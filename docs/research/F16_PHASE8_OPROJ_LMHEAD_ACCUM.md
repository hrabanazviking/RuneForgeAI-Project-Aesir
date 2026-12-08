# F16-131 -- o_proj + lm_head Accumulation at Production Shapes

- Slice: F16-131 -- o_proj + lm_head accumulation (Gufo F16 Speed +
  Robustness campaign, Phase 8 -- FP16 numerics & fidelity hardening)
- Date: 2026-12-07
- Base: Ugla main @ cf487c54d36ca48c65f393a95a739b6d59241dfc
  (ls-remote verified this tick; branch yrsa/f16-131-oproj-lmhead)
- Machine: purpleraider (gfx1151, RDNA 3.5). Resident Gufo supervisor
  pid 3453405 verified alive before and after; never touched.
- Law: PRECISION_BOUNDS_GPU.md (F16-007) -- GEMV filed max_rel <= 1e-5
  at all K (abs filed 3e-5 @K=1024, 2e-4 @K=4096); GEMM filed max_rel
  1.1e-5 @K=1024, 3.6e-5 @K=4096 (abs 5e-5 @K=1024, 2.6e-4 @K=4096);
  bounds = 2x measured at the F16-007 filing shape M=1/8, N=32.
  Pure-FP16 accumulation is disqualifying.
- Fix owed: NONE, and none made. The F16-129 audit (ACCUM_AUDIT.md)
  classified every kernel these paths route through as FP32-acc:
  o_proj = rows A2/A6/D7/D15, lm_head = rows A1/A2/D1-D5/D7. This
  slice changes NO engine code; its work is the roadmap's per-kernel
  error filing vs the F64 reference at production shapes only. No
  output change exists to grade under A-111; no ctest battery is
  owed (F16-125/126/129/130 measurement-only pattern).

## Method

Kernel-level bench extending the F16-007 precision harness
(`~/src/gufo-f16-bench/precision/precision_gpu.hip.cpp`) and the
F16-130 precedent: F16 storage, naive per-output-thread sequential-K
dot (the F16-007 harness kernel verbatim), measured twice -- FP32
accumulate (engine policy) and pure FP16 accumulate (contrast).
Reference: Float64 scalar loops over the EXACT stored F16 inputs
(F16-007 convention; input quantisation is an input property, not
compute error). Inputs uniform [-1,1], deterministic LCG seed
12345+K (the F16-007 stream). Outputs kept in F32 (no final F16
rounding), max_rel over outputs with |ref| >= 1.0 (F16-007 stats).
Program + logs on purpleraider under `~/src/gufo-f16-bench/olm131/`
(`olm131.hip.cpp` sha256 658b5f49..., `run1.log` exit 0, DONE;
control `olm131_ctrl.hip.cpp` sha256 955222ac..., `run_ctrl.log`
exit 0, DONE). Runs under `flock ~/src/.gufo-sr-gpu.lock`,
MemAvailable ~115 GiB checked before each run; resident pid recorded
in resident_before.txt / resident_after.txt in the same folder.

## Production shapes -- what was measured and why

From the campaign census (PLE_CENSUS.md / FIXTURES.md, GGUF headers):

- gemma4 E4B (42 blocks, hidden 2560, heads 8): attn_output is
  [2048, 2560] in 35 blocks (head_dim 256) and [4096, 2560] in 7
  blocks (head_dim 512). So o_proj GEMV decode: K=2048, N=2560 and
  K=4096, N=2560. Prefill GEMM rows use M=8 (the F16-007 GEMM batch)
  at the same K/N.
- Core llama (SmolLM2 fixture: hidden 2048, heads 32, head_dim 64):
  o_proj K = 32x64 = 2048, N=2048 -- the one core shape that differs
  from the gemma4 rows, measured as OPROJ_GEMV_LLAMA. Core qwen3
  (Zen fixture: heads 32, head_dim 128) gives K=4096, N=2560 --
  identical to the gemma4 head_dim-512 row, so it is covered by it
  and not duplicated.
- lm_head: output.weight is ABSENT in all E4B rungs (tied embedding);
  the lm_head dot is token_embd [2560, 262144] transposed: K=2560
  (hidden), N=262144 (vocab). The GPU run computes the FULL vocab
  for M=1 (decode GEMV) and M=8 (prefill GEMM); the F64 reference is
  evaluated on a sampled subset of outputs (n<512 or n%997==0;
  nsamp 774 for M=1, 6192 for M=8) because per-output error depends
  on K, not on the output index, and a full 262144x2560 F64 host
  pass is not the measured quantity. Sampled verification is stated
  here and in every lm_head log line.

## Measured error vs the F64 reference (run1.log) -- FP32 accumulate

| Row | M | N | K | max_abs | max_rel | rms_abs | Applicable F16-007 filed band | Inside? |
|---|---:|---:|---:|---:|---:|---:|---|:---|
| OPROJ_GEMV_GEMMA_HD256 | 1 | 2560 | 2048 | 1.09686e-04 | 1.41222e-05 | 1.17127e-05 | GEMV rel 1e-5 (all K) | NO -- rel |
| OPROJ_GEMV_GEMMA_HD512 | 1 | 2560 | 4096 | 1.58631e-04 | 3.02489e-05 | 2.44828e-05 | GEMV rel 1e-5; abs 2e-4 | NO -- rel (abs inside) |
| OPROJ_GEMV_LLAMA | 1 | 2048 | 2048 | 1.09686e-04 | 1.41222e-05 | 1.16974e-05 | GEMV rel 1e-5 (all K) | NO -- rel |
| OPROJ_GEMM_GEMMA_HD256 | 8 | 2560 | 2048 | 1.09686e-04 | 2.28632e-05 | 1.21311e-05 | GEMM rel: 1.1e-5 @1024, 3.6e-5 @4096 (no K=2048 band) | exceeds @1024 band; inside @4096 band |
| OPROJ_GEMM_GEMMA_HD512 | 8 | 2560 | 4096 | 2.44421e-04 | 9.93033e-05 | 2.41554e-05 | GEMM rel 3.6e-5; abs 2.6e-4 @K=4096 | NO -- rel (abs inside) |
| LMHEAD (GEMV) | 1 | 262144 | 2560 | 9.52441e-05 | 2.89904e-05 | 1.53228e-05 | GEMV rel 1e-5 (all K) | NO -- rel |
| LMHEAD (GEMM) | 8 | 262144 | 2560 | 1.08321e-04 | 2.89904e-05 | 1.48612e-05 | GEMM rel: 1.1e-5 @1024, 3.6e-5 @4096 (no K=2560 band) | exceeds @1024 band; inside @4096 band |

Contrast (pure FP16 accumulate, same log): max_rel 0.094--0.390,
max_abs 0.52--1.50 across all rows -- disqualifying as ever; the
FP32 policy remains load-bearing at production shapes.

## Control -- the harness reproduces F16-007 exactly at N=32 (run_ctrl.log)

Same kernel code, seed, and stats at the F16-007 filing shape N=32:

| Row | K | max_abs (ctrl) | F16-007 measured | max_rel (ctrl) | F16-007 measured |
|---|---:|---:|---:|---:|---:|
| GEMV | 4096 | 9.99423e-05 | 1.00e-4 | 4.76269e-06 | 4.77e-6 |
| GEMM | 4096 | 1.28421e-04 | 1.29e-4 | 1.79404e-05 | 1.80e-5 |

The control matches F16-007's measured rows to 3 significant
figures. The production-N exceedances above are therefore NOT a
harness defect: they are the same kernels, with the same error
distribution (rms_abs at K=4096 GEMV: 2.80e-5 @N=32 vs 2.45e-5
@N=2560; GEMM 2.86e-5 vs 2.42e-5), where max_rel -- a maximum over
outputs -- is taken over 80x more outputs (2560 vs 32; 262144-row
lm_head sampled at 774). max_abs stays inside every filed abs band
at its own K (GEMV K=4096: 1.59e-4 <= 2e-4; GEMM K=4096: 2.44e-4
<= 2.6e-4).

## GATE VERDICT: FAIL -- named finding F16-131-BAND-N-SCOPE

Per the slice gate (per-kernel error filed vs F64 reference at
production shapes; band-enforced against the F16-007 filed bands),
the measured max_rel at production output counts EXCEEDS the filed
rel bands on the rows marked NO above -- most sharply
OPROJ_GEMM_GEMMA_HD512 (9.93e-5 vs filed 3.6e-5 @K=4096) and
OPROJ_GEMV_GEMMA_HD512 (3.02e-5 vs filed 1e-5). The gate therefore
FAILS as filed. This record does not re-define the bands to make
it pass.

Finding F16-131-BAND-N-SCOPE: the F16-007 rel bands are
max-statistics filed at N=32. A max over outputs grows with the
output count even when the underlying per-output error
distribution is unchanged (control-proven above: identical kernel,
identical rms, F16-007's own numbers reproduced at N=32). As
filed, the rel bands cannot be met at production N by a kernel
with F16-007's own measured error distribution. The accumulation
itself is sound -- FP32-acc everywhere (F16-129), max_abs inside
the filed abs bands, rms unchanged from the filing shapes -- what
is out of scope is the BAND, not the kernel. No engine fix is
owed or made. The remedy is a band decision, not code: re-file
the GEMV/GEMM rel bands at production output counts (or grade
these paths on max_abs/rms) in a future slice or by Volmarr's /
the keeper's direction. F16-132+ scopes are unchanged.

## Scope notes

- Kernel-level bench of the accumulation pattern (the F16-007 /
  F16-130 method), not a full-model soak; the actual engine GEMV /
  GEMM paths these routes use were classified FP32-acc by source
  audit in F16-129, and this bench measures that accumulation
  pattern's error at the production K/N the routes carry.
- Inputs uniform [-1,1] (F16-007 convention); larger-magnitude
  activations scale abs error roughly linearly; rel is the
  portable claim -- and the one that fails as filed, above.

## RE-FILING -- production-N bands (2026-12-07, Volmarr's band decision, Road 1)

Decision: Volmarr, 2026-12-07 ~20:21 EST (main chat; recorded in
CAMPAIGN_STATE.md). Road 1 approved: re-file the F16-007
relative-error bands at production N for the o_proj and lm_head
paths, per production shape/K, keeping max_abs and rms as
co-gates. NO engine code changes -- none are owed; accumulation
is sound (FP32-acc everywhere per F16-129). On this re-filing,
F16-131 closes as PASS on the corrected scope, and finding
F16-131-BAND-N-SCOPE is resolved by band re-scope, not by kernel
change. The original N=32 filing above and the original FAIL
verdict at that scope are preserved unchanged -- they remain
the correct verdict against the bands as originally filed.

Margin: every re-filed band below = 2x the measured maximum
from run1.log, rounded up to two significant figures -- the
same 2x convention F16-007 itself used to file its bands
(PRECISION_BOUNDS_GPU.md: "Filed bound = 2x the measured
maximum, rounded up"). No band is set to the measured value
itself; each carries the stated 2x headroom over it.

Co-gate rule: where an F16-007 filed max_abs band exists at the
row's exact K and the production-N measured max_abs sits inside
it, that tighter original abs band is RETAINED as the binding
abs co-gate (it is not loosened). Where no exact-K abs band was
filed (K=2048, K=2560), the abs co-gate is filed here at 2x the
production-N measured max_abs. rms_abs had no F16-007 filed
band; its co-gate is filed here at 2x the measured rms_abs.

### Re-filed production-N bands -- FP32 accumulate (engine policy)

| Row | M | N | K | Meas max_rel | Re-filed rel band (2x) | Abs co-gate | Meas rms_abs | rms co-gate (2x) | Verdict |
|---|---:|---:|---:|---:|---:|---|---:|---:|---|
| OPROJ_GEMV_GEMMA_HD256 | 1 | 2560 | 2048 | 1.41222e-05 | 2.9e-05 | 2.2e-04 (2x meas 1.09686e-04; no exact-K band filed) | 1.17127e-05 | 2.4e-05 | PASS |
| OPROJ_GEMV_GEMMA_HD512 | 1 | 2560 | 4096 | 3.02489e-05 | 6.1e-05 | 2.0e-04 RETAINED (meas 1.58631e-04 inside) | 2.44828e-05 | 4.9e-05 | PASS |
| OPROJ_GEMV_LLAMA | 1 | 2048 | 2048 | 1.41222e-05 | 2.9e-05 | 2.2e-04 (2x meas 1.09686e-04; no exact-K band filed) | 1.16974e-05 | 2.4e-05 | PASS |
| OPROJ_GEMM_GEMMA_HD256 | 8 | 2560 | 2048 | 2.28632e-05 | 4.6e-05 | 2.2e-04 (2x meas 1.09686e-04; no exact-K band filed) | 1.21311e-05 | 2.5e-05 | PASS |
| OPROJ_GEMM_GEMMA_HD512 | 8 | 2560 | 4096 | 9.93033e-05 | 2.0e-04 | 2.6e-04 RETAINED (meas 2.44421e-04 inside) | 2.41554e-05 | 4.9e-05 | PASS |
| LMHEAD (GEMV) | 1 | 262144 | 2560 | 2.89904e-05 | 5.8e-05 | 2.0e-04 (2x meas 9.52441e-05; no exact-K band filed) | 1.53228e-05 | 3.1e-05 | PASS |
| LMHEAD (GEMM) | 8 | 262144 | 2560 | 2.89904e-05 | 5.8e-05 | 2.2e-04 (2x meas 1.08321e-04; no exact-K band filed) | 1.48612e-05 | 3.0e-05 | PASS |

Notes on scope of the re-filed bands:

- These bands apply ONLY to the o_proj and lm_head paths at the
  production shapes/K in the table (FP32 accumulate, F16 storage,
  F32 output, uniform [-1,1] inputs, F16-007 stats convention).
  They do not amend the F16-007 N=32 bands for any other path or
  shape; the N=32 filing stands as filed for its own scope.
- lm_head max_rel is over the F64-reference sampled outputs
  (nsamp 774 for M=1, 6192 for M=8), exactly as measured and
  stated in the method section above; the re-filed lm_head bands
  grade that same sampled statistic. No row is left unfiled:
  every production row measured in run1.log carries a re-filed
  rel band and both co-gates above.
- Pure-FP16 accumulation remains disqualifying (measured max_rel
  0.094--0.390 on these rows); nothing in this re-filing clears
  any FP16-accumulate path.
- Cross-reference: PRECISION_BOUNDS_GPU.md (the F16-007 filing,
  campaign folder -- it is not an in-tree doc) carries an
  appended dated note pointing here; its original N=32 table is
  preserved unchanged.

## GATE VERDICT (corrected scope): PASS -- F16-131 CLOSED

Against the re-filed production-N bands above, every measured
row sits inside its rel band with the stated 2x headroom, and
inside its max_abs and rms co-gates. Finding
F16-131-BAND-N-SCOPE is RESOLVED by band re-scope. No engine
code was changed in this slice or in this re-filing.
