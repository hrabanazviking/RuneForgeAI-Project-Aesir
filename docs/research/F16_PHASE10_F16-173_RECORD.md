# F16-173 RECORD — Full integration battery (classification + verdict)

**Slice:** F16-173 — Full integration battery (Phase 10). Roadmap gate
(GUFO_F16_SPEED_ROBUSTNESS_ROADMAP.md:1379–1382): "failure set =
documented allowed set, zero growth — the campaign-long standard."
**Machine:** purpleraider (homelink-775910, ROG Flow Z13, gfx1151).
**Tree:** worktree `~/src/gufo-f16-integ173` @ Ugla main
`ac80679384066534e8f5b13881eddf94d0321031` (through F16-171 integrated).
**Verdict: GATE PASS.** All 17 failures classify into documented
pre-existing / allowed sets or the one documented stale-pid artifact
(proven PASS on solo rerun with the pid override). Zero growth, zero
new failures, no code changed, nothing to bank.

## Battery summary (keeper-run, verified from disk by this finisher)

- Build: configure_exit=0, build_exit=1 — the single failing target is
  the documented pre-existing unbuildable `qwen_image_21_weight_upload_test`
  (HIP platform-define class; VERIFY_1266de51.md:64, :69). gufo binary
  sha256 `e22112996d37161f20de825e072ca898fbf25d7e1ed1af2aea7405cc7825470e`
  (`~/src/gufo-f16-bench/integ173/state.txt`).
- Full ctest -j1 under the GPU flock: started 2026-12-10 23:11:03 EST,
  BATTERY_DONE 2026-12-11 00:01:53 EST, full_exit=8
  (`~/src/gufo-f16-bench/integ173/battery_state.txt`).
- Result: **96% tests passed, 17 tests failed out of 460**
  (`ctest_full.log` summary line; failed list in
  `build-gpu/Testing/Temporary/LastTestsFailed.log`).
- Resident: supervisor pid **3207193** alive before the battery
  (battery_state.txt: resident_before_ok), after it
  (resident_after_ok), and again at this classification's close
  (etime 02:01:50, child gufo-main-ac806793 pid 3568884 serving
  127.0.0.1:18100). Never touched. MemAvailable ~84 GiB throughout;
  GPU flock free at close.

## Classification sets used

- **Set A — VERIFY_1266de51.md:17** (docs/internal/testing.md allowed
  five): qwen_chat_template_test, check_extension_isolation_test,
  extension_target_ownership_gate (+ extension_link_graph_gate,
  check_target_graph_test — both PASS on this profile, as the record
  predicts).
- **Set B — VERIFY_1266de51.md:18** (sr2 amendment, proven at pristine
  14216f7f): kernel_resources_test, persistent_deltanet_test,
  qwen_ssm_ops_test (fail); qwen_image_21_weight_upload_test,
  inference_backend_gpu_test (Not Run — unbuildable at base);
  qwen38_flash_next.in_pass_checkpoints / .layered_prefill /
  .stage_seam (Not Run — external fixtures absent). Restated at
  VERIFY_1266de51.md:73.
- **Set C — F16-159_RECORD.md:14–17** (allowed gemma4 set, exactly
  three): gemma4.artifact, gemma4.target, gemma4.kv_q8_recheck
  (the last is the F16-139-D1 acceptance gate).
- **Set D — pristine-proven extension gates:**
  INTEGRATION_2026-12-07_F16-125-127.md:55–61 (CPU set) and :67
  (GPU set) — extension_api_surface and
  extension_model_core_includes_gate both fail on pristine main
  0ba6109c with the identical name set ("baseline drift, not an
  integration regression"); A/B-confirmed again in
  INTEGRATION_2026-12-07_F16-129-133.md:45 (extension_api_surface —
  PRE-EXISTING, byte-identical output both trees) and :52
  (extension_model_core_includes_gate — PRE-EXISTING, same single
  violation src/models/llama/gpu_forward.cpp:12 →
  src/core/hip/kv_placement.hpp).
- **Set E — documented stale-pid artifact:** F16-172_RECORD.md:52
  (addendum) — gemma4.memory_regression's liveness check defaults to
  the pre-redeploy supervisor pid 3453405
  (extensions/gemma4/tools/memory_churn.py:24); with
  RESIDENT_PID=3207193 the identical test PASSes (rc=0).

## Per-test classification (all 17)

| # | Test (ctest result) | Class | Citation |
|---|---|---|---|
| 15 | qwen_image_21_weight_upload_test (Not Run) | B — unbuildable target at base; also the battery's build_exit=1 cause | VERIFY_1266de51.md:18, :64, :69 |
| 71 | check_extension_isolation_test (Failed) | A — allowed five | VERIFY_1266de51.md:17 |
| 75 | extension_model_core_includes_gate (Failed) | D — pre-existing, identical on pristine main | INTEGRATION_2026-12-07_F16-125-127.md:55–61; INTEGRATION_2026-12-07_F16-129-133.md:52 |
| 77 | extension_target_ownership_gate (Failed) | A — allowed five | VERIFY_1266de51.md:17 |
| 86 | kernel_resources_test (Failed) | B — sr2 amendment fail set | VERIFY_1266de51.md:18 |
| 186 | persistent_deltanet_test (Subprocess aborted) | B — sr2 amendment fail set (sole `speculative`-label failure; cf. F16-159_RECORD.md, core battery standing) | VERIFY_1266de51.md:18 |
| 217 | gemma4.artifact (Failed) | C — allowed three (`FAIL: 31B dimensions` class) | F16-159_RECORD.md:15 |
| 227 | gemma4.target (Failed) | C — allowed three (`FAIL: greedy MTP differs from AR`, F16-101-1 class, pristine-base proven) | F16-159_RECORD.md:16 |
| 244 | gemma4.kv_q8_recheck (Failed) | C — allowed three (files defect F16-139-D1; the test is D1's acceptance gate) | F16-159_RECORD.md:17 |
| 250 | gemma4.memory_regression (Failed) | E — stale-pid artifact, NOT a memory regression (detail below) | F16-172_RECORD.md:52 |
| 304 | extension_api_surface (Failed) | D — pre-existing SURFACE drift, byte-identical on pristine base | INTEGRATION_2026-12-07_F16-129-133.md:45; INTEGRATION_2026-12-07_F16-125-127.md:55–61 |
| 311 | qwen_chat_template_test (Failed) | A — allowed five | VERIFY_1266de51.md:17 |
| 343 | qwen_ssm_ops_test (Subprocess aborted) | B — sr2 amendment fail set | VERIFY_1266de51.md:18 |
| 392 | inference_backend_gpu_test (Not Run) | B — unbuildable target at base | VERIFY_1266de51.md:18, :69 |
| 458 | qwen38_flash_next.in_pass_checkpoints (Not Run) | B — external fixtures absent | VERIFY_1266de51.md:18 |
| 459 | qwen38_flash_next.layered_prefill (Not Run) | B — external fixtures absent | VERIFY_1266de51.md:18 |
| 460 | qwen38_flash_next.stage_seam (Not Run) | B — external fixtures absent | VERIFY_1266de51.md:18 |

Counts: Set A = 3, Set B = 8, Set C = 3, Set D = 2, Set E = 1.
Total 17 / 17 classified. **Undocumented failures: NONE** — so no
solo reruns were required by the classification rule this tick (the
only solo-rerun candidate class, memory_regression, already carries
its solo evidence; see below).

## gemma4.memory_regression — same stale line, confirmed in-tree

- integ173 failure section (`build-gpu/Testing/Temporary/LastTest.log`,
  test 250/460, 89.09 s): every memory leg healthy — used memory
  change −7.0692%, idle GTT 783,078,741 → 782,024,704 B, per-cycle
  idle GTT means stable, serve GTT growth +0.0517% — then the single
  line `FAIL: resident supervisor not alive before/after`,
  `VERDICT: FAIL`, rc=1. This is byte-for-byte the failure shape
  filed in F16-172_RECORD.md:52.
- Prior solo evidence (`~/src/gufo-f16-bench/vision172/solo_reruns/`,
  same main ac806793): as-is solo run FAILs on exactly that line
  (memory_solo_asis.log); the identical script with only
  `RESIDENT_PID=3207193` PASSes, rc=0 (memory_solo_rpid.log —
  serve GTT growth +0.0517%, the same value as this battery's leg).
- Root cause (recorded, NOT fixed by this slice, per brief): the
  test tooling's default resident pid is the pre-F16-045R supervisor
  3453405 (memory_churn.py:24). The resident was legitimately
  replaced by the F16-045R redeploy (pid 3207193, 2026-12-10
  22:02:56 EST) and was alive before/after this battery. The stale
  default remains filed for whichever slice next touches that file.

## Gate verdict

**GATE PASS.** The roadmap gate (roadmap:1381–1382) is "failure set =
documented allowed set, zero growth." The 17-name failure set is
exactly the union of the documented sets: the VERIFY allowed five
(3 present on this profile; the other two pass here, as documented),
the sr2 amendment set (8), the two pristine-proven extension gates
(2), the F16-159 allowed gemma4 three (3), and the one documented
stale-pid artifact (1) whose underlying test PASSes solo with the
current resident pid. Cross-check against the last full-suite
reference (INTEGRATION_2026-12-07_F16-125-127.md:67, GPU 14/393):
every core name there reappears here with the same class, and the
only additions are the gemma4 citizens of the now-larger 460-test
suite — all in Set C/E. **Zero growth. No new failure. No real
regression found; nothing papered over.**

## Banking / rails

- F16-173 changes no code: no commit, no push, nothing to bank.
  This record is the slice's deliverable.
- CAMPAIGN_STATE.md intentionally NOT updated by this finisher —
  the keeper records the verdict from this report.
- Resident pid 3207193 verified alive before and after this
  classification (systemd gufo-resident.service; child
  gufo-main-ac806793 on 127.0.0.1:18100); never touched, signalled,
  or reconfigured. Transient Ollama :11437 never touched. No solo
  reruns were run (none were owed — every failure was documented);
  the GPU flock was therefore never taken by this finisher and is
  free. MemAvailable ~84 GiB at close; machine up 26 days. No
  permanent services; no Docker; no hardcoded IPs; no README
  changes; no pictures or data files touched.

**F16-173 complete: full integration battery on main ac806793 —
460 tests, 17 failed, all 17 classified documented, GATE PASS.**
Next per roadmap: F16-174 (final baseline table). F16-139-D1 stands
as before (its acceptance gate, gemma4.kv_q8_recheck, fails as
filed). F16-172 remains gate-failed on the red vision case alone,
awaiting the bisect per the 2026-12-10 22:54 EST ruling.
