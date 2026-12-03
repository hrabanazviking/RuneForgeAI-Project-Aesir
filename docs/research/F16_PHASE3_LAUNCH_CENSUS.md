# LAUNCH CENSUS — F16 decode step (F16-053)

**Gate document for F16-053** (decode kernel-launch census +
graph eligibility), banked 2026-12-02 by the finisher crew from
the original crew's landed profile legs. Census only — no code
was changed for this slice.

## Evidence

- Binary: the F16-051 build (`gufo` from
  ~/src/gufo-f16-bench/fuse51/build-gpu), sha256
  `d873bb6cf93ad8bdf69edee17c5112bca45da91e…`, source branch
  yrsa/f16-051-fused-swiglu @ 5172ff8c.
- Fixture: E4B F16 rung, sha256
  `b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3`
  (pins re-verified in launch53/state.txt).
- Runs: `gufo bench -p 128 -n 256 -d {0|2048} -r 1` under nix
  rocprofv3 `--kernel-trace`, GPU flock held by run.sh;
  run.done present, warm=0 prof_d0=0 prof_d2048=0
  (launch53/run_driver.log). Traces: prof_d0 138,993 lines /
  138,992 dispatches; prof_d2048 140,235 lines / 140,234
  dispatches.
- Aggregation: launch53/agg53.py (sha256 38b75665…) →
  agg53.txt + agg53_result.json, same method as F16-051/052:
  decode segment = the last 255 single-token forwards,
  segmented on PleGather markers (grid 256) in Dispatch_Id
  order; per-token figures divide by 255.
- Source cited from the clean checkout
  ~/src/gufo-f16-stream52 @ 5172ff8c (byte-identical source to
  the profiled binary).

## Headline numbers

| | d0 | d2048 |
|---|---:|---:|
| dispatches / decode token | **534.99** | **534.99** |
| kernel time / token | 45.836 ms | 46.945 ms |
| distinct kernel names in segment | 22 | 22 |
| once-per-token (global) launches | ~11 | ~11 |
| per-layer launches | ~524 | ~524 |
| **launches / layer / step (42 layers)** | **≈12.48** | **≈12.48** |

The roadmap's premise ("36 × ~10") is stale on both factors:
the E4B has **42 layers**, and the measured per-layer launch
count is **≈12.5**, for 534.99 launches per decode step.

**Cross-check vs F16-051:** the F16-051 record filed 534.99
dispatches/token and 45.861 ms/token on this same binary;
F16-052 re-measured 534.99 / 45.892 ms/token @d0. This census
reproduces **534.99 exactly at both depths** and kernel time
within 0.06% — there is no difference to explain. The launch
count is depth-invariant: growing context changes kernel
*durations* and one grid dimension (below), never the number
of launches.

## Census by kernel (decode segment, per token)

Counts are identical at d0 and d2048 unless noted. Time shares
are of segment kernel time (45.836 ms @d0 / 46.945 ms @d2048).

| kernel | /token | /layer | avg µs @d0 | share @d0 | share @d2048 | notes |
|---|---:|---:|---:|---:|---:|---|
| HalfGemvKernel<1> | 146.00 | 3.00 + extras | 134.37 | 42.80% | 41.79% | 6 static grids (see below) |
| FusedSwiGluKernel<1> | 42.00 | 1.00 | 452.35 | 41.45% | 40.51% | the F16-051 fusion |
| FusedQkvKernel<256> | 20.00 | — | 94.98 | 4.14% | 4.07% | head_dim 256 layers |
| FusedQkvKernel<512> | 4.00 | — | 185.22 | 1.62% | 1.58% | head_dim 512 layers |
| RowSplitAttentionKernel<256,…> | 35.00 | — | 45.58 | 3.48% | 3.27% | **grid Z varies — B1** |
| RowSplitAttentionKernel<512,…> | 7.00 | — | 85.12 | 1.30% | 3.55% | **grid Z varies — B1**; 238.16 µs @d2048 |
| PostFeedForwardNormKernel<1024> | 84.00 | 2.00 | 10.35 | 1.90% | 1.85% | |
| PostAttentionNormKernel<1024> | 42.00 | 1.00 | 14.33 | 1.31% | 1.27% | |
| HalfGemvShortKKernel<1> | 42.00 | 1.00 | 9.78 | 0.90% | 0.87% | |
| PleGateActivateKernel | 42.00 | 1.00 | 3.40 | 0.31% | 0.33% | |
| QueryPostWaveKernel<256> | 15.00 | — | 8.09 | 0.26% | 0.28% | |
| QueryPostWaveKernel<512> | 3.00 | — | 18.98 | 0.12% | 0.12% | |
| AttentionMergeKernel<256> | 35.00 | — | 2.99 | 0.23% | 0.32% | takes `splits` as an argument |
| AttentionMergeKernel<512> | 7.00 | — | 3.25 | 0.05% | 0.07% | |
| __amd_rocclr_copyBuffer | 4.00 | global | 2.68 | 0.02% | 0.02% | **runtime copies — B3** |
| PleGatherF16Kernel | 1.00 | global | 17.41 | 0.04% | 0.04% | segment marker |
| SoftcapKernel | 1.00 | global | 7.71 | 0.02% | 0.02% | lm_head softcap |
| ScaleRmsNormKernel | ~1.00 | global | 6.86 | 0.01% | 0.01% | 254 in segment (boundary token) |
| PleNormCombineKernel | 1.00 | global | 4.92 | 0.01% | 0.01% | |
| BatchedArgmaxKernel<true,false> | 1.00 | global | 4.62 | 0.01% | 0.01% | sampling, device-side |
| BatchedArgmaxKernel<false,true> | 1.00 | global | 2.63 | 0.01% | 0.01% | sampling, device-side |
| BatchedEmbeddingLookupKernel | ~1.00 | global | 2.73 | 0.01% | 0.01% | 254 in segment (boundary token) |

Per-layer structure: of the ~524 per-layer launches/token,
the uniform spine is FusedQkv (24/token across the two
head_dim families), QueryPostWave (18/token),
RowSplitAttention (42), AttentionMerge (42), HalfGemv (126 =
3/layer), FusedSwiGlu (42), HalfGemvShortK (42),
PostAttentionNorm (42), PostFeedForwardNorm (84 = 2/layer),
PleGateActivate (42). The sub-42 counts (Qkv 24, QueryPost 18)
sit on the model's shared-KV structure (24 KV-owning layers,
18 shared — F16-015 census / F16-017 record); the census
files the counts as measured and does not re-derive the
mapping.

HalfGemvKernel<1>'s 6 grids are 6 distinct *static* shapes,
identical in count at both depths (blocks = grid_x/256:
2560 ×84, 256 ×42, 2048 ×15, 4096 ×3, 10752 ×1 = the PLE
projection, 262144 ×1 = the lm_head). Shape variety across
layers is not dynamic variation within a step.

## Graph-eligibility breaks

A HIP graph captures a fixed launch sequence: kernel nodes
freeze their grid dimensions at capture; kernel *arguments*
can be updated on an exec node, grids cannot (short of
re-capture). No graph-capture code exists in the executor
today (grep: zero hipGraph / hipStreamBeginCapture hits in
hip/executor.cpp, engine.cpp, hip/kernels.hip.cpp @5172ff8c)
— F16-054 builds it from zero. The breaks, each with its
cost and the fix F16-054 must carry:

### B1 — Split-K attention: grid grows with depth (the hard break)

`LaunchAttention`'s decode branch (hip/kernels.hip.cpp
:1563–1593, :1591–1592) computes `splits` host-side from the
current depth (`max_hi`/`SplitChunk(D)`) and launches
RowSplitAttentionKernel with grid `dim3(1, kv_heads,
chunk_blocks)`, chunk_blocks derived from splits. The trace
shows the third grid dimension changing *inside one run*:
at d0 it steps 1 → 2 partway through the segment (8,400
dispatches at Z=1, 525 at Z=2, per 35/token family), and at
d2048 it steps 2 → 3 (35 dispatches at Z=2, then Z=3). A
captured graph therefore goes stale at every split-count
threshold crossing — plain replay is illegal across the
crossing; F16-054 must either fix the split count per
capture (pad to a bucketed depth) and re-capture on bucket
change, or exclude attention from the graph.
**Cost: 42 launches/token (split) + 42 (merge);
2.32 ms/token @d0, 3.38 ms/token @d2048 of kernel time rides
on this launch pattern.** The merge kernel itself is
grid-fixed; it receives `splits` as an argument, which an
exec-node parameter update can carry — the grid is the
frozen part, not the argument.

### B2 — Per-token host synchronization closes every step

The generation loop is host-driven: `Executor::Forward`
returns, then the engine reads the result back —
`Executor::ReadArgmax` (hip/executor.cpp:2061–2073) does a
device→host memcpyAsync + `hipStreamSynchronize`, called per
step from engine.cpp:1256 and engine.cpp:1961 (the
ReadLogits / ReadCandidates siblings at executor.cpp
:2096–2136 sync identically on their paths). Capture cannot
span a host sync, and the loop's EOS / next-token decision
needs the host value, so as the code stands a graph could
only ever cover the forward's interior while the per-token
sync — and the launch latency of 535 individually queued
launches — remains. **Cost: 1 sync/token, and the whole
non-kernel gap it exposes: wall period 47.42 ms/token
(F16-052 tg 21.09 @d0) vs 45.836 ms kernel = ≈1.58 ms/token
of launch + sync overhead @d0 (≈1.53 ms/token @d2048) — that
gap is the ceiling on what capture can recover.** F16-054's
K8 work (device-resident position/scatter/scratch, per the
roadmap) is what moves the token feedback on-device; until
the readback leaves the per-token path, capture's win is
bounded by this gap.

### B3 — Per-token host→device token upload + runtime copy dispatches

`Executor::Forward` opens by uploading the step's tokens
from a host vector (hip/executor.cpp:893–894,
hipMemcpyAsync H2D on stream_), and the trace shows
**4 `__amd_rocclr_copyBuffer` dispatches/token** inside the
decode segment (≈10.7 µs/token @d0). Memcpy nodes are
capturable in principle, but the source is a host buffer the
loop rebuilds per step — the upload pattern as written ties
the step to the host. F16-054 must stage the next-token
buffer device-side (again the K8 device-resident work) so
the copy source is stable at capture. **Cost: 4
launches/token, ≈10.7 µs/token kernel time, plus the host
staging dependency.**

### B4 — Latent: conditional realloc sync inside the executor

hip/executor.cpp:1796–1804: when the copy-runs buffer needs
to grow, the executor calls `hipStreamSynchronize` +
`hipFree` mid-stream. It did not fire per-token in these
traces (no cost measured; it is not a per-token break), but
if it ever fired during a capture window it would abort the
capture. F16-054 should pre-size or exclude that path before
capturing. **Cost: 0 measured; a capture-abort hazard, not a
per-token tax.**

## Examined and NOT breaks (evidenced)

- **All GEMV / norm / PLE / sampling kernels have fixed
  grids** per layer shape: the grid sets are identical at d0
  and d2048 for every kernel except RowSplitAttention (B1).
  Depth enters them as arguments (pointers, KV length),
  which graph exec-node updates handle.
- **Scratch:** Scratch_Size is 0 for every decode kernel
  except RowSplitAttentionKernel<512> (324 B, constant at
  both depths) — no dynamic scratch allocation in the step.
- **No device-side launches / dynamic parallelism** appear in
  either trace; every dispatch is host-queued on one stream.
- **The multi-row branches of the attention launcher**
  (hip/kernels.hip.cpp:1594–1648, template/grid selection by
  row count) are prefill / speculative paths; the decode
  branch (rows == 1) is a single fixed template choice. Not
  a decode-capture break beyond B1 — filed plainly so
  F16-054 does not chase it.
- **A mid-forward host sync inside `Executor::Forward`** was
  looked for and is **not evidenced**: the syncs in
  executor.cpp sit in the readback functions (B2), the
  conditional realloc (B4), and load-time paths — none fires
  between the forward's first and last launch on the greedy
  decode path these traces record. The full-logits readback
  (ReadLogits, executor.cpp:2096–2106) likewise did not fire
  in the bench's greedy path; if a serve path selects it per
  token, it is B2 with a 262144-float payload, not a new
  class.

## What F16-054 inherits

1. A fixed 534.99-launch step to capture: ~524 per-layer
   launches with fixed grids + ~11 global launches.
2. Exactly one grid that moves (B1) — bucket the depth /
   fix the split count per capture, re-capture on bucket
   change, and let the merge kernel's `splits` argument ride
   an exec-node update.
3. The host loop (B2 + B3) is the real gate: device-resident
   token/position state (K8) decides whether capture covers
   the whole step or only its interior, and the recoverable
   prize is bounded at ≈1.5–1.6 ms/token of launch + sync
   overhead at current depths.
4. Pre-size the copy-runs buffer (B4) before any capture
   window opens.

Fidelity: census only. Resident supervisor pid 3666125
verified alive before and after; never touched.
