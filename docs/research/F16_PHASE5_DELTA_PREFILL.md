# DELTA_PREFILL.md — F16-099 interim prefill verdict

**Slice:** F16-099 (Phase 5): the F16-012 baseline table's prefill
rows re-issued (pp512/2048/4096/16384 per fixture + a
TFLOPS-vs-yardstick column) on the integrated Ugla main.
**Tree/binary:** Ugla main @ `026964ac6f6eff4f8c0a1c9b9cdf5cb536c82183`
(worktree `~/src/gufo-f16-p5-099`, branch
`yrsa/f16-099-interim-prefill-verdict`), binary sha256
`96199c8018465c01685f6b55df4a36c1185ead8d1f4e27e7a4fc9685a8c4f3fe`
(build_exit=0). **Machine:** purpleraider (ROG Flow Z13, gfx1151).
**Run:** 2026-12-05 13:02–13:38 EST, `~/src/gufo-f16-bench/prefill99/`
(`run99.py`, `SESSION_DONE` in `state.txt`), one GPU job at a time
under `flock ~/src/.gufo-sr-gpu.lock`; resident Gufo supervisor pid
**3453405** recorded before/after in `state.txt` and re-verified
alive by the write-up finisher before and after this write-up.
**Baseline judged against:** BASELINE_TABLE.md §3 (F16-012,
verify/P0 binaries @ `1266de51`/`d575e026`). This run's binary is
the phase tree, so the delta is phase-tree vs baseline-tree — the
interim verdict the roadmap asks for (contrast F16-065, where the
llama/qwen3 legs were baseline-binary control re-runs).

**Protocol:** bench prompt stream, `-n 1 -d 0`, warm. Qwen3-driver
(Zen) rows: one invocation, `-r 3` bench mean ± spread (F32 `-r 1`).
Llama-driver rows (SmolLM2, Ministral): median of 3 single
invocations at pp512/2048/4096; pp16384 single invocation (reps 1).

## 1. Parser defect found in the run's own harness (house law 5)

`results.json` carries `pp_tps: null` for **all 24 Zen cells**:
`run99.py`'s `ppval()` regex expects `pp<L> |` or `pp<L> (d0) |`,
but this build's bench table prints `pp<L> @ d0 |`. Every Zen
invocation itself rc=0 (run.log), and the values stand in the logs'
bench tables. The finisher extracted every Zen number below from
its log's `pp<L> @ d0` row — no cell was re-run, estimated, or
taken from `results.json` for the Zen family. The llama-family
parser matched, so SmolLM2/Ministral medians stand in
`results.json` as recorded. Harness bug only; the fix belongs to
the bench-harness line, not this slice (F16-012 §2b precedent).

## 2. Re-issued prefill table — pp t/s (d0, warm)

| Fixture | pp512 | pp2048 | pp4096 | pp16384 |
|---|---:|---:|---:|---:|
| Zen IQ1_S | 1220.34 ± 16.57 | 1656.44 ± 3.95 | 1354.33 ± 0.78 | 596.43 ± 1.40 |
| Zen IQ2_S (file) | 1286.68 ± 18.67 | 1700.19 ± 0.53 | 1375.53 ± 1.75 | 604.96 ± 1.39 |
| Zen IQ2_XS | 1250.57 ± 20.75 | 1650.24 ± 2.14 | 1365.59 ± 5.13 | 599.76 ± 0.41 |
| Zen IQ2_M (file) | 1262.70 ± 11.27 | 1664.58 ± 2.74 | 1394.53 ± 0.56 | 605.09 ± 1.45 |
| Zen IQ3_XXS (control) | 1263.42 ± 5.90 | 1679.18 ± 1.86 | 1366.87 ± 0.97 | 598.84 ± 0.37 |
| Zen F32 (oracle, -r 1) | 244.51 ± 0.00 | 245.39 ± 0.00 | 236.19 ± 0.00 | 194.33 ± 0.00 |
| SmolLM2 IQ2_M | 249.66 | 242.46 | 181.97 | 61.72 |
| SmolLM2 IQ1_S | 248.57 | 243.14 | 182.70 | 61.75 |
| Ministral-3-3B Q4_K_M | 126.68 | 122.98 | 110.74 | 54.11 |

Sources: Zen cells — `prefill99/logs/pp_zen_<fixture>_<len>.log`
bench table row (see §1). Llama cells — `results.json` `prefill`
medians; per-rep runs: SmolLM2 IQ2_M 246.91/249.66/251.08,
242.18/242.46/242.60, 181.70/181.97/182.17; SmolLM2 IQ1_S
247.23/248.57/250.06, 242.10/243.14/243.23, 182.01/182.70/182.90;
Ministral 126.38/126.68/127.87, 122.71/122.98/123.25,
110.72/110.74/110.91; pp16384 single runs in
`logs/pp_<fixture>_16384_r0.log` (rc=0, `error_lines: []`).

Notes on the pp16384 column (new — F16-012 issued pp8192, not
pp16384, so this column has **no baseline counterpart** and carries
no delta): SmolLM2's native ctx is 8192 (BASELINE_TABLE.md §2b);
its pp16384 invocations nevertheless completed rc=0 in ~266 s —
reported as measured, single-rep, not promoted to a served-shape
claim. Zen pp16384 walls ~110 s per invocation (F32 170.1 s);
Ministral pp16384 wall 304.8 s, inside its 1500 s harness cap —
the F16-012 Ministral decode-depth timeout does not recur on this
prefill leg.

## 3. Delta vs the F16-012 baseline (pp512/2048/4096 only)

Δ% = (now − baseline) / baseline × 100, baseline from
BASELINE_TABLE.md §3. Noise band: the F16-010 null band ±3%.

| Fixture | Δ pp512 | Δ pp2048 | Δ pp4096 | Verdict |
|---|---:|---:|---:|---|
| Zen IQ1_S | −2.07% | −0.44% | +0.35% | unchanged (in band) |
| Zen IQ2_S (file) | −0.84% | −0.54% | −0.59% | unchanged (in band) |
| Zen IQ2_XS | +1.48% | −0.65% | +0.85% | unchanged (in band) |
| Zen IQ2_M (file) | −0.18% | −0.79% | +2.03% | unchanged (in band) |
| Zen IQ3_XXS | +0.08% | +0.38% | +0.59% | unchanged (in band) |
| Zen F32 | −0.71% | −0.33% | −0.03% | unchanged (in band) |
| SmolLM2 IQ2_M | **+12.87%** | **+38.13%** | **+74.79%** | **improved** |
| SmolLM2 IQ1_S | **+9.45%** | **+38.02%** | **+75.39%** | **improved** |
| Ministral Q4_K_M | **+5.48%** | **+13.90%** | **+33.31%** | **improved** |

**Verdict, from the numbers only:** no regressions anywhere. The
qwen3/Zen prefill shape is unchanged — all 18 comparable cells
inside ±3%, largest single cell Zen IQ1_S pp512 −2.07%. The
llama-family prefill is materially faster at every comparable
cell, and the gain grows with length (SmolLM2 pp4096 ≈ +75%),
consistent with the Phase 5 prefill work landing on the
dequant-fallback llama path that CENSUS_F16_PREFILL.md named as
the baseline's weak road. Absolute levels still leave the llama
family ~5–7× below the Zen rows at pp2048/4096 — improved, not
closed.

## 4. TFLOPS-vs-yardstick column

| Fixture | TFLOPS vs yardstick |
|---|---|
| all 9 fixtures, all lengths | **not-sourced** — see below |

The only yardstick figure in the campaign records is the recorded
hipBLASLt **39.07 TFLOPS @8192³** FP16 GEMM cube (roadmap K3;
F16-088_RECORD.md, DISPATCH_RULES.md). It is a single GEMM-shape
figure, not a per-fixture prefill figure, and no record on disk
converts these fixtures' prefill t/s to TFLOPS (that conversion
needs a per-fixture FLOP/token count no campaign record files).
F16-088/F16-089 also record that 39.07 was **not reproduced** live
on this build (LT-best 16.52 @8192³ in F16-088; 17.16 in F16-089;
vendor bench binary broken). Rather than invent a conversion, the
column is filed as not-sourced for every cell — a named gap (R2),
reopenable when a per-shape prefill TFLOPS census exists. The
per-GEMM-shape TFLOPS tables that do exist (F16-088 §table,
DISPATCH_RULES.md) are kernel-level evidence, not this table's
column.

## 5. Contention control

SmolLM2 IQ2_M pp512 control, median of 3 (`results.json`
`control_start`/`control_end`; logs `ctrl_start_r*.log` /
`ctrl_end_r*.log`): **262.50 → 246.99 t/s, drift −5.91%** — outside
the ±3% F16-010 null band (named remainder R3). Reading: the start
control sits above every in-run SmolLM2 pp512 rep (246.91–251.08),
while the end control (246.99) matches the in-run median (249.66)
within 1.1% — the drift is a high start reading, not a mid-run
collapse. It cannot explain the llama-family gains (+9.45%…
+75.39%, all far outside the drift) and the Zen verdict (all cells
within ±2.07% on the qwen driver, which the llama-driver control
does not measure). Filed plainly; the verdicts in §3 stand.

## 6. Fidelity — archived greedy outputs diffed

Prompt `The capital of France is`, raw, greedy `-t 0`, seed 42,
`-n 128`, `--no-display-prompt`, this run's binary; archive
`prefill99/greedy/` (9 files, sha256 in `results.json` `greedy`).
Diffed on-device by the finisher against the F16-012 archive
`~/src/gufo-f16-bench/baseline/greedy/` with the F16-065 method:
generated-text portion compared after masking load/timing lines
and this build's dispatch-telemetry JSON lines (the new archive
files carry full stderr telemetry, so raw sha256s differ on all
9 — expected, not a fidelity signal).

**Result: generated text byte-identical on all 9 fixtures**
(zen_iq1_s, zen_iq2_s, zen_iq2_xs, zen_iq2_m, zen_iq3_xxs,
zen_f32, smol_iq2_m, smol_iq1_s, ministral_q4km).
**Fidelity: PASS.**

## 7. Named remainders

- **R1 — harness parser defect (§1):** `run99.py` `ppval()` missed
  the `pp<L> @ d0` table dialect; all Zen `pp_tps` are null in
  `results.json`. Numbers recovered from logs for this table; the
  harness fix belongs to a future bench-harness slice.
- **R2 — TFLOPS-vs-yardstick column not-sourced (§4):** no
  per-fixture prefill TFLOPS conversion exists in the campaign
  records; the 39.07 @8192³ cube yardstick does not convert.
- **R3 — contention control drift −5.91% (§5):** outside the ±3%
  null band; attributed to a high start reading on the evidence
  above; does not move any §3 verdict.
- **R4 — pp16384 has no baseline counterpart:** F16-012 issued
  pp8192; the roadmap's re-issue set is 512/2048/4096/16384, so
  pp8192 was not re-measured and pp16384 carries no delta. The
  pp16384 column stands as the new reference for the next verdict.
- **R5 — blocked fixtures unchanged in scope:** stories260K F16
  and synth512 F32 were load-blocked at baseline (BASELINE_TABLE.md
  §6) and were not part of this run's fixture set; no re-probe was
  run (measurement-only write-up; no new GPU runs by the finisher).

## Gate verdict: F16-099 PASS

DELTA_PREFILL.md (this file) is banked with every cell in the
re-issued table either sourced to its `results.json` cell or its
named log, or named (R1–R5); the delta verdict is stated per
fixture from the numbers; fidelity PASS 9/9. Measurement-only
slice: no code changes, no commit, no branch push (F16-052 /
F16-065 precedent); worktree left clean at `026964ac`.
