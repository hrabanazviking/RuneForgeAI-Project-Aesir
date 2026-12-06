# F16-105 — MTP for PLE models (the E4B prize) — RECORD

Slice completed by the continuation crew, 2026-12-05 (keeper dispatch ~20:44 EST; original crew's sweep + rerun finished 18:43 EST, then stalled 2 h and was replaced per the keeper rule).
Machine: purpleraider (ROG Flow Z13, gfx1151). Worktree `~/src/gufo-f16-mtp105`, branch `yrsa/f16-105-mtp-ple`, base bb14336 (F16-102).
Roadmap gate: *"E4B speculative verdict filed per rung — engaged + measured, or the precise refusal named. Fidelity: byte-identical where engaged."*

## Per-rung verdict — ENGAGED + MEASURED on all three E4B ladder rungs

MTP engaged on every rung (draft model `mtp-gemma-4-E4B-it.Q8_0.gguf`, `--speculative mtp`), all 18 sweep legs ready, every client rc=0 (source: `~/src/gufo-f16-bench/mtp105/driver.log`, `rerun.log` — RERUN_DONE, `results.json` — all legs `ready: true`).

Acceptance (draft-token acceptance rate; source: `~/src/gufo-f16-bench/mtp105/acceptance.json`, derived from the per-leg draft traces in `raw/*_trace.jsonl`; re-verified from the file by the continuation crew):

| Rung | prose | code | long |
|---|---|---|---|
| f16 | 73.39% (320/436, 80 cycles) | 76.35% (310/406, 64 cycles) | 75.22% (173/230, 43 cycles) |
| q8_0 | 71.30% (313/439, 87 cycles) | 74.63% (306/410, 65 cycles) | 72.44% (163/225, 44 cycles) |
| q4_k_m | 70.89% (319/450, 84 cycles) | 68.34% (300/439, 79 cycles) | 69.00% (158/229, 44 cycles) |

Decode speed, completion tokens/s, AR → MTP (source: `results.json` per-leg `usage.completion_tokens_per_second`; single-run legs, treat ratios as indicative — two legs are visibly noisy, noted below):

| Rung | prose | code | long |
|---|---|---|---|
| f16 | 11.68 → 34.67 (2.97×) | 18.69 → 39.27 (2.10×) | 7.05 → 13.66 (1.94×) |
| q8_0 | 33.00 → 64.65 (1.96×) | 32.91 → 84.86 (2.58×) | 32.50 → 10.07 (0.31× — MTP leg slower; this leg was re-run at 18:42 and its AR counterpart is anomalously fast vs its sibling AR legs' pattern; recorded as measured, not explained away) |
| q4_k_m | 6.87 → 84.96 (AR leg anomalously slow vs q4_k_m AR code/long ≈ 44 t/s; ratio not meaningful) | 44.93 → 92.02 (2.05×) | 44.18 → 76.53 (1.73×) |

## Fidelity verdict — NOT byte-identical on 7 of 9 rung/class pairs (honest negative)

Sampling was greedy (temperature 0, seed 42; source: `client105.py`). Output SHA-256 per leg is recorded in `results.json` (`sha` field) and matches the raw outputs in `raw/<leg>/<leg>_<class>.txt`, both re-hashed by the continuation crew:

- Byte-identical: **f16 prose**, **q4_k_m prose** (2 of 9).
- Divergent: the other 7 pairs. In every divergent pair the MTP output shares a long verbatim prefix with the AR output and first differs at a wording choice, then continues coherently (first-divergence points measured by the continuation crew: f16 code char 365/1181, f16 long 68/517, q8_0 prose 668/963, q8_0 code 365/1185, q8_0 long 68/523, q4_k_m code 981/1137, q4_k_m long 386/539). All legs finish `length` in both modes.
- Reading: this is the signature of near-tie argmax flips between the AR decode path and the MTP verify path's numerics — not corruption, not truncation, not a crash. But against the roadmap's stated fidelity bar ("byte-identical where engaged"), **F16-105 does not meet byte-identity on 7 of 9 pairs**, and this record does not claim otherwise. Whether the house accepts greedy near-tie divergence as the standing fidelity grade for MTP, or wants the verify path made bit-exact with AR decode, is a judgement call above this slice; the evidence is filed here either way.
- Evidence limit: AR was run once per pair, so AR-vs-AR run-to-run determinism on this rig was not separately established in this slice's evidence.

## The fault + the fix (why this slice carries a code change)

On the un-fixed tree, the first E4B draft generation faulted (HSA, QueryPostWaveKernel). Root cause: `Config::SharedKvSource` scanned **all** target layers, including the shared-KV tail. An E4B target (42 layers, `attention.shared_kv_layers = 18`, verified from the GGUF metadata of `gemma4-e4b-heretic-housetuned.F16.gguf`) has 18 trailing layers that own no KV (no attn_k/attn_v/attn_k_norm tensors). Returning a tail layer made DraftChains pass that layer's null `attn_k_norm` as QueryPost's `key_weight`.

Fix (port of the F16-045-B candidate fix aa84aa2e), `extensions/gemma4/config.cpp` +9/−1: `SharedKvSource` now scans only KV-owning layers (`owning = num_layers - shared_kv_layers`). Classification by the continuation crew: **correct and minimal** — one bound change plus explanatory comment; the not-found sentinel (`num_layers`) and all callers (config.cpp draft validation, hip/executor.cpp DraftChains) are untouched; with the fix, the whole 18-leg sweep above ran fault-free with the acceptance measured.

## Test coverage

Pre-existing coverage touched SharedKvSource only with `shared_kv_layers = 0` (config_test `CheckWeights`) and covered shared-KV parsing/binding separately (`CheckSharedKvConfig`, `CheckSharedKvWeights`) — **no test asserted SharedKvSource against a shared-KV target**. Added in this slice:

- `config_test.cpp`: new `CheckSharedKvSource()` — synthetic 6-layer target with 2 shared-KV tail layers asserts sliding/global draft sources are the last KV-owning layers (2 and 3), never the tail. Runs in `gemma4.config` (passed).
- `artifact_test.cpp`: `CheckDraft`'s expectation encoded the pre-fix behaviour (it named the target's last layers, which on an E4B are tail layers); corrected to compute the last KV-owning sliding/global layers. Compile-verified; it could not be exercised end-to-end here because artifact_test's target fixture is the 31B — pointed at the E4B file it fails earlier, in CheckTarget, with "31B dimensions" (pre-existing, unrelated to this change; the 31B artifact is not on this machine). In the plain battery (no model env) gemma4.artifact skips (77) by design.

## Battery (continuation crew, 2026-12-05 ~20:47–21:00 EST, under the GPU flock, MemAvailable ≈ 79 GiB at start)

Build: `cmake --build build-gpu --target gufo gemma4_tests` — exit 0 (`~/src/gufo-f16-bench/mtp105/battery105.log`).
`ctest -L gemma4`: **45 of 46 passed, 11 skipped** (model-env-gated by design), 1 failed:

- `gemma4.decode_regression` — **not a code failure**: its own verdict file (`build-gpu/extensions/build/gemma4/build/decode_regression/verdict.txt`) reads `VERDICT CONTENTION_SUSPECT (control drift > 3%, F16-010 rig rule) — no verdict`: the d0 control drifted 6.15% (20.32 vs 21.61 t/s) because this battery ran ctest with `-j 2` and a second GPU test was executing concurrently (visible in the run's own `reg_state.txt`). All bench legs exit 0. The changed code is draft-only (SharedKvSource) and does not touch the AR decode path this test measures. Classified: contention artifact of the parallel battery run, per the test's own rig rule.

No other failures. `gemma4.config` (with the new CheckSharedKvSource), the speculative-labelled tests (4), draft_policy, draft_vocab, and mtp-adjacent suites all pass.

## Resident verification

Resident Gufo supervisor pid **3453405** alive and untouched before, during, and after (driver.log resident_before/after 3453405; battery log resident_after 3453405; final check etime 2-18:58). The transient Ollama was not touched. GPU flock free at every check.

## Banking

Code (config.cpp fix + the two test changes) banked on branch `yrsa/f16-105-mtp-ple` of hrabanazviking/RuneForgeAI-Ugla (fork remote) — commit + ls-remote verification recorded by the keeper from the continuation crew's report. Nothing pushed to main; nothing pushed to the archived gemma4-gufo-extension repo.
