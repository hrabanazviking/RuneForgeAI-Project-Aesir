# F16-164 — Phase 9 close-out + Aesir banking — RECORD

**Slice:** F16-164 (Phase 9, F16-145…164 — the LAST slice of
Phase 9, Robustness). **Machine:** purpleraider
(homelink-775910, ROG Flow Z13, gfx1151). **Date:** 2026-12-10
EST. **Work:** main integration (F16-162, the one
unintegrated Phase 9 slice) + phase record + Aesir banking;
resident never touched.

**Verdict: PHASE 9 COMPLETE.** Slices F16-145…163 are all
banked (20/20 before this close-out) and, with this slice's
integration, ALL of Phase 9 is in Ugla main. The Aesir
banking leg's outcome is in the Aesir section at the end of
this record (appended on completion, F16-144 pattern).

## State this close-out started from (verified live)

- Ugla main @ `11f1702a5ee20541c82f92096f8a445050129e00`
  (ls-remote verified) — already carrying the F16-161 +
  F16-163 merges (ea069d27, 11f1702a; battery then: ctest
  -L gemma4 59 passed / 2 skipped / 3 failed = exactly the
  F16-159 allowed three).
- Branch `yrsa/f16-162-resident-safety` @
  `2618c7c97ce8380dba131b9c9c5163893fb89833` — BANKED,
  doc-only (docs/internal/RESIDENT_SAFETY.md, +158),
  descending from 484d97ea.
- The merge of F16-162 into the integration line and the
  merged-main battery launch were executed by the main
  agent (Yrsa) at ~07:07 EST (CAMPAIGN_STATE entry of
  2026-12-10 07:07 EST): merge head
  `a57dd3c0b8a4b605e8232bc3df9afaf45e9298b0`, evidence
  ~/src/gufo-f16-bench/integ162/. This crew verified that
  state from disk/device, monitored the battery to
  completion, classified its failure set, and performed
  the push + Aesir banking + records.

## Resident status (stated plainly)

Resident Gufo supervisor pid **3453405** verified alive by
this crew before, during, and after this slice via device
`system.run`, never touched, signalled, or restarted
(etime 7-05:09 at pre-check, 7-05:31 at close). The battery
driver itself recorded `resident_after_battery_ok` in
integ162/state.txt. MemAvailable ~115 GiB (121,148,012 kB
at battery close; machine up 25 days). GPU flock free at
close. The transient Ollama on :11437 (Yrsa's Skein rig)
was never touched. F16-045 gate unchanged — no resident
redeploy in this slice, nothing reserved to Volmarr was
crossed.

## Slice-by-slice table, F16-145…164

| Slice | Subject | Banked as |
|---|---|---|
| F16-145 | F16 soak at 32768 (item-8 standard) — STABLE | records-only, F16-145_RECORD.md |
| F16-146 | F16 soak at 65536 — STABLE, cap not lowered | records-only, F16-146_RECORD.md |
| F16-147 | 24-hour endurance — GATE PASS, 24/24 cycles, 0 errors | records-only, F16-147_RECORD.md (+ LAUNCH record) |
| F16-148 | Memory-leak hunt — GATE PASS, no per-cycle climb | records-only, F16-148_RECORD.md |
| F16-149 | Failure injection: corrupt artifacts — GATE FAIL → defect F16-149-D1 | F16-149_RECORD.md; fix below |
| F16-149-D1 | Loader declared-type validation fix — GATE PASS, inject re-run 6/6 rejected | `yrsa/f16-149-d1-type-validation` @ `66971df9` |
| F16-150 | Failure injection: runtime insults — GATE PASS, health proof 18/18 | records-only, F16-150_RECORD.md |
| F16-151 | Graph-capture failure behaviour — GATE PASS w/ findings F1/F2 | records-only, F16-151_RECORD.md |
| F16-152 | Speculation fault behaviour — GATE PASS w/ minor W1 | records-only, F16-152_RECORD.md |
| F16-153 | Thermal/power endurance (2 h) — GATE PASS, tg decay ≈ 0% | records-only, F16-153_RECORD.md |
| F16-154 | Concurrent-abuse soak (8 clients, 2 h) — GATE PASS, 592/592, 0 contamination | records-only, F16-154_RECORD.md |
| F16-155 | Restart/recovery drills — GATE PASS, 20/20 clean recoveries | records-only, F16-155_RECORD.md |
| F16-156 | Error-message quality pass (ERROR_SURFACE.md) | `yrsa/f16-156-error-surface` @ `b3cd61a4` |
| F16-157 | Telemetry completeness audit — GATE PASS, 2 named gaps carried | `yrsa/f16-157-telemetry-audit` @ `1942466e` |
| F16-158 | Chaos day — GATE MET, one named follow-on F16-158-D1 | records-only, F16-158_RECORD.md |
| F16-159 | Battery-doc renewal — allowed failure set fixed at exactly three | `yrsa/f16-159-battery-doc` @ `c9a61b7c` |
| F16-160 | Robustness regression battery — GATE PASS, standing nightly citizen | `yrsa/f16-160-regression-battery` @ `92a05ff3` |
| F16-161 | Interim robustness verdict (ROBUSTNESS.md) | `yrsa/f16-161-robustness-verdict` @ `e7f5eeca` |
| F16-162 | Resident-adjacent safety proof — audit PASS, zero unaccounted touches | `yrsa/f16-162-resident-safety` @ `2618c7c9` |
| F16-163 | Rollback rehearsal, full stack — GATE PASS, 5.9 s vs 300 s bound, byte-identical | `yrsa/f16-163-rollback-rehearsal` @ `a0f354fc` |
| F16-164 | This close-out + Aesir banking | Ugla main integration below + Aesir branch below |

Integration history within the phase: the code/doc chain
149-D1 → 156 → 157 → 159 → 160 integrated into main @
484d97ea (2026-12-10 06:13 EST, integmerge battery 61/64,
failures exactly the allowed three); 161 + 163 integrated
@ 11f1702a (integ161163 battery 59/2/3, allowed three);
162 integrated by THIS slice (below).

## Vault-grade numbers (the phase's headlines, with sources)

- **Soaks:** F16-145 STABLE @32768 (24 legs / 48 door-legs,
  zero errors, byte-identical repeats, hashes matching
  F16-044's banked rows cross-tree); F16-146 STABLE @65536
  (deep49 ×5 + deep64 ×5 byte-identical, cap NOT lowered).
- **Endurance:** F16-147 24/24 hourly cycles, 168 legs all
  rc=0, errors_cumulative 0 on every line, oracle +
  band_match true ×24, tg flat h0→h23, RSS no drift
  (391,256–392,840 kB band). One transient hour-14 tg dip
  under resident serve activity, recovered hour 15,
  recorded as contention, not decay.
- **Leaks:** F16-148 — 1,069 requests, errors 0; RSS
  plateau +0.37% bounded, no per-cycle climb; GTT returned
  to exactly baseline after each of 3 create/destroy kills.
- **Injection:** F16-149 found the phase's one real defect
  class — a declared-type-swapped embedding tensor LOADED
  AND SERVED deterministic garbage silently (5/6 cases
  rejected loudly). F16-149-D1 fixed it (declared-type
  validation at bind); the re-run rejects 6/6 loudly at
  load, and F16-160 made the six cases a standing battery
  leg. F16-150 runtime insults: health proof 18/18, no
  hangs, no crashes, no 5xx, no wrong output.
- **Fault behaviour:** graph capture (F16-151) never falls
  back silently and never diverges on any reachable path;
  speculation faults (F16-152) degrade to AR-identical
  output or a loud load refusal, visible in telemetry.
- **Thermal:** F16-153, 2 h max load — 301 cycles, 0
  errors, decode decay ≈ 0% (gate 15%), edge plateau
  75.0 °C max, ~70 W settled, no throttle note owed.
- **Abuse + chaos:** F16-154 — 592/592 oracle rows ok,
  CONTAMINATION_EVENTS 0, no client starved. F16-158 —
  494 incidents, 418 resolved; the 76 unresolved are all
  the one named defect F16-158-D1 (below).
- **Recovery:** F16-155 restart drills 20/20 clean
  (kill -9 mid-generation; restart ready 2.0 s; health +
  continuation byte-exact every time). F16-163 full-stack
  rollback rehearsal: **5.9 s against the filed 300 s
  bound**, rolled-back outputs cmp-identical to the
  campaign-start tree's own references.
- **Resident safety:** F16-162 audit PASS — supervisor pid
  3453405 continuous since 2026-12-03 01:59:26, no
  resident file modified after that second, every pid
  transition in the campaign accounted to the F16-045
  family under Volmarr's recorded words, zero unaccounted
  touches.

## Named remainders carried forward

1. **F16-139-D1 — q8_0 KV single-token decode defect
   (REAL ENGINE DEFECT, carried from Phase 8):** decode
   diverges at token 1; `gemma4.kv_q8_recheck` is its
   standing battery witness and one of the three allowed
   failures. q8_0 KV stays opt-in; f16 KV remains the
   default. Repair is a named follow-up slice, NOT done
   in Phase 9.
2. **F16-158-D1 — flood-excess refusal quality:** of 24
   concurrent requests exactly 16 are admitted in every
   round; the excess 8 are dropped at the connection
   layer instead of receiving clean backpressure (the
   429 queue_full shape proven in F16-124). Reproduced
   live in F16-160 and filed as a standing noted leg —
   a refusal-quality defect in the HTTP accept layer,
   not capacity or stability: the serve never crashed
   or corrupted an admitted request.
3. **Clean-MTP near-tie divergence (F16-101-1/F16-105):**
   `gemma4.target` remains an allowed failure on this
   family; fault-degraded speculation is AR-identical
   (F16-152), clean MTP is not byte-identical in general.
4. **F16-131 band-decision owed (carried from Phase 8):**
   the production-N bands filed in F16-131 cover o_proj /
   lm_head only; the successor decision on the band scope
   for the remaining rows is still owed, as are
   ACCUM-FIX-1/2/3 and FORMAT-136-A/B (Phase 8 remainders,
   unchanged by Phase 9).
5. Minor filed items, open as recorded: F16-152 W1
   (truncated-drafter error mislabel — load still fails
   loudly), F16-151 F1/F2 (serve-path graph capture
   ineligible by design; fallback telemetry
   first-occurrence-per-reason), F16-157's two telemetry
   gaps (core dispatch-telemetry JSON unwired on the
   extension serve path; roads-not-taken zeros now
   counted, not silent), check-docs' 10 pre-existing
   errors (vendored snapshot links + 2 unlinked public
   pages; none campaign-caused, documented in F16-159).
6. The two remaining allowed battery failures are
   documented pre-existing: gemma4.artifact (driver-env)
   and gemma4.target (item 3 above).

## Phase verdict

Phase 9 subjected the integrated F16 tree to everything
the roadmap asked: full-depth soaks at both context caps,
a full day of endurance, a leak hunt, artifact and
runtime failure injection, graph and speculation faults,
thermal load, concurrent abuse, restart drills, and a
chaos day — and the tree held. Every gate passed or, in
the one case that mattered most, failed honestly and was
then fixed and re-proven inside the same phase
(F16-149 → F16-149-D1 → F16-160's standing leg). The
rollback road back to the campaign-start tree is
rehearsed and timed at 5.9 s. The resident was proven,
by audit, never to have been disturbed by any of it.
Two real defects ride forward named and witnessed —
F16-139-D1 (q8_0 KV decode) and F16-158-D1 (flood-excess
refusal quality) — neither papered over, both with a
standing battery citizen watching them. Phase 10
(F16-165…176, Serve path & integration) is next in
roadmap order. F16-045 gate unchanged.

## Integration (this slice) — COMPLETED 2026-12-10

Merge in ~/src/gufo-f16-integrate-main: the main agent
merged `fork/yrsa/f16-162-resident-safety` (2618c7c9)
into the integration line @ 11f1702a — CLEAN (ort), one
file +158 (docs/internal/RESIDENT_SAFETY.md, 8,997 B),
merge head `a57dd3c0b8a4b605e8232bc3df9afaf45e9298b0`.
This crew verified from disk/device: worktree clean @
a57dd3c0, fork/main 11f1702a is an ancestor of HEAD, the
only commits past it are 2618c7c9 + the merge itself.
Battery on the merged tree (evidence
~/src/gufo-f16-bench/integ162/ on purpleraider; driver
launched by the main agent, monitored to completion by
this crew): configure_exit=0, build_exit=0, ctest
-L gemma4 **59 passed / 2 skipped / 3 failed of 64** —
failures EXACTLY the F16-159 documented allowed three
(gemma4.artifact, gemma4.target, gemma4.kv_q8_recheck /
F16-139-D1); gemma4.prefill_regression Passed outright
(132.54 s), no excess failure, no solo rerun owed;
state.txt carries GEMMA4_DONE + resident_after_battery_ok.
Push (this crew, after fetch + ancestor check):
explicit refspec HEAD:refs/heads/main to fork,
11f1702a..a57dd3c0; ls-remote verified — **Ugla main is
now a57dd3c0b8a4b605e8232bc3df9afaf45e9298b0.**
Resident pid 3453405 alive before/during/after, never
touched; MemAvailable ~115 GiB; flock free at the end.
A runtime execution-risk notice was attached to one
device result during this slice (the push verification
read, on Volmarr's own repo) — noted here per Household
Law 15; the ordered work continued and every result was
independently verified by ls-remote.
