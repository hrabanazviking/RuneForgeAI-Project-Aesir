# ROBUSTNESS.md — Interim robustness verdict, Ugla F16 tree (Phase 9)

**Compiled:** 2026-12-10, slice F16-161, from the Phase 9 slice
records F16-145…F16-160 ONLY. Every verdict below names its source
record (campaign folder `~/workspace/your_files/gufo-f16-speed-robustness/`)
and its on-device evidence log (purpleraider, `~/src/gufo-f16-bench/`);
every log path cited was verified to exist on device at compile time.
Tree judged: Ugla main (the soak binary was built from 98097c7c;
Phase 9 code slices 149-D1/156/157/159/160 are integrated in main
484d97ea). Fixture unless stated: gemma4 E4B F16 GGUF sha256
b1945ca2…, side instances only. Resident supervisor pid 3453405 was
alive and untouched in every slice below.

## Interim verdict

**The F16 tree is robust at its proven depths and under its proven
insults, with three open defects named honestly below (F16-139-D1,
F16-158-D1, and the clean-MTP near-tie family).** Soaks are STABLE
at both caps; the 24 h endurance passes with zero errors; corrupt
artifacts are rejected 6/6 after the F16-149-D1 fix; runtime insults,
graph/spec faults, thermal load, concurrent abuse, restart drills
and chaos all pass their gates — the single systematic failure is
flood excess dropped at the connection layer (F16-158-D1), a
refusal-quality defect, not a stability defect. This is an INTERIM
verdict: F16-162 (resident-adjacent safety proof), F16-163 (rollback
rehearsal) and F16-164 (Phase 9 close-out) still stand ahead.

## Soak verdicts by depth

| Depth / cap | Verdict | Source record | Evidence log |
|---|---|---|---|
| 24k/12k/short in 32768 cap (deep legs ~24.7k positions) | **STABLE** — byte-identical repeats 24k ×6, 12k ×6, short ×11, both doors; RSS flat after warm-up; recall HARROW-1007 correct at 12k/24k | F16-145_RECORD.md | ~/src/gufo-f16-bench/soak145/manifest.log (+ results.jsonl, drift.tsv) |
| 49,362 and 64,721 prompts in 65536 cap (65,233 total positions) | **STABLE at 65536 — cap NOT lowered** — byte-identical ×5 at both depths, both doors; RSS flat after warm-up; recall correct at 49k/64k; shared legs match F16-145 hashes byte-for-byte | F16-146_RECORD.md | ~/src/gufo-f16-bench/soak146/manifest.log (+ results.jsonl, drift.tsv) |

## Endurance result

**GATE PASS.** 24/24 hourly cycles, 168 legs, **0 errors cumulative**,
oracle marker pass and band_match true on all 24 hours (outputs
byte-identical to the F16-145/146 banked hashes throughout), no tg
decay h0→h23 in any class, PLE-instance RSS 391,256–392,840 kB with
no drift. One transient recorded plainly: hour 14 mid12/deep24 tg
dipped (11.31 / 21.45 t/s) with band_match still true; hour 15 onward
fully in band — a single-cycle contention artifact, not decay.
Source: F16-147_RECORD.md (+ F16-147_LAUNCH_RECORD.md). Evidence:
~/src/gufo-f16-bench/endurance147/telemetry.jsonl and
~/src/gufo-f16-bench/endurance147/manifest.log (ENDURANCE147_DONE).

Memory-leak hunt (companion endurance evidence): **GATE PASS** —
1,069 requests, 0 errors; footprint returns in full after each of 3
process create/destroy cycles; long-serve RSS drift +1,424 kB
(+0.37%, bounded, one late step, no per-request leak signature);
GTT slope negative over the run; hashes byte-stable in every phase.
A −2.0 MiB post-kill GTT delta vs baseline was recorded as observed
(negative — cannot be Gufo retention). Source: F16-148_RECORD.md.
Evidence: ~/src/gufo-f16-bench/leak148/manifest.log (LEAK148_DONE,
+ samples_main.csv, results.jsonl).

## Injection results

**Corrupt artifacts (F16-149): GATE FAIL at first run, then PASS 6/6
after the fix.** Five of six cases (truncated GGUF, missing PLE
tensor, bad census value, scalar zero-dimension, scalar NaN) were
rejected loudly at load with named errors; the sixth — wrong tensor
type (token_embd.weight declared Q8_0 in an F16 model) — was loaded
and **served deterministic garbage**, filed as DEFECT F16-149-D1.
Source: F16-149_RECORD.md. Evidence:
~/src/gufo-f16-bench/inject149/manifest149.log (+ cases/*.log).

**F16-149-D1 fix: BANKED, gate re-run PASS 6/6.** Declared-type
validation (layout + rung checks) in extensions/gemma4/weights.cpp,
commit 66971df9, integrated in main 484d97ea; the type case now
rejects at load naming the tensor, its declared type and both byte
counts; zero tokens served in any case. Source: F16-149-D1_RECORD.md.
Evidence: ~/src/gufo-f16-bench/d1fix/manifest149_rerun.log.

**Runtime insults (F16-150): GATE PASS, no defects.** Disconnect
mid-stream and RST kill both cancelled cleanly; sequential (30/30)
and concurrent (8/8) floods served; oversized prompt rejected 400
`context_length_exceeded`; context-overflow request capped by
stopping (recorded as observed behaviour); 10 malformed-body
sub-cases each rejected with a named JSON error. Health proof
byte-identical to the known-good hash 18/18 times; slowest response
15.55 s vs the filed 120 s bound. Source: F16-150_RECORD.md.
Evidence: ~/src/gufo-f16-bench/insult150/manifest150.log
(+ results150.jsonl, serve150.log).

**Graph-capture failure behaviour (F16-151): GATE PASS with
findings.** In-process capture+replay byte-identical to eager
(31/31 captures, memcmp-equal logits). On the HTTP serve path
capture never engages — by design: continuation-adapter fences route
every decode step to a counted, loud eager fallback, so the
mid-flight capture-failure scenario has no serve-path instance
today and no silent fallback exists anywhere. Outputs
byte-identical across every boundary crossed. Findings F1 (capture
unreachable on serve path; re-run this slice if serve decode ever
goes fence-free) and F2 (serve log prints each fallback reason once;
per-event counts are not on the serve surface) stand open as
visibility/design notes, not correctness defects. Source:
F16-151_RECORD.md. Evidence:
~/src/gufo-f16-bench/graph151/manifest151.log.

**Speculation fault behaviour (F16-152): GATE PASS.** Corrupted
drafter: 4/4 door-rows byte-identical to AR, acceptance collapsing
to 0 on the short legs — visible in telemetry, never a wrong token.
Mismatched and truncated drafters: loud load refusals, zero served.
Finding W1 stands: the truncated-drafter load error mislabels its
cause (reports an unrelated chat-template string) — a minor
error-labelling wart, flagged for an engine fix. Clean-MTP caveat
re-measured, not hidden: clean MTP diverges from AR on 3 of 6
door-rows — the pre-existing F16-101-1/F16-105 near-tie family, not
a fault effect. Source: F16-152_RECORD.md. Evidence:
~/src/gufo-f16-bench/spec152/manifest152.log (+ results152.jsonl).

## The throttle curve (F16-153)

**GATE PASS — no throttling.** 2 h max-load run, 301 cycles, 0
errors, one output hash across all 301 cycles. Decode tg first-5
mean 21.432 t/s → last-5 mean 21.450 t/s (**decay ≈ 0%**, far inside
the 15% gate; no sustained-performance note is owed). Telemetry
(723 samples): temp_edge mean 72.5 °C, max 75.0 °C; tctl max
74.5 °C; sclk mean 2,808.7 MHz with no downward trend; package
power settles ~70 W after an 80.6 W opening sample; GPU busy
~100%. The GPU reaches a ~73–75 °C plateau within minutes and holds
it at full speed for the full window. Source: F16-153_RECORD.md.
Evidence: ~/src/gufo-f16-bench/thermal153/telemetry.csv and
~/src/gufo-f16-bench/thermal153/manifest.log (THERMAL153_DONE).

## Concurrency, restart, chaos

- **Concurrent-abuse soak (F16-154): GATE PASS.** 8 clients, 2 h,
  592/592 per-client oracle checks hash-exact, **0 contamination
  events**; the full abuse surface (malformed ×10 kinds, oversized,
  disconnects, RST kills, flood bursts) survived with oracle rows
  passing after each; per-client latency medians 71.8–81.7 s (queue
  time under 8-way concurrency; no client starved). Source:
  F16-154_RECORD.md. Evidence:
  ~/src/gufo-f16-bench/abuse154/manifest.log (ABUSE154_DONE).
- **Restart/recovery drills (F16-155): GATE PASS, 20/20 clean.**
  kill -9 mid-generation ×20 (incl. 3 kills during 24k prefill);
  every restart ready in 2.0 s, post-restart health hash-exact and
  continuation re-issue byte-identical to the uninterrupted oracle
  in all 20; no post-restart tg degradation. Honest limit filed in
  the record: continuation correctness is proven by deterministic
  re-issue (cache_prompt=False), not by cache-restore hits. Source:
  F16-155_RECORD.md. Evidence:
  ~/src/gufo-f16-bench/restart155/manifest.log (RESTART155_DONE).
- **Chaos day (F16-158): GATE MET with one named follow-on.** 494
  incidents across 3 drills / 76 rounds: 418 RESOLVED, 76
  UNRESOLVED — all 76 the same class: of 24 concurrent flood
  requests exactly 16 return 200 in every round; the excess 8 fail
  at the connection level instead of receiving a clean refusal.
  Everything else resolved every time (churn 76/76, malformed
  76/76, deep-context byte-exact 76/76, kill-9 16/16, health probes
  98/98 oracle-exact, no degradation trend). Named follow-on:
  **F16-158-D1** (below). Source: F16-158_RECORD.md. Evidence:
  ~/src/gufo-f16-bench/chaos158/incident_log.jsonl,
  ~/src/gufo-f16-bench/chaos158/extended/incident_log.jsonl,
  ~/src/gufo-f16-bench/chaos158/extended2/incident_log.jsonl.

## Supporting audits

- **Error-message quality (F16-156): GATE PASS.** Every F16-era
  admission/binding/session refusal now names cause + size;
  21 triggers test-asserted; live probe fired the sized refusals
  verbatim on the real rung. Gate doc:
  docs/internal/ERROR_SURFACE.md. Source: F16-156_RECORD.md.
  Evidence: ~/src/gufo-f16-bench/err156/probe156.log.
- **Telemetry completeness (F16-157): GATE MET with named gaps.**
  PLE, attention-path, graph-spec, acceptance and lifecycle
  counters all observed live on a real serve after wiring the
  serve-side PLE/attention surfaces. Named gaps carried forward:
  core dispatch-telemetry JSON emitted zero records on the gemma4
  serve roads (emitter not exercised by these forwards), and
  several counters are counted-and-zero on roads these shapes do
  not take. Source: F16-157_RECORD.md. Evidence:
  ~/src/gufo-f16-bench/tele157/F16-157_RECORD.md (+ serve logs in
  the same dir).
- **Battery standing (F16-159/F16-160):** the gemma4 suite stands
  at 64 citizens; the allowed failure set is exactly three, each
  with pristine-base evidence — gemma4.artifact (driver-env),
  gemma4.target (F16-101-1), gemma4.kv_q8_recheck (F16-139-D1).
  check-docs reports the same 10 pre-existing errors (vendored
  snapshot links + 2 unlinked pages), none campaign-caused.
  F16-160 folded the Phase 9 gates into the standing battery as
  gemma4.robustness_regression (nightly class): standalone PASS
  169.54 s — injection 6/6 rejected, insults healthy after every
  group, graph byte-identical, spec faults AR-identical or loudly
  refused, restart drills 3/3 — and reproduced F16-158-D1 live at
  exactly the filed 16/24 split. Sources: F16-159_RECORD.md,
  F16-160_RECORD.md. Evidence:
  ~/src/gufo-f16-bench/doc159/spot3.log,
  ~/src/gufo-f16-bench/batt160/ctest_gemma4.log.

## Open defects (honest list, verified from the records)

1. **F16-139-D1 — OPEN.** q8_0 KV single-token decode attention
   path is broken (all-NaN logits rows 0–3 via
   DequantQ8Lane/DequantQ8PackedLane; the prefill read of the same
   cache is healthy). Filed in F16-139_RECORD.md; carried as the
   standing gemma4.kv_q8_recheck allowed failure in F16-159/F16-160.
   Consequence on record: q8_0 KV remains opt-in, f16 KV the
   default. The kv_q8_recheck test is the repair's acceptance gate.
2. **F16-158-D1 — OPEN.** Flood excess (>16 concurrent) is dropped
   at the HTTP connection layer instead of refused cleanly (429
   `queue_full` shape or clean 503). Deterministic 16/24 split,
   76/76 chaos rounds (F16-158_RECORD.md), reproduced live in the
   F16-160 battery. Refusal-quality defect only: 16 admitted is
   stable; no admitted request was ever corrupted.
3. **Clean-MTP near-tie divergence (F16-101-1 / F16-105 family) —
   OPEN, standing house judgement call.** Clean MTP output is NOT
   byte-identical to AR in general (3 of 6 door-rows diverged on
   re-measurement in F16-152_RECORD.md); it is the gemma4.target
   allowed failure. Fault-degraded speculation, by contrast, IS
   AR-identical (F16-152).
4. **F16-152 W1 — OPEN (minor).** Truncated-drafter load failure
   mislabels its cause. Load still fails loudly, zero served.
5. **F16-151 F1/F2 — OPEN (design/visibility notes).** Graph
   capture unreachable on the serve path by design (F1); fallback
   counts not printed on the serve log surface (F2). No silent
   fallback, no divergence.
6. **F16-157 named gaps — OPEN (carried forward).** Core
   dispatch-telemetry JSON not emitted on gemma4 serve roads;
   snapshot state-file refusals carry cause but no size
   (F16-156 out-of-scope note).
7. **check-docs 10 pre-existing errors — OPEN (not
   campaign-caused).** Byte-identical on pristine base per
   F16-159_RECORD.md; fixing them is its own small slice if
   Volmarr wants it.

**Closed by Phase 9:** F16-149-D1 (wrong tensor type served) —
FIXED and banked (66971df9, in main 484d97ea); its replica is now
a standing green leg of the robustness battery (F16-160).

## Discipline record

Every slice above ran on side instances under the GPU flock, one
heavy job at a time, MemAvailable checked; the resident supervisor
(pid 3453405) and the transient Ollama Skein rig were never
touched; no verdict in this document lacks its log.
