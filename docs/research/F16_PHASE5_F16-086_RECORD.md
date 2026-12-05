# F16-086 RECORD — Per-kernel predicate refactor

**Slice:** F16-086 (Phase 5). **Date:** 2026-12-04. **Gate: PASS.**
**Branch:** `yrsa/f16-086-per-kernel-predicates` @ **76e7ac1b2da99233d6caf20a553b2227159b7b14**
(ls-remote verified after explicit-refspec push to `fork` =
hrabanazviking/RuneForgeAI-Ugla). **Base:** 1660efe4 (F16-085 tip).
Worktree `~/src/gufo-f16-pred86` on purpleraider; bench dir
`~/src/gufo-f16-bench/pred86/`. Resident Gufo supervisor pid
**3453405** alive and untouched before and after (verified each leg);
MemAvailable ~120.7–120.9 GB throughout; all GPU runs under the flock,
one at a time.

## What changed (4 files, +223/−20)

- `src/families/qwen/hip_common/attention_policy.hpp` — the shared
  admission predicate is split structurally:
  - `AttentionShape` + compile-time tables: `kWmmaAttentionShapes`
    = {(24,4,256)}; `kTiledAttentionShapes` = {(24,4,256), (32,8,128)};
    `kOnlineAttentionHeadDim` = 256 (the online leg's one instantiated
    head_dim).
  - `AttentionRuntimeAdmitted` — the runtime conditions (non-empty
    batch, fits context, F16 K+V planes) shared by the table kernels.
  - `IsWmmaAttentionSupported` / `IsTiledAttentionSupported` now read
    only their own table + the shared runtime conditions — semantics
    unchanged, proven by the battery.
  - `IsOnlineAttentionSupported` (new) — the baseline launcher's
    bounded-memory leg: score row overflows LDS AND head_dim 256 AND
    valid GQA grouping.
  - `ClassifyPrefillAttention` (new) → `PrefillAttentionKernel`
    {kWmma, kTiled, kOnline, kBaseline, kNone} in dispatch order.
    kNone = admitted nowhere at this context.
- `src/families/qwen/kernels/attention_batched.hip` — the online
  leg's open-coded throw condition now reads `IsOnlineAttentionSupported`
  (single source; the throw itself is unchanged).
- `src/models/qwen/hip/prefill_chunk.cpp` — when WMMA declines and
  classification is kNone, dispatch records the F16-081 telemetry
  record `prefill_unadmitted` (fallback=true) BEFORE the baseline
  launcher throws — the loud fallback. No other dispatch change.
- `tests/models/qwen/hip/attention_policy_test.cpp` — table-content
  checks (exact shapes/counts) + classification checks: native→kWmma;
  Zen (32,8,128) at 512 visible → kBaseline (the F16-085 T4 leg, now
  structural), at 1024 → kTiled, at 20000 → kTiled (tiled precedes the
  LDS bound); non-table (16,4,256) at 20000 → kOnline, at 512 →
  kBaseline; (8,2,512) at 20000 → kNone; non-divisible GQA (22,4,256)
  at 20000 → kNone.

## Gate evidence — byte-identical before/after

Prefill battery (7 tests, the neighbouring-slice set) run on the
unmodified base build (BEFORE) and the refactored build (AFTER), both
under the flock, all rc=0 both sides:

- 6 of 7 logs **byte-identical** (sha256 in
  `~/src/gufo-f16-bench/pred86/before/hashes.txt` and
  `~/src/gufo-f16-bench/pred86/after/hashes.txt` on purpleraider).
- `qwen_attention_regression_test.log`: identical except
  `median_us_per_dispatch` / `marginal_slope_gb_s` timing lines.
  Proven inherent noise, not a behaviour change: a second run of the
  SAME after-build binary (`after2_regression.log`) differs from the
  first after run in 16 lines, all of them timing lines; the
  before↔after diff contains **zero** non-timing differing lines.

## Process notes

- The bench `run_battery.sh` inherited from the interrupted worker
  never exported its build-dir variable into the inner shell, so its
  first two battery attempts rc=127'd on empty paths; fixed in the
  bench dir (harness only, not repo code) and the BEFORE battery
  re-run clean — the filed BEFORE evidence is that clean run.
- One new test case initially asserted kNone for (22,2,256), which is
  in fact divisible GQA and correctly classifies kOnline; the case
  was corrected to (22,4,256). Test bug, not a code bug; the policy
  test passes on the final build.
- AFTER build: exit 0 (incremental, in the pred86 build-gpu tree).
