# DELTA_DECODE.md — F16-065 interim decode verdict

**Slice:** F16-065 (Phase 3, roadmap gate artifact). **Machine:**
purpleraider (ROG Flow Z13, gfx1151, 128 GB unified). **Date:**
2026-12-03 EST. **Baseline:** F16-012 BASELINE_TABLE.md (tree
`1266de51`, 2026-12-02). **Roofline denominator:** 242.2 GB/s pure
READ (F16-001). **Noise band:** the F16-010 rig's null band,
ratio 0.99–1.03 — a delta inside ±3% is not distinguishable from
measurement noise on this rig.

## Headline verdict

**No regression beyond noise anywhere. No gain beyond noise
anywhere either — and the reason is structural, stated plainly
in §1: the Phase 3 mainline tree cannot run these fixtures at
all, so the llama/qwen3 numbers below are an exact-protocol
re-run on the F16-012 baseline binaries (a control re-run),
while the actual phase-tree delta is carried by the E4B
extension leg (§3), which PASSES at ratios 1.000–1.007.**

## 1. What was actually measured — read this first

Three runs exist under `~/src/gufo-f16-bench/delta65/` on
purpleraider. Only two carry evidence:

1. **Original run (`results65.json`, 09:46–10:05 EST) —
   SUPERSEDED, its per-fixture probes are NOT used.** Every
   llama/qwen3 probe failed rc=1 with `Error: unsupported model
   architecture for benchmark`: the script drove those fixtures
   with the gemma4-only battery64 extension binary
   (sha256 `324b1e2d…`). Its E4B regression leg (§3) used the
   correct binary and is sound; its 3 E4B greedy outputs (§5)
   are sound.
2. **Finisher attempt 1 (`fin_attempt1_mainline50632f/`,
   10:37 EST) — FAILED, not used.** The mainline build of the
   phase-tree tip (core60 @ `5f63032f`, F16-060 tip; binary
   sha256 `9abe8dd8…`, built in `delta65/build-mainline/`)
   refused every llama/qwen3 fixture: `unsupported model
   architecture for benchmark` (bench) / `for prompt` (greedy),
   all rc=1. **The Phase 3 mainline tree has no qwen3/llama
   provider.** That is a finding of this slice, not a harness
   error: Phase 3's slices (F16-047…064) worked the gemma4
   extension + the E4B F16 rung and the mainline sampler path;
   the qwen3/llama bench doors do not exist on that tree.
3. **Corrected re-run (`fin/`, 10:39–12:04 EST, ALL_DONE,
   PY_DONE rc=0) — THE evidence for §2.** Per its own script
   header (`run_delta65c.py`): "F16-012 protocol EXACTLY" —
   qwen3 depth curves on the F16-004 P0 bench binary
   (`~/src/gufo-f16-p0/build/gpu-test/gufo` @ `d575e026`,
   sha256 `5f01786a…`), llama decode + greedy + blocked probes
   on the untouched-tree verify binary
   (`~/src/gufo-f16-verify/build/gpu-test/gufo` @ `1266de51`,
   sha256 `8f9df1bf…`) — i.e. the same binaries F16-012 used.
   The §2 delta therefore measures **protocol reproducibility
   + machine state on the baseline tree**, and bounds any
   llama/qwen3 change at exactly zero-by-construction: no
   Phase 3 code is in these binaries. Anyone wanting a
   phase-tree llama/qwen3 delta must first land a provider —
   named as Remainder R1.

## 2. Delta table — decode by depth, tg128, warm

Values: F16-012 baseline → F16-065 fin re-run, tok/s, with
Δ% and the F16-063 roofline re-issue (effective GB/s = GGUF
file bytes × tg; % of 242.2 GB/s). Zen rows are the qwen3
driver's `--depth-curve -r 3` bench means; llama rows are the
median of 3 single invocations (F16-012 protocol, unchanged).
Sources: baseline BASELINE_TABLE.md §2; fin
`delta65/fin/results_fin.json` + `fin/logs/curve_*.log`,
`fin/logs/dec_*.log`.

### 2a. Zen 4B family (qwen3 driver)

| Fixture (file GB) | Depth | Base t/s | Fin t/s | Δ% | Eff. GB/s base→fin | % roofline base→fin |
|---|---|---:|---:|---:|---:|---:|
| Zen IQ1_S (1.055) | d0 | 69.23 | 69.33 | +0.14 | 73.1→73.2 | 30.2→30.2 |
| | d512 | 48.51 | 48.58 | +0.14 | 51.2→51.3 | 21.1→21.2 |
| | d2048 | 27.24 | 27.37 | +0.48 | 28.7→28.9 | 11.9→11.9 |
| | d8192 | 10.01 | 9.95 | −0.60 | 10.6→10.5 | 4.4→4.3 |
| | d24576 | 3.72 | 3.72 | +0.00 | 3.9→3.9 | 1.6→1.6 |
| Zen IQ2_S file (1.417) | d0 | 52.12 | 53.56 | **+2.76** | 73.9→75.9 | 30.5→31.3 |
| | d512 | 40.72 | 41.09 | +0.91 | 57.7→58.2 | 23.8→24.0 |
| | d2048 | 25.31 | 25.29 | −0.08 | 35.9→35.8 | 14.8→14.8 |
| | d8192 | 9.74 | 9.71 | −0.31 | 13.8→13.8 | 5.7→5.7 |
| | d24576 | 3.69 | 3.68 | −0.27 | 5.2→5.2 | 2.2→2.2 |
| Zen IQ2_XS (1.354) | d0 | 55.61 | 55.42 | −0.34 | 75.3→75.0 | 31.1→31.0 |
| | d512 | 42.28 | 42.27 | −0.02 | 57.3→57.2 | 23.6→23.6 |
| | d2048 | 25.84 | 25.75 | −0.35 | 35.0→34.9 | 14.4→14.4 |
| | d8192 | 9.79 | 9.79 | +0.00 | 13.3→13.3 | 5.5→5.5 |
| | d24576 | 3.69 | 3.69 | +0.00 | 5.0→5.0 | 2.1→2.1 |
| Zen IQ2_M file (1.513) | d0 | 52.91 | 52.84 | −0.13 | 80.1→79.9 | 33.1→33.0 |
| | d512 | 40.49 | 40.49 | +0.00 | 61.3→61.3 | 25.3→25.3 |
| | d2048 | 25.30 | 25.25 | −0.20 | 38.3→38.2 | 15.8→15.8 |
| | d8192 | 9.73 | 9.72 | −0.10 | 14.7→14.7 | 6.1→6.1 |
| | d24576 | 3.69 | 3.68 | −0.27 | 5.6→5.6 | 2.3→2.3 |
| Zen IQ3_XXS control (1.670) | d0 | 52.40 | 52.47 | +0.13 | 87.5→87.6 | 36.1→36.2 |
| | d512 | 40.16 | 40.29 | +0.32 | 67.1→67.3 | 27.7→27.8 |
| | d2048 | 25.44 | 25.11 | **−1.30** | 42.5→41.9 | 17.5→17.3 |
| | d8192 | 9.71 | 9.68 | −0.31 | 16.2→16.2 | 6.7→6.7 |
| | d24576 | 3.68 | 3.68 | +0.00 | 6.1→6.1 | 2.5→2.5 |
| Zen F32 oracle (16.096) | d0 | 21.46 | 21.28 | −0.84 | 345.4→342.5 | 142.6→141.4 † |
| | d512 | 19.12 | 18.99 | −0.68 | 307.8→305.7 | 127.1→126.2 † |
| | d2048 | 14.63 | 14.55 | −0.55 | 235.5→234.2 | 97.2→96.7 † |
| | d8192 | 7.61 | 7.59 | −0.26 | 122.5→122.2 | 50.6→50.4 † |
| | d24576 | 3.34 | 3.33 | −0.30 | 53.8→53.6 | 22.2→22.1 † |

† F32 proxy-invalid by construction (F16-063): the file-size
proxy overstates F32 bytes/token (full embedding matrix in the
numerator); >100% rows falsify the proxy, not the roofline.
Exact F32 bytes need shape attribution. Carried, not hidden.

### 2b. Llama family (llama driver, median of 3)

| Fixture (file GB) | Depth | Base t/s | Fin t/s | Δ% | Eff. GB/s base→fin | % roofline base→fin |
|---|---|---:|---:|---:|---:|---:|
| SmolLM2 IQ2_M (0.615) | d0 | 91.21 | 91.20 | −0.01 | 56.1→56.1 | 23.2→23.2 |
| | d512 | 79.51 | 79.64 | +0.16 | 48.9→49.0 | 20.2→20.2 |
| | d2048 | 59.22 | 59.11 | −0.19 | 36.4→36.3 | 15.0→15.0 |
| | d8192 | NOT RUNNABLE | NOT RUNNABLE | — | native ctx 8192 (F16-012 named row, unchanged) | — |
| | d24576 | NOT RUNNABLE | NOT RUNNABLE | — | native ctx 8192 (F16-012 named row, unchanged) | — |
| SmolLM2 IQ1_S (0.412) | d0 | 106.51 | 107.17 | +0.62 | 43.9→44.2 | 18.1→18.2 |
| | d512 | 91.49 | 91.20 | −0.32 | 37.7→37.6 | 15.6→15.5 |
| | d2048 | 64.62 | 64.98 | +0.56 | 26.6→26.8 | 11.0→11.1 |
| | d8192 | NOT RUNNABLE | NOT RUNNABLE | — | native ctx 8192 (as above) | — |
| | d24576 | NOT RUNNABLE | NOT RUNNABLE | — | native ctx 8192 (as above) | — |
| Ministral-3-3B Q4_K_M (2.147) | d0 | 54.03 | 54.15 | +0.22 | 116.0→116.3 | 47.9→48.0 |
| | d512 | 49.54 | 49.54 | +0.00 | 106.4→106.4 | 43.9→43.9 |
| | d2048 | 39.51 | 39.51 | +0.00 | 84.8→84.8 | 35.0→35.0 |
| | d8192 | 22.66 | 22.65 | −0.04 | 48.7→48.6 | 20.1→20.1 |
| | d24576 | **TIMEOUT** | **TIMEOUT** | — | named cell, §4 R2 | — |

Run detail behind the medians (fin): SmolLM2 IQ2_M d0 runs
were 90.82 / 91.20 / **102.01** — one hot outlier; the median
(91.20) is unaffected and is the filed value, per protocol.
All other llama cells' 3 runs sit within ~1% of their median
(`results_fin.json` carries every run).

## 3. The phase-tree leg — E4B extension regression (the real delta)

The Phase 3 tree's own fixture is the E4B ladder on the
extension line (phase-tree tip = F16-064 @ `6ab361f3`). Its
delta was measured by the original run's regression leg
(`delta65/regression/`, battery64 extension binary sha256
`324b1e2d…`, the F16-064 battery's own check re-run at
10:02–10:05 EST, resident-quiet: control drift **0.09%**):

| Check | F16-065 | F16-064 baseline | Ratio |
|---|---:|---:|---:|
| tg d0 | 21.66 | 21.54 | 1.0056 |
| tg d512 | 21.56 | 21.51 | 1.0023 |
| tg d2048 | 21.54 | 21.54 | 1.0000 |
| tg d8192 | 21.24 | 21.19 | 1.0024 |
| tg d24576 | 20.34 | 20.31 | 1.0015 |
| roofline d0 blended | 219.19 GB/s | 218.20 | 1.0045 |
| roofline d0 ffn_gate_up / ffn_down / lm_head | 232.26 / 238.45 / 210.75 | 231.42 / 236.83 / 210.25 | 1.0036 / 1.0069 / 1.0024 |
| roofline d2048 blended | 219.31 GB/s | 218.59 | 1.0033 |
| roofline d2048 ffn_gate_up / ffn_down / lm_head | 232.35 / 238.33 / 211.15 | 231.76 / 237.60 / 209.94 | 1.0026 / 1.0031 / 1.0058 |

**VERDICT PASS (0 failing checks)** — `regression/verdict.txt`.
Blended 219.19 GB/s = **90.5% of the 242.2 roofline** on the
shape-attributed F16-063 method (the E4B rung's exact-bytes
road, not the file-size proxy). Supplementary tg256 d0 rows
from the same run's ladder probes (`results65.json`): E4B F16
21.70 (controls 21.66/21.66), E4B Q8_0 33.23 (33.18/33.21),
E4B Q4_K_M 44.97 (44.92/44.95) — d0 only; the JSON's tg fields
for the deeper ladder depths are null (bench parse), and the
depth curve for the F16 rung is the regression table above,
not those nulls.

**Phase 3's decode gains live here, not in §2:** against the
F16-047-era plain-fixture reading (19.75 t/s, F16-063 record),
the E4B F16 rung now reads 21.66–21.70 tg at d0 in quiet
windows, and F16-064 established that the mid-campaign
16.03 t/s reading was resident-active contention, not a
regression. The §2 fixtures never moved because no Phase 3
code path serves them (§1).

## 4. Named remainders — every regression beyond noise, and every named cell

**Regressions beyond noise: NONE.** Every §2 cell sits inside
the F16-010 null band (±3%). The largest cells are named
anyway, per the gate:

- **R-a (largest gain, in-band):** Zen IQ2_S file d0 +2.76%
  (52.12 → 53.56). In-band; not claimed as an improvement —
  the binary is the baseline binary (§1).
- **R-b (largest regression, in-band):** Zen IQ3_XXS d2048
  −1.30% (25.44 → 25.11); next Zen F32 d0 −0.84%, Zen IQ1_S
  d8192 −0.60%. All in-band protocol noise on identical
  binaries; no engine change exists to attribute them to.

Named cells carried, none hidden:

- **R1 — NO PHASE-TREE LLAMA/QWEN3 DELTA EXISTS.** The
  mainline phase-tree build (core60 @ `5f63032f`) refuses all
  llama/qwen3 fixtures (`unsupported model architecture for
  benchmark` / `for prompt`, attempt-1 logs in
  `fin_attempt1_mainline50632f/logs/`). §2 is a baseline-binary
  control re-run. Reopen: when a qwen3/llama provider lands on
  the phase tree, re-run this exact protocol against it.
- **R2 — Ministral Q4_K_M d24576 TIMEOUT (unchanged from
  F16-012).** All 3 fin reps hit the 900 s harness cap inside
  depth pre-fill: rc=−99, wall 900.1 s each
  (`fin/logs/dec_ministral_q4km_d24576_r{0,1,2}.log`;
  run.log 11:33 / 11:48 / 12:03 EST). Unlike F16-012, the
  finisher burned all 3 reps (~45 min) confirming the cell —
  tg128 at d24576 on Ministral remains **not reachable within
  900 s end-to-end** on the baseline binary. No fin median
  exists; `results_fin.json` records the cell as null.
- **R3 — Blocked rows (unchanged from F16-012), re-probed in
  fin, rc=1:** stories260K F16 — `Error: unsupported model
  architecture for prompt`; synth512 F32 — `llama: tokenizer
  refused this file: llama tokenizer: unsupported
  tokenizer.ggml.model 'llama' (gpt2 only)`
  (`fin/logs/blocked_*.log`, exact errors in
  `results_fin.json`).
- **R4 — SmolLM2 d8192/d24576 NOT RUNNABLE** (native ctx
  8192), carried as named rows in §2b, as in F16-012.
- **R5 — F32 roofline proxy invalid** († in §2a): carried
  from F16-063; the F32 %roofline figures are the proxy's,
  flagged in place, never presented as achieved bandwidth.
- **R6 — Superseded original run.** `results65.json`'s
  per-fixture probes (wrong binary, all rc=1) are reported
  here as superseded by `fin/` and were used for nothing;
  only its E4B regression leg (§3) and E4B greedy outputs
  (§5) stand.

## 5. Fidelity — greedy outputs diffed vs F16-012

Protocol (identical both campaigns): prompt `The capital of
France is`, raw, greedy `-t 0`, seed 42, `-n 128`, verify
binary. Fin archive: `delta65/fin/greedy/` (all 9 rc=0);
baseline archive: `~/src/gufo-f16-bench/baseline/greedy/`
(sha256 pins in BASELINE_TABLE.md §7).

**Verdict: generated text BYTE-IDENTICAL for all 9 fixtures;
raw files differ only in timing lines.** Every fin file is
exactly the same byte length as its baseline twin (642 / 579 /
672 / 619 / 652 / 215 / 669 / 192 / 761 B). A normalized diff
(timing lines masked: `[Model Load]` seconds, `Model loaded
in … ms`, the `Generated … pp/tg` line) is **identical for
9/9**. The raw sha256s therefore all differ — e.g. Zen IQ1_S
baseline `ec72afb0…` vs fin `886ed819…` — and the exact raw
diffs are, per fixture, only:

- Zen family (qwen3 prompt door): the single line
  `Model loaded in 409 ms (success).` → `397 ms` (IQ1_S;
  analogous ms values on the other rungs).
- Llama family: `[Model Load]: 0.0110223 s` → `0.0116753 s`
  and `Generated 13 tokens … pp 22.9956 tok/s, tg 120.285
  tok/s` → `pp 24.1886, tg 122.259` (SmolLM2 IQ1_S; analogous
  timing-only lines on IQ2_M and Ministral).

No token, whitespace, or EOS difference anywhere. Fidelity
verdict: **PASS — no output drift on the baseline tree.**

E4B greedy outputs (original run, `delta65/greedy/`):
`e4b_f16.txt` sha256 `9a0c3ec7…` (255 B), `e4b_q8_0.txt`
`2f3d5424…` (255 B), `e4b_q4_k_m.txt` `feebed67…` (829 B).
**No F16-012 counterpart exists** — the PLE ladder was
load-blocked at baseline (BASELINE_TABLE.md §6) — so there is
nothing to diff against; these three files are the FIRST
archived greedy outputs for the ladder and become the
baseline for later-phase diffing. (E4B F16's file opens with
a 5.37 s model-load line and the continuation ` Paris.` —
the extension prompt door's own format, recorded as-is.)

## 6. Contention discipline

Both evidence runs held `flock ~/src/.gufo-sr-gpu.lock`, one
GPU job at a time. Fin state.txt: resident supervisor pid
3453405 alive at start (10:39, MemAvailable 121,122,924 kB)
and at end (12:04, 121,195,400 kB); every fin run.log line
records the resident's child list empty before/after each leg
(`rchild_before=[] after=[]`) — the resident was not actively
generating during the fin window, so the F16-064 contention
failure mode does not apply to §2. The §3 regression leg
self-certifies the same: control drift 0.09%, well inside the
F16-064 absolute guard. Resident never touched.

## Gate verdict: F16-065 PASS (with R1 named)

DELTA_DECODE.md is banked; every regression beyond noise is
named (there are none — §4); the TIMEOUT and blocked cells
are carried as named rows (R2/R3); the superseded run is
stated plainly (§1, R6); greedy fidelity is PASS (§5). The
honest interim decode verdict for Phase 3 is: **the phase
tree's own fixture (E4B F16) holds its F16-064 numbers at
90.5% of roofline with zero failing checks, and the F16-012
fixture families show a zero delta because the phase tree
does not serve them (R1).**
