# 02 — Strata Deep Dive

*Source: Strata at `7db50583baa0cb355bcb156cd51651260c771546` (main), MIT
License (© 2026 Niko1221 and the Strata contributors), upstream
https://github.com/Niko1221/Strata. Strata vendors parts of llama.cpp/ggml
under MIT and carries further third-party notices in `notices/` (DFlash2
drafter kernels by tjm8874/Jesús Gulfo, MIT; Inkling-2-Mini-DFlash2 drafter
weights, Apache-2.0; a web font, SIL OFL 1.1; a speed-projection vector,
Qwen Community License 1.0; Qwen4 tokenizer fixtures, Apache-2.0). All
paths below are relative to that tree.*

## 1. Identity: a memory-hierarchy engine

Strata is a local, single-user-first inference product whose central
problem is deliberately hostile: run very large sparse Mixture-of-Experts
models — headline Qwen3.8-Flash-Next / Qwen4-35B-A3B class models with
24,576 routed experts (512 per layer × 48 layers), plus Tencent Hy4-Flash,
Ling, Inkling-2-Mini, Qwen3.5/3.6-35B-A3B, DeepSeek-style MLA models and an
image (DiT) pipeline — on a consumer desktop with 6–32 GiB of VRAM,
32–128 GiB of RAM and an NVMe SSD, at speeds a datacentre engine would be
proud of. Its answer, stated in `docs/HOW_IT_WORKS.md`, is **tiering**: the
GPU holds what every token needs plus the hottest experts, RAM holds every
expert pinned, the CPU computes cache misses *in parallel* with the GPU
instead of feeding them over PCIe, and the SSD holds only a giant
n-gram/PLE lookup table read a few 90-byte rows at a time.

Everything else follows from that one decision. Strata is not "a faster
GEMM library". It is a memory-hierarchy engine: most of its 2,983 files
under `engine/` exist to decide *where* a byte lives, *when* it moves, and
*which processor* touches it, and to make the common case — the expert is
already resident, the prefix is already cached, the draft is accepted —
cost almost nothing. The project's own rule of thumb, from
`docs/DETAILS.md`, states the economics plainly: *more VRAM beats a faster
GPU*, because each extra GiB holds ≈700 more experts and every resident
expert is CPU work that never happens.

The product shape wraps the engine: a Tauri desktop app (`app/desktop/`)
that downloads the correct engine build for the detected GPU on first
start; a Node web host (`app/host/`) with chat UI and a live Monitor
(tok/s, tier hit rates, VRAM); a Python terminal and server (`terminal/`)
exposing OpenAI- and Anthropic-compatible HTTP on `127.0.0.1:8080` plus an
MCP server and calibration/profiling tools; the C++20 engine (`engine/`);
and tools (`tools/`) for profile building and quant/pack production.
Headline measured results from the project's own docs (RTX 5070 12 GB,
Ryzen 5 7600, Qwen3.8-Flash-Next ISTA packs, MTP on): prompt processing
1,300–2,200 tok/s from 4K–128K context (≈1,300 at the full 262K), decode
43–93 tok/s depending on quant and context, speculative acceptance
2.4–3.2 tokens per verify pass.

## 2. Architecture map and two design habits

```
engine/
  include/strata/          public headers, organised by subsystem
    artifact/   .strata + GGUF readers, dequant, family/layout detection
    core/       session, weights, expert cache, MTP, graph registry, VMM,
                conversation cache, geometries, ~150 small policy headers
    kernels/    kernel contracts: QSA, GDN, KV (q8/q4/stream), sampler,
                n-gram/PLE, MMVQ, megakernel, NVFP4, MLA, DFlash2
    hy4flash_gguf/  Hy4 engine contracts
    image/      DiT GEMM, Qwen-Image (qi21) pipeline
  src/
    core/       the main loop: session.cpp, verify.cpp, mtp.cpp, graph.cpp,
                expert_cache.cpp, weights.cpp, device.cu, pinned.cu, vmm.cpp
    kernels/{cuda,hip,cpu}/  backend kernels (the CUDA dir is also HIP source)
    prefill/    prompt path: gemm.cu, moe_fused*.cu, gdn_chunk.cu, prefill.cpp
    spec/       speculative controller, draft policy/sources, suffix drafter
    program/    generation driver (generate.cpp), batch groups
    qwen35/ hy4flash/ hy4flash_gguf/ ling32/ inkling2/ image/  family engines
    mgpu/ comm/ split/ tp/   multi-GPU
    ngram/ quant/ artifact/ bridge/ platform/ plan/
  metal/        standalone Apple Silicon project (MSL kernels + compat shim)
  sycl/         standalone Intel Arc project (oneAPI SYCL + oneMKL)
  spark/        DGX Spark (GB10, aarch64) build script
  third_party/  strata-ggml (vendored ggml fork), ggml headers,
                strata-gguf-py (HF→GGUF converter), stb, zstd-dec
  tests/        hundreds of parity/bench/rule tests, per subsystem
  bench/        micro-benchmarks (GDN chunk, QSA prompt attention, fusions)
```

Two habits explain most of the tree's size. First, **policy as headers**:
hundreds of tiny headers under `include/strata/core/` (`kv_grow_rules.hpp`,
`pin_budget.hpp`, `low_vram_rules.hpp`, `draft_cap.hpp`,
`q4_arch_switch.hpp`, …) each encode one measured decision rule as pure,
unit-tested functions, so the hot loops stay free of heuristics and every
rule has a `*_test.cpp` beside the code that uses it. Second, **parity as
a way of life**: nearly every kernel has a `*_parity.cpp` pinning its
arithmetic bit-for-bit (or to a stated tolerance) against a reference —
which is what makes aggressive kernel rewrites safe to land.

The build system (`engine/CMakeLists.txt`, project `strata 0.1.78`, C++20)
is a thin orchestrator including per-backend files from
`engine/cmake/backends/`, plus `strata_geometry.cmake` (compile-time model
geometry, `-DSTRATA_GEOMETRY=`, default `flash_next`),
`strata_ggml.cmake`, and `strata_symbols.cmake`. Backends are mutually
exclusive options; CUDA requires sm_80+ and the build *refuses* older
arches rather than silently producing a slow binary.
`STRATA_WINDOW_MAX_T` (auto = 64 on Blackwell builds, 16 on HIP, 8 on CUDA)
compiles the verify/batch window width. A portable release mode pins an
AVX2 baseline for ggml-cpu while Strata's own AVX-512 kernels remain
runtime-dispatched per file.

## 3. Six backends, one host codebase

The engine is C++20 throughout. GPU code is CUDA C++ for NVIDIA, the *same*
`.cu` sources recompiled as HIP for AMD, SYCL/C++ for Intel Arc, and Metal
Shading Language plus Objective-C++ for Apple Silicon. The architectural
choice that makes this tractable: **one host codebase, many device
runtimes**, achieved by compat shims rather than forks. The Metal project
compiles the shared host sources from `engine/src/` *unchanged*, putting
`include/metal_compat` first on the include path so CUDA-runtime names
resolve to a Metal device runtime (`engine/metal/src/gpu/runtime.cpp`,
metal-cpp). HIP does the identical trick with
`engine/include/strata/hip_compat/` (its own `cuda_runtime.h`,
`cublas_v2.h`, `cuda_fp16.h`, plus `dp4a_rdna1.hpp` intrinsics); SYCL
follows the same pattern from `engine/sycl/`. The payoff: scheduling,
caching, speculation and sampling logic exist once; only kernels and the
device runtime are per-backend. An optimisation to the shared loop lands
on every backend at once.

| Backend | Build | Strategy | Hardware |
|---|---|---|---|
| CUDA | `STRATA_ENABLE_CUDA` | Native `.cu` in `engine/src/kernels/cuda/`, `engine/src/prefill/` | NVIDIA sm_61 via dedicated paths through sm_120; main kernels guarded to sm_80+ |
| HIP wave32 | `STRATA_ENABLE_HIP` | Same engine, HIP toolchain, RDNA-tuned kernels (`rdna_mmvq.cu`, `rdna_gr.cu`, `hip_unsloth_wmma.cu`, `hip_unsloth_dp4a.cu`) | gfx1010–gfx1201, Strix Halo gfx1151 |
| HIP wave64 | `STRATA_HIP_GFX906` | The CUDA targets themselves compiled as HIP through `hip_compat/` | gfx906 (MI50 / Radeon VII), wave64 |
| SYCL | `STRATA_ENABLE_SYCL` → `engine/sycl/` | Separate project; unported host sources + SYCL kernels; icpx + oneMKL | Intel Arc (Battlemage/Xe2 focus), experimental |
| Metal | `engine/metal/` | Shared host sources over the shim + MSL kernels compiled at runtime | Apple Silicon M1+, macOS ≥15 |
| CPU-only | default | ggml-cpu experts + Strata AVX kernels, runtime ISA dispatch | AVX2 floor portable |

Inside CUDA/HIP, per-era kernel families are selected at runtime by arch
probes (`arch_probe.hpp`, `arch_defaults.hpp`, `sm75_series.hpp`,
`sm120_series.hpp`, `volta_forever.hpp`, `tc_sm75.hpp`): Pascal gets
`q8_sm60.cuh` and TQ lookup-table i8; Volta gets `i8h_volta.cuh` and WMMA
prompt attention; Turing gets tensor-core GEMV; sm_80+ gets tf32 MMA and
cp.async double-buffered dequant (`dense_q6k_cpasync.cuh`); sm_120 gets
native NVFP4 decode and 64-row verify windows; AMD families get their own
DP4A/WMMA compat, community SDWA tuning, QSA score swizzles, and
hipBLASLt/rocBLAS tuning tables. Runtime arch probing with per-device
default tables means the *same binary* picks sane switches per card.
Checked and absent: there is **no Vulkan, OpenCL, DirectML or WebGPU
backend** — `engine/cmake/backends/` contains only bridge, clean_p2(+neon),
comm, cpu, cuda, hip, metal, mgpu, quant, sycl.
## 4. Request lifecycle

Entry points include the `strata-device` planner binary
(`engine/src/core/device_main.cpp` — probes hardware, sizes caches, prints
FITS/does-not-fit verdicts), loader and overlap mains, per-family mains
(`qwen35/q36_main.cpp`, `inkling2/ink_main.cpp`, `image/qi21_image_main.cpp`,
`plan/plan_main.cpp`, `mgpu/topo_main.cpp`), and the long-lived serving
process driven by the Python server over its per-model config
(`strata-<model>.json`: engine `args` + `env`), with lazy load, idle
unload, and `/load`/`/unload` endpoints. One request's life:

1. **Admission & conversation match.** The server hands tokens to the
   engine session (`engine/src/core/session.cpp`, `SessionState`). The
   conversation cache (`conversation_cache.hpp`, `conversation_buffer.hpp`,
   `conversation_snapshot.hpp`, `conversation_segment_pool.hpp`,
   `conversation_spill.hpp`) tries to reuse a parked conversation: exact
   token-prefix equality plus image identity plus steering mode are all
   required for a hit. Checkpoints snapshot not just KV but the GDN
   recurrent state, PLE history, QSA indexer tails and block positions
   (`ConversationCheckpoint`), so a resumed conversation recomputes *no*
   stateful layer. Periodic checkpoints are also taken *inside* long
   prompts (`prompt_checkpoint_grid.hpp`), so an interrupted 200K prompt
   resumes mid-prefill.
2. **Prefill.** New tokens are processed in chunks of up to 8,192 by the
   prompt kernels (§9): fused QSA/GDN prompt attention, BLAS or fused-KQ
   expert GEMMs, expert streaming over PCIe overlapped with attention, and
   a CPU share of expert rows computed on host cores concurrently. Only
   the *new* suffix is read.
3. **Decode — verify windows, not single tokens.** A window of up to
   `STRATA_VERIFY_MAX_T` rows (8 default CUDA, 16 HIP, 64 Blackwell) is
   assembled from drafts (MTP head, DFlash2 block drafter, suffix/prompt
   lookup, n-gram — §10), then **one** pass over all layers verifies the
   whole window (`engine/src/core/verify.cpp`,
   `engine/include/strata/kernels/verify_kernels.hpp`). Accepted tokens
   commit; the first rejected position is corrected by the model's own
   logits. This is the single largest decode-speed lever: it amortises
   the per-token fixed cost of 48 layers over 2.4–3.2 accepted tokens.
4. **Per layer, per window:** hyper-connection gated residual (`fused_gr`
   kernels) → mixer (GDN recurrent scan on 36 of 48 layers, QSA sparse
   attention on 12 — §5) → router (top-10 of 512) → expert split three
   ways: VRAM-resident grouped kernel, PCIe-share streamed to GPU, CPU
   pool in pinned RAM (§7) → shared expert + PLE embedding add → next
   layer.
5. **Head & sampling.** The LM head runs over the window rows; sampling is
   a fused GPU chain (§11). Per-request tier statistics (`ram_blobs`,
   `file_blobs`, `drafts_offered/accepted`, `hit_rate`, `pcie_share`) are
   recorded for `/metrics` and the Monitor.
6. **Adaptation between windows.** The adaptive expert tier observes
   routing counts and swaps VRAM cache slots toward the current
   conversation (§7); the KV pool may grow into freed expert slots
   (`--kv-grow`, §6); conversation state is checkpointed for the next turn.

Why this shape is fast: state reuse is *total* (prefix reuse covers KV and
recurrent, convolutional and indexer state, because all of it is
checkpointable bytes, not recomputed activations); the serial bottleneck
is attacked directly — `expert_cache.hpp`'s header records the measurement
that shaped the engine: CPU expert bytes were ~663 MB/token at ~40 GB/s ≈
16 ms of a ~53 ms token, 96% exposed because the residual chain is serial;
and fixed costs are paid once per window, not per token.

## 5. Attention and sequence mixers: QSA, GDN, MLA

Strata's headline models are *hybrid*: of 48 layers, 36 are Gated DeltaNet
(GDN) recurrent layers and 12 are attention layers (`graph.hpp`: "36 GDN
layers and 12 QSA, at indices 3, 7, … 47"). That hybrid is itself the
biggest attention saving: three quarters of layers carry O(1)-per-token
recurrent state instead of a growing KV cache.

**QSA — sparse attention.** QSA does not attend to the whole context. An
indexer first scores KV blocks and selects a budget of cells; attention
then runs only over the selection. Contracts: `engine/include/strata/kernels/qsa.hpp`
(shapes: indexer heads, `idx_dim 128`, `idx_block 4`, `idx_top_k 2048`
selection budget; selection width `min(n_kv, idx_top_k + idx_block − 1)`),
`native_qsa.hpp`, `native_qsa_indexer.hpp`, `native_qsa_score.hpp`,
`qsa_decode_attn.hpp`, `qsa_prompt_attn.hpp`, `qsa_select.hpp`. Kernels:
`engine/src/kernels/cuda/qsa.cu`, `native_qsa.cu`, `native_qsa_indexer.cu`,
`native_qsa_score.cu`, `qsa_decode_attn.cu`, `qsa_pattn.cu`,
`qsa_prompt_attn.cu`, `qsa_select.cu`; Metal: `qsa.metal`, `qsa2.metal`,
`qsab.metal`, `qsa_prompt.metal`. The indexer head is low-dimensional
(128-wide) with its own small KV — the "indexer tail" kept in checkpoints
— and top-k block selection produces a compact id list the attention
kernel gathers from the paged KV pools. Cost per token is therefore
roughly constant in context length once the context exceeds the selection
budget — this is how 262K contexts decode at 50–60 tok/s on a 12 GB card
(project's figures). A two-pass variant splits score/select for very long
contexts. The attention output is multiplied by a sigmoid gate from the
second half of the Q projection (`native_qsa_gate_apply`: q_full rows are
[query channels, gate channels], output = attn·sigmoid(gate)) — fused into
the attention epilogue. Per-family query-layout swizzles reorder indexer
queries so score computation reads KV in warp-friendly order. RoPE uses
YaRN scaling (`rope_scaling.hpp`, `native_rope.hpp`, `mrope.hpp` for
vision): YaRN's `mscale` temperature correction `1 + 0.1·ln(F)` is applied
in the scaling header, keeping long-context attention temperature at its
trained value without extra passes.

**GDN — recurrent layers.** Contracts/kernels: `gdn.hpp`, `fused_gdn.hpp`,
`native_gdn.hpp`, `native_gdn_preprocess.hpp`, `gdn_pairing.hpp`; CUDA
`gdn.cu`, `fused_gdn.cu`, `native_gdn.cu`, `megakernel_gdn.cu`; prefill
`engine/src/prefill/gdn_chunk.cu`; Metal `gdn.metal`, `gdn_prompt.metal`.
Decode is a recurrent state update — fixed-size state per layer, no KV
growth — fused into a megakernel variant (`megakernel.hpp`) that keeps the
whole layer's small ops in one launch. Prefill uses the chunked parallel
form (`gdn_chunk.cu`, bench `engine/bench/gdn_chunk_bench.cpp`): the
sequence is split into chunks, each chunk's intra-chunk part computed as
matmuls (tensor-core friendly, WY representation — Metal names its variant
`gdn_cprep2`/`gdn_cstate2` with GC=32 simdgroup-matrix scan) while
inter-chunk state is carried by a scan, converting an inherently serial
recurrence into GEMM-shaped work for long prompts. The GDN layer's
QKV/z/a/b projections are issued as *one* GEMM (`gdn_fused_inputs` on
Metal; `fused_gdn` on CUDA), and the gated-residual + norm epilogues are
fused (`native_gr_norm.hpp`, `native_gr_postops.hpp`, `fused_gr.hpp`,
kernels `fused_gr.cu`, `gr.cu`, `rdna_gr.cu`) — the "GR" machinery that
wraps every layer.

**MLA — latent attention.** `engine/include/strata/kernels/mla_latent_attn.hpp`
with `mla_latent_attn.cu` (+ `mla_latent_attn_tc.inc`,
`mla_latent_attn_wmma.inc`) implements DeepSeek-style multi-head latent
attention: K/V are stored as a single compressed latent, so the KV
footprint per cell is the latent width rather than heads×dim, and the
up-projections are absorbed/fused per variant. Ling-2.5 additionally mixes
KDA layers (`engine/src/ling32/`). For families that need it,
`native_flash_attn.hpp/.cu` provides a native flash-attention
(online-softmax, tiled) implementation — running max/sum rescaling over KV
tiles so no full score matrix is ever materialised — and the QSA prompt
path applies the same tiling discipline over the *selected* cells.
Kernels are compiled per **geometry** (`STRATA_GEOMETRY`,
`geometry.hpp`, `geometries/*.hpp`): head counts, head_dim (256 for QSA KV
heads; indexer dim 128), GDN dims and expert shapes are compile-time
constants for the target family, letting compilers unroll and size shared
memory exactly. Runtime "native" variants pin llama.cpp-derived F32
arithmetic where bitwise parity with the reference matters (headers state
the pinned upstream commit).

## 6. KV cache: quantised, paged, streamed, elastic

KV lives in per-layer pools addressed through a **page table** (`page_table`
+ `step` index arrays appear in every KV kernel signature, e.g.
`kv_append_q4_step` in `engine/include/strata/kernels/kv_q4.hpp`). Cells
are one token × one layer. Kernels never assume contiguity of a sequence's
cells, which is what enables prefix sharing, streaming residency and
elastic growth. Contracts: `kv_q8.hpp`, `kv_q4.hpp`, `kv_fp8.hpp`,
`kv_stream.hpp`; kernels `engine/src/kernels/cuda/kv_q4.cu`, `kv_q8.cu`,
`kv_stream.cu`; Hy4 has its own `hy4flash_gguf/kv_cache.hpp/.cu`; Inkling's
variant is documented in `docs/INKLING_KV.md`.

**Three storage precisions (plus FP8).** (1) **INT8** (default,
`--kv int8`): per-cell K and V in 8-bit with scales; 1,056 B per cell.
(2) **Q4_0 with Hadamard rotation** (`--kv q4_0`, from PR #21): K and V are
rotated by the orthonormal 256-point Walsh–Hadamard matrix H before q4_0
quantisation (block of 32: fp16 scale + 16 B codes = 18 B; 144 B per head
per cell, 576 B per cell total — ~45% smaller than INT8). Rotation spreads
outlier channels over all 256 dims, making 4 bits usable. Because H is
orthonormal and self-inverse, the query is rotated the same way
(`<Hq,Hk> = <q,k>`, scores unchanged), attention output is rotated back,
and only the rounding is lossy (project-measured: ~4% *faster* at 128K;
perplexity +8–12% on long documents, needle tests pass —
`docs/DETAILS.md`). The FWHT itself is a GPU kernel (`fwht256_cuda`, scale
1/16). (3) **K8V4** (`--kv k8v4`): keys stay 8-bit, values rotated 4-bit:
23% less memory than INT8, more precise than q4_0 on long documents,
prompts 2–5% slower. (4) **FP8 KV** (`kv_fp8.hpp`) where E4M3 storage is
native.

**KV streaming (host-resident KV).** `--kv-streaming` + `--kv-resident N`
(default N=32768): the full KV lives in a **pinned host copy**
(`KvHostPools`); only the blocks attention is about to read are resident
in VRAM, in the same block granule for both INT8 and Q4. Append kernels
write through to the host copy and to VRAM only if the block is resident.
Cost: ~13.7 KB of pinned RAM per context token (1.7 GB at 128K); benefit:
VRAM that would hold cold KV instead holds thousands more experts. Setup
enables it from 64K context when RAM allows; never under WSL (driver
pinning limits). Host registration is tunable (`STRATA_KV_HOST_REGISTER`,
`kv_host_dma.hpp`, DMA batching in `dma_batch.hpp` / `docs/BATCHED_DMA.md`,
prefetch in `docs/KV_PREFETCH.md`).

**Elastic KV growth (`--kv-grow`).** The KV pool takes VRAM only for cells
actually reached; the expert cache holds the rest and **gives slots back
as the context grows** (`kv_grow_rules.hpp`, `ink_kv_grow.hpp`,
`ink_kv_reserve.hpp`). Preconditions are checked and reported (single GPU,
expert profile present, whole KV in VRAM, all experts in RAM). On HIP it
is implemented over virtual memory management (`vmm.hpp`/`vmm.cpp` —
reserve address space, commit pages on growth); the HEAD-adjacent commit
`5173db096` fixed its race: "the elastic K/V maps a pool's chunks before
it zeroes any of them" (`pool_grow`). It pays on ≤24 GB cards at ≥128K
context.

**Prefix/conversation caching.** Checkpoints store KV as byte prefixes of
the cell-major pools; segment pools (`conversation_segment_pool.hpp`)
share unchanged message-boundary segments across branches
(`docs/MESSAGE_BOUNDARY_CACHE.md`); spill to disk (`conversation_spill.hpp`,
`conversation_file.cpp`) parks cold conversations; a shared-prefix pin
(`pin=N`) makes a checkpoint unevictable for fan-out queries. Eviction is
LRU over parked conversations with pinned exemptions (`window_evict.hpp`,
`park_pool_policy.hpp`). Prompt processing keeps persistent workspace
buffers sized to the chunk and grown monotonically (§12 on Metal).

Why it is fast/lean: quantised KV halves (or better) the bytes attention
must read at long context — attention at 128K+ is bandwidth-bound, so KV
precision *is* attention speed. Paging + streaming + elastic growth
convert KV from a fixed VRAM tax into a pay-for-what-you-reach cost, and
every byte saved converts directly into expert-cache slots (≈700
experts/GiB), which is decode speed.
## 7. MoE expert tiering — the heart of Strata

A Flash-Next-class model has 24,576 experts; a token routes to 10 per
layer × 48 layers = 480 expert evaluations, but the union over a
conversation is Zipf-distributed — a few thousand experts do most of the
work. Strata's answer is a tiered cache with three main tiers and two more:

1. **VRAM expert cache** (`engine/src/core/expert_cache.cpp`,
   `engine/include/strata/core/expert_cache.hpp`). Slots of packed expert
   blobs in VRAM, indexed by a residency table answering
   `(layer, expert) → slot | −1` (`kNotResident`). Filled initially from a
   **profile** (`profile.bin`, magic `STRP`, written by
   `tools/make_profile.py` from routing traces): pairs ranked by routing
   frequency. The header records why: leave-one-out cross-validated hit
   rate 0.6447 at 4,105 slots, vs 0.4864 for naive compulsory-miss
   filling — the profile is worth ~4 ms/token of CPU drain. Only 4.6% of
   (layer,token) pairs have all ten experts resident, so the design is a
   per-expert three-way split, never a per-layer grouped shortcut.
2. **PCIe share** (`--pcie-frac`, `pcie_share_rule.hpp`). A tunable
   fraction of misses is *copied to the GPU and computed there* instead of
   computed on CPU — the right choice depends on link speed vs CPU speed,
   hence `--calibrate` measures it per machine.
3. **CPU pool in pinned RAM** (`engine/include/strata/kernels/cpu/pool.hpp`,
   `pool_plan.hpp`, `engine/src/core/pinned.cu`). All experts live in
   page-locked RAM; the CPU computes misses **in place, concurrently with
   the GPU's resident experts**, and results join at the layer's
   accumulation. Thread placement is deliberate: `--pool-workers`,
   NUMA-aware pool (`cpu/numa_pool.hpp`), cgroup awareness
   (`cpu/cgroup_cpu.hpp`).
4. **File tier** (low-RAM modes): experts mmap'd from `experts.bin`/GGUF;
   Linux adds zero-copy page-cache compute (`STRATA_COLD_OVERLAP`), I/O
   prefetch threads with router lookahead (`STRATA_IO_PREFETCH`, gated by
   a usefulness judge every 16 windows), and sequential readahead —
   project-measured as cutting follow-up turns from ~65 s to ~25 s in the
   fault-bound regime.
5. **Peer/remote experts** (multi-GPU, §13): experts resident on another
   card computed there (`peer_experts.cpp`, `remote_experts.cpp`, UniEP
   multicast).

**The adaptive tier.** The static profile is only the starting point.
With `--adapt-every N`, routing counts (decayed, `--adapt-decay`) are
accumulated per window and every N windows the cache **swaps**: cold
resident experts are evicted for hot non-resident ones (`--adapt-swaps`,
default curves differ for tiny (<15%) and mid (15–65%) caches and per
backend — CUDA's mid curve is on, HIP's off, both from measurements quoted
in `docs/DETAILS.md`). `--adapt-async 1` moves swaps to a helper thread
between windows. The learned state can be persisted
(`expert_profile_save`, `rank_learned_profile`: residents first, then by
heat, then by prior rank) so the next start begins where the last ended.
An exchange-rotation mode (`STRATA_EXCHANGE_ROTATE`,
`docs/EXCHANGE_ROTATION.md`, `exchange_storage.hpp`) hands buffer ownership
over instead of copying the evicted blob back to RAM. A parallel RAM-side
adaptation (`STRATA_RAM_ADAPT`) keeps the *host* copy's hot set aligned
too. Disjoint-cache and foresight variants are also in-tree
(`docs/DISJOINT_EXPERT_CACHE.md`, `foresight_swap.hpp`, `expert_heat.hpp` in
the Hy4 engine), and router lookahead (`router_lookahead_v2.hpp`,
`route_prior.cu`) predicts next layers' experts early enough to prefetch
them from file/RAM tiers while the current layer computes.

**Routing itself.** Router kernels (`router_top10.cu`, `native_router.cu`)
compute the gate GEMV + top-10 in one fused pass; grouped execution then
sorts/batches the window's routed experts by residency and by expert id
(`mmq_resident_sort.hpp`, `moe_wave_plan.hpp`) so each resident expert is
launched once for all rows that need it, and CPU rows are packed into
per-expert batches for the pool (`batch_rows.hpp`, `own_rows.hpp` in Hy4).

**Sizing law.** `device_free_bytes()` (in `expert_cache.hpp`) decides how
many slots exist: free VRAM after dense weights, KV plan and reserves —
with special accounting on unified-memory systems (MemAvailable − 6 GiB
headroom instead of `cudaMemGetInfo`, which ignores the page cache there)
and an NVML cross-check option on Windows/WDDM. VRAM-elastic mode (§13)
can later shrink/grow the cache in 512 MiB segments at runtime.

Why it is fast: the expected cost of a token is
`hit_rate × GPU_cost + (1−hit_rate) × max(CPU_cost overlapped, PCIe_cost)`
instead of `sum of all experts from the slowest tier`. Raising hit rate
(profile + adaptation), overlapping the miss path (CPU pool beside GPU),
and shrinking miss cost (PCIe share, prefetch, zero-copy) are three
independent multipliers on the same term — and Strata pursues all three,
with measurements, per machine, via `--calibrate`.

## 8. Quantisation: formats, codebooks, fused dequant

Strata is format-plural because its models arrive from many quantisers
(ISTA-DASLab GSQ-RCO, Unsloth, Gyro, its own SQ/S packs). Supported weight
formats (per `docs/QUANTS.md` + quant headers) include: **GGML K-quants**
(Q2_K, Q3_K, Q4_K, Q5_K, Q6_K, Q4_0, Q5_0, Q5_1, Q8_0 — super-block formats
with per-block scales/mins; kernels templated per format in
`engine/src/kernels/cuda/iq_kernels.cu`, ggml-cpu for host experts);
**I-quants** (IQ1_M, IQ2_XS, IQ3_XXS, IQ3_S, IQ4_XS, IQ4_NL — codebook
formats; nibble/codebook decode in `iq_kernels.hpp`, `expert_nibble.hpp`,
CPU codebooks in `engine/include/strata/kernels/cpu/iq_avx{1,2,512}.hpp`);
**GSQ / Strata-native "S" formats** (S2/S4/S5/S6/S8 packs, the `.strata`
container's own quant layer in `engine/src/quant/` — built with *no ggml
dependency*, enforced by `tools/check_no_ggml.py` — Q4S, Q4M on Metal);
**FP formats** (FP16/BF16 dense, FP8 E4M3, MXFP8 prompt GEMM
`gemm_mxfp8.cuh`, **NVFP4** with a native Blackwell decode path
`nvfp4_decode_sm120.hpp/.cu` and CPU AVX2/AVX-512 fallbacks);
**Trellis/TQP** (TQP5/6/7 pair-trellis on Metal, TurboQuant-style TQ on
CPU); and **INT8 experts** (dense i8 tensor-core path `dense_i8_tc.hpp/.cu`).
Per-file reality: in Unsloth packs the routed experts differ per file
(e.g. UD-Q4_K_XL: gate/up Q4_K, down Q5_1, with Q8_0 islands in layers
2/4/30/46/47) while attention/SSM/shared/PLE/embedding stay Q8_0 and the
router stays F32 — the engine dispatches *per tensor, per layer*, not per
file.

**Fused dequant + GEMM/GEMV is the core trick.** Weights are never
dequantised to a scratch buffer for decode. The grouped expert kernels and
GEMV kernels read the packed bytes and expand values in registers/shared
memory inside the multiply loop: `s_gemv.cu`, `s2_gemv*.cu`, `bf16_gemv.cu`,
`q4s_expert.cu`, `s2_expert_grouped.cu`, `iq_kernels.cu` — each templated
on the quant format so the inner loop is format-specific: nibble unpack +
codebook LUT for i-quants, scale/min affine for K-quants, DP4A integer dot
where the format allows (activations quantised to Q8_1 on the fly,
`quantize_act.cu`, `q8_1_il.cuh` interleaved layout). The activation side
is quantised once per row (Q8_1 blocks) and reused across all experts of
the layer — dequant cost is paid on weights only, and even that is folded
into the dot product. The prompt path is the deliberate exception: for
large token counts the FP16 path (dequantise experts to FP16, call BLAS)
or fused-KQ MMQ-style kernels win, and `docs/QUANTS.md` tabulates per-format
× per-backend which prompt path runs (switches `STRATA_MMQ_KQ`,
`STRATA_PF_FUSED_KQ`). Formats cost nothing unless used: kernels for unused
formats are still loaded at start so no launch ever waits on module load,
and format instances are added per grouped kernel only where a shipped
file needs them (a Q6_K gate/up instance: +19 KB of sm_60 code, measured
to change expert-cache slot counts by zero).

**Calibration / pack production.** Strata's own packs (SQ-*, GSQ-RCO) are
produced by its quant tooling (`tools/squant/`,
`terminal/tools/quant_formats.py`, the `.strata` writer in
`engine/src/artifact/`), using routing-aware calibration: experts are
quantised with error compensation informed by real routing/activation
data, and per-layer mixed precision (the Q8_0 islands above) is allocated
where sensitivity demands it. Expert *pruning* is also a pack-level
technique: the Coder pack keeps 256 of 512 experts per layer chosen on
code/agent/vision data, halving RAM with the same top-10 routing. Host
dequant references for every format (`engine/include/strata/artifact/dequant.hpp/.cpp`,
`dequant_bf16.hpp`, `dequant_s2.hpp`) plus golden-vector parity
(`engine/tests/quant/quant_parity.cpp`, `golden_x86.txt`) pin x86 and GPU
dequant to identical results, which is what allows the same pack to run on
every backend.

Why it is fast: decode of an MoE token is pure weight-bandwidth — a token
reads ~1.2–2.5 GB of expert bytes depending on format (`docs/QUANTS.md`
table). Every bit removed from the format is a bit not read from
RAM/VRAM/PCIe. Fusing dequant into the dot product means the *packed* size
is also the *traffic* size — there is no FP16 shadow copy doubling
bandwidth — and codebook formats trade a register LUT for bytes, the right
trade when bandwidth, not ALU, is the wall.

## 9. GEMM/GEMV kernels and prefill

**Decode GEMV (T = 1…window rows).** `s_gemv.cu` / `s_gemv_pair.cu` — the
S-format GEMV; the *pair* variant processes gate+up together, reading the
activation row once and keeping both accumulations in registers, halving
activation traffic for the SwiGLU pair. `s2_gemv.cu`, `s2_gemv_fast.cu`,
`s2_gemv_q8.cu`, `s2_gemv_quads.cu` — Q8-activation dots, quad-row
processing (four output rows share one weight read where the window
allows). `bf16_gemv.cu` for dense BF16. `native_mmvq.cu` — MMVQ kernels:
the verify window's rows processed as a small matrix against quantised
weights, with an interleaved activation layout (`mmvq_il_parity.cpp`,
`docs/MMVQ_IL_TABLE.md`) chosen so each warp's lanes read consecutive
nibbles without bank conflicts. `vhead_bitplane.cu` — the LM head over a
248K vocabulary using a bit-plane weight layout: the head is the single
largest dense GEMV per token, and bit-planing lets the kernel stream it as
integer planes with DP4A dots. Tensor-core decode variants where the arch
pays: `moe_tc_kq_w64.cuh`, `dense_i8_tc.cu`, Blackwell NVFP4 TC decode.
Inner loops are built on 128-bit vector loads of packed weights, DP4A for
integer formats on pre-TC hardware, WMMA/MMA fragments on TC hardware, and
`__shfl` warp reductions; on CPU the same rows run AVX-512 → AVX2 → AVX1
kernels selected at runtime (§14 in the corpus; §15 below).

**Prompt GEMM (large T).** `engine/src/prefill/gemm.cu` + `wmma_gemm.cu/.h`,
`gdn_tc.cuh`, `gemm_mxfp8.cuh`: tiled tensor-core GEMMs for the dense
projections, with three expert strategies (FP16-dequant+BLAS via
cuBLAS/hipBLASLt/rocBLAS with per-arch tuning tables; fused-KQ MMQ-style
kernels that keep weights packed; i8/FP8/FP4 TC kernels `moe_fp8_mxf_tc.cu`,
`moe_fp4_tc.cu`, `dense_fp4_tc.cu`). Tile/fusion decisions are rule headers
(`fused_tile_rule`, `fp16_rows_rule`, `fewrows_rule`) — below a row
threshold the "few-rows" route sends a chunk back to decode-style kernels
because a full GEMM tile would be mostly padding.

**Prefill pipeline.** Prompts are processed in chunks of up to **8,192
tokens**. Chunk size is not fixed: a host-memory planner (Linux file tier)
picks chunk and ring sizes minimising predicted bytes read given
page-cache size, drive class and PCIe link (`STRATA_PREFILL_HOST_PLAN`),
and `--prefill N` / `STRATA_PREFILL_RING` override. Per chunk, per layer
(`engine/src/prefill/prefill.cpp`, `kernels.cu`, `gemm.cu`, `moe_fused*.cu`,
`gdn_chunk.cu`): dense projections as tiled TC GEMMs; GDN layers in their
chunked WY form; QSA layers with prompt attention over selected cells; and
two overlaps that define the design — **expert streaming overlapped with
attention** (the next layer's experts stream over PCIe *while* the current
layer's attention runs; prompt stages borrow expert-cache slots as staging
"lend regions", and the resident-budget logic reserves RAM for exactly
those borrowed slots' experts so a long prompt reads them from RAM, not
file) and a **CPU share** of prompt expert rows computed by the CPU pool
concurrently (`STRATA_PREFILL_CPU_SHARE`, on by default where it applies).
Prefill of a 262K prompt takes minutes, so it is *preemptible*:
`engine/src/program/prefill_yield.hpp` lets decode requests interleave,
and periodic prompt checkpoints persist mid-prompt state (including the
prompt plan — chunk size, lend layout — so a resumed read continues in
identical chunks). Project numbers (Q2_0 pack): 2,171 tok/s at 32K, 2,126
at 64K, 2,107 at 128K, 1,304 at 262K on an RTX 5070/Ryzen 7600 — prompt
cost grows far slower than context, because QSA selection caps attention
work and expert streaming is bandwidth-pipelined rather than
latency-exposed.

**Fusion inventory** (each removes a full read+write of an intermediate):
gate+up pairing; down-projection epilogue accumulation into the residual;
gated-residual + RMSNorm + hyper-connection mixing (`fused_gr.cu`, `gr.cu`,
`native_gr_norm.cu`, `native_gr_postops.cu` — one kernel does what a naive
graph would do in 3–4 passes); GDN whole-layer megakernel; router chain
(GEMV + top-10 + prior/lookahead); QSA gate epilogue; RoPE into Q/K
production; elementwise glue (`elementwise.cu`, `cvec.cu`). Launch
discipline: all kernels loaded at engine start on CUDA (lazy loading
would make first-use latency unpredictable; on HIP the opposite choice is
exploited — code objects load on first use, so wider window instantiations
cost nothing until used); separate compute/copy streams with events only
at true dependencies; PDL (`pdl.hpp`/`pdl_parity.cpp`) lets a kernel's
successor start before full drain on supporting hardware.
## 10. Speculative decoding: four draft sources, one verifier

Strata's decode is *verify-centric*: the main model always has the last
word, and four independent draft sources compete to fill the verify window.
Controller: `engine/src/spec/controller.cpp`; policy: `draft_policy.cpp`;
sources: `draft_source.cpp`; contracts in `spec_proposal.hpp`, `spec_prob.hpp`,
`draft_cap.hpp`, `gated_proposal.hpp`.

1. **The model's own MTP layer** (`engine/src/core/mtp.cpp/.hpp`,
   `mtp_head_rule.hpp`). The built-in multi-token-prediction head drafts up
   to 3 tokens (`--spec 4 --spec-min-p 0.5` are setup defaults: depth and
   the confidence threshold for extending a draft). The MTP head is itself
   heavily optimised: its forward is captured into CUDA graphs per step
   count (`prefill_exec_`, `round_exec_`, `step_exec_` arrays in
   `mtp.cpp`), its hidden norm can be per-stream (`--mtp-hnorm stream`),
   and its draft vocabulary can be restricted to a script subset
   (`--draft-vocab`: en/cyrillic/fr/latin — worth +10–26% on matching
   languages per the table in `docs/DETAILS.md`, ~110 MiB VRAM saved,
   because the draft head's output projection shrinks). Measured
   end-to-end: 2.4–3.2 tokens accepted per verify pass, 1.6–1.8× wall-clock.
2. **DFlash2 block-diffusion drafter** (`engine/src/core/dflash2.cpp/.hpp`,
   `dflash2_attention_mode.hpp`; kernels `engine/src/kernels/cuda/dflash2.cu`).
   A separate small block-diffusion draft model (weights by Inco AI/z-lab,
   Apache-2.0; two kernels adapted from tjm8874's MIT implementation).
   Instead of drafting autoregressively, it denoises a whole block of
   future tokens in parallel, conditioned on **taps** — hidden states
   harvested from selected layers of the main model during its forward
   (the Metal window exposes the same tap machinery: `taps_enable`,
   `tap_deliver`). Its drafts are also graph-captured per block size
   (`exec_`, `exec_tree_` — a tree mode verifies branching drafts). Used by
   the Inkling engine as its primary drafter and available to the Qwen path.
3. **Suffix / prompt lookup** (`engine/src/spec/suffix_drafter.cpp`). When
   the reply repeats the context (code edits, quoted text), the
   continuation is drafted by matching the recent suffix against the
   prompt/history and copying what followed last time — up to 5 tokens. It
   is *gated by measurement*: the controller tracks acceptance and cost
   per source and only offers lookup drafts where they pay (project docs:
   code edits 6–11% faster, other text unchanged). `--lookup-chain-min`
   sets the shortest match the chain extension uses (default 3).
4. **N-gram / PLE-coupled drafts.** The n-gram machinery of the PLE table
   (§12) doubles as a statistical drafter (`coupled_draft.hpp`,
   `ink_draft_rule.hpp`): cheap host-side proposals from token n-gram
   statistics, verified like everything else. Hy4's engram system plays
   the same role there.

**Verification** (`engine/src/core/verify.cpp`, `verify_kernels.hpp/.cu`,
`tree_verify_kernels.cu`): one forward pass over the window rows produces
logits for every drafted position; acceptance is the standard speculative
rule (accept while the target's sampled/greedy token matches the draft,
emit the target's own token at the first divergence, plus the bonus
token). `row_top_prob` and its split variant (8 blocks/row,
bitwise-identical reduction order — the header is explicit that the split
kernel is *bitwise* `row_top_prob`) give the probabilities the
probabilistic acceptance test needs without a second pass. Tree
verification handles branching draft sets. Admission control
(`spec_admission_test.cpp`, `gated_proposal.hpp`) decides whether a
proposal is even worth a window slot, and per-source statistics feed the
draft policy that sizes each source's contribution (`draft_cap.hpp`).
A determinism note is documented honestly: drafting changes which kernel
shapes run, and for i-quant CPU experts one-token and multi-token groups
round differently — so temperature-0 output can legitimately differ
between draft configurations; `STRATA_IQ_MT_MIN=1` forces multi-token
kernels everywhere to remove that dependence (at 1–3% decode cost).
Why it is fast: verification cost is dominated by expert bytes, which are
*shared* across window rows (a resident expert is read once for the whole
window). Drafting therefore converts spare arithmetic into tokens at
near-zero marginal bandwidth — and acceptance rate, not draft cost, is the
metric the controller optimises.

## 11. Sampling, graph capture, and launch discipline

**Fused GPU sampling.** Contract: `engine/include/strata/kernels/sampler.hpp`;
kernel: `engine/src/kernels/cuda/sampler.cu`; Metal: `sample.metal`. The
chain order is pinned to llama.cpp's (issue #53, both headers say so):
**penalties → top-k → top-p → min-p → temperature → pick**, one penalties
stage, temperature *after* truncation. Three implementations share one
tail: the **split top-k** (default) cuts the vocabulary (248,320 logits)
into 4,096-logit blocks spread over the whole GPU; each warp keeps the
top-k of its 1,024 logits in registers, blocks merge, and
`sampler_split_merge_kernel` runs the tail — this exists because the naive
one-block-per-row sampler kept a row on one SM of 170 and walked the full
vocab k times. The **one-block sampler** (k rounds of block argmax) is
kept for small cases. The **warp tail** (`sampled_tail_warp`) does top-p
(double-precision cumulative), min-p, temperature scaling and a single
Philox draw, executed identically by all lanes so no divergence in the
pick. Top-k is capped at 64 (`kSelMax`); greedy (temperature ≤ 0) bypasses
to argmax — on Metal, sampling can be *inside* the captured window graph
with greedy as "the in-graph argmax". Penalties read a per-row history
window. A prior bug is preserved as a lesson in the header: an early
version ran sampling in *one thread per token* and made
temperature-bearing requests ~30× slower than greedy. Hy4 has its own GPU
sampler (`hy4flash_gguf/gpu_sampler.cu` + host `sampler.cpp`); the sampler
is per-engine but the chain semantics are shared.

**CUDA graph capture.** `engine/include/strata/core/graph.hpp` + `graph.cpp`:
a `GraphRegistry` capturing layer bodies keyed by `(LayerType, n_tokens)`,
replayed via `CapturedGraph::launch`. The header records three *measured*
rules that define the design: (1) the completion wait must **poll an
event** (a driver query), never spin on memory — on Windows the display
driver batches submissions and a pure memory spin never flushes (5.9M
spins in 500 ms measured; the event poll costs 0.021 ms); (2) a graph
re-reads its **input buffers** at replay but **not its kernel arguments**
— so anything that changes per step (position, page-table base, token id)
must live in device buffers, never in arguments; (3) all buffers a
captured body touches must be allocated before capture and never
reallocated — fixed addresses are the caller's obligation. Motivation,
measured: 10–22 µs of host cost *per driver call*, ~0.1 ms per
8-submission layer — at 48 layers that is the difference between a
launch-bound and a compute-bound decode. MTP and DFlash2 keep their own
per-shape graph-exec arrays for the same reason. Metal's equivalent
discipline is command-buffer reuse with pre-bound buffers (§12); SYCL
uses its own session windows (`bmg_window_session.hpp`). Checked and
absent: **no torch.compile / Triton / XLA** anywhere in the engine build —
"graph capture" in this tree always means CUDA graphs (or Metal
command-buffer caching), never a compiler graph transform.

## 12. The Metal backend and the prompt workspace

The HEAD commit itself is a Metal test-only merge — "Metal
prompt_workspace_growth fixture follows the architecture work's PromptBufs
and pc_setup" — whose parents (`5dcc1fed6`, `8eb55ca2c`) show the fixture
tracking the workspace machinery. That machinery deserves its own section;
it is the most fully documented example in any of the three engines of how
a non-CUDA backend solves the graph-capture problem.

`engine/metal/` is a standalone CMake project (macOS-only, deployment
target 15.0). The kernel tree (`mac-kern`) has the runtime face
`src/mtl_rt.mm/.h` (metal-cpp), MSL kernels in `kernels/*.metal` **compiled
at runtime** from source (so variants are selected per machine/M-series
generation without shipping binaries), CPU references `src/ref_quant.cpp`,
the `gguf_lite.cpp` reader, and parity/bench programs in `tests/*.cpp`.
The engine (`mac-design`) compiles the shared host sources *unchanged*
over `include/metal_compat` plus `src/gpu/runtime.cpp`; the engine proper
is `src/engine/`: `window.cpp` (the Window class — the whole
decode/prompt machine), `stream.cpp`, `setup_host.cpp`, `mmvq_host.cpp`,
`iq_host.cpp`, `msl_libs.h`, plus `.inc` bodies (`loop.inc`,
`prompt_chain.inc`, `dflash2.inc`) and `stubs_*.cpp` files satisfying the
shared host code's backend surface. Hy4-Flash GGUF Metal is an opt-in
separate target deliberately *not* linked against the shared host library.

**The Window and its cached dispatches.** `Window` owns every device
buffer for a session and exposes `run / commit / finish / sample_rows /
checkpoint_save / checkpoint_restore / run_slots / mtp_* / taps_*`. Because
Metal dispatch encoders are expensive to rebuild, dispatches are **cached
pointing at fixed buffer objects** — which dictates two visible design
rules: batch slots swap buffer *contents* rather than buffers
(`slot_copy`/`activate`), and sampling parameters are set into the window
(`set_sampling`) rather than rebuilding the graph. This is Metal's
analogue of the CUDA-graph fixed-address rule.

**PromptBufs and pc_setup — the prompt workspace.** `struct PromptBufs`
(window.cpp, ~line 224) is the persistent prompt workspace: ~90 named
`mtl::Buffer`s covering a chunk's entire working set — activations (`R`,
`R2`, `xn`, `xnh`), QKV and GDN intermediates (`qkv`, `z`, `al`, `be`,
`gqn`, `gkn`, `gvc`), QSA scorer state (`iqr`, `ikr`, `scores`, `qids`,
`part`), expert staging (`XS`, `HS`, `YE`, tile metadata `tiles`, `meta`,
`bcnt`, `boff`, `eoff`), PLE (`pemb`, `pkey`, `pval`), logits, and
per-variant weight views. Two comments in the struct are load-bearing:
"Buffer has no releasing destructor. Keep each allocation once for
workspace growth." — buffers are pushed into an `owned` vector and **never
freed on regrow**; `pc_setup(int C)` (re)builds the workspace for a chunk
of C rows, growing allocations monotonically. The `prompt_workspace_growth`
ctest (a Python-driven compile-and-run fixture, timeout 180 s) pins
exactly this growth behaviour — the test the HEAD commit updates. The
variant flags record how per-generation Apple silicon is: `k4` (MPP
matrix-unit prompt experts on macOS 26, `.strata` experts as `matmul2d`
GEMMs in `q4m_mm.metal`), `sxsg` (M1–M4 simdgroup `half8x8` path in
`q4m_moe.metal`), `v6` (ragged expert tiles: groups of 16-row subtiles
share one weight decode), `sxhl` (activations split as fp16 hi+lo, two
matmuls, for precision), `gwy` (WY chunked GDN scan, GC=32
simdgroup_matrix), `rot_act` (rotate fp16 *activations* instead of
de-rotating dense weights — the Hadamard trick of §6 applied to weights'
dual), `fused` (GDN input projections as one GEMM).

**Activation preparation.** `struct Act`: a prepared activation is stored
as **4 planes of MAXT rows plus per-16 sums**, with an optional fp16
half-plane copy. This is the Q8-style blocked activation layout the MMVQ
kernels consume: pre-scaling activations once into planes lets every
expert kernel read them in the exact vector order it wants, with the sums
needed for quantised dot products already computed. The MSL inventory
mirrors the CUDA one (`gemv.metal`/`gemvu.metal`, `mma.metal`/`dense_mm.metal`/
`mm_i8.metal`, `q4m_mm.metal`/`q4m_moe.metal`, `moe.metal`, `qsa*.metal`,
`gdn.metal`, `gr.metal`/`gr2.metal`/`hcf.metal`, `router.metal`,
`sample.metal`, `quant.metal`, `glue.metal`, `sk_codes.metal`). On Apple
silicon there is no H2D copy to optimise away — instead the runtime uses
shared buffers throughout, the CPU expert pool reads the same physical
pages the GPU dispatches read, and budgeting follows the UMA rule
(MemAvailable-based). Runtime MSL compilation buys per-generation kernel
selection from one source; the persistent, grow-only PromptBufs workspace
removes allocation and encoder-rebuild costs from the prompt path
entirely; and unified memory collapses the three-tier MoE design into two
tiers with zero copy cost between them.
## 13. Weight loading, I/O, memory, scheduling, multi-GPU

**Formats and readers.** GGUF (native packs): `gguf_reader.hpp`,
`gguf_split.hpp` (multi-shard), `engine/src/artifact/gguf_reader.cpp`;
Metal's lean reader `gguf_lite.cpp/.h`; the vendored converter
`engine/third_party/strata-gguf-py/` turns HF checkpoints into GGUF. The
**`.strata`** container (`strata_reader.hpp`, `strata_layout.hpp`,
`engine/src/artifact/strata_reader.cpp`) is a sectioned file (6 sections)
with 4 KiB-page alignment in v1.x files up to 0.2.22 and a 16 KiB layout
for newer Inkling packs; the layout header's job is to *prove* which
layout a file is (strict checks on section ids, alignment, ranges,
overlap) and refuse ambiguity rather than guess — alignment is what makes
direct mmap/pinned registration of sections possible. Sections hold dense
weights, experts (`experts.bin` companion in some packs), the profile, and
an engram/PLE hash. `model_family.hpp` / `family_layout.hpp` detect the
family and per-tensor layout so one loader serves all packs; safetensors
is read directly only where a family ships it (Inkling's
`ink_safetensors_loader.h`, DFlash2's `dflash2.safetensors`).

**Loading discipline.** mmap first: experts are memory-mapped from
`experts.bin` or the GGUF shards in place; what happens next depends on
the memory mode (normal: copy all experts into pinned RAM; resident: copy
only the non-GPU ones; budget: copy the hottest N GiB of the missing ones;
mapped: compute from the mapping). Startup readahead (`madvise`/
`posix_fadvise` WILLNEED in 128 KiB steps over weights and MTP files,
`STRATA_READ_AHEAD`, `STRATA_FILL_AHEAD=256`) hides cold-drive latency;
downloads are SHA-256-verified, 16-connection, resumable. Zero-copy where
possible: the layouts are designed so tensor bytes can be consumed at
their file offsets — GPU uploads go straight from mapped/pinned source to
device, and the Linux cold-overlap path computes CPU experts *directly
from the page cache* when all three tensors' pages are resident, with no
staging copy at all. Pinning is budgeted (`pin_budget.hpp`, `pinned.hpp`,
`pinned_ring.hpp` — a ring of staging buffers reused for PCIe transfers),
with reserves kept for the driver (Windows: 640→160 MiB ladder,
`STRATA_PIN_RESERVE_MIB`) and a named failure
(`[pinned-memory-exhausted]`) instead of an OOM crash. Large pages are
used where the OS grants them.

**Allocators and arenas.** All non-expert weights are placed once in a
single device arena at load; nothing in the hot loop allocates device
memory (a precondition for graph capture). On HIP, elastic pools are
built on virtual memory (`vmm.hpp`): address space reserved up front,
physical pages committed on growth — the mechanism under `--kv-grow` and
elastic VRAM. Workspaces (prompt workspace, verify scratch such as
`row_top_prob_scratch_bytes`) are persistent buffers grown monotonically
to the high-water mark and then reused forever. Host arenas: the expert
RAM copy is one pinned allocation; conversation checkpoints use segment
pools so parking/unparking many conversations does not fragment the heap;
`release_free_heap()` (glibc `malloc_trim`) hands freed checkpoint memory
back to the OS when RAM gates are tight. The fragmentation stance is
uniform: long-lived, size-classed pools everywhere; per-request allocation
confined to host-side metadata.

**The SSD tier: the PLE n-gram table.** The largest single structure in
the system is not a weight: the per-layer-token-embedding table is 51.2e9
elements / 28.8 GB (`engine/include/strata/kernels/ngram.hpp`: 320,001,536
rows of 160 values, 90 B/row as IQ4_NL). It is *never* loaded. Each token
needs 16 rows (from a host-side hash of the last 3 token ids —
multiply/xor in 64-bit, `% vocab_size` against prime-ish vocab sizes, EOS
propagation rules all pinned by `ple_parity.cpp`), read through the OS
page cache from the mmap'd GGUF shard (`PleTable`, `PleReader` in
`engine/src/ngram/`). A few KB of random reads per token against an
OS-cached file is the entire cost — a deliberate trade of SSD capacity for
28.8 GB of RAM nobody has to buy. Hy4's engram (`engram.hpp`,
`engram_io.hpp`) is the same idea for its hash-embedding table. I/O
prefetch runs on its own threads (`STRATA_IO_PF_THREADS=8`) doing whole-blob
`pread`s; file reads use a direct-file layer
(`engine/src/platform/direct_file.cpp`) with I/O priority control
(`io_priority.cpp`) so expert streaming does not starve the OS; NUMA and
cgroup topology are probed (`platform/memory.cpp`, `vram_guard.cpp`)
before budgets are set.

**Scheduling and batching — and a deliberate absence.** Strata is a local
engine: its primary regime is **one interactive conversation**, and its
"batch" is first of all the *speculative window* (§10). On top of that,
`--serve` supports true multi-sequence batching: **batch slots**
(`--batch N`) — N independent sequences share one engine, each slot owning
its session state, windows formed per slot and run through the same
kernels with per-slot sampling (on Metal, `run_slots` runs S one-token
rows each in its own state; slot state is swapped by exchanging buffer
*contents* because cached dispatches point at fixed buffers) — and
**batch groups** (`--batch-groups`), where slots are grouped so their rows
form one wider window (up to the compiled `STRATA_VERIFY_MAX_T` — 64 on
Blackwell builds, built for "four pipelined groups of 16 slots = 64 slots
on a four-card split", `docs/BATCHING.md`), amortising dense-layer cost
across users. Checked: there is **no preemption/priority scheduler** in
the vLLM sense — no priority queue, no preempt-and-recompute, no
chunked-prefill scheduler thread. Preemption exists only as *prefill
yielding* (`prefill_yield.hpp` — a long prompt yields between chunks to
decode work) and request-level unload/load. For a single-user desktop
engine this is a deliberate absence: the latency target is one user's
token stream, and continuous-batching machinery would tax exactly that.
The default serve loop is serial per request (`adapt wait + verify +
commit/emit + draft + adapt join + other`, the `STRATA_DECODE_TIMING`
breakdown in `docs/DETAILS.md`); adaptation is scheduled *between*
windows, optionally on a helper thread, so cache maintenance never blocks
a token.

**Multi-GPU: three strategies.** (1) **Layer split** (`engine/src/split/`,
`docs/SPLIT_ENGINE.md`, `SPLIT_SERVE.md`): layers partitioned across
cards; activations flow card→card; prompt chunks pipeline
(`--prefill-pipe`). Per-card defaults and split rules are policy headers.
This is the consumer route (mixed cards, e.g. 4090+3090). (2) **Expert
parallelism / UniEP** (`engine/src/comm/uniep.hpp`, `uniep_kernels.cu`):
experts sharded across cards, routed tokens dispatched to the owning
card, with multicast (`STRATA_UNIEP_MULTICAST`) when several cards need
the same expert. Peer experts are the two-card special case. (3)
**Tensor/data parallel** (`engine/src/tp/`): NCCL/MPI runtimes with packet
tests — present, tested at the transport level, and clearly the least
productised of the three. Supporting all three is the **mgpu layer**
(`engine/src/mgpu/`): topology probe (PCIe link widths measured, not
assumed — `pcie_link.cpp`, `probe_kernels.cu`), placement planner
(`placement.cpp`), transport choice (`transport_choice.cpp` — P2P vs
staged-by-host per link), and per-device guards. The planner, not the
user, decides which strategy a given card set gets. **VRAM elasticity**
(`--vram-elastic`, one NVIDIA GPU) allocates the expert cache in 512 MiB
segments; `POST /v1/vram {"reserve_mib": N}` shrinks it between requests
(those experts fall back to CPU) and `null` regrows it — the engine trades
decode speed for coexistence with other GPU programs without a restart.

**Transfer discipline.** Pinned staging rings for all H2D expert traffic;
async copies on separate streams with event joins only at layer
boundaries; KV host pools written through during append rather than
copied back; on unified-memory backends the copy disappears entirely and
budgeting switches to MemAvailable accounting (`uma_cache.hpp`,
`hip_uma_guard.hpp`). Synchronisation avoidance is a stated invariant —
the graph header's "zero synchronization calls in the layer loop" rule,
and decode timing separates `adapt wait` precisely so accidental syncs are
visible.

## 14. CPU kernels, threading, precomputation, lookup tables

The CPU pool is a first-class compute backend, not a fallback
(`engine/include/strata/kernels/cpu/`). **ISA-tiered quant dots:**
`iq_avx512.hpp`, `iq_avx2.hpp`, `iq_avx1.hpp` and the matching `kq_avx*.hpp`
(K-quant) families, plus `nvfp4_avx512/avx2`; dispatch is at runtime per
CPU (CPUID), portable releases build ggml-cpu at an AVX2 baseline while
Strata's own kernels keep AVX-512 variants behind checks; an experimental
floor (`STRATA_ISA_FLOOR=avx|none`) rebuilds ggml-cpu for AVX-only or
SSE4.2 machines. The vendored strata-ggml CPU backend (with AMX support)
computes i-quant expert rows on x86; on aarch64 (DGX Spark GB10)
`portable.cpp` stands in for the AVX kernels and NEON dot products in
ggml-cpu do the work. Pool mechanics: `pool.hpp` (worker pool),
`pool_plan.hpp` (row partitioning), `pool_quant.hpp`,
`expert.hpp`/`native_expert.hpp` (one expert row's computation),
`expert_layout.hpp`, `row_prefetch.hpp` (software prefetch of the next
expert rows — CPU caches are managed explicitly because expert access is
random), `hadamard.hpp` (CPU FWHT), `tq_cpu.hpp`. Thread placement:
worker count is a tuned parameter (`--pool-workers`; on hybrid CPUs fewer
can be faster — E-cores are detected and calibration measures it),
NUMA-aware sharding, cgroup CPU limits respected, home/aux CPU sets probed.

**Precomputation** is everywhere: the expert profile (routing statistics
computed offline from traces, shipped in the pack); activation scales/sums
(per-16 sums precomputed in the prepared-activation layout; Q8_1
activation quantisation once per row, reused by all experts); RoPE tables;
draft-vocab subsets (`terminal/tools/draft_vocab.py` builds the script
subsets offline); BLAS tuning tables (rocBLAS/hipBLASLt per-shape choices
shipped as headers); router priors (`route_prior.cu` — per-layer routing
priors folded into the router kernel); and eager kernel loading at start
so no first-use cost lands inside a request. **Lookup tables as a speed
technique:** codebook quantisation is the pervasive one (i-quant LUTs in
registers/shared memory), plus TQ LUT int8 (`tq_lut_i8.cuh`), the MMVQ
interleaving table (`docs/MMVQ_IL_TABLE.md`), per-series default tables,
and the giant PLE table itself — the engine repeatedly trades a table read
for arithmetic or for bytes moved, whichever is scarcer on the target.
The threading model for the whole engine: one serial decode thread per
request (the residual chain is serial; parallelism lives *inside* layers:
GPU kernels + CPU pool), plus CPU pool workers, I/O prefetch threads, an
optional adapt-async helper, the server's request threads, and per-card
threads in multi-GPU modes; synchronisation between them is by
events/futures at window boundaries only.

**Determinism engineering.** Bitwise-parity harnesses for nearly every
kernel and a documented reproducible-output recipe
(`docs/DETERMINISTIC.md`, `docs/DETAILS.md`) are performance infrastructure
in disguise: they are what makes it safe to keep landing kernel rewrites
at this pace. The corpus counts hundreds of test files under
`engine/tests/` organised by subsystem. Checked and absent: **no JIT code
generation** in the engine (Metal's runtime MSL compilation is the only
runtime compilation); **no external inference framework** (no ONNX
Runtime, TensorRT, or vLLM/SGLang dependency — the only borrowed compute
substrate is the vendored ggml, used for CPU i-quant experts, GGUF parsing
heritage, and as a parity oracle, `STRATA_ORACLE_GGML_DIR`); **no
disk-based KV cache tier** à la LMCache (KV persistence is the
conversation-checkpoint spill to disk, which is session state, not a
reusable cross-request KV store beyond the conversation cache itself).

## 15. Where Strata's speed comes from — summary

Strata's expected token cost is set by one equation — resident experts on
the GPU, misses computed on the CPU in parallel or streamed over PCIe,
state reused wholesale across turns — and every subsystem is a multiplier
on one of its terms: the profile and adaptive tier raise the hit rate; the
CPU pool and PCIe share hide or shrink the miss cost; QSA selection and
GDN recurrence cap the attention cost; quantised and streamed KV convert
memory into expert slots; verify windows amortise fixed costs over
accepted tokens; graph capture and cached dispatches remove launch
overhead; and the compat-shim architecture means every one of those wins
lands on six backends at once. The price is complexity in exactly one
place — the memory hierarchy — accepted because on a consumer desktop the
memory hierarchy *is* the problem.
