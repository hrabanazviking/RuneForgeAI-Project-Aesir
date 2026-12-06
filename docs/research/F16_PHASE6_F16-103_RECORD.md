# F16-103 RECORD — Draft-length tuning at F16

**Verdict: GATE PASS with one named pre-existing fidelity defect
carried (F16-101-1, code class) — BANKED as measurement-only,
zero code changes** (2026-12-05 ~18:08–18:35 EST; all facts
verified from disk on purpleraider, device homelink-775910).
Gate artifact: **DRAFT_LENGTH.md** in this folder (per-class
optimal-N table, acceptance + speed, serve-default decision).

- **Branch:** `yrsa/f16-103-draft-length` created from the
  F16-102 base `bb14336cd8be93880772734e532794dfc8f4459d`
  (ls-remote verified before worktree creation; Ugla main
  unchanged @ 3b11e7b2). Worktree `~/src/gufo-f16-draft103`.
  **No commit exists and none is claimed:** the sweep's per-N
  provider-cap edits were measurement instruments, each reverted
  by the driver; `git status` at close is clean at bb14336.
  There is nothing to push — banking is these records.
- **Fixture choice + pins (stated per brief):** the resident-class
  26B-A4B Q8_0 target (sha256 `1f2e89b8…`, F16-002 pin re-verified
  on disk) + its MTP drafter (sha256 `6326fb9f…`) — the
  F16-101/F16-102 fixture pair. The E4B F16 rung was NOT used:
  its speculation baseline belongs to F16-105 by the roadmap, and
  F16-101 set the Phase 6 baseline on this pair. Prompt classes:
  F16-008 set (sha `54b3e11b…`) mapped code→code, long→factual,
  prose→creative (mapping stated in DRAFT_LENGTH.md §0).
- **Method in one line:** draft length on this engine is
  model-owned (all CLI `--draft-tokens` surfaces are deprecated-
  and-ignored — verified in source); the sweep varied the gemma4
  provider's mtp `max_draft_tokens` ∈ {1,2,3,4,5} (+ incumbent 15
  as control) with the production calibrated policy held constant,
  one incremental rebuild per cap, two fresh serve legs per cap,
  F16-102 usage telemetry for acceptance. Binary sha256 per cap:
  15 `20a75a9e…`, 1 `5111d3b7…`, 2 `a951ccdb…`, 3 `59f686ed…`,
  4 `b15c1168…`, 5 `237032b7…` (build.log, all build_exit=0).
- **Headline numbers** (decode t/s, mean of 2; full table +
  acceptance in DRAFT_LENGTH.md): creative optimal **N=2**
  (56.03, plateau N≥2); code **monotonic** — N=5 96.93 in-sweep,
  incumbent 15 best at 99.86; factual optimal **N=4** (89.13),
  incumbent 15 tied (90.88). Literature's N=3/N=4 **not
  confirmed** as a general default on this engine.
- **Serve default:** unchanged and justified in DRAFT_LENGTH.md
  §4 — cap 15 + calibrated policy is best-or-tied on every class;
  the calibrated policy self-limits where depth doesn't pay.
- **Fidelity:** creative + factual byte-identical to AR at every
  N; code differs from AR at every N (incl. N=1) while being
  byte-identical across all N and to F16-101's MTP body — the
  pre-existing **F16-101-1** verify-path divergence, draft length
  exonerated; named home F16-112. No new divergence at any N.
- **Battery:** speculative neighbour subset on the final (clean,
  base-identical) tree, under the flock with
  `GUFO_GPU_FLOCK_HELD=1` exported (the F16-102 harness trap
  avoided): `ctest -R 'gemma4\.(mtp_precision|draft_policy|
  draft_vocab|cycle_trace)'` — **4/4 Passed** (cycle_trace 0.06 s,
  draft_policy 0.14 s, draft_vocab 0.06 s, mtp_precision 5.55 s;
  ctest_exit=0; `~/src/gufo-f16-bench/draft103/battery.log`).
  Failure set vs F16-102's classified set: **no growth** (the
  subset contains none of the classified failures — artifact,
  target, graph_decode — and all four of its tests pass).
- **Machine state:** resident supervisor pid **3453405** alive
  before/after every leg, never touched; resident serve pid
  1289174 (gufo-fixed-aa84aa2e) actively serving throughout —
  sweep legs flock-serialized, contention stated in
  DRAFT_LENGTH.md §0; MemAvailable ~79 GiB at close (resident
  serve load; idle ~115 GiB); up 20 days. Transient Ollama
  :11437 never touched. Evidence root:
  `~/src/gufo-f16-bench/draft103/` (driver103.sh, sweep103.py,
  setcap.py, driver.log, build.log, battery.log, results.json,
  logs/, raw/).
- **Harness note (honest):** the first driver launch failed
  wholesale (nix develop invoked from the bench dir — no flake —
  so no binary was built and every leg errored); the failure is
  visible in the first driver.out, the driver was fixed (cd to
  the worktree) and the full sweep re-ran clean. No numbers from
  the failed attempt are used anywhere.

**Phase 6: F16-101, 102, 103 banked. Next in roadmap order:
F16-104 (depth discipline test). F16-045 gate unchanged.**
