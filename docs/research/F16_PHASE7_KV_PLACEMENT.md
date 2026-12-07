# KV_PLACEMENT.md - F16-118 KV placement & pinning

**Slice:** F16-118 (Phase 7). **Date:** 2026-12-06.
**Machine:** purpleraider (homelink-775910, ROG Flow Z13,
gfx1151, 128 GB unified LPDDR5X). **Tree:** branch
`yrsa/f16-118-kv-placement` stacked on F16-117 tip `5dc8aa2b`.
**Evidence:** `~/src/gufo-f16-bench/kv118/` (kvscan microbench +
runner, scan_results.json, scan_rerun2_gemma8192.json, fidelity
logs + hashes, build/ctest logs).

## Question

KV is the depth-growing allocation; its placement decides the
scan's achieved bandwidth. Compare KV allocations -- device-local
(hipMalloc, the engine's current placement via
`hip::AllocateDevice`) vs system-visible pinned (hipHostMalloc) --
for scan bandwidth at depths 8192/24576, per family; adopt the
winner per family. A third variant, hipMallocManaged coarse-grain
(the fallback flavour inside AllocateDevice), was measured too.

## Method

- **Scan microbench** (`kvscan.hip.cpp` in the evidence dir): an
  attention-style scan kernel -- per simulated decode token, one
  block per (layer, kv-head) reads every K row at the depth (dot
  with a fixed scale) and every V row (weighted sum), i.e. exactly
  the KV read traffic of a decode attention scan, nothing else.
  Buffers are filled with one deterministic pattern in every
  placement; the kernel's output checksum must agree across
  placements (it did, in every cell -- see Fidelity).
- **Shapes** (KV bytes/token from F16-009 MEMORY_BASELINE.md and
  the F16-115 census): SmolLM2/llama 393,216 B/token, F32 cache
  (24 layers x 32 kv-heads x 64 dim); Zen/qwen3 147,456 B/token,
  F16 (36 x 8 x 128); gemma4 E4B 57,344 B/token, F16 -- measured
  with the effective shape 28 x 4 x 128, whose total bytes are
  exactly the census figure (the real layout is 20 layers of
  512-wide K/V plus 4 of 1024-wide, 18 shared-KV layers storing
  nothing; K elems/token 14,336 either way).
- **Contention protocol** (F16-010/F16-064 discipline, adapted):
  one discarded warm-up, then 9 measured runs in the rotating
  order D P M P M D M D P (device rows double as the untouched
  control), min-of-medians over 3 blocks, verdict withheld as
  CONTENTION_SUSPECT when device control drift exceeds +/-3%.
  All legs under the campaign GPU flock, resident live.

## Scan GB/s table (medians; ratio vs device; min-of-medians ratio)

| family | depth | device (current) | pinned | managed | pinned min-med | managed min-med | drift | verdict |
|---|---|---|---|---|---|---|---|---|
| SmolLM2 (llama, F32 KV) | 8192 | **218.56** | 215.91 (0.988x) | 218.40 (0.999x) | 0.986 | 0.998 | 1.003 | OK |
| SmolLM2 (llama, F32 KV) | 24576 | **221.09** | 219.33 (0.992x) | 221.40 (1.001x) | 0.990 | 1.000 | 1.002 | OK |
| Zen (qwen3, F16 KV) | 8192 | **199.13** | 158.91 (0.798x) | 198.21 (0.995x) | 0.768 | 0.995 | 0.993 | OK |
| Zen (qwen3, F16 KV) | 24576 | **172.60** | 157.83 (0.914x) | 173.34 (1.004x) | 0.913 | 1.000 | 0.999 | OK |
| gemma4 E4B (F16 KV) | 8192 | **192.82** | 149.87 (0.777x) | 193.02 (1.001x) | 0.776 | 0.971 | 0.998 | OK (re-run) |
| gemma4 E4B (F16 KV) | 24576 | **176.43** | 149.01 (0.845x) | 176.91 (1.003x) | 0.842 | 1.000 | 1.001 | OK |

Denominator (F16-001): pure device READ 242.2 GB/s. The scan
kernel reaches 72-91% of it depending on shape/depth -- it is a
reduction scan, not a pure stream, so the gap is kernel shape,
not placement. Depth lowers the F16 families' absolute rate
(199->173, 193->176 GB/s) identically in every placement: a
working-set effect, not a placement effect.

gemma4 @8192 history, kept honestly: the first session flagged
CONTENTION_SUSPECT (device drift 0.946, runs ~0.16 s -- clock
ramp on short runs), a second likewise (drift 1.045, device rows
still rising). The filed cell is a third session with 256-token
runs and 3 warm-ups: drift 0.998, verdict OK. The pinned ratio
was ~0.78 in all three sessions.

## Placement choice (adopted)

**Device-local (hipMalloc via `hip::AllocateDevice`) wins or
ties in every cell, for every family. It is adopted per family:
llama, qwen3, gemma4 -- device.** System-visible pinned loses
decisively on both F16 families (-9% to -22%) and never wins
anywhere; managed is a statistical tie with device everywhere
(0.995-1.004x), i.e. the AllocateDevice fallback flavour costs
nothing when it engages, but offers no gain either.

Device was already the engine's placement everywhere, so the
adoption changes no default behaviour. What the slice ships is
the selection mechanism that makes the choice explicit,
reproducible and re-checkable:

- `src/core/hip/kv_placement.hpp`: `KvPlacement`
  (device|managed|pinned), `KvPlacementFromEnv()`
  (GUFO_KV_PLACEMENT), `AllocateKv`/`FreeKv`. Default = device.
- Wired into the two discrete KV allocation paths:
  gemma4 `Executor::CreateCache` (single cache allocation;
  `KvCache` frees through its placement) and llama
  `LlamaGpuForward` K/V caches (all other llama buffers keep
  plain hipMalloc). The header is published to extensions via
  `include/gufo/ext/experimental/kv_placement.hpp` + the SURFACE
  audited-header list, the same road managed_alloc uses.
- **qwen3 remainder, named:** the qwen3 KV lives inside
  core-owned SessionState regions (state_region / page pool,
  demand-mapped shared pages) -- there is no discrete KV
  allocation to re-place without rewriting the session-state
  architecture, which is out of this slice's scope. Its shape
  was measured above and its current placement is the same
  device class the table adopts; the recorded choice applies to
  it unchanged.

## Interaction with F16-117 admission accounting

None. Placement changes where the cache's pages come from, never
how many: `Executor::CacheBytes` is untouched, the gemma4 GTT
admission figures (weights + KV<= bound + reserve) are identical
under every placement, and the fidelity runs' admission lines
confirm the same KV bound (320,514,048 B at ctx 4096). On this
UMA machine all three placements draw on the same physical pool
and register in MemAvailable/GTT the same way at these sizes;
no residency byte count changes.

## Fidelity (placement only -- outputs byte-identical)

- Scan level: the kvscan output checksum was identical across
  all placements in every cell (checksum_identical=true x6).
- Engine level: greedy `gufo prompt` (16 tokens, t=0,
  "The capital of France is") under GUFO_KV_PLACEMENT=device /
  pinned / managed on the slice binary -- after stripping
  timestamped log lines and timing lines, the remaining bytes
  (including the full generated text) hash identically per
  family: gemma4 bccc1f18..., SmolLM2 781bf416..., Zen
  43a5557f... (fidelity_hashes.txt in the evidence dir; full-log
  diffs are only timestamps, load times and the GTT-in-use
  counter). For qwen3 the env does not reach its SessionState KV
  (remainder above), so its engine leg proves the unchanged path
  is untouched; its placement invariance rests on the scan-level
  checksum.
