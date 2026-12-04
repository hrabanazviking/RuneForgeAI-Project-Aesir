# F16-083 — Interim Attention Verdict (DELTA_ATTENTION)

Date: 2026-12-04. Machine: purpleraider (ROG Flow Z13, gfx1151).
Base: Ugla main 4a36218b96ef46d7ee9a8c0664c5cc7541f63eef (through F16-082).
Gate: this file banked with start-vs-now slopes and caps — see Verdict.
Every number below names its on-device archived source. No number is
carried from a report; all were re-read from disk on this tick.

## 1. What "now" means

The current (phase-tree) attention state is the F16-082 decode
regression battery (bench dir ~/src/gufo-f16-bench/reg82/), which files
per-dispatch median microseconds at depths 512 / 4096 / 16384 and a
marginal slope in GB/s for every admitted (family, head_dim) pair, with
an oracle grade at every depth. Its attention ctest selection passed
26/26 (reg82/ctest_attention.log). F16-081 telemetry path proofs are
inside the same battery: every dispatch record names kernel + shape +
fast/fallback path (reg82/*.log dispatch lines; e.g. llama_templated,
path=fast, headDim 64, sequenceLength 512).

## 2. NOW slopes — kernel level (F16-082, reg82/)

### llama — serial softmax, F32 KV (reg82/llama_reg_serial.log)
| head_dim | us @512 | us @4096 | us @16384 | marginal slope GB/s |
|---|---|---|---|---|
| 64  | 29.43 | 233.21 | 910.80 | 18.57 |
| 96  | 36.80 | 315.76 | 1300.49 | 19.17 |
| 128 | 29.67 | 253.29 | 1732.00 | 17.02 |
| 256 | 31.58 | 263.40 | 4149.24 | 12.95 |
| 512 | 369.55 | 3129.79 | 23169.91 | 5.02 |
Oracle worst_abs_err at every depth: 2.664e-08 .. 4.392e-08 (same log).
All dims: "marginal slope above the collapse floor", curve non-decreasing.

### llama — DPP path (reg82/llama_reg_dpp.log)
| head_dim | us @512 | us @4096 | us @16384 | marginal slope GB/s |
|---|---|---|---|---|
| 64  | 14.33 | 109.80 | 458.97 | 36.04 |
| 96  | 21.38 | 197.73 | 824.24 | 30.13 |
| 128 | 14.71 | 126.95 | 617.80 | 51.27 |
| 256 | 19.19 | 155.88 | 3936.38 | 13.31 |
| 512 | 353.66 | 3057.68 | 23099.30 | 5.02 |
DPP vs serial at 16384: dim 64 458.97 vs 910.80 us (1.98x faster);
dim 128 617.80 vs 1732.00 us (2.80x); dim 512 unchanged (5.02 GB/s both).

### qwen (reg82/qwen_reg.log) — REG82 QWEN PASS
| pair | us @512 | us @4096 | us @16384 | marginal slope GB/s | oracle max_diff @16384 |
|---|---|---|---|---|---|
| zen 32/8/128 (head_dim 128) | 21.9905 | 82.0365 | 366.472 | 176.953 | 1.76343e-08 |
| qwen 24/4/256 (head_dim 256) | 93.2121 | 799.689 | 14888.9 | 3.57236 | 2.2773e-07 |
Headline: the 128 Zen pair is the fastest attention slope in the tree
(176.953 GB/s marginal); the 256 graph-decode pair holds oracle grade
at 16384 but its marginal slope (3.57 GB/s) is the qwen weak row —
recorded, not hidden.

### gemma4 (reg82/gemma_reg.log) — REG82 GEMMA4 PASS
- sliding-256 (E4B G4): oracle grade at keys 256/512/4096
  (worst_abs 1.75615e-06 / 1.85748e-06 / 2.00793e-06); curve flattens
  past the window cap — the 256-key sliding window is the proven cap
  behaviour; no single-pass fallback launches.
- global-512 (G4): us curve non-decreasing to keys 16384, marginal
  slope 175.055 GB/s, oracle worst_abs 2.43797e-06 @16384.
- global-512 (32/4): graded to keys 8192, marginal slope 141.954 GB/s,
  oracle worst_abs 3.16528e-06 @8192.

### qwen long-context kernel slope (F16-077, slope77/kernel77_out.log)
SLOPE77_KERNEL_PASS. At depth 65536: split-K median 1540.4 us/dispatch
vs tiled 2420.47 us; at 8192: split-K 160.786 vs tiled 232.532 us.
Oracle max_diff grows 1.06635e-08 @8192 to 7.23707e-08 @65536 — inside
the F16-007 sqrt(K) band (cross-checked by F16-078, numerics78/).

## 3. START slopes — Phase-0 baseline (F16-012 era)

The Phase-0 baseline was measured at MODEL level (whole-stack decode
tg128, tokens/s), not kernel us/dispatch. Source:
~/src/gufo-f16-bench/baseline/results.json (bins gufo-f16-verify@1266de51
and gufo-f16-p0@d575e02), logs in baseline/logs/.

### qwen / Zen 4B (head_dim 128) — decode_depth_curve tg128 t/s
| quant | d0 | d512 | d2048 | d8192 | d24576 |
|---|---|---|---|---|---|
| IQ2_S | 52.12 | 40.72 | 25.31 | 9.74 | 3.69 |
| IQ2_XS | 55.61 | 42.28 | 25.84 | 9.79 | 3.69 |
| IQ2_M | 52.91 | 40.49 | 25.30 | 9.73 | 3.69 |
| IQ3_XXS | 52.40 | 40.16 | 25.44 | 9.71 | 3.68 |
| F32 | 21.46 | 19.12 | 14.63 | 7.61 | 3.34 |
Start behaviour: decode throughput collapses ~14x from d0 to d24576
(IQ2_S 52.12 -> 3.69 t/s), quant-independent at depth — the signature
of the pre-campaign attention slope this phase set out to fix.

### llama / SmolLM2-1.7B — decode_llama tg128 median t/s
| quant | d0 | d512 | d2048 |
|---|---|---|---|
| IQ2_M | 91.21 | 79.51 | 59.22 |
| IQ1_S | 106.51 | 91.49 | 64.62 |
Ministral Q4_K_M: 54.03 @d0, 49.54 @d512, 39.51 @d2048, 22.66 @d8192;
d24576 = TIMEOUT (single invocation exceeded the 900 s harness cap in
depth pre-fill; results.json decode_llama.ministral_q4km.24576.status).

### gemma4 26B-A4B Q8_0 — extension baseline-f16 summary
Source: extensions/gemma4/campaign/kv-harness/results/baseline-f16/summary.txt
(in-repo, gufo 4f73737, 2026-11-17). pp MEDIAN t/s: 2237.76 @512,
2939.85 @4096, 2545.34 @16384. tg MEDIAN t/s: 42.69 @512, 41.18 @4096,
39.90 @16384 — nearly flat: gemma4 decode barely degraded with depth
even at baseline, unlike qwen/llama above.

## 4. Start-vs-now reading

- Units differ by design of the eras (model t/s then, kernel us/dispatch
  + GB/s marginal slope now); the honest comparison is behavioural:
  (a) at start, whole-model decode collapsed with depth (Zen ~14x by
  24576; Ministral timed out at 24576); (b) now, every admitted pair
  holds oracle grade at 16384 in the regression battery, every marginal
  slope sits above its collapse floor, and the two fast paths (llama
  DPP, qwen split-K) measurably beat their serial/tiled counterparts
  at depth (sections 2). No admitted pair regressed below grade at
  any filed depth.
- NAMED GAP: no Phase-0 KERNEL-level us/dispatch or GB/s slope archive
  exists on-device (the baseline era filed model-level curves only;
  census/ logs are likewise model-level bench output). A numeric
  kernel-slope delta (start GB/s -> now GB/s) therefore cannot be
  stated without inventing the start figure, and is not stated.
  The start-vs-now claim above rests on the model-level collapse
  curves vs the now kernel-level grades/slopes, each fully sourced.

## 5. Proven context caps (per family)

- llama: 65536 PROVEN at kernel level, both paths — F16-075
  (ctx75/ctx_serial.log + ctx_dpp.log: dims 64/128/512 at depths
  32768/49152/65536, worst_abs_err <= 4.250e-08, "LLAMA ATTENTION
  CONTEXT 65536: PASS") and soaked in F16-076 (soak76/results76.txt:
  gate ctx=49152 and ctx=65536, 5/5 runs byte-identical, sha256
  0f257c49a2e37dc1c9bcbddedc14b7a3c3c6fcf06b4b3693d5c90a1c98676822).
- qwen: kernel slope PROVEN to 65536 (F16-077 split-K/tiled, section 2);
  numerics inside band to 65536 (F16-078). Model-level (Zen) serving
  legs in slope77/state77.txt pass to d24576 (rc=0) and stop at 32768
  (rc=1) — that is the model's own context limit, not an attention
  kernel cap; the two are not to be conflated.
- gemma4: global-512 PROVEN to 16384 keys at oracle grade (reg82);
  sliding path cap is the 256-key window by design, curve flat past
  it (reg82/gemma_reg.log). Baseline-era serving reached tg16384
  (summary.txt above). No 32768/65536 gemma4 attention proof is on
  file — named gap, not a failure: no slice has claimed it yet.

## 6. Fidelity — archived outputs diffed

- soak76/results76.txt: CTX serial runs 0-4 byte-identical
  (sha256 05140f89c5ba77aa624cd505dc4f2a3e90cbdc624b50792011996c5e48441367),
  CTX dpp runs byte-identical (b23dc9ea27b1d77bbe68ed0c493525bfd5be4778fab9bbf3198bd7876b24d542),
  serial_matches_f16_075_banked=True, dpp_matches_f16_075_banked=True;
  re-verified this tick: sha256 of soak76 gate_65536_r0.log == r4.log
  == 0f257c49a2e37dc1c9bcbddedc14b7a3c3c6fcf06b4b3693d5c90a1c98676822.
- reg82 oracle grades at every depth (section 2) are the diff of live
  kernel output against the archived oracle definition in the F16-082
  tests; worst errors stay in the 1e-08 (llama/qwen) and 1e-06
  (gemma4) bands at all depths.
- Endurance caveat on file (soak76): full-64-token endurance output is
  NOT byte-identical to a fresh 64 (first8 tokens match; recorded in
  results76.txt) — pre-existing F16-076 finding, unchanged by this slice.

## Verdict

GATE PASS with two named gaps (no Phase-0 kernel-level slope archive;
no gemma4 attention proof beyond 16384). Attention at the phase tree:
every admitted (family, head_dim) pair graded at 512/4096/16384, all
marginal slopes above collapse floors, proven caps llama 65536 /
qwen kernel 65536 / gemma4 global 16384 + sliding 256 — against a
baseline era whose whole-model decode collapsed ~14x by 24576 and
timed out on the largest llama-family cell.
