# 01 — ninfer Deep Dive

*Source: ninfer at `dc60e8e94c3562386389b3ded024223e7000ffd1` (master),
Apache-2.0, upstream https://github.com/Neroued/ninfer — a standalone
original project by Neroued. All paths below are relative to that tree.*

## 1. Identity and design posture

ninfer describes itself, in its README's paraphrase, as native C++/CUDA
inference for selected models on exactly two hardware targets: the GeForce
RTX 5090 (`sm_120a`, x86-64) and the DGX Spark / GB10 (`sm_121a`, AArch64).
It serves text and image/video generation through a local CLI and through
OpenAI- and Anthropic-compatible HTTP APIs, runs on a single device or
model-parallel across two Sparks, and offers CUDA Graph decode, speculative
decoding, and shared-prefix caching. One `Engine` serves one model with a
configurable resident-request capacity.

Everything about the engine follows from the narrowness of that target set.
Because the model list is closed (Qwen3.5/Qwen3.6/Qwen3.8 dense and MoE,
Qwen4 MoE, Qwen3.8-Flash-Next, GLM-5.3-Flash, Inkling-2-Mini) and the silicon
list has two entries, ninfer can afford — and everywhere chooses —
*specialisation over generality*: kernels compiled for exact shapes,
weights stored in a bespoke artifact already encoded in the layout the
kernels want, operator contracts written per profile rather than per
concept. The build system enforces the posture: CMake 3.28+, C++20, Ninja,
CUDA toolkit 13.4 as the development toolkit, presets named
`rtx5090-release` / `dgx-spark-release` (and `-dev` / `-ops` variants), and a
CMake check on the requested `sm_120a`/`sm_121a` architecture. There is no
generic-CUDA fallback, no AMD path, and no CPU-only transformer; CPU code
exists for expert offload, media decode, and control.

The supported-model table in the README is worth reading as a design
document. Each row pairs a model with a *deployment shape* (RTX 5090
resident, RTX 5090 with CPU expert offload, one Spark, two Sparks with
TP2 + attention DP2 and optional EP2) and a *speculative backend* (MTP,
DFlash, DFlash2, DSpark). Deployment shape and speculation are per-model
decisions made by the engine's authors, not runtime discoveries — the same
posture as the kernel tree.

## 2. Architecture map

The codebase is layered, and the layering is strict enough that the public
headers read as contracts:

- **`include/ninfer/`** — the public API. `engine.h` exposes `Engine`,
  `PreparedPrompt`, `GenerationHandle`; `types.h` holds all public
  option/result types; `kv_cache_format.h` and `linear_state_format.h`
  define persistent cache formats; `ops/*.h` is one header per operator
  family (roughly seventy: `linear.h`, `moe.h`, `softmax_attention.h`,
  `qsa.h`, `gated_delta_net.h`, `sampling.h`, `rope.h`, `rmsnorm.h`,
  `ple.h`, `mhc.h`, `kpool_mla.h`, …), each stating preconditions, layouts,
  aliasing rules, and workspace ownership; `observability/` holds the
  snapshot/execution/request/resource reporting types.
- **`src/core/`** — the substrate: the bump `MemoryArena`, `Buffer`/`Tensor`/
  `Weight` value types, `Device`/`DeviceMemory`, the paged KV cache
  (`paged_kv_cache.*`, `paged_kv_geometry.*`, page size 64), the cyclic KV
  cache, the byte-pool context allocator (`context_pool.*`, 1,290 lines —
  the largest single core file), CUDA graph capture/patching
  (`decode_graph.*`), PDL helpers (`pdl.cuh`), the MoE expert cache
  (`expert_cache.*`, 796 lines), GDN/KDA replay records, NF4 helpers,
  `transfer.*` (pinned/async copy discipline), and `cpu/` (hwloc topology,
  affinity, task pool, executor) plus `io/` (pread files, io_uring queue).
- **`src/artifact/`** — the `.ninfer` v3 weight-artifact system: `reader`,
  `schema`, `framing`, `formats`, `layouts`, `materializer`, `binder`,
  `placement`, `csf_selection`, `encoded_slice`, `views`, `backing`.
- **`src/ops/`** — operator implementations organised first by op, then by
  dtype/format, then by target, then by exact shape (see §7).
- **`src/models/`** — per-architecture model *programs*. `common/` holds
  shared machinery (`context/`, `frontend/`, `graph/`, `moe/` + `offload/`,
  `qwen/`, `speculative/`, `dflash/`, `vision/`); each concrete model
  (`qwen3_5/`, `qwen4/`, `glm5next/`, `inkling2/`) is split into
  `execution/`, `frontend/`, `load/`, `parallel/`, `program/` (+ `planning/`
  for qwen3_5), `session/`, `state/`, `vision/`. The repetition of this
  exact decomposition across four architectures is deliberate.
- **`src/runtime/`** — the serving engine: `engine/` (the `Engine::Impl`,
  scheduler, startup and startup-memory planning, the context cache with
  its prefix index / placement / reclaim / recovery-cost policies,
  speculative calibration), `executor/` (local and distributed executors,
  execution pool, worker loop), `contract/`, `observability/`.
- **`src/serve/`, `src/product/`, `src/text/`, `src/media/`,
  `src/distributed/`** — the HTTP server (`ninfer-serve`), CLI-facing
  concerns (TOML config, logging, media acquisition, prompt input),
  tokenisation fed by the artifact's embedded tokenizer and chat template,
  image/video decoding, and the two-Spark distributed layer with its
  native RDMA backend.
- **`apps/`** — `ninfer`, `ninfer-serve`, `ninfer-perplexity`, and
  `ninfer-worker` (distributed builds only).

## 3. The public surface: prepare once, submit many

The API (`include/ninfer/engine.h`, `include/ninfer/types.h`) splits work
into two phases with very different costs, and the split is a performance
decision:

1. **`Engine::prepare(PromptInput)` → `PreparedPrompt`** — tokenisation
   (artifact tokenizer + chat template), vision/media preparation, and
   prompt-identity computation. A prepared prompt is an opaque, move-only,
   *reusable* object: the expensive front-end work is done once and can be
   submitted repeatedly. `prepare_tokens()` exists for raw-token
   measurement with no template overhead.
2. **`Engine::submit(PreparedPrompt, RequestOptions)` → `GenerationHandle`**
   — submission "establishes queue membership synchronously with a fixed
   output consumer mode"; it is cheap and synchronous, execution is not.
   Destroying an unconsumed handle cancels the request. `wait()` and
   `wait_for_admission()` separate *admission* (a lane and resources were
   granted) from *completion*, so a server can distinguish queueing delay
   from generation time.
3. **`Engine::generate(...)`** composes submit + wait for one-shot use.

`Engine` is a pImpl over a `shared_ptr<Impl>`; `request_stop()` is
idempotent and thread-safe, rejects new work immediately, and drains device
consumers before the worker terminates requests. Measurement is a
first-class API: `begin_measurement` / `end_measurement` are "synchronous
boundaries on the execution thread" that reset window peaks and start/stop
the profiler on every rank. The engine is built to be benchmarked honestly,
which matches the discipline of its `docs/performance/methodology.md`.

## 4. Startup-planned capacity and the execution thread

The README states the central scheduling invariant: "One Engine serves one
model with a configurable resident-request capacity. Startup checks the
resources required by that capacity; decode batches use the requests
currently ready to run." Concurrency is not discovered at runtime and paid
for with mid-generation allocation failures — it is *planned at startup*
(`src/runtime/engine/startup.cpp`, `startup_memory.cpp`,
`context_capacity.cpp`): weights, execution resources, and the context pool
are sized against each other before the first request, with a default
512 MiB memory headroom (`kDefaultMemoryHeadroomBytes` in
`include/ninfer/types.h`). If the capacity cannot be resourced, startup
fails, rather than the hundredth request failing.

Execution runs on a dedicated worker thread (per rank in distributed mode;
`src/runtime/engine/worker.*`, `src/runtime/executor/worker_loop.h`,
`execution_pool.h`, `local_executor.h`, `distributed_executor.h`). Public
threads only enqueue; the worker owns the GPU stream(s), the scheduler
state, and all device-side bookkeeping. This single-owner discipline is why
so much state can live in raw device buffers without locks: scheduler,
context resource manager, and graph patcher all run on the one execution
thread, and host structures such as the scheduler's membership vectors are
preallocated to capacity and `clear()`ed per round rather than reallocated
(`Scheduler::RoundMembership` reserves lane capacity in its constructor —
`src/runtime/engine/scheduler.h`).

## 5. Lifecycle of one request

Synthesising `engine.h` and `src/runtime/engine/engine_schedule.inl` /
`engine_requests.inl` / `engine_execution.inl` with the scheduler header:

1. **Prepare** (caller thread): text/media → tokens + prompt identity; no
   GPU work.
2. **Submit** (caller thread): a request record is created, queue membership
   established synchronously, a `GenerationHandle` returned.
3. **Admission** (worker): the scheduler grants a *lane* — a fixed slot in
   the resident set — when capacity and context-pool feasibility allow;
   `wait_for_admission()` unblocks.
4. **Prefix match** (worker): the request's exact prefix is looked up in the
   context cache (§9); matched tokens are not re-prefilled, and for hybrid
   models the linear-attention state at the frontier is restored rather
   than recomputed.
5. **Prefill** (worker): the unmatched suffix is prefilled in chunks
   (`engine.prefill_chunk`, a multiple of 128; default 4096 for
   Qwen4/GLM/Inkling2/CPU-offload paths, 1024 elsewhere —
   `docs/startup-configuration.md`), interleaved with other lanes' decode
   rounds so a long prompt never monopolises the GPU.
6. **Decode rounds** (worker): each round, the scheduler builds decode
   membership from lanes that `is_decode_ready()`; the batch executes inside
   a patched CUDA graph (§12); sampling happens on-device (§13); accepted
   speculative drafts advance a lane by several tokens in one round (§11).
7. **Pressure handling** (worker): if the context pool cannot satisfy
   growth, the resource manager first reclaims cached prefixes; if that is
   insufficient it *pauses* active requests, whose state is checkpointed
   and later restored or replayed (§9).
8. **Completion**: finish reason, usage, and result are published through
   the handle; streaming consumers receive one exact `GenerationStart`
   followed by deltas. The lane and its context records are released — or
   retained as a cached prefix for the next identical request.

## 6. Model programs: plan once, execute statically

Each architecture separates `program/` (the static execution plan: layer
sequence, operator selection, buffer layout, graph structure), `load/`
(artifact → resident weights for this rank's slice), `session/`
(per-request state), `state/` (state-image layouts), and `execution/` (the
step functions the worker calls); `src/models/common/graph/` holds the
shared graph-building machinery. The payoff is that per-token work contains
no model-shape discovery: shapes, dtypes, kernel variants, and buffer
offsets were all resolved when the program was built at startup. The cost
— paid willingly — is that adding a model means writing a new program, not
configuring a generic one. Observability is likewise built in rather than
bolted on: `include/ninfer/observability/` and `src/runtime/observability/`
define structured snapshots, `Engine::snapshot()` is public API, and NVTX
ranges (`src/core/nvtx.h`, named categories) annotate the hot path for
Nsight. The fitted speculative cost model (§11) consumes exactly this kind
of per-step timing.

## 7. Quantisation formats and the linear/GEMM system

### 7.1 Fifteen weight encodings, each with a layout contract

Evidence: `src/core/weight.h` (`QType`, `QuantLayout`, `Weight`,
`Csf32ScaleView`), `src/core/nf4.*`, `src/ops/common/quant/`
(`nvfp4.cuh/.h`, `fp8.cuh`, `integer.cuh`, `csf32.cuh`).

`QType` enumerates the complete weight-format set: groupwise integers
`Q4_G64_FP16`, `Q5_G64_FP16`, `Q6_G64_FP16` (4/5/6-bit, group 64, FP16
scales) and `Q8_G32_FP16`; the unquantised `BF16`, `FP32`, `INT32`; `NVFP4`
(NVIDIA FP4 with micro-block scales, scale operation **Divide**) and
`NVFP4_MUL` (scale operation **Multiply** — Inkling-2's native format);
`NF4_G16_E4M3FN` (NormalFloat-4, group 16, FP8-E4M3FN scales); and the FP8
family `FP8_E4M3FN_ROW_BF16` (one BF16 scale per row),
`FP8_E4M3FN_BLOCK128X128_BF16` / `_FP32`, `FP8_E4M3FN_BLOCK64X64_BF16`, and
`MXFP8` (OCP microscaling FP8, shared power-of-two exponents).

`QuantLayout` is a separate axis — the *physical* arrangement:
`Contiguous`, `RowSplit`, `RowScale`, `RowGroupScale`,
`BlockScaleK16M128x4`, `BatchedBlockScaleK16M128x4`, `BlockScaleM128K128`,
`BlockScaleM64K64`, `RowPagedG16_4K`, and `Csf32`. A `Weight` carries the
payload plus an optional high plane (for split-bit formats), scale planes
with their own shape/strides, scalar `weight_scale`/`input_scale`, group
size, padded shape, and — for CSF — a compressed-scale view
(`Csf32ScaleView`: bases, nibbles, offsets, page bases, and an *exceptions*
list for outlier scales that do not fit the compressed representation).

The format+layout pair is chosen **per matrix at conversion time**, so each
kernel reads exactly the layout it wants — scales interleaved or planar,
rows split across devices, blocks pre-tiled to the MMA tile shape. No
runtime transposition or re-packing happens on the serving path. The
`MatrixScaleOperation` distinction (Divide vs Multiply) is folded into the
kernel's scale application so NVFP4 and NVFP4_MUL share kernel bodies with
one different arithmetic step. Mixed precision is per-component, not
per-model: published artifacts mix formats freely (Flash Next is "Mixed
NVFP4/Q8/NF4", GLM "Mixed NVFP4/Q8", Qwen4 "Calibrated NVFP4/FP8/NF4 PLE"
with row-scaled FP8 projections and W4A4 NVFP4 routed experts). Calibration
is a conversion-time activity; the runtime never calibrates.

### 7.2 Operators decomposed by what is fused into the GEMM

Evidence: `include/ninfer/ops/linear*.h`, `src/ops/linear/`. The linear
layer is decomposed by *what else is fused*: `linear` (plain projection),
`linear_split` (one GEMM, several logical outputs — QKV and gate/up
splits), `linear_pair` (two projections sharing the input), `linear_swiglu`
(SwiGLU in the epilogue: `silu(gate) * up` computed as results are written,
so the intermediate never round-trips global memory at full width),
`linear_add` (residual/bias add in the epilogue), `linear_bias`, and
`linear_topk` — GEMM fused with a Top-K reduction over the output. The
HEAD-era commit for the last is explicit: "row-parallel grouped Q4 MMA with
CTA-end WarpMergeSort for linear_topk" — a 248,320-row vocabulary
projection (shape directories `n248320_k5120`, `n248320_k2048`) emits its
top-20 candidates directly instead of materialising full logits for a
separate sampling pass. This is the bridge between GEMM and sampling (§13).

### 7.3 Specialisation discipline: dtype × target × exact shape

The directory layout is the documentation:
`src/ops/linear/{projection,split,pair,swiglu,add,bias,topk}/{bf16,fp8,fp8_block,nvfp4,nvfp4_mul,mxfp8,q4,q5,q6,q8,q4_q5,…}/{rtx5090,dgx_spark}/shapes/{n…,k…}/`.
Tile sizes, pipeline depths, split-K factors, and vector widths are tuned
per shape, not parameterised at runtime — decode shapes (T=1..16) get
GEMV-like schedules utterly different from prefill shapes, and both exist
side by side (commits: "tune T=2..16 shared MMA", "pipeline … schedules for
T<=16"). Blackwell tensor cores are the assumed substrate: block-scaled
formats map onto the hardware's block-scaled MMA (the MoE tree names this
directly, `src/ops/moe/kernels/cuda/block_scaled/`). The cost is binary
size and conversion-time commitment: a new model shape means new tuned
kernels. ninfer accepts this because its model list is closed and small.

### 7.4 Dequantisation: fused, on the fly, in-register

There is no dequantise-then-GEMM path for weights. Each format's kernel
dequantises weight tiles as they stream through shared memory/registers
into the MMA — group scales per group (G64/G32/G16), block scales per
block, row scales per row — so memory traffic is the *quantised* size (a
quarter of BF16 for 4-bit) while compute runs at tensor-core rate. For
decode, where GEMV is purely bandwidth-bound, this is the entire game.
Activation quantisation is likewise fused where the format demands it
(commits name "vectorize FP8 A8 quantization" and "fuse shared FP8
quantization"): the input is quantised to FP8 inside the preceding
epilogue or a small fused kernel, feeding W8A8/W4A4 MMA without a separate
quantise pass. The CPU expert path has its own shape-specialised kernels
(`src/ops/moe/kernels/cpu/{groupwise_int,nvfp4}/`,
`src/ops/moe/routed_swiglu/cpu/{nvfp4,q4_q5,q4_q6}/shapes/…`), so an
offloaded expert executes in its stored format on CPU cores too. Absent,
by design: runtime weight quantisation, dynamic per-token activation-scale
search, any cuBLAS/CUTLASS dependency in the op tree, and any FP16 weight
format (BF16 is the unquantised baseline everywhere).
## 8. Attention: a family, not a kernel

ninfer has no single attention kernel; it has a family of operators with
narrow registered profiles (contracts in `include/ninfer/ops/`, kernels
under `src/ops/softmax_attention/`). Volume 04 compares them against the
other engines; here is the family as ninfer itself organises it.

**Dense causal GQA with fused append + attend** is the workhorse
(`include/ninfer/ops/softmax_attention.h`; kernels in
`src/ops/softmax_attention/kernels/causal/{bf16,fp8,int8,k8v4,nvfp4}/`).
The main op appends the current K/V rows into the paged cache *and*
computes causal grouped-query attention in the same call — "the current
k/v row is appended before it is observed" — so there is no separate
cache-write pass, and the append crosses the persistent codec boundary
(quantising K/V into the cache's storage format) inside the op. Registered
dense profiles are `[D,Hq,Hkv] = [256,24,4]` (group 6) and `[256,16,2]`
(group 8) at scale `1/sqrt(256)`; one KV head's tile is loaded once and
reused across its query-head group (kernel files are literally named
`grouped_mma.*` and `tiled_mma.*`). Partial results from split partitions
are combined by a `merge.*` stage using online-softmax rescaling
(`kernels/softmax.cuh`). Tile loading uses `cp.async` with OOB clearing —
`kernels/causal/bf16/tile_io.cuh` states that it "mirrors FA's predicated
K/V cp.async + Clear_OOB path", with 16-byte vectorised loads
(`VecPerRow = D/8`). Batches are described by device-resident `positions`,
`valid_columns`, and `kv_table_rows` tensors, and the contract stresses
that "dense/masked topology is chosen by the caller and never inferred by
copying device metadata to the host" — a decode step never stalls on a
device→host copy just to learn the batch shape. Width domain: B=1 accepts
any positive width W (prefill); B>1 accepts W=1..16 (decode and
speculative verification).

Quantised caches are consumed natively by the same op: BF16, INT8-G64,
FP8-E4M3FN-G128/UE8M0, NVFP4-G16, and K8V4, one kernel directory per
format, dequantised *inside* the kernel as tiles are consumed. The codec
semantics are documented exactly: INT8/FP8 keys store `R*K` with
`R = H256/16` (a per-head rotation/scaling folded into the stored key),
logits use `R*q`, and NVFP4/K8V4 store `R*V` and apply `R^T` after the
complete value reduction. Folding the rotation into the stored
representation is what makes the quantised path cheap: the rotation cost
is paid once at append, and the query-side multiply is a single
scalar-vector scale.

**QSA — quantised sparse attention** (Qwen4's headline;
`include/ninfer/ops/qsa.h`, `src/ops/softmax_attention/qsa/`) is two-stage:
a lightweight indexer (head dim 128, separate `index_query`/`index_key`
projections in `QsaProjectionView`) scores index keys and selects a subset
of KV blocks; the sparse GQA kernel then attends only over the selection.
Per-query-head selections are *unioned* into shared 64-row blocks (the
"union8" and "sub4" kernels split the union work differently), so the main
kernel loads each selected block once per group rather than once per head.
The Spark kernels pipeline tile loads with two buffers (double-buffered
K/V tiles), a named commit removes union8 register spills (spilled
registers in the inner loop would tax every tile through local memory),
and the whole chain keeps the same node count across context buckets so
decode graphs are re-parameterised rather than recaptured (§12).

**KPool-MLA** (`include/ninfer/ops/kpool_mla.h`,
`src/ops/softmax_attention/kpool_mla/`) applies the same pattern to
GLM-style multi-head latent attention: a pooled key index, a sparse MLA
kernel over selected latent entries, and the same graph discipline ("same
node count across K2..M1" buckets, patchable by both
`cudaGraphExecKernelNodeSetParams` and `cudaGraphExecUpdate`). Sparsity
buys cost proportional to selected entries rather than context length;
MLA latent compression reduces the per-entry cost on top.

**Sliding-window and relative attention**
(`include/ninfer/ops/sliding_window_attention.h`,
`relative_attention.h`) bound or re-geometry the visible key set without
contaminating the main causal path; the dense header caps visible keys at
the K256 context bucket. **Context buckets**
(`include/ninfer/ops/context_bucket.h`) quantise the *length* axis itself:
attention and its graphs are parameterised by discrete buckets
(`ContextBucket::K2` … up to M-scale), a request's frontier selects the
smallest covering bucket, and kernels are specialised per bucket — the
standard trick for making CUDA graphs and pre-tuned schedules work over
variable lengths, at the price of some padded work inside a bucket.
**Non-causal packed attention** serves vision and bidirectional segments
over `cu_seqlens` segments (profiles D ∈ {64, 72}, Hq=Hkv=16); an
equal-length overload "needs no workspace or descriptor-setup launch" —
even here, the pattern is to remove a launch and a metadata pass wherever
the shape allows. Absent: any external attention library (kernels are
first-party `.cuh`) and any generic any-head-dim kernel.

## 9. KV cache, the context pool, and prefix reuse

### 9.1 One byte pool for all continuation state

The single most consequential memory decision in ninfer: there is no
per-request KV allocation and no separate allocator per state kind. At
startup the engine sizes **one byte pool per rank** (`context_capacity`;
`auto` = whatever budget remains after weights and execution resources are
planned, minus headroom). Everything that lets a request continue — paged
KV records, cyclic KV records, GDN/KDA recurrent state, QSA tail state —
is carved from this pool as *records* (`src/core/context_pool.h/.cpp`).

The pool is a record-class allocator, not a malloc clone. `RecordSpec` /
`RecordClassGeometry` group allocations into classes by (bytes,
alignment); each class packs records into blocks with a fixed stride and
`records_per_block`. `AllocationId` is (pool_id, index, **generation**) —
a generational handle, so a stale reference to a recycled record is
detectable rather than silently aliasing a new tenant. `RecordBinding`
carries a `binding_epoch`; `RecordMove` describes relocations. The pool
supports maintenance/compaction: `PoolAssessment` reports `Ready`,
`NeedsMaintenance`, `WaitingForRetirement`, `InsufficientCapacity`, or
`MaintenanceInProgress`, with `move_bytes`/`move_count` estimates and a
`reclaim_bytes` bound. Admission consults the assessment *before*
committing. Records also have lifecycles beyond live/free — `reserved`,
`pending_retirement`, and `future` records are accounted separately in
`ContextPoolOccupancy`; pending-retirement is what lets asynchronous GPU
consumers finish reading state the host has already logically freed.
Retirement is deferred until the stream retires it, never freed under an
in-flight kernel.

Why it is fast and lean: one pool means one fragmentation problem, solved
by class packing + whole-block reclaim + occasional relocation, instead of
per-layer cudaMalloc traffic; startup sizing means the hot loop never
allocates device memory at all; and because KV, recurrent state, and
speculative state share the pool, a hybrid model's memory mix adapts to
the actual request mix instead of being statically partitioned.

### 9.2 Paged KV: 64-token pages, plane-per-record layout

Evidence: `src/core/paged_kv_geometry.h` (`kPagedKVPageSize = 64`,
`KVPlaneGeometry`, `KVPageGeometry`, `plan_kv_page_layout()`),
`src/core/paged_kv_cache.h`, `include/ninfer/kv_cache_format.h`
(`KvCacheStorage`). A page holds 64 tokens and is a *record* in the pool
containing several *planes* (K, V, and optional K-scale/V-scale planes).
Planes are "dense in [feature, row, head] order on Device and Host alike"
with 256-byte alignment — the same layout on host and device is what makes
host-tier context storage a plain copy rather than a transcode. Pages are
addressed through an I64 byte-offset table shared by all planes of a
layer; attention kernels take the table row per batch lane
(`kv_table_rows`) and resolve pages on-device. `tokens_per_row` exposes
sub-row granularity ("a prefix of c original tokens exposes
floor(c/tokens_per_row) complete rows"), so compressed/pooled planes share
the page machinery with a coarser ratio instead of needing a second
allocator. Storage formats: BF16, FP8-E4M3FN group-128 with UE8M0 scales,
INT8, NVFP4, K8V4 — FP8 KV roughly halves cache bytes versus BF16, which
directly doubles the pool's token capacity at fixed bytes.

### 9.3 Cyclic KV: the ring alternative

For sliding-window layers, `src/core/cyclic_kv_cache.h` offers a ring:
"absolute position p resides at p % capacity", one dense
`[D, capacity, H]` field per layer (plus optional UE8M0 scale fields for
FP8 storage), built inside a `StateImage`. A ring needs no page table, no
append scatter, and no eviction bookkeeping — the write position is
arithmetic. Layers with a bounded window use the ring; layers with full
attention use pages. Choosing per layer avoids paying paging costs where
the architecture guarantees a bounded horizon.

### 9.4 Exact prefix caching with continuation state

Evidence: `src/runtime/engine/context_cache/` (`prefix_index.h`,
`resource_manager.h`, `placement_policy.*`, `reclaim_selection.h`,
`recovery_cost.h`, `capture_policy.*`, `context_cost.*`); README: "Serve
retains exact text and multimodal prefixes, including the state needed to
continue them." Matching is exact and semantic: `PrefixIndex` maps a
`PrefixId` to retained entries, and its comment is explicit — "Runtime
indexes cache visibility. Native owns exact semantic prefix matching and
lifetime." A hit is bit-exact continuation, so no correctness is traded
for reuse. Crucially, a retained prefix keeps *everything* needed to
continue: KV pages **and** the recurrent/linear-attention state image at
the frontier, QSA tail state, and positions. For hybrid models this is the
difference between prefix caching as a minor TTFT optimisation and prefix
caching eliminating nearly all repeated prefill, because GDN state at
token N cannot be reconstructed from KV alone. The index tracks
per-prefix statistics distinguishing *shared* prefixes from *continuation*
prefixes, and the resource manager uses these plus per-prefix costs
(`context_cost.*`; `recovery_cost.h` builds a cost graph over checkpoints
with `recovery_precedes` ordering) to decide what is worth keeping, what
to reclaim first, and whether restoring a paused request is cheaper than
replaying it. Placement is scored (`placement_policy.h` scores
`local_prefix_tokens` and load terms — "prefer local prefixes, then
lighter loads"), which matters on two Sparks; on RTX 5090 retained
context can spill to pinned host memory, while on Spark it stays in device
(unified) memory.

### 9.5 Reclaim, pause, restore, replay

The ordering under pressure is designed: reclaim *unowned* cached prefixes
first (losing them costs recompute only for a future request), and only
then pause *active* requests. A paused request is checkpointed — its
records are the checkpoint, so checkpointing is bookkeeping plus possibly
a device→pinned-host copy — and on resumption the manager chooses
**restoration** (copy state back) versus **replay** (re-prefill from
retained tokens, or fold GDN transition records, §10) by the recovery-cost
model. Both paths exist and a cost model picks; this is preemption without
the swap-or-recompute coin flip. The append and materialise op families
(`include/ninfer/ops/kv_cache_append.h`, `context_kv_materialize.h`,
`src/ops/kv_cache/`) are where the persistent codec is applied on write
and where a retained context's pages are gathered into the dense layout a
restore needs, as bulk device operations rather than per-page host copies.
## 10. MoE: fused routing, expert cache, CPU execution, PLE tiers

Evidence: `include/ninfer/ops/moe.h`, `src/ops/moe/`, `src/core/expert_cache.*`,
`src/models/common/moe/offload/`.

**Routing is fused with everything around it.** At the bottom,
`topk_softmax_route` / `topk_sigmoid_route` compute routing weights and
expert indices. One rung up, `topk_softmax_swiglu_moe` /
`topk_sigmoid_swiglu_moe` are *single operators* spanning route → dispatch
→ expert gate/up GEMM → SwiGLU → down GEMM → combine, specialised by
format (fp8, nvfp4, q4_q5, q4_q6, q8_q8) and by exact expert geometry
(`shapes/h2560_i640_e512_k10` = hidden 2560, intermediate 640, 512 experts,
top-10; `h4096_i2048_e288_k8`; `h2048_i512_e256_k8`). Fusing the whole MoE
layer removes every intermediate global-memory round trip except the ones
the schedule deliberately keeps. The routed-SwiGLU kernels are the
expert-GEMM core: tokens grouped by expert, each expert's gate/up as a
grouped GEMM in its stored format with fused dequant, SwiGLU in the
epilogue, down projection consuming the activated values. HEAD-era commits
show the micro-tuning level: a contiguous K-burst vector gate/down form for
low-load experts (a tiled MMA would starve), TMA prefetch of gathered NVFP4
scales, and the *removal* of a decode gate-to-down PDL that caused SM
contention — PDL is applied empirically and removed where measurement says
it hurts (§12). Shared experts get separate treatment: fused shared FP8
quantisation and a separately tuned T=2..16 shared MMA schedule, because at
decode widths the shared expert is a fixed cost on every token.

**Expert parallelism and placement** are deployment choices: resident on
one GPU; TP2 with expert-TP across two Sparks; EP2 as an option on top of
TP2 for Flash Next and GLM. The routing op's output is placement-aware, and
cross-rank traffic goes through the distributed layer (§14).

**CPU expert offload is a genuine cache, not demand-paging.** On a 32 GB
RTX 5090, a 35B MoE's experts do not all fit beside KV and activations.
`ExpertCache` (`src/core/expert_cache.h/.cpp`, 796 lines) holds a bounded
device-resident subset of expert matrices (gate_up and down banks) backed
by the full bank in host memory. `ExpertCacheConfig` defaults: batches
capped at 96 MiB and 4,096 copies, **3 upload slots**, up to 8 in-flight
uses — uploads are pipelined through multiple slots so H2D expert traffic
overlaps compute. Each round's routing produces an `ExpertCacheRequest`
with `required` (experts this step cannot run without) and `prefetch`
(experts worth warming) lists; `ExpertCacheProgress` reports
`required_published`, `prefetch_ready`, `waiting_for_uploads` — the
executor proceeds the moment required experts are resident and lets
prefetch land opportunistically. Placement is explicit and 256-byte
aligned, with generation-tagged uses (`ExpertCacheUse{slot, generation}`),
so an expert being uploaded into a slot cannot be confused with the
previous tenant by an in-flight kernel. The offload subsystem has its own
`plan` / `schedule` / `graph` / `execution` / `resources` modules; the
indirection through fixed slots is precisely what makes graph capture
possible over a dynamically-resident weight set — the graph references
cache slots, and slot contents are bound per round. When an expert is not
worth uploading, it can instead *execute on CPU* in its stored format via
the shape-specialised CPU kernels (§7.4); the plan layer chooses per expert
per round among {resident, upload-then-GPU, CPU-execute} by cost.

**PLE — per-layer embeddings — are a memory tier of their own**
(`include/ninfer/ops/ple.h`, `src/ops/ple/`, `src/models/qwen4/ple/{host,disk}/`,
`PlePlacement {Auto, Host, Disk}`). Qwen4's PLE tables are large, sparsely
touched (one row per token per layer), and latency-tolerant, so they get
their own placement axis: device-resident on Spark (unified memory makes
this cheap), host-RAM-resident on RTX 5090, or even disk-backed, in NF4
format. Only the rows for the current tokens are gathered. Every PLE byte
evicted from the GPU is a byte the context pool gets back.

## 11. Linear attention: GDN, KDA, and replay

The Qwen3.5/Qwen4 and GLM families are *hybrid*: most layers are
linear-attention layers with a recurrent state, interleaved with full
softmax-attention layers. ninfer's recurrent side is as engineered as its
attention.

**Gated DeltaNet** (`include/ninfer/ops/gated_delta_net.h` and the stage
headers `gdn_control`, `gdn_input_conv`, `gdn_input_proj`, `gdn_replay`,
`causal_conv1d_silu`, `dynamic_grouped_conv`, `short_conv`; kernels under
`src/ops/linear_attention/gated_delta_net/`) is decomposed into fused
stages: input projection + short causal depthwise convolution (with SiLU),
format-specialised like linears so the conv consumes projected values in
the projection's output format; control (per-token gating/decay/beta terms,
BF16); and the recurrence proper over a `[128,128,Hv]` state per sequence.
The recurrence contract specifies FP32 internal accumulation even when
state storage is BF16, optional Q/K normalisation, and `Hv % Hqk == 0` head
grouping. A chunked implementation (`recurrence/chunked/`) processes long
prefills in chunks — the chunkwise form of the delta rule, where
within-chunk computation is matmul-shaped (tensor-core friendly) and
cross-chunk state is carried explicitly — while decode uses the single-step
form. Same contract, two schedules, chosen by width. State fields are
addressed through `StateFieldView` / record byte offsets — the recurrent
state lives in the context pool in the same state-image layout used for
checkpoint/restore, so prefix retention and pause/resume cover GDN layers
with no extra machinery. A zero/inactive row "reads no input values,
offsets or state, writes exact BF16 zero output, and preserves every state
field" — masked lanes are free.

**Replay** is the trick that makes preemption and prefix restore cheap for
hybrid models (`include/ninfer/ops/gdn_replay.h`,
`src/core/gdn_replay_records.*`, and the KDA pair `kda_replay.h`,
`kda_replay_records.*`). The distinct-state recurrence overload *records
transitions*: "private transition records bind that prefix to the initial
state S0 for `GdnReplayFoldPlan`." Reconstructing a GDN state at a
frontier can then be done by **folding recorded transitions** over the
initial state instead of re-running every layer's recurrence token by
token — and folding can start from a *nearby* checkpoint state. For hybrid
models, "replay the tokens" therefore does not mean "redo all prefill";
it means applying compact transition records, whose size and cost are far
below the original token stream's full layer stack. This technique has no
analogue in pure-transformer engines, because pure transformers have
nothing to fold — their state *is* the KV.

**Kimi Delta Attention (KDA)** (`include/ninfer/ops/kimi_delta_attention.h`,
`src/ops/linear_attention/kimi_delta_attention/`) mirrors the GDN
decomposition — input conv, chunked recurrence, replay records — sharing
the state-image and pool infrastructure. Short-conv is factored out as its
own op family. Newer architectures' extras are likewise first-class fused
ops rather than compositions of primitives: `mhc` (manifold-constrained
hyper-connections, `include/ninfer/ops/mhc.h`), block attention-residual
(`block_attn_res.h`), and the gated-residual family whose `mix` and
`norm_combine` stages are fused per format/target/shape (HEAD-era commits:
"fuse combine-norm-mix", "coalesce T=1 up loads", "optimize GB10 h2048
decode up_stream_vec and L2 slab tiling" — note *L2 slab tiling*: the
kernel tiles its working set to reside in L2, a cache-residency
optimisation, not just a shared-memory one).

## 12. Speculative decoding with a fitted cost model

Evidence: `include/ninfer/types.h` (`SpeculativeOptions`,
`SpeculativeBackend`, `ProposalHead`, `SpeculativeLengthPolicy`),
`src/models/common/speculative/{controller,cost_model,cost_query,growth,round_plan,calibration}.*`,
`src/models/common/dflash/`, `src/runtime/engine/speculative_calibration.h`.

**Four backends, one framework.** MTP (multi-token prediction heads built
into the target artifact), K = 1..5. DFlash / DFlash2 (companion draft
weights shipped in the artifact), K = 1..15. DSpark (Inkling-2-Mini),
K = 1..7 with query width K+1. K is startup-fixed — the graphs, buffers,
and kernel shapes for the speculative round are built once. What adapts at
runtime is not K's maximum but how much of it each round actually uses.
Speculative weights are versioned, hashed components of the artifact like
any other weight (the HEAD commit itself updates an MTP weights manifest
and hash). `ProposalHead {Full, Optimized}` offers a cheaper proposal path
versus a higher-fidelity one as a startup choice, priced into the cost
model.

**The round is all on-device.** A round proposes up to K draft tokens,
runs the target once over the K+1-wide batch (the extra column is the
bonus position), and accepts the longest prefix matching the target's own
sampling decision, plus one correction/bonus token. The sampling contract
reveals the mechanism: RNG purposes include `SpeculativeAccept`,
`SpeculativeCorrection`, and `SpeculativeBonus` as distinct counter-based
subkeys, and the vocabulary-candidate op takes a `drafts` operand whose
occurrences feed the penalty overlay per column — acceptance is the
standard speculative-sampling construction (rejection sampling against the
target distribution, preserving the target's exact output distribution),
implemented inside the device sampling path rather than as host-side token
comparison. Draft confidences are tracked per position (`controller.h`:
`accepts_` over `kMaxSpeculativeDrafts`,
`observe_speculative_round(attempted_extent, accepted_drafts, …)`). For
DFlash2, the controller "finalizes each row in prefix order before choosing
the physical route" — per-row acceptance lengths differ within a batch,
and the physical execution route for the next round is chosen after
acceptance is known, per row, in order.

**Adaptive length is governed by a fitted cost model — the distinctive
piece.** Most engines fix draft length or adapt it with a heuristic. ninfer
fits a `SpeculativeCostModel` that predicts a round's milliseconds from a
16-feature description (`CostQuery`: physical batch shape, logical rows,
width, MTP steps, head columns, active target tokens, proposal rows,
target/proposal context buckets, expert counts, hybrid token counts).
Calibration happens at startup: timed anchors are measured on the real
hardware (`TimedCostAnchor{query, total_ms}`, `fit(anchors, elapsed_ms)`)
and feature weights fitted to them. The model then updates online — "one
coordinator owns the fit and updates it once per retired step";
`observe_retired_step(query, total_ms)` folds each real round's measured
time into per-cell online corrections (`OnlineCell` keyed by
rows/width/steps/head-columns/buckets/residency). The growth policy
(`growth.*` + `SpeculativeController`) decides per row/round how many
drafts to attempt, growing the attempted extent when recent acceptance is
high and the model says the marginal draft is profitable, shrinking it
otherwise. `SpeculativeLengthPolicy {Adaptive, Fixed}` exposes the choice;
Adaptive is the default, pinned by a `static_assert`. The published Qwen4
Spark results show why: 80.1%–86.9% acceptance under DFlash2 K=7 and decode
at 1.34×–2.93× over MTP0 across context lengths
(`docs/performance/qwen4-35b-a3b.md`) — the machinery sustains high
acceptance at C=1..32 rather than only in a demo configuration.

Speculative rounds interact carefully with state: verification is why
decode widths run W=1..16 rather than W=1; rejected drafts must not pollute
persistent state, so KV appends for unverified positions stay speculative
until acceptance fixes the frontier (the paged layout's per-row
valid-column discipline supports exactly this), and GDN replay records
give the recurrent layers a rollback mechanism — a round's transitions
bind to the pre-round state, so rejection discards records rather than
unscrambling state. Absent: n-gram/prompt-lookup drafting, an external
draft server, and tree attention (acceptance is a linear prefix per row).
The framework's bet is depth of cost-model control over breadth of draft
sources.
## 13. CUDA graphs, graph patching, PDL, and fusion

**Decode runs inside CUDA graphs — captured once, patched per round**
(`src/core/decode_graph.h/.cpp/.cu`, 379 lines of header/cpp;
`src/models/common/graph/`). Decode is launch-bound: dozens of small
kernels per layer × dozens of layers, each launch costing microseconds of
CPU time that rival the kernel's own runtime at small widths. ninfer
captures the decode step as a CUDA graph and replays it, but the important
part is how it avoids recapture when the batch changes:

- **Node-parameter patching.** `DecodeGraph` keeps the captured node list;
  per round it rewrites kernel parameters in the instantiated exec graph
  via `cudaGraphExecKernelNodeSetParams` instead of recapturing. Batch
  width, record offsets, table rows, and bucket-dependent parameters are
  parameters, not structure.
- **Child graphs and slices.** Captured sub-graphs are embedded as child
  graph nodes (`cudaGraphAddChildGraphNode`,
  `cudaGraphExecChildGraphNodeSetParams`), and kernel *slices* (contiguous
  kernel chains identified by `kernel_chain()` walking dependent nodes)
  can be re-parameterised as units — this is how one captured topology
  serves multiple context buckets. The QSA and KPool-MLA contracts both
  promise "the same node count across buckets", a constraint the kernel
  authors maintain specifically so patching stays valid.
- **Switchable sections.** Sections can be toggled with
  `cudaGraphNodeSetEnabled` (e.g. speculative vs non-speculative tails).
  The source carries a hard-won platform note: switchable sections forbid
  memset nodes, because disabling a captured memset node triggers Xid 31
  faults on native-Linux Blackwell; capture therefore rejects
  non-kernel/non-memcpy nodes in switchable sections and refuses
  cooperative kernels in patchable chains (detected via
  `cudaKernelNodeAttributeCooperative`).
- **Exec update with fallback.** `cudaGraphExecUpdate` is attempted for
  structural refreshes; on failure (other than OOM, which is fatal) the
  code falls back to destroying and re-instantiating the exec graph.
  Upload is explicit (`cudaGraphUpload`) before launch.

**PDL — Programmatic Dependent Launch** (`src/core/pdl.cuh`:
`ninfer::pdl::launch_dependent`, `trigger_dependents`,
`wait_for_dependencies`) lets a consumer kernel begin executing (and
prefetch its inputs) while its producer is still finishing, synchronising
only at the first dependent access via `cudaGridDependencySynchronize()`.
The discipline is tiny and strict: producers must call
`cudaTriggerProgrammaticLaunchCompletion()` ("at least once or exit"),
consumers must call `wait_for_dependencies()` on *every* control path
before touching producer data, and launches go through `launch_dependent()`
which sets `cudaLaunchAttributeProgrammaticStreamSerialization`. In a
decode step of many small dependent kernels, PDL shaves the inter-kernel
bubbles graphs alone cannot remove — the graph removes launch overhead,
PDL removes serialisation gaps. The commit history shows it tuned
empirically per site: enabled for grouped_up at T=2..32, for shared-expert
decode, for HC combine — and removed for MoE gate-to-down where it caused
SM contention on Spark. PDL is a measured tool here, not a religion.

**Fusion is static and structural.** There is no runtime fusion pass
searching a graph of primitive ops; the operator library is defined at
fused granularity from the start: the `linear_*` family (§7.2); norm
fusions (`residual_add_rmsnorm`, `rmsnorm_rope`, `paired_rmsnorm_concat`,
`rmsnorm_gathered_features`, `weighted_sum_rmsnorm`,
`gated_rmsnorm_linear`) so the normalised tensor is produced once, in the
form the next op wants; whole-MoE-layer fusion (§10); MHC norm-combine +
mix; KV append fused into attention; sampling's candidate reduction fused
with the LM-head projection via `linear_topk`; and small glue ops
(`embedding`, `position`, `logit_softcap`, `candidate_selector`) that exist
to keep glue work on-device and inside the graph. Every eliminated
intermediate is an eliminated global-memory write+read and an eliminated
launch. Absent: JIT kernel compilation at serve time, Triton, graph
*search*, and CUDA graphs for prefill (prefill shapes vary too much;
graphs are a decode/steady-state tool, with prefill chunk shapes
regularised to multiples of 128 to stay kernel-friendly).

## 14. Sampling: never materialise the distribution

Evidence: `include/ninfer/ops/sampling.h`, `src/ops/sampling/`
(`selection.cu`, `decision.cu`, `token_counts.cu`, `candidate_path/`,
`kernels/`, `markov_head/`), `include/ninfer/ops/{candidate_selector,target_logprobs,markov_head}.h`.

Sampling splits into a **vocabulary reduction** and a **decision**, both
on-device. `vocabulary_candidates()` is the "sole O(V) vocabulary
reduction Op": it scans the full BF16 logits `[V,T,B]` exactly once and
emits, per column, either the single best candidate (K=1, greedy) or a
sorted **Top-20** list. Candidates are encoded as sortable 64-bit keys —
FP32 score bits order-transformed (the sign-bit flip trick) and packed as
`(U64(u) << 32) | (UINT_MAX - global_id)`, so larger keys win and ties
prefer the smaller token id. Because keys are totally ordered integers,
"MAX combines greedy keys; concatenating sorted Top-20 lists preserves
global Top-20" — the reduction composes across vocabulary shards (TP
ranks, split projections) with integer max/merge instead of floating-point
re-normalisation. The `KeysWithLse` format additionally emits, per column,
the log-sum-exp of adjusted scores (with the shard max factored out), so
the global softmax normaliser is recoverable from shard partials — exact
top-p and exact top-1 probability readout over a sharded vocabulary
without gathering logits. The decision op then works on at most 20
candidates × up to 16 ranks per row: merge shard lists, apply Top-K
(contract-capped at 20), min-p, top-p with renormalisation, and draw.
Sampling cost after the head projection is O(V) once for the scan and
O(20·R) for everything else — temperature, nucleus, and penalties never
touch the full vocabulary twice.

Penalties and masks are *inside* the scan, not after it: presence and
frequency penalties apply during candidate selection
(`adjusted_v = logits_v − presence·(c_v > 0) − frequency·c_v`), where
`c_v` is the device-resident committed occurrence-count array
(`token_counts.cu`) **plus** occurrences of v in the current speculative
draft columns — a token drafted twice in one round is penalised as if
already generated twice, exactly matching sequential semantics. Grammar/
JSON/regex constraint masks (`SamplingMask`, packed bitmask words per
column) are consumed inside the scan too: disallowed tokens simply never
become candidates, so constrained decoding costs a bitmask test per logit
in a kernel that was already reading every logit. Randomness is
counter-based, keyed by `(seed, logical_position, purpose)` with purposes
Prefill, Decode, SpeculativeAccept, SpeculativeCorrection,
SpeculativeBonus, DFlash2Proposal — draws are reproducible regardless of
batch composition or scheduling order, speculative streams are independent
at the same position, and no RNG state needs checkpointing for
pause/resume: the counter *is* the state. Greedy is a fast path, not a
special case: temperature ≤ 0 selects argmax, K=1 with `configs == nullptr`
is "raw greedy mode", and K=20 handles mixed greedy and stochastic rows in
one launch. A Markov head (`markov_head`) applies a previous-token-
conditioned bias at decision time, and `target_logprobs` provides exact
log-probability readout from the same LSE machinery. Inactive rows, as
everywhere in ninfer, read nothing and emit zero words.

## 15. The `.ninfer` artifact, loading, and I/O

An artifact is a single logical file (optionally split into storage parts
that must sit beside the entry file — Flash Next ships 4 files / 101 GiB,
GLM 6 files / 178 GiB) containing *everything*: weights in their final
quantised encodings, model configuration, tokenizer, chat template, and
component resources (vision tower, MTP/DFlash draft weights, PLE tables).
Version 3 is current; v2 files upgrade locally with the conversion tooling
(`docs/weight-conversion.md`). Conversion from upstream checkpoints happens
**offline** — quantisation, calibration, layout packing, CSF scale
compression, and rank slicing are all conversion-time decisions, so the
serving path never sees a source-format checkpoint. Consequences: the
loader does no runtime format archaeology; startup validates the artifact's
framing/directory and the resources required by the configured capacity
before allocating; model cards record a manifest + hash per component; and
for two-Spark deployments the complete artifact set sits on each node with
"rank-specific slicing happens during loading" — TP/EP partitions are cut
from the stored layout during materialisation, not pre-sharded into
per-rank files.

The `Reader` (`src/artifact/reader.h`) "owns the cold directory and lazily
opened files. Runtime views borrow materialized storage, never this
Reader. Encodings are interpreted only for requested objects." Reads are
expressed as `ReadSegment` lists (file index, file offset, destination
offset, bytes) so a multi-part artifact reads as one logical stream.
Underneath (`src/core/io/`): files are read with **`pread`** into explicit
destinations, including a direct-IO mode — there is **no mmap** of the
weight file in the loading path (grep for `mmap` in `src/artifact` and
`src/core/io` returns no hits; the design deliberately copies into owned,
pinnable, registrable buffers instead of faulting pages in). Bulk reads go
through an **io_uring read queue** (`src/core/io/read_queue.cpp`): the ring
is initialised once, files and destination buffers are *registered*
(`io_uring_register_files`, `io_uring_register_buffers`), and fixed-buffer
reads (`io_uring_prep_read_fixed`) are submitted in batches — registration
removes per-IO syscall overhead on the multi-gigabyte load path, and
batched submission overlaps reads across segments/files. Laziness is real:
optional components (vision, speculative heads, scoring-only text loads)
cost nothing when unused.

The materializer (`src/artifact/materializer.*`, `src/core/weight_bank.*`,
`src/core/weight_view.*`) produces `WeightBank`s — laid-out, device-resident
(or host-resident, for offload banks) weight collections the programs bind
against. `WeightView` handles submatrix views that "retain the original
geometry and a logical row origin", so TP slicing and expert sub-ranges are
views over one materialised bank, not copies. Where a stored encoding needs
a device-side transform (CSF scale expansion, layout conversion), it
happens once here, at load, on the GPU — never per token. Startup planning
(`src/runtime/engine/startup_memory.*`, `src/core/startup.h`) computes the
full memory budget in order — weights per rank slice, execution resources
(workspaces sized by the ops' `*_workspace_capacity_bytes()` contracts,
graph storage, communication buffers), then the context pool takes what
remains under `auto` capacity with the 512 MiB headroom preserved — and
reports it in the `StartupReport` on the public API.

## 16. Memory, scheduling, transfers, CPU substrate, distributed

**Allocation discipline.** Transient workspace is a bump arena
(`src/core/arena.h`): every op that needs scratch takes a `MemoryArena&`
and a precomputed capacity; `MemoryArena` is non-owning, aligns to 256 by
default, `Scope` RAII-rewinds the cursor, `peak_used()` tracks the
high-water mark. Per-step execution therefore performs **zero allocator
calls** — scratch is pointer arithmetic over a startup-owned buffer, reused
every round. Long-lived state is pool records (§9), also startup-allocated.
Device allocation happens at startup and at capacity-changing events, not
per token and not per request. Arena peaks and pool occupancy are
observable, so over-provisioned arenas show up as permanently low peaks.

**The scheduler is deliberately narrow** (`src/runtime/engine/scheduler.h`):
"Membership and fairness only. Native stores own every physical
reservation." It manages a fixed array of **lanes** and builds three kinds
of membership per round: decode membership (lanes `is_decode_ready()`, each
with a `RoundBudget` of remaining generated tokens — recovery-pending
requests are limited to exactly 1 token, so a recovering request cannot
monopolise a round), control membership, and prefill membership (each lane
with a `PrefillGrant` and an `is_replay` flag distinguishing replay-prefill
from first prefill). This *is* continuous batching in the strict sense: the
batch is rebuilt every round from whichever lanes are ready, requests join
at admission and leave at completion, and chunked prefill bounds the latency
a long prompt can inflict — the published Qwen4 long-prefill figure is
260,107 tokens, 37.14 s TTFT, 7,009.8 tok/s, consumed as ~64 granted chunks
interleaved with other lanes' decode rounds. Under pressure the order is:
stop admitting → reclaim cached prefixes by ranking → run pool maintenance
if the assessment says `NeedsMaintenance` → pause active requests chosen by
the recovery-cost model (cheapest-to-restore first) and resume by
restore-or-replay. No step drops a request or loses generated tokens.
Absent: priority classes or SLA tiers, prefill/decode disaggregation, and
request migration between engines.

**Transfers** (`src/core/transfer.h/.cu/.cpp`, `transfer_work.h`,
`CudaHostView` in `src/core/memory.h`): pinned host memory is the only host
endpoint; `CudaCopyBatch` accumulates bounded copies and coalesces adjacent
runs before submission, and `try_append` returns false on capacity or an
*ordering dependency*, forcing the caller to submit and start a new batch
rather than silently serialising. Row copies are first-class
(`copy_rows_async`, `copy_host_2d_async` with explicit pitches) because the
real workloads are row-shaped: KV/state record moves, expert rows, PLE
gathers. Synchronisation avoidance is contractual — ordering is the
caller's, "through the stream or an event"; the synchronous overload is the
exception. **The CPU substrate** (`src/core/cpu/`) uses hwloc topology
discovery with validated, affinity-pinned worker sets, and a bounded FIFO
`TaskPool` whose `try_enqueue` returns `Accepted/Full/Closed` — backpressure
is explicit, never an unbounded queue. **Distributed** execution
(`src/distributed/`) prefers a native RDMA backend (libibverbs, collectives
in `collective.cu`) over NCCL where available: at two nodes with a direct
interconnect, a hand-rolled RDMA collective tuned to the exact message
pattern beats a general library's launch and protocol overhead. Attention DP
for GLM — attention replicated-data-parallel while MLPs shard — matches each
stage's communication profile instead of forcing one scheme on the whole
model.

## 17. Where ninfer's speed comes from — summary

Almost nothing in the hot path is generic. Weights arrive in a bespoke
artifact already encoded in one of ~15 formats with layouts chosen per
matrix; every linear, MoE, and attention operator is specialised by dtype ×
target × exact shape; decode runs inside patched CUDA graphs whose kernel
parameters are rewritten in place per bucket; adjacent kernels are chained
with PDL; KV and recurrent state live in a single startup-sized byte pool
with exact-prefix reuse across requests; speculative decoding is governed
by a fitted, online-updated cost model; and the resident-request set is
scheduled by a lane scheduler doing continuous batching, chunked prefill,
preemption-by-replay, and memory-pressure reclamation as first-class
operations. The price — a closed model list, per-shape kernel authorship,
conversion-time commitment — is stated as plainly in the tree as the wins.
