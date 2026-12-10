# F16-158 RECORD — Chaos day — GATE MET WITH ONE NAMED FOLLOW-ON SLICE (494 incidents logged across 3 runs; 418 RESOLVED, 76 UNRESOLVED — all 76 the same request-flood defect, named F16-158-D1 below)

**Runs:** three bounded combined-insult fire drills against the
full F16 stack on the side serve (:18753), all on 2026-12-10 EST,
all rc=0, all closing with CHAOS158_DONE in their manifest.log:
(1) initial drill 03:15:25–03:20:41, 6 rounds, 42 incidents;
(2) extended drill (chaos158b) ~03:23–03:44:11, 30 rounds, 194
incidents; (3) extended2 drill (chaos158c) 03:45:25–04:15:31,
40 rounds, 258 incidents. Keeper-verified from disk/device
2026-12-10 ~04:23 EST after the final run closed: every number
below is computed from the three incident_log.jsonl files in
~/src/gufo-f16-bench/chaos158{,/extended,/extended2}/ on
purpleraider. Binary sha256 d1b47f0b… (the F16-157 branch build,
~/src/gufo-f16-tele157/build-gpu/gufo); model gemma4 E4B F16
GGUF sha256 b1945ca2…, re-verified unchanged in every manifest
at close. Every GPU leg under the flock
~/src/.gufo-sr-gpu.lock (FLOCK_HELD in each manifest); flock
free at keeper verification. Serve started with
`--context 32768 --cache-disk <bench>/cache-disk`, no other
flags (defaults).

## Drill design (each round, all three scripts the same shape)

client_churn (16 events: 8 aborted partial requests + 8 tiny
requests) → request_flood (24 concurrent short requests) →
malformed_set (the F16-150 10-kind set) →
oversized_context_pressure (31k prompt + 8192 max_tokens) →
deep_context_pressure (2 concurrent deep24/128 generations,
oracle-checked byte-exact) → health_probe (F16-145 known-good
short prompt, sha256 must equal b9b07dd4…); every 5th round
added kill9_mid_generation (kill -9 the side serve mid-stream,
port-free + restart on the same cache-disk + health probe).

## Gate verdict (roadmap: the log files every incident and its
resolution; any unresolved incident becomes a named slice) —
MET, with the one unresolved class named as F16-158-D1

- **494 incidents logged, 418 RESOLVED, 76 UNRESOLVED.** The
  incident logs are complete and are the artifact (roadmap
  fidelity rule): incident_log.jsonl + drill_stdout.log +
  manifest.log + per-restart serve logs in each run directory.
- **Everything except the flood resolved, every time:**
  client_churn 76/76 (tiny_ok 8/8 every round, serve never
  disturbed); malformed_set 76/76 (all 10 kinds rejected 400,
  unknown_model 404); oversized_context_pressure 76/76 (200
  admitted, the F16-150/154 observed behaviour); deep_context
  76/76 (both concurrent generations byte-exact vs oracle,
  walls ~17.5 + ~35 s); kill9_mid_generation 16/16 (in-flight
  every time, port free, restart ready in 2.0 s, post-restart
  health oracle-matched); health_probe 98/98 (sha256
  b9b07dd4… exact every probe, decode 20.8–21.6 t/s — no
  degradation trend across 76 rounds of insults).
- **The one unresolved class — request_flood, 76/76 rounds:**
  of 24 concurrent short requests, exactly 16 returned 200 in
  EVERY round of EVERY run (16×76 = 1,216 completions); the
  remaining 8 never received a clean HTTP refusal — they
  failed at the connection level (`URLError`, i.e. reset /
  refused at accept time) in all 76 rounds, with a clean 503
  appearing for some of the 8 in only 29 of 76 rounds. The
  serve itself never crashed, hung, or corrupted an admitted
  request: every post-flood insult in the same round resolved,
  and the round-end health probe stayed oracle-exact.

## Named follow-on slice (per the gate)

- **F16-158-D1 — flood excess is dropped at the connection
  layer instead of refused cleanly.** When more than 16
  requests arrive concurrently, the excess should receive the
  serve's clean backpressure response (the 429 `queue_full`
  shape proven at the generation queue in F16-124, or a clean
  503) — not a connection reset with no HTTP response at all.
  Evidence: the three incident logs above (deterministic
  16/24 split, 76/76 rounds). Scope note: 16 admitted is
  consistent and stable, so this is a refusal-quality defect,
  not a capacity or stability defect; the fix belongs to the
  HTTP accept/connection layer, not the generation queue.

## Discipline notes

- Resident supervisor pid 3453405 alive and untouched before,
  during, and after every run (each manifest records
  resident_before_ok / resident_after: 3453405; keeper
  re-verified 04:23 EST, etime 7d02h23m). Transient Ollama
  :11437 never touched. Only the bench serve on :18753 was
  killed, always -9, always its own pid.
- MemAvailable: 121,194,948 kB before run 1; 121,057,888 kB at
  extended2 close; keeper check 04:23 EST 121,149,456 kB —
  fully restored. Up 25d8h23m. Port :18753 released
  (final_serve_stopped port_free=True in every manifest); no
  stray serve or drill processes at verification.
- Records-only slice (F16-145…155 pattern): no repo code
  changed, no commit. The worktree ~/src/gufo-f16-chaos158
  stands clean on branch yrsa/f16-158-chaos-day at the
  F16-157 head 1942466e. Evidence on device:
  ~/src/gufo-f16-bench/chaos158/ (chaos158.py,
  run_chaos158.sh, incident_log.jsonl, drill_stdout.log,
  manifest.log, serve_*.log), extended/ (chaos158b set),
  extended2/ (chaos158c set).

**Phase 9: F16-145–158 banked. Next per roadmap: F16-159
(battery-doc renewal — docs/internal/testing.md brought to
F16-era truth). F16-158-D1 stands as the named flood-refusal
follow-on. Main-integration: 3 code slices past integrated
main (149-D1, 156, 157; 158 is records-only) — below the
5-slice threshold, none due. F16-045 gate unchanged.**
