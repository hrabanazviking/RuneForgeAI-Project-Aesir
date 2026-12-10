# F16-155 RECORD — Restart/recovery drills — GATE PASS (20/20 clean recoveries)

**Run:** 2026-12-10 00:20:09–00:32:54 EST (full run,
RESTART155_DONE in the on-device manifest.log; runner pid
1623240, drill rc=0). Verified from disk/device after the run
closed: every number below is computed from
~/src/gufo-f16-bench/restart155/ on purpleraider
(manifest.log, results.jsonl — 20 rows, serve_d00–d20 logs).
A 1-drill smoke run preceded it (00:16:04–00:17:00, clean
1/1, results_smoke.jsonl) — it proved the harness end to end
before the full run; no harness defect was found. Binary
sha256 2891e369… (Ugla main 98097c7c line); model gemma4
E4B F16 GGUF sha256 b1945ca2…, re-verified unchanged in the
manifest at close. GPU leg under the flock (FLOCK_HELD
00:20:09); flock free at verification 00:33 EST. Serve on
:18753 only — that instance alone was kill -9'd.

## Drill design

Each drill: a streaming generation in flight (temperature 0,
seed 1234, ignore_eos; shapes rotating short-prompt/1024 tok
×7, 12k-prompt/512 tok ×7, 24k-prompt/512 tok ×6), then
kill -9 of the serve at a seeded-random point (delays
8.3–23.7 s), port-free check, serve restart, then
post-restart checks: (a) health probe = the F16-145
known-good short prompt, output sha256 must equal
b9b07dd4…; (b) continuation check — deterministic re-issue
of a rotating oracle shape (short_batt ×8, mid12_batt ×4,
deep24_batt128 ×4, deep24_batt ×4; temperature 0, seed 1234,
cache_prompt False, the F16-154 harness pattern) whose
output sha256 must match the uninterrupted oracle exactly.
A drill counts clean only if the generation was in flight
at the kill, the restart succeeded, and both checks passed.

## Continuation machinery — what this build actually has

Investigated before the drills: the serve's continuation
support is the component cache (`docs/extension-api.md`:
"Test each component by restoring it and comparing byte for
byte with an uninterrupted run"), exposed at serve time as
`--cache-disk <DIR>` — "Opt-in restart-safe continuation
cache directory". The drills ran with it enabled
(cache-disk/ in the bench dir). Evidence it worked as
designed: loader lines in every restart log carry
`disk_cache=enabled` with disk_capacity_bytes=8589934592;
checkpoints were published during generation
(`event=published … payload_bytes=10578844`); the on-disk
cache grew to 7.1 GB across the 20 kills and every restart
came up on the same directory — including its LOCK file,
which no SIGKILL ever wedged. Honest limit: the oracle
re-issues deliberately used cache_prompt=False (the proven
F16-154 determinism pattern), so post-restart requests ran
as cache misses and continuation correctness is proven by
byte-exact deterministic re-issue against the uninterrupted
oracles — the extension-api's own acceptance test — not by
cache-restore hits.

## Gate verdict (roadmap: 20/20 clean recoveries or the
failure mode is named and fixed) — PASS, 20/20 clean

- **All 20 drills clean.** Every generation was in flight
  at its kill (stream chunks already received: 0–507; the
  three 0-chunk drills — 9, 12, 18, all 24k shapes killed
  at 8.3–11.1 s — were still in the 24k prefill, request in
  flight, none had completed), every restart came ready in
  2.0 s (the harness's 2 s poll granularity; initial cold
  start was 8.0 s), every post-restart health probe hashed
  exactly b9b07dd4…, and every continuation/oracle re-issue
  matched its oracle hash exactly (20/20).
- **Post-restart fidelity:** health decode held
  21.49–21.63 t/s across all 20 restarts (baseline before
  drill 1: 21.57 t/s) — no degradation trend over the kill
  series. Oracle re-issue walls post-restart: short_batt
  3.0–3.1 s, mid12_batt 17.2–17.3 s, deep24_batt128
  17.4–17.7 s, deep24_batt 36.5–36.6 s.
- No failure mode occurred, so no defect is named and no
  fix was needed; no repo code changed.

## Discipline notes

- Resident supervisor pid 3453405 alive and untouched
  before, during, and after (manifest resident_after:
  3453405; re-verified 00:33, etime 6d22h34m). Transient
  Ollama :11437 never touched. Only the bench serve on
  :18753 was killed, always with -9, always its own pid.
- MemAvailable at close 120,923,188 kB — fully restored;
  up 25d4h34m; port :18753 released; flock free; no stray
  serve processes.
- Cosmetic note, recorded plainly: drill155.py logs each
  manifest line twice (its own manifest append plus the
  wrapper's stdout redirect into the same file). Content is
  identical in both copies; results.jsonl is single-written
  and is the authoritative per-drill record.
- Evidence on device: manifest.log, results.jsonl (20
  rows), results_smoke.jsonl, serve_d00_initial.log +
  serve_d01–d20_restart.log, cache-disk/ (7.1 GB),
  drill155.py, run_restart155.sh in
  ~/src/gufo-f16-bench/restart155/. Records-only slice
  (F16-145…154 pattern): no repo code changed, no commit.

**Phase 9: F16-145–155 banked. Next per roadmap: F16-156
(error-message quality pass).**
