# F16-148 RECORD — Memory-leak hunt — GATE PASS

**Closed:** 2026-12-09 18:45:17 EST (LEAK148_DONE in the
on-device manifest.log). Worker-verified from disk/device —
every number below recomputed from
~/src/gufo-f16-bench/leak148/samples_main.csv (19,090 sampler
rows) and results.jsonl (1,069 lines) on purpleraider, not from
the runner's own summary. Binary sha256 2891e369… (the
F16-145/146/147 binary); model gemma4 E4B F16 GGUF sha256
b1945ca2….

## Gate verdict (roadmap: footprint plateaus; any unbounded
growth is a bug-law fix)

- **Errors: 0 across all 1,069 requests** (P: 3 process
  create/destroy cycles × 3 prompts; A: 1,000 short cycles on
  one long-lived instance; B: 40 × mid12; A2: 20 short cycles
  after B). Every phase's client rc=0 in manifest.log.
- **Process create/destroy (Phase P): footprint returns in
  full.** After each of the 3 kills, host GTT returned to
  exactly the pre-run baseline 91,152,384 B and VRAM to
  3,013,550,080 B; per-cycle serve RSS 387,748 / 387,516 /
  387,776 kB — no cycle-over-cycle growth.
- **Long-serve RSS plateaus (Phase A, 1,000 cycles, sampler at
  5 Hz):** RSS 387,076 → 388,500 kB over the whole main-instance
  life (A + B + A2). First-third mean 387,605 kB, mid-third
  mean 387,611 kB (flat), last-third mean 388,134 kB; total
  drift +1,424 kB (+0.37%), bounded, with VmHWM constant at
  547,216 kB throughout. Least-squares slope +0.045 kB/sample
  is the single late step, not a per-cycle climb — no unbounded
  growth, no per-request leak signature.
- **GTT plateaus:** in-instance GTT 17,647,620,096 → peak
  17,650,094,080 B (max drift +2.26 MiB over baseline load,
  inside the first third), last sample 17,647,996,928 B;
  least-squares slope over the run is negative (−65 B/sample).
  Threads constant 9; file descriptors 13–14 the whole run.
- **Host MemAvailable stable during serve** (102,518,076 –
  102,623,932 kB across all samples; the ~17.5 GB step down
  from the ~120 GB idle baseline is the model's own GTT
  allocation) and restored after the final kill:
  120,103,468 kB at +5 s, 120,110,896 kB at +20 s.
- **Fidelity: output hashes byte-stable in every phase.**
  Short-prompt hash b9b07dd4… on all 1,029 short requests
  (P0/P1/P2/A/A2 — identical across process restarts); mid12
  hash 7f8dff98… on all 40 B requests.
- **Decode speed stable:** Phase A t/s in ten 100-cycle blocks:
  21.50, 21.49, 21.48, 21.48, 21.48, 21.49, 21.48, 21.49,
  21.49, 21.49 (overall min 21.44 / max 21.62, mean 21.49);
  B steady at 20.85 (20.83–20.87); A2 back at 21.49 — no decay
  after 1,000 cycles or after the mid12 phase.
- **Anomaly, recorded plainly:** after the final kill, host
  GTT settled at 89,055,232 B — exactly 2,097,152 B (2.0 MiB)
  BELOW the 91,152,384 B pre-run baseline, while VRAM returned
  to exactly baseline (3,013,550,080 B). A negative delta
  cannot be Gufo retention (nothing of Gufo's remained
  allocated); it is consistent with a transient 2 MiB non-Gufo
  GTT allocation that was present at the baseline reading and
  released during the ~65-minute run. Recorded as observed;
  it does not affect the gate — retention after kill is zero
  by construction of the sign.
- **Resident supervisor pid 3453405 alive and untouched**
  before and after (manifest resident_before_ok /
  resident_after: 3453405); GPU flock held by the runner for
  the run and released at LEAK148_DONE.
- Telemetry banked on device: manifest.log, results.jsonl
  (1,069 lines), samples_main.csv (19,090 data rows),
  serve_main.log + serve_p0/p1/p2.log, client148.py,
  sampler148.py, run_leak148.sh in
  ~/src/gufo-f16-bench/leak148/. Records-only slice
  (F16-145/146/147 pattern): no repo code, no commit.

**Phase 9: F16-145, F16-146, F16-147, F16-148 banked. Next:
F16-149 (failure injection: corrupt artifacts).**
