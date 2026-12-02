# F16-031_RECORD.md — PLE regression battery / Phase 1 consolidation

**Slice:** F16-031 (Phase 1). **Date:** 2026-12-02. **Machine:** purpleraider (homelink-775910).
**Base:** `yrsa/f16-029-quant-ple` @ 84ddb8b6238829d033b0237b14403c3e644d9c46; merge `yrsa/f16-030-ple-audit` @ 30f782bffdffb591fe87265f6e5d4f8c4c9b042b (both ls-remote verified this session).
**Branch:** `yrsa/f16-031-ple-battery`. **Worktree (device):** `~/src/gufo-f16-ext-battery`. **Evidence (device):** `~/src/gufo-f16-bench/battery/`.
**Resident:** supervisor pid 3666125 verified alive at start (cmdline unchanged); never touched.
**Pre-phase failure-set baseline:** Phase 0 records (F16-014 + BASELINES.md) judge the tree against the documented allowed set (roadmap law 1: five entries, docs/internal/testing.md); every Phase 1 slice's extension battery ran with **zero failures** (F16-029 GPU `ctest -L gemma4`: 32/32 pass; F16-030 CPU 17/17 + GPU 33/33 pass, failure set unchanged). The explicit diff for this slice: FULL ctest on the merged tree vs FULL ctest on the un-merged 029-tip build (same harness) — failure sets must be byte-identical.

Status: IN PROGRESS.

## Merge + coverage (verified from disk)

- Merge CLEAN, no conflicts: worktree `~/src/gufo-f16-ext-battery` from 84ddb8b6, merge commit **79e01486f4e911822c71629ee3b6d4f3e8844c33** (ort strategy; 11 files, +339/−5 — telemetry + ple_audit from the 030 line; the 029 line's quant gather/admission already in base ancestry).
- PLE guard inventory in the merged tree (extension.cmake): ple_gather (cpu), ple_gather_ops (gpu; F16/Q8_0/Q6_K), ple_proj, ple_proj_ops, ple_inject, ple_inject_ops, ple_prefill_ops, ple_boundaries, ple_audit, ple_continuation (MODEL) — all five named guards present.
- **Gap found + fixed:** the only model-backed PLE test was ple_continuation (F16 rung, restore-specific); no battery test loaded a *quantized* rung end-to-end. Added `tests/ple_rung_load_test.cpp` + registration `gemma4.ple_rung_load` (MODEL, hip): loads GUFO_GEMMA4_MODEL (any rung), prefill + 8 greedy decode steps via engine Session, asserts F16-030 telemetry balanced (gathers == token_rows, injections == L × token_rows, L from the model's own config); exits 77 without a model / non-PLE model.

## Gate — FULL ctest, failure-set diff: PASS (zero growth)

- Builds (evidence `~/src/gufo-f16-bench/battery/`): CPU full build exit 0; GPU build (`gemma4_tests gufo` targets, the house pattern — a full-target GPU build fails in the core's unrelated qwen_image_21 test targets, pre-existing) exit 0; merged binary sha256 `282f98f62d3fa205…`.
- **CPU FULL ctest (merged): 100% passed, 0 failed out of 198.**
- **GPU FULL ctest, identical invocation, same build profile:** baseline (un-merged 029-tip build, quantple/build-gpu) 232 failed / 318; merged 228 failed / 320 (+2 tests = ple_audit + ple_rung_load). The bulk of both sets is never-built core test binaries (both builds built only `gemma4_tests gufo`), identical in both. **Name-set diff (`fail_baseline.txt` vs `fail_merged.txt`): NOTHING only-in-merged — zero growth.** Four names only-in-baseline (extension_role_test, extension_runtime_test, ext_runtime_neutral_contracts_test, ext_text_hidden_states_contract_test — their binaries existed in the merged build dir from its initial full-target attempt). Merged failure set ⊆ baseline set.
- Extension battery proper: every `gemma4.*` test in the merged GPU run Passed or Skipped (MODEL tests skip without GUFO_GEMMA4_MODEL in ctest; ple_rung_load proven directly below). All PLE guards present and passing: ple_gather, ple_gather_ops, ple_proj, ple_proj_ops, ple_inject, ple_inject_ops, ple_prefill_ops, ple_boundaries, ple_audit, ple_continuation (skip), ple_rung_load (skip in ctest, PASS direct).

## Gate — three-rung smoke on the merged tree: PASS

- `gemma4.ple_rung_load` run directly against each ladder rung: F16 / Q8_0 / Q4_K_M all exit 0 — `layers=42 token_rows=15 gathers=15 injections=630` (= 42 × 15, balanced) on every rung.
- Bench tg128 d0 (merged binary, `-r 3`): F16 **20.19 ± 0.03** (F16-028 reference 20.11 — within noise ✓), Q8_0 **32.41 ± 0.23** (F16-029: 32.25 ✓), Q4_K_M **43.96 ± 0.48** (F16-029: 44.00 ✓). Every rung loads and generates on the consolidated line.

## Banking + resident

- Branch `yrsa/f16-031-ple-battery` @ **e8e6696a8edfc89316300134c618f142036c1154** (merge 79e01486 + test commit e8e6696a); pushed with explicit refspec to `fork`; `git ls-remote` verified at that commit.
- Resident supervisor pid 3666125 alive, cmdline byte-identical before/after (diff of ps snapshots empty); never touched. All GPU work ran under `~/src/.gufo-sr-gpu.lock`; MemAvailable ~120 GB before runs. Ladder rung sha256s re-verified = census pins (F16 b1945ca2…, Q8_0 dad677cd…, Q4_K_M 1851c855…) — untouched.

## Status: COMPLETE — GATE PASSED (PLE is a permanent battery citizen; failure set zero growth; consolidated line proven whole on all three rungs).
