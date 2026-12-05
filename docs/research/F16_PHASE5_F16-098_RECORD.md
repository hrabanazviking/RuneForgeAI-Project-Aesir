# F16-098 RECORD — Prefill regression battery

**Verdict: GREEN — banked.** Branch `yrsa/f16-098-prefill-battery` @ `026964ac` in hrabanazviking/RuneForgeAI-Ugla (base fe71fccb, the F16-096 tip), push verified by ls-remote. Roadmap gate met: per-shape pp checks + validate-prefill gates wired into the battery; failure set unchanged.

## What was built
Recovered from the interrupted prior worker's uncommitted work in `~/src/gufo-f16-p5-098` and completed (4 files, +362):
- `extensions/gemma4/tools/prefill_regression.py` — checker: per-shape pp within [0.97, 1.03]× the locked baseline (band inherited from F16-064 / F16-010 null result); qwen `--validate-prefill` gates must report finite=yes + top1_match=yes (a missing gate line FAILS); llama pp512 control pair at start/end withholds the verdict as CONTENTION_SUSPECT (exit 2) on >±3% drift or a control mean below 0.97× baseline (uniform contention). Modes: check / measure / self-test.
- `extensions/gemma4/tools/run_prefill_regression.sh` — runner under the campaign GPU flock (nested-flock guard per the F16-064 deadlock lesson): llama SmolLM2 IQ2_M pp 128/512/2048/4096; qwen zen-4b IQ2_M --validate-prefill 512 + 2048; gemma4 E4B F16 pp 128/512/2048; pp512 repeated as the contention control.
- `extensions/gemma4/tools/prefill_regression_baseline.json` — NEW (prior worker never created it): locked from the MEASURE run below.
- `extensions/gemma4/extension.cmake` — wiring: `gemma4.prefill_regression_logic` (host-only, always runs) + `gemma4.prefill_regression` (GPU, labels gemma4;hip;gpu;gfx1151;external-model;slow, RESOURCE_LOCK gemma4, SKIP_RETURN_CODE 77).

## Bug found & fixed in-slice
First MEASURE run exited SKIP: "no pp row in gemma_pp128.log". The runner bench dialect prints `| Hf | 13.92 GiB | ROCm (HIP) | pp128 | 1131.03 ± 0.00 |` — the rate carries a spread suffix, so the checker's PP_RUNNER_RE (which demanded a trailing pipe) never matched. Fixed by dropping the trailing-pipe requirement, exactly as F16-064's TG_RE already does; a synthetic runner-dialect parse case was added to the self-test. Self-test: PASS (bands bite, validate gates bite, contention withholds, runner dialect parses).

## Build road that worked
The prior worker's three full all-target builds failed on pre-existing unrelated targets (qwen_image_21 weights_test / qwen27b serving_test HIP-platform define errors; NPU qwen3pre aiecc) — base fe71fccb code this slice does not touch; not chased. Proven road recovered from F16-097's `~/src/gufo-f16-bench/visprefill97/build_one.sh` and replicated in `~/src/gufo-f16-bench/battery98/`: nix develop → cmake configure `-DBUILD_TESTING=ON -DENGINE_ENABLE_HIP=ON -DGUFO_BUILD_TOOLS=ON -DGUFO_EXTENSIONS=* -DGUFO_EXTENSION_DIRS=$W/extensions/gemma4` → `cmake --build --target gufo`. Result: configure_exit=0, build_exit=0; gufo sha256 bc0f1dd0d97cd6a2f436baccf30975e572dc638d5e74b252eecd6a1ed86b6117. All 36 gemma4 test targets also built green (build_exit=0) for the neighbour run.

## Battery results (all numbers from disk on purpleraider)
- Logic: ctest `gemma4.prefill_regression_logic` + `gemma4.decode_regression_logic` — 2/2 passed.
- Baseline MEASURE run (`~/src/gufo-f16-bench/battery98/measure2/`, 2026-12-05): llama pp128 216.92, pp512 263.40, pp2048 250.79, pp4096 183.18 t/s; gemma pp128 1135.09, pp512 2270.14, pp2048 2708.23 t/s; control pair 263.40/258.59 (drift 1.83%, in band); validate v512 top1_match=yes finite=yes cosine 0.99999845, v2048 top1_match=yes finite=yes cosine 0.99989903. Fixture sha256s recorded in the baseline file (SmolLM2 71b43b8b…, zen-4b d5ba2657…, gemma4 E4B b1945ca2…).
- Check run 1 (ctest #233): CONTENTION_SUSPECT — control drift 0.9615 outside [0.97, 1.03] with the resident serving; verdict withheld by design, not an engine conviction.
- Check run 2 (ctest #233, flock 2026-12-05T11:34:46-05:00): **Passed, VERDICT: PASS**. Ratios vs baseline: llama pp128 0.9956, pp512 0.9944, pp2048 1.0007, pp4096 1.0021; gemma pp128 0.9964, pp512 1.0013, pp2048 0.9753 — all inside [0.97, 1.03]; control drift 0.9780; both validate gates top1_match=yes finite=yes.

## Failure-set classification
Neighbour suite, gemma4 cpu-label ctest in the battery98 build: **21/21 passed, 0 failed**; gemma4.artifact Skipped (exit 77, fixture not present for that subdir invocation — in the F16-064 baseline it is the sole known pre-existing GPU-model failure; here it is a skip, not a new failure). No new failures anywhere; failure set unchanged vs the F16-064 baselines. The full-build failures in qwen_image_21 / qwen27b / NPU targets are pre-existing on the base and outside this slice's targets; classified, not fixed, per slice scope.

## Resident & machine
Resident Gufo supervisor pid **3453405** verified alive before (11:16 EST) and after (11:43 EST) — never touched. MemAvailable ~121 GiB → ~120 GiB; machine up 20 days (no just-booted concern). All heavy GPU work ran one-at-a-time under `~/src/.gufo-sr-gpu.lock`. Evidence: `~/src/gufo-f16-bench/battery98/` (build.log, measure/, measure2/, ctest_prefill.log = CONTENTION_SUSPECT attempt, ctest_prefill2.log = PASS).
