# F16-071 RECORD — head_dim 512 attention (Gemma global layers)

**Verdict: GATE PASS.** Banked as commit `85731a3` on branch
`yrsa/f16-071-hd512-attention` in worktree `~/src/gufo-f16-hd512-71`
(base F16-064 tip `6ab361f3`, extension line). **Push exception:** the
fork repo `hrabanazviking/gemma4-gufo-extension` was ARCHIVED
(read-only) during this slice — push returned 403 "This repository
was archived so it is read-only"; ls-remote confirms no remote
f16-071 branch. The commit is intact locally (worktree clean).
Named remainder: the keeper's main-integration duty routes this
commit into the Ugla repo (`hrabanazviking/RuneForgeAI-Ugla`,
`extensions/gemma4/` — the fold-in destination per the 2026-12-03
Ugla amendment); the archived extension repo is left untouched.

## Recon — what the <512> instantiation already was (from disk)

The 512 shape was ALREADY first-class on both roads; it was not a
generic fallback. No tiling change was needed or made:

- Decode/verify: `RowSplitAttentionKernel<512, G, R, WPH, CW>` via
  `LaunchAttention<512>` (hip/kernels.hip.cpp). Its own tiling:
  `SplitChunk(512) = 512` keys/split vs 128 at D=256; at hd512 the
  block stages each 32-key tile once in shared memory for all 8 head
  waves (`kStaged`, G == kWaves); score-group `KG = 2` at D=512
  (P = D/kWave = 16) vs 4 at D=256; hd512-specific row/wave layouts
  in `LaunchSplitAttention` (R=3/4, WPH 1–4 by row count and grid).
  F16-056 widened its KV loads; F16-058 extended the staged road to
  G=4 (E4B groups 4 at D=512).
- Prefill (rows > kSplitRows=16, binary16 cache): WMMA road
  `LaunchWmmaPrefillAttention` → `Launch<512, 4, 1>` — its own
  instantiation (4 heads × 1 query block, 4 waves/row block);
  derived-key global shapes take the global template; the D=512 q8
  instantiation has quarter-tile LDS staging (R3-E2,
  hip/attention_wmma.hip.cpp).
- The single-pass `AttentionKernel` IS in the tree as a fallback
  (WMMA-declined legacy prefill shapes; q8 shapes the split kernel
  does not take) — and it computes identical numbers, so output
  equality alone could never prove the gate.

**The real gap:** no telemetry anywhere recorded which road a launch
took. The roadmap gate ("telemetry proves the fast path ran") was
unprovable. That is what this slice built.

## Work (3 files, +103/−1)

- `hip/kernels.hpp`: `AttentionPathTelemetry` {split_launches,
  wmma_prefill_launches, single_pass_launches} +
  `SnapshotAttentionPathTelemetry()` / `ResetAttentionPathTelemetry()`.
- `hip/kernels.hip.cpp`: host-side counters incremented at the
  launch sites (LaunchSplitAttention entry; both
  LaunchWmmaPrefillAttention acceptance branches; both single-pass
  AttentionKernel sites). One `if (!Launch)` was restructured to
  `if (Launch) {count} else {…}` with identical semantics. Counting
  touches no kernel arithmetic.
- `tests/attention_ops_test.cpp`: `CheckPathTelemetry(depth)` gate +
  timed FP64-verified cases at 4096/16384 (decode 1 row; prefill 512
  rows), derived-key production shape (heads 32, kv_heads 4,
  rope_pairs 64). The telemetry gate uses its own RNG so the
  pre-existing case stream keeps its exact historical draws (see
  Fidelity note).

## Gate — depths 4096 / 16384 / 32768 (attn71b.log, GPU flock)

Telemetry, all three depths, exact:
- decode: `split=+1 wmma=+0 single_pass=+0`
- prefill: `split=+0 wmma=+1 single_pass=+0`

Timed, FP64-verified (derived global shape):
| depth | decode µs | GB/s K/V | max err | prefill 512 rows µs | max err |
|---|---|---|---|---|---|
| 4096 | 111.479 | 300.99 | 4.16e-6 | 5452.45 | 0.00680 |
| 16384 | 525.979 | 255.18 | 4.84e-6 | 23601.2 | 0.00482 |
| 32768 | 965.343 | 278.07 | 4.14e-6 | 49815.4 | 0.00554 |

Whole test PASS rc=0. Base comparison (attn_base.log, F16-064 tip):
global decode 32K 951.5 µs base vs 965.3 µs here (+1.5%; run window
load ~5.5 with the resident active — inside noise, no code path
changed). No fallback path taken at any depth.

## Fidelity (A-111)

Every pre-existing case's max error in attn71b.log is BIT-IDENTICAL
to attn_base.log (e.g. derived global prefill from zero 0.00978429,
global multi-split 2.0743e-06, sliding decode 32K 2.46345e-06).
First run of this slice (attn71.log) failed that one case at
0.013618 vs its 1e-2 limit because the telemetry gate initially
drew from the shared RNG and re-rolled the case's data — the case
sits at ~98% of its limit on its historical draws (0.00978). Fixed
by giving the gate its own RNG (seed 20261203); the case is
pre-existing-marginal, not regressed: identical kernel arithmetic,
identical draws, identical result.

## Battery (standard gemma4 battery on this tree)

- CPU ctest -L gemma4: 19/19 PASS, exit 0 (cpu_battery.log).
- GPU no-model: 38/38 PASS, exit 0 (gpu_battery.log).
- GPU model (E4B F16 fixture, sha256
  b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3,
  re-verified from disk against first-light/rung_sha.txt): 37/38,
  exit 8 — sole failure `gemma4.artifact`, the documented
  pre-existing extension-line failure, identical to the consol-ext
  reference model leg (gpu_model.log). Failure set did not grow.
- Build: full GPU build completes except the same two documented
  unbuildable targets as battery64 (qwen_image_21 weight-upload test,
  qwen27b inference_backend_gpu_test) — identical FAILED set.

## Discipline

Resident supervisor pid 3453405 verified alive before/after every
GPU leg (state_base/state71/state71b/gpu_battery logs), never
touched. All GPU work under flock ~/src/.gufo-sr-gpu.lock (queued
behind the ugla-b2 battery 19:42–19:58, never jumped). MemAvailable
~115–118 GiB throughout. Evidence in ~/src/gufo-f16-bench/hd512-71/.
