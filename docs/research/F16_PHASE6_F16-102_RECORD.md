# F16-102 RECORD — MTP head precision assertion

**Verdict: GATE PASS — BANKED** (finisher crew, 2026-12-05 ~17:57 EST; all facts verified from disk on purpleraider, device homelink-775910).

- **Branch:** `yrsa/f16-102-mtp-precision` @ **bb14336cd8be93880772734e532794dfc8f4459d**
- **Base:** 026964ac (F16-098 tip; Ugla main has since advanced to 3b11e7b2 by the all-branches ancestry integration, zero tree change vs 026964ac per INTEGRATION_2026-12-05_ALL_BRANCHES.md — the slice joins main under the keeper's normal integration duty)
- **Push:** explicit refspec to remote `fork` (hrabanazviking/RuneForgeAI-Ugla), fetch + remote-diff first; **ls-remote verified**: `bb14336cd8be93880772734e532794dfc8f4459d refs/heads/yrsa/f16-102-mtp-precision`; main unchanged @ 3b11e7b27821b20ec6b029c0d14901c0c67ff5da.
- **Diff:** 10 files, +235/−23 (9 modified under extensions/gemma4/ + new tests/mtp_precision_test.cpp, 125 lines). Assertions + telemetry only; no kernel or behaviour change.

## What the slice does (diff inspected line by line by the finisher)

1. **Filed-side assertion (weights.cpp, DraftWeights::Bind):** records `head_filed_type` from the GGUF tensor info for `token_embd.weight`; if the filed type is outside the admitted embedding set (F16, BF16, Q8_0, Q4_0, Q4_K, Q5_K, Q6_K) the load fails there, naming the head, the filed precision, and the requirement — never silently skipped, repacked, or rebound.
2. **Resident-side assertion (engine.cpp, Model::Load):** after upload, resident draft head type must equal the filed type, else the load fails loudly naming both precisions. New accessors `MtpHeadFiledPrecision()` / `MtpHeadResidentPrecision()`.
3. **Silent repack removed (hip/device_model.cpp):** the former silent Q8_0 → Q4_K repack of the draft vocabulary head at upload is deleted (−17 lines); the head stays at its filed precision. Executor comment updated to match.
4. **Per-request draft engagement telemetry (engine.cpp FinishCycle + engine.hpp Statistics + drivers.cpp):** on MTP sessions, `draft_requests`, `draft_requests_engaged`, `last_request_drafted`, `last_request_accepted` are counted per verify cycle and printed in the serve telemetry line — an MTP session proposing nothing is now observable instead of silent.
5. **Test:** `gemma4.mtp_precision` registered in extension.cmake / extension.json (labels hip;gpu;gfx1151;external-model;speculative).

## Gate evidence (roadmap gate: packed-head artifact fails load loudly; live serve telemetry shows draft_tokens > 0 with MTP configured)

Evidence root: `~/src/gufo-f16-bench/mtp102/` on purpleraider.

- **Test leg (a) filed == resident:** ctest LastTest.log (build-gpu/Testing/Temporary/LastTest.log, test 225): `MTP head: filed=Q8_0 resident=Q8_0`.
- **Test leg (b) telemetry:** same log: `telemetry: cycles=16 drafted=24 accepted=5 draft_requests=16 draft_requests_engaged=16 last_request_drafted=2 last_request_accepted=2 generated=23`.
- **Test leg (c) packed-head loud failure — EXERCISED, not skipped:** the battery runner (run_battery.sh) exported `GUFO_GEMMA4_MTP_PACKED_MODEL=mtp-head-packed-q5_0.gguf` (461,766,816 B artifact present in the bench folder), and the test log records: `packed-head load error: MTP drafter: MTP head precision assertion failed: the draft LM head 'token_embd.weight' is filed as Q5_0, a packed precision the draft path cannot execute at its filed precision (the MTP head must be filed as one of F16, BF16, Q8_0, Q4_0, Q4_K, Q5_K, Q6_K); refusing to skip, repack or rebind the MTP head silently` → `PASS: mtp_precision`, **gemma4.mtp_precision Passed 5.13 s** in battery.log (46-test ctest -L gemma4 run, completed 2026-12-05 15:46 EST, ctest_exit=8 from the 5 classified failures below).
- **Serve leg:** run102.log / serve_mtp102.log (campaign test serve, 2026-12-05 14:48 EST): long-prompt request draft_rounds 7, draft_n 65, draft_n_accepted 38 (58.5%); all four requests drafted (16/245/275/65 proposed, acceptance 53.1–76.7%). draft_tokens > 0 with MTP configured: **shown**.

## Battery failure classification (5 failures in the 46-test battery; NONE introduced by this slice)

| Test | Result in 102 battery | Classification | Evidence |
|---|---|---|---|
| gemma4.artifact | Failed 0.07 s, "unqualified gemma4 chat template (sha256 2dfbfc7d…)" | **Pre-existing, documented** | Same failure recorded as the documented pre-existing failure at F16-038, F16-039, F16-064 and throughout CAMPAIGN_STATE.md; unrelated code path (chat template qualification). |
| gemma4.target | Failed 95.00 s, "boundary snapshot diverges after its tail" (decode/8-row/prefill KL all top-1 22/22) | **Pre-existing on base — PROVEN by A/B** | Finisher solo rerun of the slice binary reproduced it with byte-identical KL numbers (rerun_finisher/target.log); the pristine base-026964ac binary (~/src/gufo-f16-base102) fails **identically**, same KL values, same message (rerun_finisher/target_base.log, rc=1). |
| gemma4.graph_decode | Subprocess aborted 9.87 s, "graph path not offered" | **Pre-existing on base — PROVEN by A/B** | Finisher solo rerun reproduced the abort (rerun_finisher/graph_decode.log); pristine base-026964ac binary (built targeted in gufo-f16-base102, build_rc=0) aborts **identically** (rerun_finisher/graph_decode_base.log, rc=134). The 102 diff is additionally inert for this test: it loads without a drafter and every 102 change is drafter-guarded. Named remainder: graph capture not offered in the current machine state (resident serve active) — owed to the graph road, not this slice. |
| gemma4.decode_regression | Timeout 1500.11 s, **zero output** | **Harness artifact — nested-flock deadlock class (pre-existing mechanism)** | mtp102/run_battery.sh holds the campaign flock for the whole battery without exporting `GUFO_GPU_FLOCK_HELD=1`, so the test's run_decode_regression.sh blocked re-acquiring the flock on a fresh fd — the exact mechanism documented at F16-064 (deadlock) and classified at F16-082. The 102 diff touches neither the runner nor the regression scripts. |
| gemma4.prefill_regression | Timeout 1500.11 s, **zero output** | **Harness artifact — same nested-flock mechanism** | Same runner, same missing export; run_prefill_regression.sh carries the same F16-064 nested-flock guard and blocked identically (LastTest.log: empty output, 1500.11 s). |

Note on the comparison source: the integ-all-2026-12-05 battery could not classify the gemma4 failures — its GPU ctest contained no gemma4 tests at all (GPU build rc=1 solely on the two documented unbuildable qwen targets). Classification above therefore rests on the base-binary A/B runs and the campaign record, both cited.

**Named remainders (not this slice's to fix):** (1) gemma4.target boundary-snapshot divergence exists on pristine 026964ac — an open base-line defect for its own road; (2) gemma4.graph_decode "graph path not offered" in the current machine state; (3) battery runners must export `GUFO_GPU_FLOCK_HELD=1` when they hold the flock across ctest (the F16-082 lesson, re-bitten here in the crew's bench runner — bench-side only, no repo change needed).

## Machine state

- Resident supervisor pid **3453405** alive before, during, and after (etime 2-15:56 at close), never touched. Resident serve pid 1289174 (gufo-fixed-aa84aa2e, since 17:14) actively serving throughout the finisher's work — the finisher yielded to it: no full-battery rerun, only two small correctness reruns + two base A/B runs, all solo under the GPU flock `~/src/.gufo-sr-gpu.lock`.
- MemAvailable ~75 GiB (78,846,968 kB) at close, depressed by the resident serve load (idle ~115 GiB); up 20 days — no just-booted-machine concern.
- Evidence: `~/src/gufo-f16-bench/mtp102/` (battery.log, run102.log, serve_mtp102.log, client_mtp102.log, rerun_finisher/{graph_decode,target,graph_decode_base,target_base}.log) on purpleraider.

**Phase 6: F16-099…102 banked (102 not yet integrated; main-integration under the keeper's standing duty). Next slice in roadmap order: F16-103.**
