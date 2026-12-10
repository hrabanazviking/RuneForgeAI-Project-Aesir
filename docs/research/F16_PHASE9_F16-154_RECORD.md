# F16-154 RECORD — Concurrent-abuse soak — GATE PASS (8 clients, 2 h, 592/592 oracle checks, 0 contamination)

**Run:** 2026-12-09 22:10:27–2026-12-10 00:12:13 EST (real run,
dur_s=7200; ABUSE154_DONE in the on-device manifest.log).
Keeper-verified from disk/device after the run closed: every
number below is computed from ~/src/gufo-f16-bench/abuse154/
on purpleraider (manifest.log, results_c0–c7.jsonl — 715 rows
total, serve.log — 808 completed requests). Two earlier smoke
runs are in the same manifest: smoke 1 failed at client start
(prompt_12k.txt filename bug in client154.py, fixed before
smoke 2), smoke 2 (300 s) passed clean — the bug was in the
harness, not the engine, and is recorded here plainly.
Binary sha256 2891e369… (Ugla main 98097c7c line); model
gemma4 E4B F16 GGUF sha256 b1945ca2…, re-verified unchanged
in the manifest at close. GPU leg under the flock
(FLOCK_HELD 22:10:27, runner pid 1597885); flock free at
keeper check 00:13 EST. Serve on :18753 (pid 1597918),
client pid 1597972 — both exited cleanly (client rc=0,
serve shutdown signal 15 at 00:12:05 after health_end).

## Gate verdict (roadmap: no cross-client contamination —
each client's outputs oracle-checked; latency table filed;
fidelity per-client A-111) — PASS

- **592 oracle rows, 592 ok, all HTTP 200.** Every per-client
  correctness sample hash-matched its oracle exactly:
  short_batt 139, short_nat 90, mid12_batt 99, mid12_nat 88,
  deep24_batt 44, deep24_batt128 88, deep24_nat 44.
  **CONTAMINATION_EVENTS 0**; no contamination.log file was
  ever created (the client writes it on the first failed
  oracle check — none occurred).
- **Health probe identical at both ends:** health sha256
  b9b07dd4… (the F16-145 known-good hash) at start and end;
  health_tps 21.64 → 21.49 (−0.7%, inside noise).
- **Abuse surface (115 abuse rows from clients c6/c7):**
  malformed ×10 kinds (not_json, empty_body, json_array,
  json_number, prompt_wrong_type, empty_prompt,
  missing_prompt, garbage_bytes, max_tokens_negative —
  each 400 ×6; unknown_model 404 ×6); oversized_prompt
  400 ×11; disconnect_midstream ×13 and abrupt_rst_kill
  ×12 (serve survived all, oracle rows after each kept
  passing); flood_burst ×12 (120 sub-requests, 113×200 —
  the last c7 burst was cut at 1/8 by run end, not by a
  failure). context_overflow (31k prompt + 8192 max_tokens)
  returned 200 ×7 — the serve admitted and completed it
  within its context handling rather than refusing; recorded
  as observed behaviour, not a gate item for this slice.

## Latency table (oracle rows, wall_s under full 8-client load)

| Oracle shape | n | Mean | Median | Min | Max |
|---|---|---|---|---|---|
| short_batt | 139 | 78.7 | 78.7 | 6.1 | 116.4 |
| short_nat | 90 | 84.8 | 80.8 | 3.1 | 132.4 |
| mid12_batt | 99 | 94.5 | 92.9 | 20.3 | 132.3 |
| mid12_nat | 88 | 68.3 | 68.8 | 15.3 | 88.9 |
| deep24_batt | 44 | 94.5 | 99.8 | 80.8 | 119.9 |
| deep24_batt128 | 88 | 85.8 | 79.5 | 74.3 | 113.4 |
| deep24_nat | 44 | 63.1 | 61.9 | 40.5 | 77.5 |

Per-client oracle medians cluster tightly (c0 80.8, c1 73.0,
c2 71.8, c3 73.0, c4 80.8, c5 78.7, c6 79.8, c7 81.7 s) —
no client was starved or favoured; the wall times are queue
time under the serial-c1 plan at 8-way concurrency, with
decode holding ~20.9–21.5 t/s in the serve log throughout.

## Discipline notes

- Resident supervisor pid 3453405 alive and untouched
  before, during, and after (manifest resident_after:
  3453405; keeper re-verified 00:13, etime 6d22h13m).
  Transient Ollama :11437 never touched.
- MemAvailable at close 121,012,604 kB (manifest) — fully
  restored; keeper check 00:13: 121,015,112 kB, load falling
  (0.50/1.01/1.10), up 25d4h13m. Port :18753 released; no
  stray serve/client processes.
- Evidence on device: manifest.log, results_c0–c7.jsonl
  (715 rows), serve.log, client154.py, health154.py,
  run_abuse154.sh, watcher154.sh in
  ~/src/gufo-f16-bench/abuse154/. Records-only slice
  (F16-145…153 pattern): no repo code changed, no commit.

**Phase 9: F16-145–154 banked. Next per roadmap: F16-155
(restart/recovery drills — kill -9 the serve mid-generation
×20, post-restart health + continuation checks).**
