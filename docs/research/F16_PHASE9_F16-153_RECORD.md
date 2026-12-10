# F16-153 RECORD — Thermal/power endurance — GATE PASS (2 h max-load run, throttle curve filed, zero tg decay — no sustained-performance note required)

**Run:** 2026-12-09 19:40:00–21:40:47 EST (THERMAL153_DONE in the
on-device manifest.log). Keeper-verified from disk/device after
the run closed: every number below is computed from
~/src/gufo-f16-bench/thermal153/ on purpleraider
(manifest.log, results.jsonl — 301 cycles, telemetry.csv —
723 samples, serve.log, tg_now.txt). Binary sha256 2891e369…
(the F16-145…152 binary, Ugla main 98097c7c); model gemma4
E4B F16 GGUF sha256 b1945ca2…, re-verified unchanged in the
manifest at close. GPU leg under the flock (FLOCK_HELD
19:40:00, runner pid 1569521); flock free at keeper check
21:43 EST. Serve on :18753 (pid 1570155), client pid 1570210,
sampler pid 1570208 — all exited cleanly at run end.

## Gate verdict (roadmap: the throttle curve is filed; if tg
decays >15%, a sustained-performance note goes into the
serving guidance) — PASS, no decay

- **301 cycles completed, 0 errors.** Every cycle: 35 prompt
  tokens → 512 completion tokens, finish=length, HTTP 200.
- **Output determinism:** all 301 cycles carry ONE output
  sha256 (98a780518657…) — no thermal-time drift in output.
- **Health probe identical at both ends:** health sha256
  b9b07dd4… and health_tps 21.53 at start (19:40:12) and at
  end (21:40:39) — the F16-145 known-good hash, unchanged
  after 2 h at full load.
- **tg curve (the throttle test):** per-cycle decode_tps
  first-5 mean **21.432 t/s**, last-5 mean **21.450 t/s**
  (+0.08%); whole-run min 21.40, max 21.59. tg_now telemetry:
  plateau 21.41–21.43 throughout. **Decay ≈ 0% — far inside
  the 15% gate. No sustained-performance note is owed.**

## Throttle curve (telemetry.csv, 723 samples over 2 h)

| Channel | First | Min | Mean | Max | Last |
|---|---|---|---|---|---|
| temp_edge_c | 61.0 | 61.0 | 72.5 | **75.0** | 73.0 |
| tctl_c | 68.25 | 67.6 | 72.8 | **74.5** | 73.75 |
| sclk_mhz | 2770 | 2733 | 2808.7 | 2852 | 2797 |
| ppt_w | 80.6 | 69.9 | 70.0 | 80.6 | 70.0 |
| gpu_busy_pct | 94 | 94 | 99.99 | 100 | 100 |

Reading: the GPU reaches a thermal plateau at ~73–75 °C
edge / ~74.5 °C tctl within the first minutes and holds it
for the full 2 h; core clock holds ~2.81 GHz mean with no
downward trend (first 2770 → last 2797 MHz); package power
settles ~70 W after an 80.6 W opening sample. There is no
throttle slope to file beyond this plateau: on this machine,
sustained F16 decode at this shape is thermally stable at
full speed indefinitely within the measured window.

## Discipline notes

- Resident supervisor pid 3453405 alive and untouched
  before, during, and after (manifest resident_after:
  3453405; keeper re-verified 21:43, etime 6d19h43m).
  Transient Ollama :11437 never touched.
- MemAvailable at close 120,875,388 kB (manifest) — fully
  restored; keeper check 21:43: 120,881,088 kB, load falling
  (0.28/0.80/0.99), up 25d1h43m. Port :18753 released; no
  stray serve/client/sampler processes.
- Evidence on device: manifest.log, results.jsonl (301
  rows), telemetry.csv (723 samples), serve.log,
  tg_now.txt, client153.py, sampler153.py, health153.py,
  run_thermal153.sh in ~/src/gufo-f16-bench/thermal153/.
  Records-only slice (F16-145…152 pattern): no repo code
  changed, no commit.

**Phase 9: F16-145–148, F16-150–152 banked; F16-149 GATE
FAIL stands on DEFECT F16-149-D1 (fix written, uncommitted
in ~/src/gufo-f16-d1fix — finisher dispatched by the keeper
this tick, its solo re-run now unblocked by this run's
close). F16-153 executed — GATE PASS (throttle curve filed
above; tg decay ≈ 0%, no serving-guidance note owed).
Next per roadmap: F16-154 (concurrent-abuse soak), after
the D1 finisher banks or in parallel as flock allows.**
