# F16-147 RECORD — 24-hour endurance run — GATE PASS

**Closed:** 2026-12-09 17:28:27 EST (ENDURANCE147_DONE in the
on-device manifest.log). Launch record: F16-147_LAUNCH_RECORD.md.
Keeper-verified from disk/device at the 17:32 EST tick — every
number below recomputed from
~/src/gufo-f16-bench/endurance147/telemetry.jsonl on purpleraider,
not from the runner's own summary.

## Gate verdict (roadmap: no drift, no tg decay beyond noise, no
error growth; full telemetry banked; hourly oracle in band)

- **24/24 hourly cycles completed** (hours 0–23), 168 legs in
  results.jsonl, every leg rc=0 in manifest.log.
- **Errors: 0 cumulative across all 24 cycles**; client_err.log
  is 0 bytes.
- **Oracle: oracle_marker_pass true on all 24 lines.**
- **Fidelity: band_match true on all 24 lines** for
  short/mid12/deep24/deep49 (byte-identical to the F16-145/146
  banked hashes throughout).
- **tg stability (h0 → h23):** short 35.43 → 35.42; mid12
  53.41 → 53.31; deep24 51.96 → 51.91; deep49 47.33 → 47.27;
  oracle49 33.02 → 32.99; ctl_short 76.51 → 76.76; ctl_mid12
  87.29 → 87.13 t/s. No downward trend.
- **One transient dip, recorded plainly:** hour 14
  (2026-12-09T08:29:35-0500) mid12 11.31 and deep24 21.45 t/s,
  with short/deep49/oracle/control classes near normal and
  band_match still true; hour 15 onward fully back in band.
  A single-cycle contention artifact, not decay — no other
  hour shows it.
- **Footprint: no drift.** PLE-instance RSS across 24 cycles:
  min 391,256 / max 392,840 kB (h0 391,680, h23 391,628 kB).
- **Resident supervisor pid 3453405 alive and untouched at
  close** (etime 6-15:33 at the closing tick); GPU flock
  released after ENDURANCE147_DONE (fuser: free).
- Telemetry banked on device: telemetry.jsonl (24 lines),
  results.jsonl (168 legs), manifest.log, drift.tsv, raw/ +
  per-hour serve logs in ~/src/gufo-f16-bench/endurance147/.
  Records-only slice (F16-145/146 pattern): no repo code, no
  commit — the endurance worktree ~/src/gufo-f16-endurance147
  stands clean at Ugla main 98097c7c.

**Phase 9: F16-145, F16-146, F16-147 banked. Next: F16-148
(memory-leak hunt).**
