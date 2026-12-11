# F16 evidence in Aesir — index (F16-179 harvest, 2026-12-11)

The Gufo F16 speed + robustness campaign (built as **Ugla**,
`hrabanazviking/RuneForgeAI-Ugla`) banks its evidence into this
repo's `docs/research/` on per-phase `yrsa/` branches, one
curated set per phase, `F16_PHASE<N>_` prefixed. Aesir main is
never touched by the harvest; the Aesir build stays PAUSED
(127/216). This index is the cross-link for the whole set.
It was created by hand in F16-179: no pre-existing research
index file exists in this repo (verified from the trees of
Aesir main and of the campaign pin `bf17778e`), and no prior
harvest edited one — every prior phase record states
"No README touched".

## Phase 11 — this branch (`yrsa/f16-179-aesir-harvest`)

| File | What it is |
|---|---|
| `F16_PHASE11_VERIFICATION.md` | F16-177: independent re-verification of FINAL_TABLE — 41/41 headline decode cells within ±3%, PLE categorical headline reproduced |
| `F16_PHASE11_F16-177_RECORD.md` | F16-177 slice record |
| `F16_PHASE11_CLAIM_AUDIT.md` | F16-178: claim-by-claim audit — 206 claims, 166 traced / 40 traced-with-note / 0 untraced |
| `F16_PHASE11_F16-178_RECORD.md` | F16-178 slice record (incl. the log-absence finding: bench trees `baseline/`, `raw/`, `census-f16-009/`, `rig/`, `spec101/`, `parity/` are gone from purpleraider; re-measurement, not recovery, is the only road back) |
| `F16_PHASE11_FINAL_TABLE.md` | FINAL_TABLE.md as annotated by F16-178 (supersedes the F16_PHASE10_ copy) |
| `F16_PHASE11_F16-176_RECORD.md` | F16-176: Phase 10 close-out record (not in the Phase 10 set, by that slice's own pattern) |
| `F16_PHASE11_F16-045R_RECORD.md` | F16-045R: resident redeploy execution record (resident on Ugla main ac806793, supervisor pid 3207193) |

## Earlier phases (one branch each, same folder)

| Phase | Branch | Headline evidence |
|---|---|---|
| 0 | `yrsa/f16-phase0-evidence` @ 643ee53b | baselines, decode/prefill censuses, `F16_PHASE0_PRECISION_BOUNDS_GPU.md` (the bounds) |
| 1 | `yrsa/f16-phase1-evidence` @ 12d582e1 | the PLE implementation record: `F16_PHASE1_PLE_CENSUS.md`, `F16_PHASE1_PLE_SPEC.md`, `F16_PHASE1_PLE_COST.md`, `F16_PHASE1_ITEM11_ANSWER.md` (the item-11 verdict) |
| 2 | `yrsa/f16-phase2-evidence` @ 4cf3fe6e | crossing decision, parity, port audit, redeploy runbook |
| 3 | `yrsa/f16-phase3-evidence` @ c7fb5d00 | roofline, GEMV map, launch census, decode/prefill deltas |
| 4 | `yrsa/f16-phase4-evidence` @ a4297340 | attention delta, F16-071 HD512 record, sliding audit |
| 5 | `yrsa/f16-phase5-evidence` @ cb72cb5d | prefill shapes, dispatch rules, vision-door records |
| 6 | `yrsa/f16-phase6-evidence` @ ea32b625 | speculation baseline/delta, depth curve, draft length |
| 7 | `yrsa/f16-phase7-evidence` @ 771c9705 | memory: UMA census, KV placement, GTT budget, PLE mmap |
| 8 | `yrsa/f16-phase8-evidence` @ 2ebfe243 | numerics verdicts: `F16_PHASE8_PRECISION_BOUNDS_GPU.md`, `F16_PHASE8_QK_HARDENING.md` (the Gemma QK filing), determinism, coherence grading |
| 9 | `yrsa/f16-phase9-evidence` @ becd6034 | robustness verdict `F16_PHASE9_ROBUSTNESS.md` + slice records 145–164 |
| 10 | `yrsa/f16-phase10-evidence` @ 261cf574 | serve-path records 165–175, `F16_PHASE10_FINAL_TABLE.md`, `F16_PHASE10_SERVING_GUIDANCE_F16.md` |

Campaign folder of record (VM): `~/workspace/your_files/gufo-f16-speed-robustness/`
(F16-179_RECORD.md carries this harvest's sha256 table and
verification lines).
