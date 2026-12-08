# FORMAT_MAP — F16-136 BF16 vs FP16 path parity

Base: Ugla main 88b77d75. Census: core qwen/llama F16 path +
extensions/gemma4 (raw: ~/src/gufo-f16-bench/parity136/census_*.txt;
311 half-cast refs, 307 BF16 refs in the F16-path trees). Harness:
parity136.hip.cpp (sha256 bea857ad…), run1.log, gfx1151, GPU flock.
Refs: F64/F32 over exact stored inputs (F16-007 convention).

## Exact swaps — error identically zero (band-neutral, PASS)

| # | Swap | Site | Proof |
|---|------|------|-------|
| 1 | F16 weight -> FP32 widening, decode GEMV/QKV | qwen gemv.hip:84, qkv.hip:61,195 (F16-087) | exhaustive: 63490/63490 non-NaN F16 patterns widen exact |
| 2 | BF16 weight -> FP32 widening (parity baseline) | gemv.hip:105, ggml_gemm.cpp:53 | exhaustive: 65282/65282 patterns exact |
| 3 | BF16 -> binary16 weight conversion at upload (gemma4) | device_model.cpp:248-290,562-596; gemv.hip.cpp ConvertBf16ToHalf | exhaustive over all 65536 BF16 patterns: in the guarded range [2^-17, 65504] 8450/8450 exact, 0 changed; 28674 patterns sit in the overflow range and the loader FAILS the load if any converted tensor contains one (overflow counter checked per tensor) — no silent saturation |

## Activation rounding — prefill hipBLAS (the BF16/FP16 mirror pair)

| # | Swap | Site | act-only rel (K=256/512/2560/4096) |
|---|------|------|------|
| 4 | FP32 act -> F16, F16 hipBLAS GEMM (FP32 compute/out) | hipblas_gemm.hip:58 LaunchHipblasGEMMF16 | 1.81e-04 / 1.78e-04 / 1.85e-04 / 1.74e-04 |
| 5 | FP32 act -> BF16, BF16 hipBLAS GEMM | hipblas_gemm.hip:26 | 1.34e-03 / 1.53e-03 / 1.45e-03 / 1.30e-03 |

Verdict: NOT zero, by design (half-precision GEMM input), but the
F16 swap is 7.4x finer than its BF16 counterpart at every K — a
BF16<->FP16 path swap never makes the F16 path the less accurate
one. Total (F16 weights + act) rel: F16 2.2-2.7e-04 vs BF16-act
1.35-1.53e-03. PASS (parity holds, F16 dominates).
Adjacent BF16 staging copies on the BF16-model prefill road
(RMSNorm out_bf16 prefill_norm.hip:93, SwiGLU out_bf16
prefill_swiglu.hip:32, attention context out_bf16
attention_batched.hip:239) are the same rounding class as #5 and
are not taken by the F16 hipBLAS road. Quant-shard dequant->BF16
scratch (prefill_gemm.hip LaunchDequantizeToBf16) and the FP16
quant-GEMM road (prefill_fp16.hpp) serve quantized weights, not
the F16 rung; named here, out of scope by the roadmap wording.

## Attention / MoE half stagings (gemma4 WMMA + qwen F16 KV)

Measured at D=256/512, T=1024 keys, synthetic unit-variance inputs:

| # | Swap | Site | Effect | Verdict |
|---|------|------|--------|---------|
| 6 | Q FP32 -> _Float16 WMMA fragments | attention_wmma.hip.cpp:365 | prob maxabs 1.08e-04 (D256) / 1.97e-04 (D512) | NOT band-neutral vs the decode road's filed prob band (1.5e-06, F16-133) — named FORMAT-136-A |
| 7 | K staged __half in LDS + KV cache __half storage (gemma4); qwen F16 KV cache __float2half_rn (attention_batched.hip:60) | attention_wmma.hip.cpp:296,404 | prob maxabs 2.29e-04 / 7.37e-04; V-rounding out_rel 1.92e-04 / 1.90e-04 | NOT band-neutral on probs — named FORMAT-136-A (same class) |
| 8 | Softmax probs -> __half p_lds before S.V | attention_wmma.hip.cpp:302,1263 | prob maxabs 8.2e-05 / 1.08e-04; S.V out_rel 2.08e-04 / 1.76e-04 | NOT band-neutral — named FORMAT-136-B |
| 9 | MoE prefill SaturatedHalf epilogue staging (clamp + round, x2 sites) | moe_prefill.hip.cpp:184,543,571,1306 | elem maxabs 1.95e-03 @|v|<=8; downstream dot rel 7.50e-06 @K=2560 | band-neutral (inside GEMV-class bands, F16-131) PASS |

FORMAT-136-A/B: the WMMA prefill road is half-fragment by
construction (WMMA inputs are half; there is no FP32-fragment
WMMA road on gfx1151 in-tree). These stagings are pre-existing,
deliberate, and bounded above at prob 7.4e-04 / out_rel 2.1e-04
on adversarial synthetic data — but they are NOT proven
band-neutral against the scalar decode road, and this slice does
not remove them: removal means a new FP32-score prefill road, a
successor-slice decision. Filed plainly, not papered over.

## Gate verdict: PASS on parity, with named findings A/B

Every BF16<->FP16 swap in the F16 path is either exact (1-3),
F16-finer than its BF16 mirror (4-5), band-neutral (9), or a
named bounded finding (6-8). No silent swap makes an F16-path
output worse than the corresponding BF16-path output.
Limitations: kernel-level harness on synthetic inputs (no
in-engine per-swap trace hook); A-111 probe not re-run per swap
(no engine code changed in this slice — the probe tests the
unchanged engine); WMMA numbers at T=1024, D=256/512 only.
