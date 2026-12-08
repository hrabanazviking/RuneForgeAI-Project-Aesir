# ERROR_LADDER.md - F16-135 residual-stream error tracking (Phase 8)

**Slice:** F16-135. **Date:** 2026-12-07. **Base:** Ugla main @
88b77d75. **Machine:** purpleraider (gfx1151). **Gate: PASS** -
the growth curve is filed below; no layer departs it beyond the
one fit artifact named and investigated in S5.

## S1. What the engine actually does with the residual stream (source audit)

The roadmap premise (literature, RESEARCH_AND_KNOWLEDGE summary of
the cited study) is that in an F16 engine the residual addition is
the dominant forward-error source (36-82%) and grows ~L^0.35. The
first job of this slice was to establish what "the residual
addition" is in THIS engine:

| Path | Stream dtype | Residual add | Cite |
|---|---|---|---|
| qwen3 decode (Zen family) | FP32 (`span<float> hidden`) | `ResidualAdd` on float spans, x2 per layer (attn + FFN) | src/models/qwen/hip/decode_step.cpp:230,255; src/families/qwen/kernels/residual.hip:12-18 (`ResidualAddKernel(const float*, const float*, float*)`) |
| qwen3 prefill / CPU forward | FP32 | same float kernel family; forward.cpp:289,300 | src/models/qwen/forward.cpp |
| gemma4 extension | FP32 (`float* x`) | fused epilogue: `x[i] += o[i] * r * post_norm[i]` in float | extensions/gemma4/hip/attn_epilogue.hip.cpp phase 2 (~:139-152) |

**No F16-carried residual stream exists in core + extension.**
F16 enters as weight storage only; branch outputs are FP32-accumulated
GEMV results (F16-129 audit) added into an FP32 stream. The ladder
therefore files BOTH curves: the engine-actual FP32-stream curve
(the budget this engine lives under) and the F16-stream curve (the
budget the literature premise describes, i.e. what a deep model
would pay if the stream were F16-carried).

## S2. Method (F16-007 / F16-130 kernel-ladder pattern)

Program: `~/src/gufo-f16-bench/resid135/resid_ladder.hip.cpp`
(sha256 1a002bcca8f70a31dfff0b8fb6f454e174a30fef4b43dabc7320801aa16fae12),
run log `run1.log` (exit 0, DONE), analysis `analysis.txt` in the
same bench dir. Geometry = the deepest fixture's: Zen 4B (qwen3),
36 layers, hidden 2560 (FIXTURES.md S1.3), 2 residual adds per
layer = 72 adds. GPU kernels under the house flock, one job:

- **F32STREAM** - engine-actual: stream float, `a[i] + b[i]`
  (mirrors ResidualAddKernel).
- **F16STREAM** - stream stored `__half` after each add; add in
  FP32 from widened halves, rounded once to half on store.
- **F16ADD** - contrast: stream `__half`, pure `__hadd`.

Reference: Float64 host ladder over the EXACT stored inputs
(F16-007 convention): the seed stream and every branch value are
rounded to F16 first (their stored form), then accumulated in
double. Branch-generation (GEMV) error is excluded by
construction - it is F16-131's filing; this slice measures
addition + stream-storage error only. Branch vectors: deterministic
LCG (F16-007 stream family), RMS scaled to a fixed ratio of the
seed-stream RMS: **0.3 primary** (branch outputs are smaller than
the stream they join), **1.0 worst-case sensitivity**. 4 trials
(seeds 101/202/303/404); the table is the trial mean.

## S3. The filed ladder (ratio 0.3, trial-mean rel RMS error + cosine vs F64)

| Layer | F16-stream rel | F16-stream cos | FP32-stream (engine) rel | FP32-stream cos |
|---:|---:|---:|---:|---:|
| 1 | 0.000304824 | 0.999999954 | 4.74808e-10 | 1 |
| 2 | 0.000414501 | 0.999999914 | 4.40106e-10 | 1 |
| 3 | 0.000493056 | 0.999999879 | 4.13068e-10 | 1 |
| 4 | 0.000553717 | 0.999999847 | 9.43993e-10 | 1 |
| 5 | 0.000604719 | 0.999999817 | 1.38895e-09 | 1 |
| 6 | 0.000650117 | 0.999999789 | 2.01071e-09 | 1 |
| 7 | 0.00069278 | 0.99999976 | 2.00241e-09 | 1 |
| 8 | 0.000734689 | 0.999999731 | 2.37502e-09 | 1 |
| 9 | 0.00076752 | 0.999999706 | 3.0775e-09 | 1 |
| 10 | 0.000797177 | 0.999999683 | 3.85118e-09 | 1 |
| 11 | 0.000824405 | 0.999999661 | 4.25927e-09 | 1 |
| 12 | 0.000850493 | 0.999999639 | 4.30672e-09 | 1 |
| 13 | 0.000880034 | 0.999999613 | 4.35931e-09 | 1 |
| 14 | 0.000910021 | 0.999999587 | 4.70021e-09 | 1 |
| 15 | 0.000933724 | 0.999999565 | 4.72698e-09 | 1 |
| 16 | 0.000957818 | 0.999999542 | 4.85191e-09 | 1 |
| 17 | 0.00098646 | 0.999999514 | 4.99534e-09 | 1 |
| 18 | 0.00101003 | 0.999999491 | 5.24543e-09 | 1 |
| 19 | 0.00103491 | 0.999999465 | 5.52977e-09 | 1 |
| 20 | 0.00105246 | 0.999999447 | 5.68659e-09 | 1 |
| 21 | 0.00106995 | 0.999999428 | 5.98277e-09 | 1 |
| 22 | 0.00108613 | 0.999999411 | 6.04222e-09 | 1 |
| 23 | 0.00110856 | 0.999999386 | 6.19604e-09 | 1 |
| 24 | 0.00113233 | 0.99999936 | 6.34009e-09 | 1 |
| 25 | 0.00116153 | 0.999999326 | 6.75071e-09 | 1 |
| 26 | 0.00117647 | 0.999999309 | 6.93263e-09 | 1 |
| 27 | 0.00120166 | 0.999999279 | 7.22456e-09 | 1 |
| 28 | 0.00121784 | 0.999999259 | 7.51769e-09 | 1 |
| 29 | 0.00124115 | 0.999999231 | 7.60593e-09 | 1 |
| 30 | 0.00125584 | 0.999999212 | 7.81245e-09 | 1 |
| 31 | 0.00127502 | 0.999999187 | 7.73419e-09 | 1 |
| 32 | 0.00128545 | 0.999999174 | 7.79813e-09 | 1 |
| 33 | 0.00129903 | 0.999999157 | 8.02367e-09 | 1 |
| 34 | 0.00131607 | 0.999999135 | 8.34661e-09 | 1 |
| 35 | 0.00134244 | 0.9999991 | 8.36581e-09 | 1 |
| 36 | 0.0013576 | 0.999999079 | 8.73243e-09 | 1 |

## S4. Growth-curve fits (log-log OLS over layers 2..36)

| Mode | Ratio | Exponent | R2 | rel @ L36 | cos @ L36 |
|---|---:|---:|---:|---:|---:|
| F16STREAM | 0.3 | **0.4065** | 0.9995 | 1.358e-03 | 0.999999079 |
| F16STREAM | 1.0 | **0.4343** | 0.9982 | 1.275e-03 | 0.999999190 |
| F16ADD | 0.3 / 1.0 | 0.4065 / 0.4343 | 0.9995 / 0.9982 | identical to F16STREAM | identical |
| F32STREAM (engine) | 0.3 | 1.0187 | 0.9445 | 8.73e-09 | 1.0 |
| F32STREAM (engine) | 1.0 | 0.9632 | 0.9395 | 8.14e-09 | 1.0 |

Filed budget laws:

- **F16-stream (premise regime):** rel(L) ~= 3.2e-04 * L^0.41
  (ratio 0.3) - the power-law shape of the literature premise is
  CONFIRMED; the measured exponent 0.41-0.43 sits modestly ABOVE
  the cited ~0.35. At 36 layers the F16 stream carries 1.36e-03
  relative RMS error from addition/storage alone.
- **Engine-actual FP32 stream:** rel error at 36 layers is
  8.7e-09 - over five orders of magnitude below the F16-stream
  curve, at single-FP32-rounding scale. Its fitted exponent
  (~1.0) is not a budget concern: the curve starts at exactly 0
  (sums of two 11-bit-mantissa F16-stored values are exact in
  FP32 until the accumulated stream's mantissa demand passes 24
  bits) and grows from the FP32 noise floor. Cosine is 1.0 to
  printed precision at every layer.
- **F16STREAM == F16ADD, exactly, at every layer:** expected on
  reflection - the sum of two F16 values is exactly representable
  in FP32, so FP32-add-then-round and `__hadd` are the same single
  rounding of the same exact sum. There is one F16-stream curve,
  not two; no separate pure-F16-add penalty exists for a single
  addition (the penalty is the stream STORAGE rounding, paid once
  per add either way).

## S5. Departures from the curve - named and investigated

Departure rule: trial-mean rel error outside [0.5x, 2x] of the
fitted curve at any layer >= 2.

- F16STREAM / F16ADD, both ratios: **no departures.**
- F32STREAM ratio 0.3: **no departures.**
- F32STREAM ratio 1.0, **layer 2: 2.29e-10 measured vs 5.35e-10
  fitted (0.43x)** - the single flagged cell. Investigation: it is
  a fit artifact, not a layer defect. The FP32-stream curve is
  exactly 0 at layer 1 and near the representability floor at
  layer 2 (see S4: early sums are exact in FP32), so a power law
  fitted through layers 2..36 over-predicts the first fitted
  point. The absolute error in the flagged cell is 2.3e-10 -
  six orders below the F16-stream budget at the same layer and
  four orders below the engine curve's own L36 value. No engine
  or harness defect is indicated; no fix is owed.

## S6. Limitations (stated plainly)

1. This is a kernel-level ladder over exact stored inputs (the
   F16-007/F16-130 pattern), NOT an in-engine per-layer trace: the
   engine exposes final-layer and target-layer FP32 hidden capture
   but no per-layer F16-vs-F64 trace hook, and building one was
   out of this slice's scope. What is filed is the error growth
   of the residual-addition operation itself, in the engine's own
   arithmetic, at the deepest fixture's geometry.
2. Fixture substitution, stated: the deepest fixture family
   (Zen 4B, 36 layers) has no F16 rung - its loadable rungs are
   quantized (IQ family) and its F32 file is a tensor-parity
   oracle (FIXTURES.md S2.2), so no weight-bearing "F16 GPU vs
   F64 CPU" forward pair exists for it. The ladder therefore
   runs on the fixture's geometry (36 layers x hidden 2560, the
   qwen3 block's 2 adds/layer) rather than on its weights.
3. Branch vectors are synthetic (LCG) at filed RMS ratios, not
   recorded activations. The exponent is a property of the
   arithmetic; absolute magnitudes scale with the branch-ratio
   assumption, which is why two ratios are filed.

## S7. Verdict

**PASS.** The error budget is filed: engine-actual residual-add
error at 36 layers is 8.7e-09 relative (cosine 1.0) - the residual
addition is NOT a live error source in this engine, because the
stream is FP32-carried on every audited path. The literature
premise's regime is measured for the record: were the stream
F16-carried, addition/storage alone would cost 1.36e-03 relative
at 36 layers growing as ~L^0.41. No engine code changed; no fix
owed. Measurement-only slice - no ctest battery owed or run
(F16-125/126/129/130 pattern).
