# F16-147 LAUNCH RECORD — 24 h mixed-load endurance (LAUNCH ONLY)

**Launched:** 2026-12-08 18:24:30 EST, purpleraider (homelink-775910).
**Status: RUNNING** — this record covers the launch only; the gate
verdict belongs to the closing tick after the 24 h run completes.
**Expected end:** 2026-12-09 ~18:24:49 EST (start_epoch + 86400 in
the on-device manifest.log).

## Live state verified before launch

- Resident supervisor pid **3453405** alive (etime 5-16:25:02 at
  launch check), never touched; re-verified alive and unchanged
  after launch (etime 5-16:29:44).
- MemAvailable 121,096,896 kB at launch; 121,112,456 kB after the
  hour-0 cycle completed (dips to ~92–103 GB only while a side
  instance is resident, as in F16-145/146).
- GPU flock ~/src/.gufo-sr-gpu.lock free before launch; held by
  the runner for the whole run afterwards (fuser: runner pid).
- Ugla main ls-remote (remote `fork`) = 98097c7c605b0b6148cfdf7fded519ed42e6f689.
  Machine up 23 d 22 h (not just-booted). Transient Ollama on
  :11437 never touched.

## The run

- **Runner pid 1145073** (setsid session leader; plain detached
  process via `setsid nohup bash run_endurance147.sh` — NOT a
  service, NOT a timer, NOT systemd). It holds the GPU flock on
  fd 9 for the full 24 h.
- **Bench dir:** ~/src/gufo-f16-bench/endurance147/ on purpleraider —
  run_endurance147.sh (sha256 11c4f488…), client147.py (368ca1e6…),
  telemetry147.py (6f445a75…), manifest.log, results.jsonl,
  drift.tsv, serve_ple_h<N>.log / serve_ctl_h<N>.log, raw/.
- **Telemetry path:** ~/src/gufo-f16-bench/endurance147/telemetry.jsonl
  — one JSON line per hourly cycle: timestamp, hour_index, legs,
  tg decode t/s per class, RSS kB, MemAvailable kB, errors this
  cycle + cumulative, oracle_marker_pass, band_match per class.
- **Binary:** the F16-145/146 build, ~/src/gufo-f16-soak145/build-gpu/gufo,
  sha256 2891e36938345e8b8d0d75c8bf3217253e4dc0e684a074a3e0cee8385c511fc8
  (Ugla main 98097c7c, byte-identical to the soaked binary).
- **Side instance only:** port **18747**, host 127.0.0.1,
  GUFO_KV_CACHE_TYPE=f16, --cache-ram-bytes off. The instance is
  started fresh for each fixture phase of each hourly cycle and
  killed afterwards; the port is verified free between phases.
- **Speculation ON:** `--speculative lookup` (prompt-lookup) on
  both fixtures — serve logs confirm `speculative=lookup`.
  Lookup was chosen over MTP because F16-106 proved it
  bit-exact vs AR decode, so the F16-145/146 banked hashes remain
  the valid fidelity band; MTP carries the known near-tie
  divergence (F16-105/112) that would pollute a drift gate.
- **Worktree:** ~/src/gufo-f16-endurance147 at 98097c7c, branch
  yrsa/f16-147-endurance, clean. **Records-only launch** (the
  F16-145/146 pattern): the harness lives only in the bench dir,
  no code was added to the repo, nothing committed or pushed.

## Load cycle design (repeats every hour, hours 0–23)

PLE phase (E4B F16 ladder rung, sha256 b1945ca2…, context 65536):
short (prompt_short, 64 tok) → mid12 (12,110 prompt tok, 256) →
deep24 (24,221 prompt tok, 512) → deep49 (49,362 prompt tok, 512)
→ oracle49 (49,362 prompt tok, 128; natural-door answer must
contain Record 7's marker HARROW-1007).
Non-PLE control phase (gemma-4-26B-A4B-it-heretic.Q8_0.gguf,
sha256 1f2e89b8…, context 32768): ctl_short (64) → ctl_mid12 (256).
Greedy, seed 1234, both doors per leg (natural chat + battery
completions with ignore_eos, as in F16-145/146). Each cycle's
legs take ~4 min; the runner then sleeps to the next hour mark.

## First evidence on disk (hour-0 cycle, verified this tick)

- manifest.log: FLOCK_HELD 18:24:30, cycle 0 start 18:24:49,
  PLE ready pid 1145152, all 5 PLE legs rc=0, control ready
  pid 1145820, both control legs rc=0, telemetry written 18:28:27.
- telemetry.jsonl line 0: tg short 35.43 / mid12 53.41 /
  deep24 51.96 / deep49 47.33 / oracle49 33.02 / ctl_short 76.51 /
  ctl_mid12 87.29 t/s (lookup-accelerated vs the ~19–21 t/s AR
  soak rates, as expected on the repetition-rich survey archive —
  F16-106's lookup class), RSS 391,680 kB, **errors 0**,
  **oracle_marker_pass true**, **band_match all true** (short
  b9b07dd4…, mid12 7f8dff98…, deep24 e7bf00b3…, deep49
  e92103e2… — byte-identical to F16-145/146).
- After the cycle: runner alive and sleeping to hour 1
  (~19:24 EST), flock still held, resident unchanged.

## How the closing tick should judge the gate

Roadmap gate: no drift, no tg decay beyond noise, no error
growth; full telemetry log banked; hourly oracle spot-checks
inside the band. Concretely, from telemetry.jsonl (24 lines
expected, hours 0–23) + results.jsonl + manifest.log
(ENDURANCE147_DONE):
- errors_cumulative stays 0 (or does not grow beyond isolated,
  explained entries in client_err.log);
- oracle_marker_pass true on every line; band_match true on
  every line for short/mid12/deep24/deep49;
- per-class tg across hours shows no downward trend beyond
  noise vs the hour-0 values above; RSS/MemAvailable show no
  monotonic drift after warm-up;
- resident pid 3453405 still alive and untouched at close;
  flock released after ENDURANCE147_DONE.
If the runner dies early, manifest.log + the last telemetry
line state exactly how far it got — record that honestly as
the slice result rather than relaunching silently.
