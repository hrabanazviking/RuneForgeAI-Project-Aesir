# F16-065 — Interim decode verdict — RECORD

**Slice:** F16-065 (Phase 3): re-run the F16-012 baseline table
protocol on the phase tree; publish DELTA_DECODE.md (decode by
depth, per fixture, tok/s + % of the 242.2 GB/s roofline per
F16-063's method); every regression beyond noise a named
remainder; archived greedy outputs diffed vs F16-012's.

**Verdict: BANKED — GATE PASS with one named remainder (R1).**
DELTA_DECODE.md in this folder is the gate artifact. This is a
**measurement-only slice: no code commit, no branch** — the
worktree `~/src/gufo-f16-delta65` was verified clean at the
F16-064 tip `6ab361f3` on `yrsa/f16-065-interim-decode-verdict`
before and after this write-up, and was left clean.

## What the measurement actually was (method, honest form)

The slice took three runs on purpleraider
(`~/src/gufo-f16-bench/delta65/`); the write-up finisher (this
record) recomputed every number from the landed JSON + logs:

1. **Original run** (`run_delta65.py`, 09:46–10:05 EST):
   per-fixture probes drove llama/qwen3 fixtures with the
   gemma4-only battery64 extension binary (sha256 `324b1e2d…`)
   → all rc=1, `unsupported model architecture for
   benchmark`. **Superseded for those fixtures.** Its E4B
   regression leg (correct binary, `regression/`) and its 3
   E4B greedy outputs are sound and are used.
2. **Finisher attempt 1** (`run_delta65b.py`,
   `fin_attempt1_mainline50632f/`, 10:37 EST): mainline build
   of the phase-tree tip — core60 @ `5f63032f` (F16-060 tip),
   built in `delta65/build-mainline/` (binary sha256
   `9abe8dd8…`). Every llama/qwen3 probe rc=1
   (`unsupported model architecture for benchmark` / `for
   prompt`): **the mainline phase tree has no qwen3/llama
   provider.** Failed attempt preserved on disk, not hidden.
3. **Corrected re-run** (`run_delta65c.py` → `fin/`,
   10:39–12:04 EST, `fin/state.txt` ALL_DONE, PY_DONE rc=0):
   the F16-012 protocol exactly, on the F16-012 binaries —
   qwen3 depth curves (`--depth-curve -r 3`, tg128) on the P0
   bench binary @ `d575e026` (sha256 `5f01786a…`); llama
   decode (median of 3, `-p 512 -n 128 -d <depth>`), greedy
   and blocked probes on the verify binary @ `1266de51`
   (sha256 `8f9df1bf…`). Script header states this road
   explicitly. Consequence, carried as DELTA §1 / R1: the
   llama/qwen3 delta is a baseline-tree control re-run
   (zero-by-construction), and the phase-tree delta proper is
   the E4B extension leg.

## Headline numbers (full table in DELTA_DECODE.md §2–§3)

- Zen IQ1_S: 69.33 / 48.58 / 27.37 / 9.95 / 3.72 t/s
  (d0→d24576) vs baseline 69.23 / 48.51 / 27.24 / 10.01 /
  3.72 — Δ +0.14 / +0.14 / +0.48 / −0.60 / +0.00%.
- Zen IQ2_S file: d0 53.56 vs 52.12 (**+2.76%**, largest cell
  in the table, inside the ±3% F16-010 null band); all other
  Zen rungs within ±1.30% (largest regression: IQ3_XXS d2048
  −1.30%). Zen F32: −0.26…−0.84% across depths.
- SmolLM2 IQ2_M: 91.20 / 79.64 / 59.11 (Δ −0.01 / +0.16 /
  −0.19%); IQ1_S: 107.17 / 91.20 / 64.98 (Δ +0.62 / −0.32 /
  +0.56%). d8192/d24576 NOT RUNNABLE (ctx 8192), as baseline.
  (IQ2_M d0 median rests on runs 90.82 / 91.20 / 102.01 — the
  102.01 outlier is in the JSON and noted in DELTA §2b.)
- Ministral Q4_K_M: 54.15 / 49.54 / 39.51 / 22.65
  (Δ +0.22 / +0.00 / +0.00 / −0.04%); **d24576 TIMEOUT on all
  3 reps** (rc=−99, 900.1 s each, in depth pre-fill) — the
  same named cell as F16-012.
- Roofline (F16-063 file-size proxy): quantized fixtures at
  d0 sit at 18.2–48.0% of 242.2 GB/s, essentially unchanged
  from baseline (e.g. Ministral 47.9→48.0%, IQ3_XXS
  36.1→36.2%, SmolLM2 IQ1_S 18.1→18.2%); the proxy falls with
  depth as in baseline, and the F32 rows remain proxy-invalid
  (>100% at d0/d512), flagged in place.
- **E4B F16 (phase tree, §3 of DELTA): regression VERDICT
  PASS** — tg ratios 1.0000–1.0056 across d0–d24576, roofline
  blended 219.19 GB/s (90.5% of roofline, shape-attributed),
  ratios 1.0033–1.0045, per-kernel 1.0024–1.0069, contention
  control drift 0.09%.

## Fidelity verdict

Greedy (`The capital of France is`, raw, `-t 0`, seed 42,
`-n 128`, verify binary), fin archive vs F16-012 archive:
**generated text byte-identical on all 9 fixtures.** Raw
files differ only in timing lines (`Model loaded in … ms` /
`[Model Load]` seconds / the `Generated … pp/tg` line);
file lengths identical per fixture; a timing-masked diff is
identical 9/9 (verified on-device by the write-up finisher).
Raw sha256s therefore differ (all 9 pairs listed via the two
JSONs: baseline pins in BASELINE_TABLE.md §7, fin pins in
`fin/results_fin.json`). The 3 E4B greedy outputs have no
F16-012 counterpart (PLE was load-blocked at baseline) and
stand as the first ladder archive. **Fidelity: PASS.**

## Contention discipline observed

- Both evidence runs under `flock ~/src/.gufo-sr-gpu.lock`,
  one GPU job at a time (fin/state.txt FLOCK_ACQUIRED
  10:39:38; regression reg_state.txt likewise).
- Resident supervisor **pid 3453405** alive at fin start
  (MemAvailable 121,122,924 kB) and end (121,195,400 kB), and
  verified alive again by the write-up finisher at 12:24 EST
  (etime 10:25, MemAvailable 121,154,288 kB); fin run.log
  records the resident child list empty before/after every
  leg — resident-quiet window, per the F16-064 discipline.
  Resident never touched, signalled, or reconfigured.
- Machine up 18 days (not just-booted); no massive-test
  concern. Ollama :11437 untouched. No GPU runs were made by
  the write-up finisher at all (reads + diffs only).

## Evidence paths (purpleraider)

- `~/src/gufo-f16-bench/delta65/fin/results_fin.json` +
  `fin/state.txt` + `fin/run.log` + `fin/logs/` (54 logs) +
  `fin/greedy/` (9 files) — the corrected re-run.
- `~/src/gufo-f16-bench/delta65/results65.json` +
  `regression/verdict.txt` + `regression/reg_state.txt` +
  `greedy/` (3 E4B files) — the original run's sound legs.
- `~/src/gufo-f16-bench/delta65/fin_attempt1_mainline50632f/`
  — the failed mainline attempt (R1 evidence).
- Baseline: `~/src/gufo-f16-bench/baseline/` (results.json,
  logs, greedy/) + VM BASELINE_TABLE.md / BASELINE_ROOFLINE.md.

## Named remainders

R1 (no phase-tree llama/qwen3 provider — the §2 delta is a
control re-run; reopen when a provider lands), R2 (Ministral
d24576 TIMEOUT, unchanged), R3 (stories260K + synth512 blocked
rows, exact errors reproduced), R4 (SmolLM2 ctx rows), R5
(F32 proxy invalid), R6 (superseded original probes) — all
stated in full in DELTA_DECODE.md §4. Regressions beyond
noise: **none** (largest in-band cells named in DELTA §4 R-a/R-b).

**Phase 3: 047–065 banked. Next: F16-066 (Phase 3 close-out +
Aesir banking).** F16-045 gate unchanged: Change A + 045-C WS1
in force (resident on the fixed build by Volmarr's order);
72-h rollback window open from 2026-12-03 ~00:19 EST.
