# F16-177 — Independent verification crew — RECORD

**Worker:** F16-177 continuation crew (keeper-dispatched
2026-12-11 07:12 EST to complete the banking step; the bench
leg itself was run by the original F16-177 crew, 04:38–05:12
EST, and is re-verified from disk here, not re-run).
**Date:** 2026-12-11 (EST). **Venue:** purpleraider
(homelink-775910) — fresh worktree + fresh build + bench
evidence read from disk; VM — comparison, gate doc, records.
**Verdict: GATE PASS.** Every headline number of
FINAL_TABLE.md reproduced within its tolerance; the full
comparison is the gate doc `VERIFICATION.md` (this folder +
repo copy, below). **No discrepancy is the headline.** The
caveats that exist are filed in VERIFICATION.md §4 and
summarised in §4 below — none papered over.

## What was verified, and how

- **Tree:** Ugla main @ `d63d162267194843de603a67a4672ad7f43fc75c`
  = the F16-174 final tree `ac806793` + the step-0 merge of
  `yrsa/f16-176-phase10-closeout` (`0c3f4c04`, docs-only
  STATE.md) performed by the original crew under the
  main-integration duty at Phase 10's close. No engine code
  differs from the measured tree.
- **Fresh build:** worktree `~/src/gufo-f16-verify177` on
  branch `yrsa/f16-177-verify`; configure_exit=0,
  build_exit=1 (classified §3); bench binary
  `build-gpu/gufo` sha256
  `b8db25f8af6af3909c9c557b7fcf697200467e8527aea14e4eabeb5cb746f762`
  (`~/src/gufo-f16-bench/verify177/state.txt`).
- **Bench session:** `~/src/gufo-f16-bench/verify177/` —
  `run_bench.py` re-issues the final174 invocations against
  the fresh binary; `bench_driver.log` ends
  `VERIFY177_RUN_DONE all` (2026-12-11 05:12:54 EST), every
  leg rc=0; `bench_state.txt` bench_exit=0, BENCH_DONE,
  resident_before_ok / resident_after_ok. All legs under the
  GPU flock, one job at a time.

## Comparison summary (full tables in VERIFICATION.md §2)

Tolerance: ±3% (the F16-010 contention-rig band).

| Set | Cells | Reproduced within ±3% | Worst cell |
|---|---|---|---|
| Zen depth curve (FINAL_TABLE §2a) | 30 | **30/30** | Zen IQ1_S d8192, −2.13% |
| Llama decode (FINAL_TABLE §2b) | 11 | **11/11** | SmolLM2 IQ1_S d512, −1.46% |
| PLE probes (FINAL_TABLE §6) | 3 rungs | **3/3 exact** (rc=0, output heads byte-identical) | — |
| Ministral d24576 TIMEOUT closure | 1 | **exact: 10.50 t/s** | rep count 1 vs 3 — §4 |

The headline slope claim (Zen d8192 ≈3.8–4.5×, d24576
≈6.8–7.4× over F16-012) stands on the reproduced cells.
PLE GTT weight bytes match FINAL_TABLE §5 exactly where the
logs carry them (F16 14,927,147,008 B; Q4_K_M
5,286,449,152 B).

## Battery + build classification

- **Step-0 battery:** `ctest -L gemma4` on the step-0 merged
  main (integrate-main build, binary sha256 af149af4…;
  `ctest_gemma4_step0.log`, ctest_exit=8): 62/65 passed,
  2 skipped (vision pair), **3 failed = exactly the F16-159
  documented allowed three** (gemma4.artifact, gemma4.target,
  gemma4.kv_q8_recheck / F16-139-D1). Zero growth vs F16-173.
  `gemma4.memory_regression` PASSED outright (88.47 s) — the
  battery script exports `RESIDENT_PID=3207193`, so the
  F16-173 Set E stale-pid artifact does not fire; consistent
  with its filed root cause; the test was not modified.
- **build_exit=1 classified:** from `verify177/build.log`,
  the only FAILED targets are
  `qwen_image_21_weight_upload_test` and
  `inference_backend_gpu_test`, both on the HIP
  platform-define error class — the documented
  two-unbuildable-targets pattern (VERIFY_1266de51 Set B;
  F16-173 Set B). The `gufo` binary built and ran every leg.
  Not a defect, not new.

## Caveats carried (VERIFICATION.md §4, in full there)

1. PLE model-load times are lower than final174's (0.99 /
   2.77 / 0.64 s vs 4.07 / 2.90 / 1.98 s); load time is not a
   FINAL_TABLE headline cell and is not graded; the
   difference is recorded, no cause asserted.
2. No greedy archive was produced by verify177 — the
   F16-012 file-level greedy diff remains unexecutable (the
   baseline archive is absent on purpleraider): the same
   named gap as FINAL_TABLE §9 / F16-176 R4(a), carried.
3. Scope: FINAL_TABLE §§2+6 + the gemma4 battery were
   re-measured; the carried sections (§1, §4, §5, §7, §8)
   stand on their own records — cell-by-cell log audit is
   F16-178's chartered work.
4. Ministral d24576 verify median rests on 1 rep by the
   runner's filed plan (final174: 3 reps); value and wall
   class (666.7 s vs ≈667 s) reproduce exactly.

## Bank

- `VERIFICATION.md` in this folder (11,729 B, sha256
  `9f5357a62a5c9243345fad75cf3595469368152764b969b7278f60630b779a7d`).
- Repo copy: `docs/internal/VERIFICATION.md` committed in
  the verify177 worktree (device-side sha256 verified
  identical before commit) on branch **`yrsa/f16-177-verify`
  @ `49eaa384f32f870851b42e1ad34b3d80f4b1aab3`** — 1 file,
  +227; fetch + remote-diff first (fork/main unmoved, HEAD ==
  main, the new doc the only change), explicit-refspec push,
  **ls-remote verified from purpleraider** (branch @
  49eaa384…; main unmoved @ d63d1622…). This follows the
  gate-doc pattern of F16-143 (NUMERICS.md), F16-161
  (ROBUSTNESS.md) and F16-162 (RESIDENT_SAFETY.md): the
  slice's gate document banks in-repo on its own branch.
  F16-173's record-only pattern does not govern here — that
  slice's deliverable was a classification of an existing
  battery, with no gate document of its own; F16-177's
  roadmap gate names VERIFICATION.md itself.
- **No main integration by this slice:** F16-177 is not a
  phase close; the branch folds into main under the keeper's
  main-integration duty (phase close or the 5-slice
  threshold), as F16-176's branch did at step 0 of this very
  slice.

## Rails held

- No heavy GPU work was re-run by this continuation crew —
  the bench leg was complete and its evidence sufficient;
  the comparison needed no new runs.
- Resident Gufo supervisor pid **3207193** verified alive
  before/after every original leg (bench + battery state
  files) and again at this record's close (etime 09:13:53,
  systemd MainPID 3207193); never touched. Transient Ollama
  :11437 untouched. MemAvailable ~120,369,812 kB at close;
  machine up 26 d 11 h; flock free.
- No engine code changed; no README touched; no file
  deleted; no service/timer/config change; no Docker; no
  hardcoded IPs. F16-172 remains gate-failed, carried open
  (F16-176 R1) — not worked by this slice. F16-045R rollback
  window open until 2026-12-13 22:03 EST.

**F16-177: COMPLETE — GATE PASS, banked.** Phase 11 opened:
1/10 (177). Next per roadmap: F16-178 (claim-by-claim audit).
