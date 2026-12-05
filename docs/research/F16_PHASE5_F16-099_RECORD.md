# F16-099 — Interim prefill verdict — RECORD

**Slice:** F16-099 (Phase 5): baseline table's prefill rows
re-issued (pp512/2048/4096/16384 per fixture + TFLOPS-vs-yardstick
column). Gate: DELTA_PREFILL.md banked. Fidelity: archived outputs
diffed.

**Verdict: BANKED — GATE PASS with five named remainders
(R1–R5, all stated in DELTA_PREFILL.md §§1, 4–5, 7).**
DELTA_PREFILL.md in this folder is the gate artifact. This is a
**measurement-only slice: no code commit, no branch push** — the
worktree `~/src/gufo-f16-p5-099` was verified clean at Ugla main
`026964ac6f6eff4f8c0a1c9b9cdf5cb536c82183` on
`yrsa/f16-099-interim-prefill-verdict` by the write-up finisher,
and was left clean. The measurement run itself completed
2026-12-05 13:38 EST (`prefill99/state.txt` SESSION_DONE); the
original crew timed out before banking, and this record was
written by the finisher from the landed evidence only — **no new
GPU runs were made by the finisher** (reads + one text diff).

## Pins

- Ugla main (fork, hrabanazviking/RuneForgeAI-Ugla) @
  `026964ac6f6eff4f8c0a1c9b9cdf5cb536c82183` — worktree head
  verified on-device; `git status --porcelain` empty.
- Binary: `~/src/gufo-f16-p5-099/build-gpu/gufo`, sha256
  `96199c8018465c01685f6b55df4a36c1185ead8d1f4e27e7a4fc9685a8c4f3fe`
  (`state.txt` pin; `build.log` build_exit=0).
- Resident Gufo supervisor pid **3453405**: recorded
  before/after in `state.txt` (MemAvailable 119,604,724 kB →
  121,197,248 kB), and verified alive by the finisher before
  (etime 2d12h05m) and after (etime 2d12h06m,
  MemAvailable 120,495,736 kB). Never touched.
- GPU flock `~/src/.gufo-sr-gpu.lock` free at finisher check;
  MemAvailable ~115 GiB throughout.

## Headline numbers (full tables in DELTA_PREFILL.md §§2–3)

- **Zen/qwen3 prefill unchanged:** all 18 comparable cells
  (pp512/2048/4096 × 6 fixtures) within the ±3% F16-010 null band
  vs F16-012 — largest cell Zen IQ1_S pp512 1220.34 vs 1246.11
  (−2.07%); Zen quant pp2048 cluster 1650.24–1700.19 t/s.
- **Llama-family prefill improved at every comparable cell:**
  SmolLM2 IQ2_M 249.66 / 242.46 / 181.97 t/s
  (Δ **+12.87 / +38.13 / +74.79%**); SmolLM2 IQ1_S 248.57 /
  243.14 / 182.70 (Δ +9.45 / +38.02 / +75.39%); Ministral Q4_K_M
  126.68 / 122.98 / 110.74 (Δ +5.48 / +13.90 / +33.31%).
- **pp16384 (new column, no baseline):** Zen quant
  596.43–605.09 t/s, Zen F32 194.33, SmolLM2 61.72/61.75,
  Ministral 54.11 — all rc=0, single-rep for the llama family.
- **No regressions** in any comparable cell.

## Method notes the verdict rests on

- **R1 (harness parser defect):** `results.json` Zen `pp_tps`
  are all null — `run99.py`'s regex predates this build's
  `pp<L> @ d0` table dialect. All 24 Zen numbers in
  DELTA_PREFILL.md were extracted by the finisher from the logs'
  bench-table rows (each log cited in DELTA §2); llama medians
  stand as recorded in `results.json`.
- **Contention control (R3):** SmolLM2 IQ2_M pp512 control
  262.50 → 246.99 t/s (−5.91%), outside the ±3% band; the end
  control matches the in-run median within 1.1%, so the drift is
  a high start reading. It cannot account for gains of
  +9.45%…+75.39% and does not measure the qwen driver. Filed in
  DELTA §5; verdicts unchanged.
- **TFLOPS-vs-yardstick (R2):** column filed **not-sourced** for
  every cell — the only yardstick in the records is the recorded
  hipBLASLt 39.07 TFLOPS @8192³ GEMM cube (F16-088/089, itself not
  reproduced live: LT-best 16.52/17.16), and no record converts
  per-fixture prefill t/s to TFLOPS. No figure was invented.

## Fidelity verdict

Greedy (`The capital of France is`, raw, `-t 0`, seed 42,
`-n 128`) archive `prefill99/greedy/` vs the F16-012 archive
`~/src/gufo-f16-bench/baseline/greedy/`, F16-065 masking method
(load/timing lines + this build's dispatch-telemetry JSON lines
masked; the new files carry full stderr telemetry, so raw sha256s
differ on all 9, as expected): **generated text byte-identical on
all 9 fixtures. Fidelity: PASS.**

## Evidence paths (purpleraider)

- `~/src/gufo-f16-bench/prefill99/results.json` (8,587 B) +
  `state.txt` (SESSION_DONE) + `run.log` (PREFILL99_DONE) +
  `run99.py` + `driver.sh`/`driver.log` + `configure.log` +
  `build.log` (build_exit=0).
- `~/src/gufo-f16-bench/prefill99/logs/` — 24 Zen pp logs,
  28 llama pp logs, 6 control logs, 9 greedy logs.
- `~/src/gufo-f16-bench/prefill99/greedy/` — 9 archived outputs,
  sha256 per file in `results.json` `greedy`.
- Baseline: `~/src/gufo-f16-bench/baseline/` (results.json,
  logs, greedy/) + VM BASELINE_TABLE.md §3/§7.

## Named remainders

R1 harness parser defect (Zen nulls in results.json; numbers
recovered from logs), R2 TFLOPS-vs-yardstick column not-sourced,
R3 contention control drift −5.91%, R4 pp16384 has no F16-012
counterpart (pp8192 not re-issued, per the roadmap's re-issue
set), R5 baseline blocked fixtures (stories260K, synth512) not
re-probed — all in full in DELTA_PREFILL.md §7.

**Phase 5: 085–099 banked (099 measurement-only, records in this
folder). Next: F16-100 (Phase 5 close-out + Aesir banking).**
F16-045 gate unchanged.
