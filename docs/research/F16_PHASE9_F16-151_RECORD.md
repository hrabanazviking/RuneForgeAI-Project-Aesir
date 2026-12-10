# F16-151 RECORD — Graph-capture failure behaviour — GATE PASS with findings (no silent fallback, no divergence; no genuine capture failure inducible on any reachable path)

**Run:** 2026-12-09 19:09:27–19:17:44 EST (GRAPH151_DONE +
TESTS151B_DONE in the on-device manifest151.log).
Worker-verified from disk/device: every verdict below is
from ~/src/gufo-f16-bench/graph151/ on purpleraider
(manifest151.log, results151.jsonl — 11 rows, serve_eager.log,
serve_graph.log, serve_pressure.log, bench_eager.log,
bench_graph.log, graph_decode_test.log). Binary sha256
2891e369… (the F16-145…150 binary, Ugla main 98097c7c);
model gemma4 E4B F16 GGUF sha256 b1945ca2…, re-verified
unchanged after all runs. All GPU legs under the flock,
serialized; flock free at close.

## The headline finding (established from code first, then live)

Graph capture on this tree is **opt-in and off by default**:
`GUFO_GRAPH_DECODE=1` (extensions/gemma4/graph_telemetry.hpp:
GraphDecodeRequested(); built by F16-054, banked opt-in
because per-step capture costs more than it saves in
autoregressive decode). The proven F16-145…150 serve config
does **not** set it, so capture was not engaged in any prior
Phase 9 serve. It IS engageable — this slice engaged it both
in-process and on a serve started with the flag on. What the
live runs then showed:

- **In-process (session API): capture engages and is
  byte-identical.** The tree's own gemma4_graph_decode_test,
  built this slice from the soak145 tree and run against the
  E4B F16 rung under the flock: **GATE PASS, rc=0** —
  pass 1 attempts=16 captures=16 replays=0 fallbacks=0;
  pass 2 attempts=31 captures=16 replays=15 recaptures=0
  fallbacks=0; graph greedy tokens == eager tokens and the
  final logits are **memcmp-equal** to eager (the test's own
  assertions). Capture + replay both proven on this binary
  family, zero fallbacks on the happy path.
- **On the HTTP serve path, capture never engages — even
  with the flag on — by design, and the fallback is loud.**
  The serve continuation adapter installs fences on its
  forwards, and Executor::Forward routes every fenced
  decode-shaped forward to eager with a counted loud
  fallback (hip/executor.cpp, the images/siblings/hooks/
  fences/tap branch; the serve runner's own comment at
  runner.cpp LogGraph states it plainly: "in serve the
  continuation adapter's fences make every forward
  graph-ineligible, so attempts stay 0 while fallbacks
  accumulate"). Live proof: serve_graph.log carries the
  stderr line, exactly once (NoteFallback prints the first
  occurrence of each distinct reason):

  `gufo graph-decode: FALLBACK to eager: decode/verify step carries images/siblings/hooks/fences/tap (telemetry-counted, never silent)`

  The eager serve (flag off) logged zero FALLBACK lines.
  So on the serve path there is no capture to fail
  mid-flight: every decode step is an eager fallback, its
  cause is logged loudly, and the outputs below are the
  eager outputs — byte-identical by construction and by
  measurement. **What would engage capture on the serve
  path:** an engine change that lets serve decode forwards
  run fence-free (or moves the fence outside the captured
  step) — flagged here, not attempted (not a trivial fix).

## Gate verdict (roadmap: outputs byte-identical across the
fallback boundary; every fallback event logged with its
cause; fidelity byte-identical) — PASS, with two findings

- **Byte-identity: PASS everywhere.** Short prompt (64 tok,
  greedy, seed 1234, battery door): sha256 **b9b07dd4…**
  (the banked known-good hash) in the eager serve, the
  graph-on serve, after the image attempt, and after the
  pressure leg — 4/4 identical. Mid12 (256 tok @ 12,110
  prompt): sha256
  7f8dff9807864566e8d6ad5cc1c1c20be286605ab12cf316e60a76aeb3885b08
  in eager, graph-on, and after pressure — 3/3 identical
  (matches F16-148's mid12 hash prefix 7f8dff98…). The
  graph-on serve's 512-token long generation completed
  normally (200, 512 tokens, 23.96 s). No divergence at
  any boundary crossed.
- **Loudness: PASS for the fallback that exists, with a
  visibility limitation (Finding F2).** Every fallback
  taken on the serve was the fenced-forward fallback; its
  cause was printed to the serve log (line above). No
  silent fallback was found anywhere: the graph-on bench
  and both test runs also show zero unexplained behaviour
  (below).
- **No genuine capture failure occurred or could be
  forced (Finding F1).** No hipStreamBeginCapture /
  hipStreamEndCapture / hipGraphInstantiate /
  hipGraphLaunch failure fired on any leg — in-process
  captures succeeded 31/31 attempts, and the serve never
  attempts capture at all. The forcing attempts are
  recorded below at exactly what they were; nothing was
  faked.

## Forcing attempts (roadmap: shape changes, memory pressure)

- **Shape / position churn (serve, graph-on):** short,
  mid12 (12,110-token prompt), and a 512-token generation —
  every decode step a new position/shape. All served 200
  with the identical hashes above; the only graph line in
  the log is the one fenced-fallback line. (On the serve
  path these steps never reach capture — see headline.)
- **Memory pressure (competing allocation under my
  control):** a second full eager instance of the same
  model was loaded on port 18752 while the graph-on serve
  lived — host MemAvailable fell 121,047,100 kB →
  85,964,424 kB with both resident — and it generated 256
  tokens (200, 12.00 s) before the graph-on serve re-ran
  its short + mid12 legs with the pressure instance still
  resident. Result: no additional FALLBACK line, no new
  graph error, hashes identical (graph2 rows). Pressure
  was deliberately kept far from OOM: the resident
  supervisor shares this machine, and pushing GTT to
  exhaustion to break hipGraphInstantiate was not a safe
  forcing method. Recorded as attempted-at-this-level,
  not as proof that extreme pressure cannot fail capture.
- **Image-carrying decode step (the other named loud-
  fallback branch): NOT REACHABLE via HTTP in this serve
  config.** A chat completion with a 1×1 PNG image_url was
  rejected at the API door in 1 ms: HTTP 400
  `model does not support image input` (no mmproj is
  loaded in the F16-145…150 serve config), before any
  decode step existed. Health proof after: short64 hash
  exact. The branch itself is code-proven (executor.cpp)
  and its sibling verify-path leg is test-proven in
  F16-109's graph_spec_test design — but that test
  **skipped here by design (rc=77)**: it requires an MTP
  drafter (GUFO_GEMMA4_MTP_MODEL), and this config has
  none (F16-145: speculative off, no E4B drafter). Its
  tap-forced loud-fallback leg was therefore not exercised
  this slice; stated plainly, not papered over.
- **In-process bench (gufo bench -p 128 -n 256 -r 1):**
  eager tg256 21.66 t/s vs graph-on tg256 20.09 t/s
  (−7.2% — the same sign and rough size as F16-054's
  measured per-step capture cost, −5.2% on its tree; the
  bench driver prints no graph counters, so this is
  filed as consistency, not as counter proof). Zero
  FALLBACK lines in either bench log.

## Findings

- **F1 — capture is unreachable on the HTTP serve path
  (by design).** Serve forwards carry continuation-adapter
  fences; every decode step is a counted eager fallback
  and attempts stay 0. F16-151's "capture fails mid-flight"
  scenario therefore has no serve-path instance today:
  the failure mode the roadmap guards against (a capture
  breaking mid-generation and silently degrading) cannot
  occur on a path that never captures, and the in-process
  path that does capture showed zero failures in 31
  attempts. If a future slice makes serve decode
  fence-free, this slice must be re-run against it.
- **F2 — serve-log telemetry visibility is
  first-occurrence only.** NoteFallback counts every
  fallback event in GraphTelemetry and prints each
  distinct reason once; the counters surface through
  Session::Statistics (asserted by the in-process tests),
  but the HTTP serve log prints no GRAPH_SPEC counter
  lines when speculation is off (0 in serve_graph.log),
  so an operator watching only the serve log sees one
  line for what may be thousands of fallback events and
  no count. The fallback is never silent and its cause
  is always named; the per-event count is simply not on
  the serve surface in this configuration. Filed as a
  telemetry-visibility limitation, not a correctness
  defect.
- **No defect in the gate's terms was found:** no silent
  fallback, no output divergence, no fallback without a
  logged cause.

## Discipline notes

- Resident supervisor pid 3453405 alive and untouched
  before, during, and after (manifest resident_before_ok /
  resident_after / resident_after_tests_b: 3453405).
  Transient Ollama :11437 never touched. Model sha256
  re-verified unchanged at close; MemAvailable restored
  to 120,944,128 kB; ports 18751/18752 free; flock free.
- Harness bug in my own runner, recorded honestly: the
  pressure serve's pid was stored in bash's readonly
  `$PPID` variable, so the runner's kill missed it and
  the pressure instance (pid 1430843) outlived the suite
  by ~2 minutes until I killed it directly and verified
  ports free + MemAvailable restored. No other process
  was affected; the graph-on serve's own kill used a
  sound variable and exited on schedule.
- Evidence on device: manifest151.log, results151.jsonl,
  serve_eager.log, serve_graph.log, serve_pressure.log,
  bench_eager.log, bench_graph.log, graph_decode_test.log,
  graph_spec_test.log (empty — skip), build_tests.log,
  client151.py, run_graph151.sh, run_tests151.sh,
  run_tests151b.sh in ~/src/gufo-f16-bench/graph151/.
  Records-only slice (F16-145…150 pattern): no repo code
  changed, no commit. (The two test binaries were built
  into the soak145 build tree to run its own tests; no
  source was modified.)

**Phase 9: F16-145, F16-146, F16-147, F16-148 banked;
F16-149 executed — gate FAIL on DEFECT F16-149-D1 (fix
crew's slice, parallel); F16-150 banked — GATE PASS.
F16-151 executed — GATE PASS with findings F1/F2 above.
Next per roadmap: F16-152 (speculation fault behaviour).**
