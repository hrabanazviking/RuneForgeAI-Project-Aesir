# F16-127 — Memory regression battery (Phase 7)

Phase 7 measured the engine's memory behaviour slice by slice. This
slice turns those measurements into standing battery checks so a
future change that leaks footprint, breaks GTT admission, or makes
churn non-deterministic fails the battery instead of being
rediscovered by hand.

## The checks (tools/memory_regression.py, driven by tools/memory_churn.py via tools/run_memory_regression.sh)

- **Footprint (F16-125):** idle used memory (MemTotal − MemAvailable)
  after churn must not grow beyond the +2% gate — the gate catches
  retention (leak/fragmentation); a decrease is freed memory and
  never retention (F16-125's own PASS row was −1.63%, and the first
  F16-127 run read −2.15% with idle GTT byte-identical, a host-side
  freeing, so the check is growth-only by design); idle GTT used
  does not grow beyond max(2% of baseline, 64 MiB); per-cycle idle
  GTT (last-half mean vs first-half mean) shows no upward drift
  beyond the same allowance. The 64 MiB floor exists because the
  idle GTT baseline is ~90 MB of resident descriptors — a pure
  percentage would be a few MB of jitter — while 64 MiB is ~0.4% of
  one E4B F16 load's GTT delta (16,781,815,808 B, F16-117), far
  below any real weights/KV/arena leak.
- **Admission (F16-117):** a load under `GUFO_GTT_BUDGET_BYTES=1e9`
  must be refused (non-zero exit) with the named, sized `GTT budget
  exceeded` error naming the model, before allocation; the same E4B
  F16 fixture in-budget must load and generate (tg32 row present).
- **Churn (F16-125):** every fresh-process cycle exits 0 with a tg32
  row; the serve leg answers every request with zero errors and
  exactly one distinct greedy output per request kind, and its GTT
  growth across the requests stays within +2% of the after-load
  value (F16-125 measured +0.053% one-time first-use growth).

## Battery scale — the reduction, stated honestly

F16-125's full endurance was 210 fresh-process cycles (42 per rung
× 5 supported rungs) plus 60 mixed serve requests. That is an
endurance run, not a battery leg. The battery runs **10 cycles
(2 per rung) + 12 serve requests (4 per kind)** — every rung and
every request kind is still exercised, footprint return and drift
are still measured against the same ±2% gate, and the leg completes
in a few minutes of flock-held GPU time. The full-scale verdict
(210/210 cycles, used memory −1.63%, serve GTT +0.053%) is
F16-125's record; this battery proves the same properties hold on
the current tree, at battery scale.

## Discipline

- The runner self-flocks on the campaign GPU flock and exports
  `GUFO_GPU_FLOCK_HELD=1` once held (F16-082 lesson), so nested
  battery runs cannot deadlock.
- Footprint gates are byte counts, not timings, so no contention
  withholding applies; a resident supervisor that dies mid-run
  fails the check outright.
- `gemma4.memory_regression_logic` (ctest, cpu label) runs the
  checker's self-test: synthetic degraded inputs (footprint growth,
  GTT drift, admitted over-budget load, unnamed refusal, churn
  errors, non-deterministic outputs, serve GTT growth) must all
  FAIL, and the clean synthetic case must PASS.
- No control-pair timing legs are added, so the F16-120–124
  power-transition control defect cannot re-enter through this rig.
