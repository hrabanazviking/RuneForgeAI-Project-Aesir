# F16-104 RECORD — Depth discipline test

**Verdict: GATE PASS — the APU position-2 collapse is REFUTED
for Gufo's MTP implementation; no depth-cap change warranted —
BANKED as measurement-only, zero code changes** (2026-12-05
~18:20–18:40 EST; all facts verified from disk on purpleraider,
device homelink-775910). Gate artifact: **DEPTH_CURVE.md** in
this folder (per-position acceptance to depth 4 per class,
confirm/refute verdict, cap decision, fidelity).

- **Branch:** `yrsa/f16-104-depth-discipline` created from the
  F16-102 base `bb14336cd8be93880772734e532794dfc8f4459d`
  (ls-remote verified before worktree creation). Worktree
  `~/src/gufo-f16-depth104`. **Measurement-only: no commit
  exists and none is claimed** — `git status` at close is clean
  at bb14336 and the branch was never pushed (ls-remote shows
  no such ref on `fork`). The existing `--draft-trace`
  telemetry separated positions exactly; no instrumentation
  was added, so there is nothing to bank but these records.
- **Fixture choice + pins:** the resident-class 26B-A4B Q8_0
  target (sha256 `1f2e89b8…`, F16-002 pin re-verified on disk
  this slice) + its resident MTP drafter (sha256 `6326fb9f…`)
  — the F16-101/102/103 pair. Prompt classes: F16-008 set
  (sha `54b3e11b…`) mapped code→code, long→factual,
  prose→creative, as in F16-103.
- **Method in one line:** production configuration measured as
  shipped (provider cap 15 + calibrated policy, unchanged);
  one serve leg per class with its own `--draft-trace` file
  (the per-class separation F16-101's pooled trace lacked),
  two MTP runs + one AR run per class, per-position rates from
  the traces' `row_acceptance`. Binary sha256 `f02ff369…`
  (build.log, build_exit=0). The two MTP runs per class are
  bit-identical in cycles, per-position counts, usage totals
  and output shas.
- **Headline curve** (positions 0–3, pooled; full table in
  DEPTH_CURVE.md §1): creative 62.3 / 62.0 / **73.5** / 72.2%
  (230 cycles); code 93.6 / 87.2 / **88.9** / 85.0% (94 cycles);
  factual 100 / 80.0 / **70.0** / 90.0% (22 cycles, EOS-limited,
  small n stated). The claim's band is 27–33% at position 2
  under either index reading; the measured minimum at any
  depth-4 position on any class is 62.0%. Acceptance *rises*
  with depth on creative and is flat-high on code — consistent
  with F16-101's pooled curve, now per class. **Collapse
  REFUTED for this implementation.**
- **Cap decision:** none — depth ≥2 pays on every class
  (positions 2+3 contribute 0.33 accepted/cycle on creative,
  where the calibrated policy already drafts deep least, and
  1.57/cycle on code; MTP decode 55.4–55.8 / 94.1 / 91.8–93.1
  t/s vs AR 40.0 / 41.0 / 40.4 in this resident-live window,
  and F16-103's sweep showed gains through N=4+). The gate's
  cap-setting condition does not trigger; no config — resident
  or otherwise — was touched.
- **Fidelity:** creative + factual byte-identical AR vs MTP;
  code differs only by the pre-existing **F16-101-1**
  verify-path divergence (MTP body `3390f085…`, identical to
  F16-101's and F16-103's at every cap; AR `3660cae2…`
  unchanged; named home F16-112). **No new divergence at any
  depth.**
- **Battery:** speculative subset on the clean base tree,
  under the flock with `GUFO_GPU_FLOCK_HELD=1` exported:
  `ctest -R 'gemma4\.(mtp_precision|draft_policy|draft_vocab|
  cycle_trace)'` — **4/4 Passed** (cycle_trace 0.06 s,
  draft_policy 0.14 s, draft_vocab 0.06 s, mtp_precision
  5.41 s; tests_build_exit=0, ctest_exit=0;
  `~/src/gufo-f16-bench/depth104/battery.log`). No failure
  growth vs F16-102's classified set (the subset contains none
  of the classified failures, as in F16-103).
- **Machine state:** resident supervisor pid **3453405** alive
  before/after every leg, never touched; resident serve pid
  1289174 (gufo-fixed-aa84aa2e) actively serving throughout —
  legs flock-serialized, contention stated in DEPTH_CURVE.md
  §0; MemAvailable ~79.7 GiB at close (resident serve load;
  idle ~115 GiB); up 20 days. Transient Ollama :11437 never
  touched. Evidence root: `~/src/gufo-f16-bench/depth104/`
  (driver104.sh, sweep104.py, client104.py, analyze104.py,
  run_battery104.sh, driver.log, build.log, battery.log,
  results.json, per_position.json, logs/, raw/ incl. traces).

**Phase 6: F16-101, 102, 103, 104 banked. Next in roadmap
order: F16-105 (MTP for PLE models — the E4B prize).
F16-045 gate unchanged.**
