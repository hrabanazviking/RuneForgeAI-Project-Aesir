# F16-047 RECORD — F16 GEMV census-to-kernel map

**Slice:** F16-047 (Phase 3 opener). **Date:** 2026-12-02.
**Deliverable:** GEMV_MAP.md in this folder. **Fidelity:**
measurement only — no code changes, no branch, no pushes.

## What was done

1. Read the campaign record first: CAMPAIGN_STATE.md (Phases 0–2
   outcomes; Phase 2 closed except the F16-045 gate, which this
   slice does not touch), CENSUS_F16_DECODE.md (F16-005),
   BASELINES.md (242.2 GB/s pure-READ roofline = the denominator),
   PLE_COST.md (F16-033), and the roadmap's Phase 3 list
   (F16-047…066) + KNOWLEDGE K1–K3, K8.
2. Verified live on purpleraider before running: resident
   supervisor pid 3666125 alive; MemAvailable 121,138,672 kB;
   up 17 days; GPU flock free; crossed-build binary present with
   sha256 c839c400… exactly as briefed — it ran all legs, no
   alternative needed.
3. Ran, under the flock, on the real E4B F16 rung (sha256
   b1945ca2… re-verified in the run's state.txt): unprofiled
   tg256 benches @ d0/d2048 and nix-rocprofv3 kernel traces of
   the same benches. Traces proven non-empty (155,864 / 157,064
   dispatches).
4. Aggregated with sequence attribution in Dispatch_Id order
   (agg.py): HalfGemv grid = N; the three N=2560 consumers
   separate by executor order within the layer. Validation:
   every per-layer consumer counts exactly 10,710 dispatches
   (42×255), zero unclassified, zero anomalies, at both depths.
   A first pass sorted on rocprof start timestamps produced
   scrambled attribution (streams interleave) and was discarded
   — Dispatch_Id is the launch order; that lesson is recorded
   in GEMV_MAP.md §header and in agg.py's comments-by-construction.

## Headline results (full table in GEMV_MAP.md)

- HalfGemv = 90.13% of decode kernel time @ d0 (88.19% @ d2048);
  blended achieved 210.9 GB/s = 87.1% of the 242.2 roofline.
- Worst three by % of roofline: **ple_proj 19.1%** (46.3 GB/s,
  2560×256 — the only kernel under the 50% gate), ple_inp_gate
  56.8% (137.6 GB/s), fused QKV 83.1% (201.2 GB/s).
- ffn_down is the map's ceiling case: 238.2 GB/s, 98.3% of the
  pure-read roofline. lm_head: 6.37 ms/token, 13.04% of decode,
  87.0% of roofline.
- GEMV is depth-flat d0→d2048; attention's share grows
  4.52% → 6.43% (Phase 4's slope).

## Gate verdict

**PASS.** GEMV_MAP.md files per-kernel shape set, dispatch
name, time share, achieved GB/s and % of roofline at d0 and
d2048 on the real F16 path; the one kernel under 50%
(ple_proj) is named as a slice candidate mapped to F16-048
(short-K specialization) and the F16-050 fusion family, exactly
as F16-033 pre-named it — now quantified on the crossed build.

## Rails

Resident pid 3666125 verified alive before and after, never
touched; F16-045 not approached; one flock-held GPU session;
MemAvailable ~115–121 GiB throughout; no services, no Docker,
no code changes. Evidence: ~/src/gufo-f16-bench/gemv-map/ on
purpleraider (run.sh, state.txt, bench logs, both traces,
agg.py/agg.txt/agg_result.json, agg_sub.py/agg_sub.txt).
