# F16-111 RECORD — Acceptance telemetry in serve

**Verdict: GATE PASS — BANKED** (worker, 2026-12-06; all facts verified from disk on purpleraider, device homelink-775910).

- **Branch:** `yrsa/f16-111-acceptance-telemetry` @ **d574cceba6dd5bb3b32102dcc9c7aae90cf955bf**
- **Base:** 1a3ac52005741843098c6b3614047f23796268c8 (F16-110 tip, branch yrsa/f16-110-rollback-audit) — stated per the F16-065 R1 rule.
- **Push:** explicit refspec to remote `fork` (hrabanazviking/RuneForgeAI-Ugla), fetch + remote-diff first (branch had no remote counterpart); **ls-remote verified**: `d574cceba6dd5bb3b32102dcc9c7aae90cf955bf refs/heads/yrsa/f16-111-acceptance-telemetry`; Ugla main untouched @ b3239bff.
- **Diff:** 9 files, +295/−3. Worktree `~/src/gufo-f16-telemetry111` on purpleraider; bench tree `~/src/gufo-f16-bench/telemetry111/`.
- **Fidelity:** telemetry only — no kernel, numerics, or behaviour change; the only engine.cpp change adds counter aggregation after the existing F16-102 accounting in FinishCycle.

## Roadmap gate

Gate text: *telemetry visible in the bench dashboard (F16-063) and a live serve log.* Fidelity: telemetry only.

## Implementation

The F16-102 per-request counters (`draft_requests` / `draft_requests_engaged` / `last_request_drafted` / `last_request_accepted` in `Session::Statistics`) are now aggregated per request class in `Session::FinishCycle` (engine.cpp), as the code supports two orthogonal class partitions:

- **Drafting backend** — `mtp` (chain minus copied tokens) and `lookup` (prompt-lookup copies). Accepted drafts form a prefix of the verify chain with MTP drafts first and copies trailing, so the lookup share of `accepted` is exactly `copies_kept` and the MTP share is the remainder: the two classes partition `drafted`/`accepted` exactly.
- **Sampling mode** — `greedy` and `sampled`, by the cycle's sampler mode (`cycle.sampled`): the two classes partition every FinishCycle.

Each class carries `requests` / `engaged` / `drafted` / `accepted` (`SpeculativeStats::AcceptanceCounters acceptance_by_class[4]`, engine.hpp, with `kAcceptance*` indices + `AcceptanceClassName`).

Surfaces:

- **Serve log:** the gemma4 serve runner (`runner.cpp` `LogAcceptance`, called from both `DecodeStep` and `DecodeBatch` beside the F16-109 `LogGraph`) prints one `ACCEPTANCE class=<name> requests=.. engaged=.. drafted=.. accepted=.. rate=..` line per class whose counters moved in a speculative step, to stderr (the serve log).
- **Bench/driver:** `drivers.cpp` prints an `[Acceptance]: mtp(requests=.. drafted=.. accepted=.. rate=..) lookup(..) greedy(..) sampled(..)` summary next to the existing `[Speculative]` line.
- **Dashboard (F16-063):** `extensions/gemma4/tools/bandwidth_dashboard.py` gains `--serve-log PATH` (repeatable): it aggregates a serve log's ACCEPTANCE delta lines per class and prints an ACCEPTANCE TELEMETRY section + a JSON `acceptance` object beside the bandwidth tables. `run_bandwidth_dashboard.sh` passes `$SERVE_LOG` through when set. With no `--serve-log`, output is unchanged (regression-proven below).

## Gate evidence (all under the GPU flock, purpleraider)

Fixtures (sha256-pinned, same as F16-109): E4B rung `gemma4-e4b-heretic-housetuned.F16.gguf` sha256 `b1945ca2…` + MTP drafter `mtp-gemma-4-E4B-it.Q8_0.gguf` sha256 `b6a72311…`.

**1. New gate test `gemma4.acceptance_telemetry`** (`tests/acceptance_telemetry_test.cpp`, labels `hip;gpu;gfx1151;external-model;speculative`): **PASS** (exit 0, also green inside both ctest batteries). Greedy phase then sampled phase on one MTP session; both partitions asserted exact in code:

```
ACCEPTANCE class=mtp     requests=32 engaged=32 drafted=152 accepted=53 rate=0.3487
ACCEPTANCE class=lookup  requests=0  engaged=0  drafted=0  accepted=0  rate=0.0000
ACCEPTANCE class=greedy  requests=16 engaged=16 drafted=82  accepted=20 rate=0.2439
ACCEPTANCE class=sampled requests=16 engaged=16 drafted=70  accepted=33 rate=0.4714
```
(mtp 152 = greedy 82 + sampled 70 drafted; 53 = 20 + 33 accepted; mtp.requests == the F16-102 `draft_requests` = 32. Lookup is zero in-process — lookup speculation is off in this harness — and non-zero in serve, below.)

**2. Live serve log** (`telemetry111/serve111.log`): side instance `gufo serve` on spare port **18761** (resident port untouched), `--speculative mtp`, E4B F16 + MTP drafter; client sweep = prose (greedy), code (greedy), sampled_prose (temperature 0.8), each with a 16-token warm-up (client111.py / client111.log; all 3 rows completed, draft_tokens 237/208/210). The serve log carries **215 ACCEPTANCE lines covering all four classes**. Dashboard aggregation of that log (dashboard111.txt / dashboard111.json):

```
   class       requests  engaged  drafted  accepted    rate
   greedy            75       73      484       196  0.4050
   lookup             3        3       22         0  0.0000
   mtp              106      104      693       304  0.4387
   sampled           31       31      231       108  0.4675
```
The partitions hold in serve too: drafted 693 + 22 = 484 + 231 = 715; accepted 304 + 0 = 196 + 108 = 304. (In serve, lookup copies engage alongside MTP — the serve path's combined drafting — which is exactly the per-backend visibility this slice exists to provide: lookup proposed 22 and accepted 0, visible instead of blended into the MTP total.)

**3. Dashboard non-regression:** the extended dashboard on the banked F16-063 d0 trace (dash63/prof_dec_d0) with no `--serve-log` reproduces the F16-063 record exactly: blended **175.94 GB/s, roof 72.6%**, attributed share 89.21% (dashboard_regress.txt).

## Battery classification

- Build: configure + build exit 0 (build2.log; the first build attempt failed only on a name collision in the new test file — `greedy`/`sampled` sampler variables vs class references — fixed and rebuilt green; no other target affected).
- `ctest -L gemma4` (49 tests, model env set): **47 passed**, 2 failed, both the documented pre-existing pair at base, unchanged:
  - `gemma4.artifact` — failed 0.07 s; documented pre-existing (F16-102 record; at F16-109 proven a driver-env artifact of the exported model env — its no-env behaviour is the standard skip).
  - `gemma4.target` — "verification rows differ from single-token decode"; pre-existing at base, proven by pristine-base A/B at F16-102 and F16-109 (identical failure on the b3239bff base binary). Its exactness question is F16-112's home.
  - Battery grew 48 → 49 with `gemma4.acceptance_telemetry` green.
- `ctest -L speculative` (11 tests): first run showed 3 "Not Run" (persistent_deltanet_test, speculative_verification_test, qwen_draft_vocab_test) — **this crew's driver omission** (only `gufo` + `gemma4_tests` targets were built), not failures. After building those targets (build3.log), rerun: **10/11**, sole failure `persistent_deltanet_test` (subprocess aborted) — the documented pre-existing failure (unchanged deltanet code; F16-109/F16-110 same result).

## Machine state

- Resident supervisor pid **3453405** alive before, during, and after (etime 3-04:36 at close), never touched; no resident-port work — serve leg used side port 18761 only. Transient Ollama :11437 untouched.
- MemAvailable ~115 GiB at start, ~120.8 GiB (120,860,924 kB) at close; up 21 days — no just-booted concern. GPU flock free at close. No execution-risk (Law 15) flag encountered this slice.
- Evidence: `~/src/gufo-f16-bench/telemetry111/` (driver.log, build/build2/build3.log, acceptance_test.log, ctest_gemma4.log, ctest_speculative.log + ctest_speculative2.log, serve111.log, client111.log + raw/, dashboard111.txt/json, dashboard_regress.txt/json).

**Phase 6: 101–111 banked; next F16-112 (speculative regression battery).** Main-integration: 3 slices past integrated main (109, 110, 111) — below the 5-slice threshold, no integration due. F16-045 gate unchanged.
