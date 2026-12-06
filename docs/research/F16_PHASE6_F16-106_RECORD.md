# F16-106 — Prompt-lookup at F16 — RECORD

Slice completed by the continuation worker, 2026-12-05 ~21:55–22:05 EST (original crew's agent timed out; its on-device sweep + battery were done but unbanked — keeper dispatched this continuation to classify, complete the battery, and bank).
Machine: purpleraider (ROG Flow Z13, gfx1151). Worktree `~/src/gufo-f16-lookup106`, branch `yrsa/f16-106-prompt-lookup`, base 5277631a (F16-105).
Roadmap gate: prompt-lookup's gain table by prompt class at the F16 rung + no regression on repetition-free text; fidelity byte-identical where engaged.

## Implementation (3 files, +17/−11) — reviewed by the continuation worker, no defect found

Prompt-lookup speculation had no runnable serve surface: the core CLI never mapped the `lookup` backend string, and the gemma4 runner hard-disabled it (an F16-039 note recorded that an older API had removed the enum). Both are now wired:

- `src/cli/speculative_settings.cpp` (+4): `SpeculativeConfigFor` maps backend `"lookup"` → `ext::TextSpeculativeBackend::kLookup` with no draft model path (prompt lookup drafts from the request's own context); `RequireDraftModel` exempts `kLookup` from the draft-model requirement.
- `extensions/gemma4/runner.cpp` (+11/−11 net): `lookup` is now `speculative.backend == kLookup` instead of hard-coded `false`; the stale F16-039 comment is replaced with the current-API note; the rejection error now reads "only MTP or prompt-lookup speculative decoding".
- `tests/cli/text_cli_dispatch_test.cpp` (+2): dispatch coverage — `is("lookup", "d", kLookup, "")` and `RequireDraftModel("lookup", {}, {}, {})` must not throw.

Review verdict: correct and minimal. The change only selects an existing backend; it does not touch the AR decode path, the sampler, or any kernel.

## Gain table by prompt class (F16 rung, E4B; AR → prompt-lookup)

Source: `~/src/gufo-f16-bench/lookup106/raw/{f16_ar,f16_lookup}/*.meta.json`, re-read and re-compared by the continuation worker. Serve legs both rc=0 (`driver.log`: SWEEP_DONE).

| Row | AR tok/s | Lookup tok/s | Δ | Lookup drafts proposed / accepted |
|---|---|---|---|---|
| repeat (repetition-heavy) | 21.385 | 52.429 | **2.45×** | 161 / 161 (100%) |
| prose (repetition-free) | 21.495 | 21.570 | +0.35% | 3 / 0 |
| code (repetition-free) | 21.556 | 21.607 | +0.24% | 0 / 0 (`lookup_n` null — no n-gram drafts proposed) |
| long (3473-token prompt) | 21.331 | 21.729 | +1.87% | 3 / 1 |

Verdict: the gain is exactly where prompt-lookup should pay — text that repeats its own context (2.45×, every draft accepted) — and there is **no regression on repetition-free text** (prose/code/long all within +0.2…+1.9%, i.e. noise-level at or above AR).

## Fidelity verdict — BYTE-IDENTICAL on all 4 rows

Continuation worker re-ran `cmp` on the raw outputs and re-checked `content_sha256` in every meta.json: prose, code, long, and repeat outputs are byte-identical between AR and lookup (sha256 638abbe6…, 235361fa…, d3749c7d…, 631c3edc… respectively). Prompt-lookup meets the roadmap's byte-identical bar on every row — unlike MTP (F16-105), the lookup verify path is bit-exact with AR decode on this evidence.

## Battery classification (evidence: `~/src/gufo-f16-bench/lookup106/`)

- **battery106.sh harness flaw (not a code failure):** its first `nix develop` ran without the worktree path (cwd=/home/volmarr), so `cli_build_exit=1` and the first cli ctest leg showed the 3 dispatch tests as Not Run (`cli_ctest_exit=8`). Superseded by the cli106.sh rerun (21:45): `cli_build_exit=0`, `ctest -R text_cli_dispatch` **3/3 PASSED** (`cli_ctest_exit=0`) — this is the leg that exercises this slice's new dispatch coverage.
- **gemma4 leg:** 45/46 passed (98%), `gemma4_ctest_exit=8` solely from `gemma4.decode_regression` (Failed, 1285.91 s). **Not a code failure:** the test's own output reads `VERDICT CONTENTION_SUSPECT (control drift > 3%, F16-010 rig rule) — no verdict` (d0 control 8.56 vs 7.08 t/s, drift 18.93%; REGRESSION_RUN_DONE rc=2) — the F16-064 contention-withheld class; the checker withholds its verdict by design under machine contention. This slice touches no AR decode code the test measures. Same classification as F16-105's battery.
- **speculative leg, completed by the continuation worker:** battery106 left 3 tests Not Run because their executables were never built (only `text_cli_dispatch_test` was built in build-gpu). Continuation built `persistent_deltanet_test`, `speculative_verification_test`, `qwen_draft_vocab_test` under the GPU flock (`spec106.log`: `spec_build_exit=0`) and re-ran `ctest -L speculative`: **7 of 8 passed, 1 skipped** (`gemma4.mtp_precision`, model-env-gated by design). The two slice-relevant tests — `speculative_verification_test` and `qwen_draft_vocab_test` — **PASS**. Sole failure: `persistent_deltanet_test` (Subprocess aborted, HIP `hipMemcpy … invalid argument` in its own kernel test) — a **documented pre-existing** member of the base GPU failure set (recorded since F16-067's battery classification), in deltanet kernel code this slice does not touch. `spec_ctest_exit=8` on that one pre-existing failure only.

No new failures anywhere attributable to this slice.

## Resident verification

Resident Gufo supervisor pid **3453405** verified alive before, during, and after (battery106.log and spec106.log both record `resident_after: 3453405`; final post-push check alive), never signalled or touched. The transient Ollama on :11437 was not touched. GPU flock free at close; MemAvailable ≈ 78.8 GiB at start of the continuation.

## Banking

Commit **ab262f3f81ad9f789606fd3499ea582f00e08583** on `yrsa/f16-106-prompt-lookup` (3 files, +17/−11), pushed to `fork` (hrabanazviking/RuneForgeAI-Ugla) with explicit refspec after fetch + remote-diff; **ls-remote verified**: branch @ ab262f3f, Ugla main untouched @ 3b11e7b2. Not merged to main (integration threshold not met; keeper's duty separately). **Phase 6: 101–106 banked. Next: F16-107 (combined drafting — lookup + MTP).**
