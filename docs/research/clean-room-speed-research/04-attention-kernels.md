# 04 — Attention Kernels Across the Three Engines

*Cross-cutting volume. Sources: ninfer at `dc60e8e9…`, Strata at
`7db50583…`, vLLM at `974bded8…` (full hashes in volume 00). Paths are
relative to each engine's tree and prefixed with the engine name.*

## 1. The shared problem

Attention is where inference engines go to be memory-bound. Prefill is a
large GEMM-shaped problem — many query tokens against many keys — and
rewards tiling, tensor cores, and fusion. Decode is the opposite: one (or
a few) query tokens against the entire history, where the arithmetic is
trivial and the cost is reading every cached key and value, every token,
forever. Every technique in this volume is one of five moves against that
asymmetry: **(a)** never materialise the score matrix (online softmax);
**(b)** read fewer bytes per key/value (quantised KV, latent compression);
**(c)** read fewer keys (sparse selection, sliding windows, recurrent
replacement); **(d)** read each byte once for many queries (grouping,
batching, verify windows); **(e)** remove the work around the kernel
(fused append, fused gating, device-resident metadata, graph capture).
The three engines differ mainly in which moves they emphasise — and the
emphasis is diagnostic of each engine's whole design.

## 2. Online softmax and split-and-merge — the universal substrate

All three engines implement the FlashAttention-family structure: tile the
key/value sequence, maintain a running maximum and running sum per query
row, rescale partial outputs as each tile's maximum arrives, and never
write an N×N score matrix to memory. The differences are in how the
structure is packaged.

**ninfer** builds it into its dense causal GQA op directly
(`src/ops/softmax_attention/kernels/causal/`, shared pieces in
`tile_io.cuh`, `partition.h`, `ragged*.cuh`, `merge.cuh`, and
`kernels/softmax.cuh`). Partitions split the key range (split-K style);
each partition produces a partial result with its own running max/sum;
the `merge.*` stage combines partials with the standard rescaling. Tile
loading is `cp.async` with predicated out-of-bounds clearing — the bf16
`tile_io.cuh` comment says it "mirrors FA's predicated K/V cp.async +
Clear_OOB path" — with 16-byte vectorised loads (`VecPerRow = D/8`, eight
two-byte elements per `cp.async`), so global→shared streaming overlaps
tensor-core work on the previous tile and edge tiles need no branches.

**Strata** ships a native flash-attention implementation for the families
that need it (`native_flash_attn.hpp` / `native_flash_attn.cu` —
online-softmax, tiled) and applies the same tiling discipline inside its
QSA prompt path (`qsa_prompt_attn.cu`), where the "keys" are the *selected*
cells rather than the whole sequence. Its decode attention is dominated
not by dense flash kernels but by the sparse and recurrent mixers of §5–§6
below, which is itself the point: on Strata's hybrid models only 12 of 48
layers run attention at all.

**vLLM** does not own one flash kernel; it owns the *interface* the flash
kernels plug into. The FlashAttention backend
(`vllm/v1/attention/backends/flash_attn.py :: FlashAttentionBackend`)
wraps the vendored `vllm/vllm_flash_attn/` package; FlashInfer
(`flashinfer.py :: FlashInferBackend`) brings its own paged-KV kernels
with a plan/run split (the plan computes the work partitioning once, the
run reuses it); the Triton backend (`triton_attn.py ::
TritonAttentionBackend`) is a portable paged-attention kernel that runs
almost anywhere and parents derivatives (`triton_attn_diffkv.py`,
`rocm_rdna_attn.py`); ROCm gets AITER fused kernels
(`rocm_aiter_fa.py`). The mechanism — online softmax over tiles — is the
same; what vLLM adds is *selection machinery*: registry, lazy import,
per-(arch, head-size, KV-dtype, layer-kind) choice. The lesson cuts both
ways: vLLM can adopt a better attention kernel by registering it, while
ninfer and Strata must write it — but vLLM pays metadata-construction and
dispatch cost per step that the specialised engines engineer away (see §8).

## 3. Fused append + attend

In a naive pipeline, each decode step first writes the new K/V rows into
the cache (a scatter kernel over global memory), then launches attention
to read the cache back. ninfer's main dense op eliminates the seam: the
append-and-attend op (`include/ninfer/ops/softmax_attention.h`) appends
the current K/V rows into the paged cache *and* computes attention in the
same operator call — "the current k/v row is appended before it is
observed" — and the append crosses the persistent codec boundary
(quantising K/V into the cache's storage format, per-group scales into the
scale planes, rotation folded in where the format requires it) inside the
op. There is no separate cache-write pass, no intermediate BF16 K/V
buffer, and no extra launch. Strata's append kernels
(`kv_append_q4_step` and siblings in `kv_q4.hpp`/`kv_q8.hpp`) similarly
fuse the codec into the append: the write path quantises (and for Q4,
rotates) as it writes, and in streaming mode writes through to the host
copy in the same operation. vLLM's backends receive slot mappings in
metadata and the cache write is part of the attention backend's forward
in the paged kernels — the same fusion, expressed through the metadata
contract rather than an op contract. The general principle, worth stating
because it recurs in volume 09: **the cache write and the cache read are
one kernel's two halves; any design that separates them pays a full
global-memory round trip for the newest rows on every token.**

## 4. Grouped-query handling and the read-once principle

All three engines serve GQA models, where several query heads share one
KV head, and all three exploit the sharing structurally rather than by
replicating KV. ninfer's registered dense profiles make the group the
kernel's unit of work: `[D,Hq,Hkv] = [256,24,4]` (group 6) and
`[256,16,2]` (group 8), with kernel files named `grouped_mma.*` — one KV
tile is loaded once and consumed by the whole query-head group through
the MMA pipeline. Strata's QSA block-union (§5) is the same principle one
level up: selections are unioned per group so a selected block is loaded
once. vLLM's backends inherit GQA handling from their underlying kernels
(FlashAttention/FlashInfer both treat the KV head as the shared resource),
with head counts and group sizes flowing through metadata. The contrast
is in *where the grouping is decided*: compile-time registered profiles
(ninfer), compile-time geometry (Strata), runtime metadata (vLLM) — in
decreasing order of specialisation and increasing order of flexibility.
## 5. Sparse attention: QSA in two engines, lightning indexing in the third

Sparse attention attacks move (c): if only a small subset of past
positions matters for the next token, score cheaply, select, and attend
densely over the selection. Both ninfer and Strata implement the Qwen
QSA design, and their implementations are instructively parallel — same
algorithm family, independently engineered.

**The indexer.** Both engines give the indexer a low-dimensional head
(dim 128 in both: ninfer's `QsaProjectionView` with separate
`index_query`/`index_key` projections; Strata's `qsa.hpp` contract with
`idx_dim 128`, `idx_block 4`). The indexer maintains its own small KV
(the "indexer tail" / QSA tail state), which both engines treat as
first-class checkpointable state — ninfer stores it in context-pool
records, Strata includes it in `ConversationCheckpoint`. This detail
matters more than it looks: a sparse engine whose indexer state cannot be
checkpointed cannot offer exact prefix reuse for its sparse layers.

**Selection.** Strata's contract fixes a selection budget
(`idx_top_k 2048`; selection width `min(n_kv, idx_top_k + idx_block − 1)`)
and offers a two-pass score/select split for very long contexts. ninfer's
sparse GQA kernel works from **block-union** selection: per-query-head
selections are unioned into shared 64-row blocks (the "union8" and "sub4"
kernels split the union work differently), so the main kernel loads each
selected KV block once for the group rather than once per head — move (d)
applied inside move (c). ninfer's Spark kernels additionally pipeline
tile loads with double buffering, and a named commit eliminates union8
register spills (a spilled inner loop taxes every tile through local
memory). Both engines fuse a **sigmoid gate** into the attention
epilogue: Strata's `native_qsa_gate_apply` documents q_full rows as [query
channels, gate channels] with output = attn·sigmoid(gate); the gate is
part of the Q projection's second half, applied as results are written,
never as a separate pass.

**vLLM's sparse paths** live in the MLA subpackage: `indexer.py`
implements the lightning-indexer top-k sparse selection for DeepSeek-style
models, with sparse decode kernels `flashmla_sparse.py` and
`flashinfer_mla_sparse*.py` (including SM90/SM120-specific variants), and
the experimental `turboquant_attn.py` / `ultraquant_attn.py` backends
explore quantised-KV attention. The architectural difference is again
packaging: in vLLM sparsity is a *backend choice* the registry can make
per layer (via the composite backend, §7); in ninfer and Strata it is the
model's *architecture*, compiled into the program/geometry.

**Cost shape.** Once context exceeds the selection budget, sparse
attention's per-token cost is roughly constant in context length — the
property behind Strata's published 262K-context decode rates on a 12 GB
card and ninfer's QSA work on Spark. The price is the indexer's own cost
(small, low-dim), selection metadata traffic, and a correctness surface
(the selection must be good enough; both engines treat indexer quality as
a model property, not an engine knob).

## 6. MLA: latent compression as an attention technique

Multi-head latent attention (DeepSeek-style) compresses K/V into a single
low-rank latent per token; attention is computed against the latent, with
up-projections absorbed into the query/output side where the algebra
allows. The win is move (b) at its strongest: KV bytes per token become
the latent width rather than heads×dim, and decode bandwidth falls in
proportion.

**ninfer's KPool-MLA** (`include/ninfer/ops/kpool_mla.h`,
`src/ops/softmax_attention/kpool_mla/` with `indexer/`, `prepare/`,
`sparse_mla/`) combines MLA with sparsity: a pooled key index is
maintained, and the sparse MLA kernel attends over selected latent
entries. Its contract carries the same graph discipline as QSA — a kernel
chain "with the same node count across K2..M1" buckets, patchable by both
`cudaGraphExecKernelNodeSetParams` and `cudaGraphExecUpdate` — because in
ninfer even the exotic attention must remain graph-patchable.

**Strata's MLA** (`engine/include/strata/kernels/mla_latent_attn.hpp`,
`mla_latent_attn.cu` with `mla_latent_attn_tc.inc` tensor-core and
`mla_latent_attn_wmma.inc` WMMA variants) is a direct latent-attention
kernel family: K/V stored as the single compressed latent, up-projections
absorbed/fused per variant. Ling-2.5's mix of MLA with KDA layers shows
the family engines absorbing yet another mixer kind into the same
framework.

**vLLM's MLA** is the most elaborated: a whole subpackage with prefill
and decode *separately* selected (`mla/prefill/selector.py`,
`registry.py` choosing among FlashAttention, FlashInfer, AITER, TRTLLM
ragged, CPU SDPA for prefill; `flashmla.py`, `cutlass_mla.py`,
`flashinfer_mla.py` and sparse variants for decode). The prefill/decode
split is the recurring vLLM pattern: the two phases have opposite
bottlenecks, so they get different kernels behind one contract. The KV
side is where MLA pays twice in vLLM: the cache stores the latent
(volume 05), so MLA shrinks both bandwidth and capacity pressure.

## 7. Sliding windows, relative positions, packed segments, hybrid dispatch

**Sliding-window attention** bounds the visible key set per query,
turning long-context attention from O(T) per token into O(window). The
engines differ in mechanism: ninfer offers it as a dedicated op family
(`sliding_window_attention.h`) and, more distinctively, pairs it with a
*cyclic* KV cache (§05) so window layers need no page table at all;
Strata's window handling lives in its KV managers and Metal window
machinery; vLLM allocates window layers a bounded rolling block set
through the sliding-window single-type KV manager, and passes window
parameters in metadata so kernels skip out-of-window blocks rather than
masking after computing scores. **Relative attention** (ninfer's
`relative_attention.h` family, with a separate prepare stage) serves
architectures with per-position relative bias/geometry without
contaminating the main causal path. **Packed non-causal attention**
serves vision/bidirectional segments: ninfer's packed overloads run
block-diagonal attention over `cu_seqlens` segments (profiles D ∈ {64,72},
Hq=Hkv=16, with an equal-length overload that "needs no workspace or
descriptor-setup launch"); vLLM routes multimodal encoder attention
through its encoder machinery and encoder CUDA graphs; Strata's image
pipeline (DiT) has its own GEMM/attention path under `engine/src/image/`.
**Hybrid dispatch** — different layers using different attention kinds in
one model — is handled by ninfer at program-build time (the program *is*
the layer sequence), by Strata at geometry-compile time (36 GDN + 12 QSA
is a compile-time fact), and by vLLM at runtime through
`composite.py :: CompositeAttentionBackend`, which dispatches layers to
different sub-backends within one request. Same problem, three binding
times — the single clearest illustration in this set of the
specialisation/generality axis.

## 8. Metadata, buckets, and the work around the kernel

Attention kernels are fast; attention *steps* are fast only if everything
around the kernel is also cheap. Three mechanisms recur. **Device-resident
metadata:** ninfer's dense op takes `positions`, `valid_columns`, and
`kv_table_rows` as device tensors and states that topology is "never
inferred by copying device metadata to the host"; vLLM builds block
tables, slot mappings and cumulative lengths into preallocated buffers in
the GPU runner (`input_batch.py`, `block_table.py`) so the steady-state
loop allocates nothing; Strata's graph rules require anything that
changes per step (position, page-table base, token id) to live in device
buffers, never in kernel arguments. **Length bucketing:** ninfer
parameterises attention and its graphs by discrete context buckets
(`ContextBucket::K2` … M-scale; a frontier selects the smallest covering
bucket), paying some padded work inside a bucket to keep kernel schedules
and graph node counts fixed; vLLM's equivalent is the CUDA-graph
batch-size ladder with padding; Strata's is the compiled window width
(`STRATA_WINDOW_MAX_T`). **RoPE handling:** all three fuse rotary
embedding into Q/K production rather than running a separate pass;
Strata adds YaRN scaling (`rope_scaling.hpp`: `mscale = 1 + 0.1·ln(F)`)
for long-context temperature correction, and multi-axis RoPE (`mrope.hpp`)
for vision; ninfer fuses RoPE with RMSNorm (`rmsnorm_rope`) so the
normalised, rotated tensor is produced once.

## 9. Comparison table

| Mechanism | ninfer | Strata | vLLM |
|---|---|---|---|
| Dense decode attention | Own grouped-MMA paged kernels, per format | Native flash + family kernels | Registry: FA / FlashInfer / Triton / AITER |
| Append fusion | Append+attend single op, codec inside | Append kernels fuse codec (+host write-through) | Slot-mapping metadata; write inside backend forward |
| Sparse selection | QSA indexer + block-union 64-row blocks | QSA indexer, top-k 2048 budget, two-pass option | MLA lightning indexer; sparse MLA kernels |
| MLA | KPool-MLA (pooled index + sparse MLA) | Latent kernel family (TC/WMMA variants) | MLA subpackage, prefill/decode separately selected |
| Window layers | Dedicated op + cyclic ring cache | KV-manager/window machinery | Rolling block set via single-type manager |
| Recurrent replacement | GDN/KDA first-class ops + replay | GDN 36/48 layers, megakernel + chunked prefill | GDN/Mamba backends behind the same interface |
| Metadata discipline | Device tensors; no host inference | Device buffers only (graph rule) | Preallocated persistent input batch |
| Length specialisation | Context buckets K2…M | Compiled geometry + window width | Graph ladder + padding |

## 10. The tensions

Three honest tensions emerge. First, **sparsity vs generality**: QSA-style
selection is the strongest long-context lever in the set, but it is a
*model architecture* feature — an engine can only exploit it for models
trained with an indexer, which is why vLLM's sparse support clusters
around MLA models and why neither engine retrofits sparsity onto dense
models. Second, **binding time**: every step from runtime metadata (vLLM)
to compiled geometry (Strata) to registered profiles (ninfer) trades
flexibility for per-step overhead removed; there is no free end of this
axis. Third, **the kernel is no longer the bottleneck**: in all three
trees, as much engineering surrounds attention (metadata, buckets,
append fusion, graph patchability, checkpointable indexer state) as
inside it — a reader planning attention work should budget accordingly.

## 11. Deepening: three mechanisms that reward a second look

**Context buckets as an attention feature (ninfer).** It is easy to file
bucketing under "graph plumbing", but in ninfer it reaches into the
attention kernels themselves: the dense op's visible-key cap is *defined*
by a bucket (`kCausalAttentionMaximumVisibleKeys =
context_bucket_tokens(ContextBucket::K256)` in `softmax_attention.h`),
and QSA/KPool-MLA kernel chains are authored to keep the same node count
across the K2..M1 bucket range. The bucket is therefore a *kernel-design
unit*: tile schedules, partition counts and merge shapes are tuned per
bucket, and a request's frontier selects the smallest covering bucket at
runtime. The cost — padded work inside a bucket — is bounded by bucket
granularity; the benefit is that no attention kernel ever faces an
unseen length. An engine adopting buckets should expect to tune bucket
boundaries against its real context-length distribution, not copy
ninfer's.

**Query swizzles and cache locality in the indexer (Strata).** Sparse
attention's hidden cost is the indexer's own memory pattern: scoring
requires reading index keys for every candidate block, in an order
dictated by the selection algorithm rather than by the memory layout.
Strata's per-family query-layout swizzles (`gfx906_qsa_query_swizzle_probe.cpp`,
bench `2026-10-11-gfx1100-qsa-scores`) reorder indexer queries so score
computation reads KV in warp-friendly order — a reminder that in a
sparse kernel, the *gather* is the kernel, and layout work on the gather
side pays like arithmetic work on the dense side. The same instinct
appears in ninfer's block-union (selection layout chosen for the main
kernel's loads) and in vLLM's MLA sparse kernels' SM90/SM120-specific
variants. Any engine implementing sparse attention should budget as much
design time for selection *layout* as for selection *quality*.

**Hierarchical and experimental sparse paths (vLLM).** The corpus notes
two vLLM subsystems that extend the sparse story beyond per-layer
selection: `vllm/v1/hisparse/` (hierarchical sparse attention support)
and the `turboquant_attn.py` / `ultraquant_attn.py` experimental backends
(quantised-KV attention). Their presence in the tree — behind the same
backend interface as FlashAttention — demonstrates the registry's real
value for attention research: a new attention idea becomes a backend
registration and an A/B comparison, not a fork of the engine. The
contrast with ninfer/Strata is not that they cannot experiment (their
per-family kernel trees are experiments that landed), but that their
experiments are *compiled in* per model/geometry, while vLLM's are
*runtime-selectable* per deployment. For attention specifically — where
the best kernel changes with head dim, KV dtype, context regime and
silicon generation simultaneously — runtime selectability is worth real
performance in aggregate, paid for with the metadata discipline of §8.
