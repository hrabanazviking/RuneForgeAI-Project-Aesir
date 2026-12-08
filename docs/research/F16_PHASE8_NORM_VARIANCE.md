# NORM VARIANCE AUDIT — F16-132 (Phase 8)

- Date: 2026-12-07. Base: Ugla main @ cf487c54d36ca48c65f393a95a739b6d59241dfc.
- Branch: yrsa/f16-132-norm-variance. Worktree ~/src/gufo-f16-norm132 on purpleraider.
- Question (roadmap F16-132): does any norm compute its variance /
  mean-of-squares (the reciprocal-sqrt input) in FP16? Hand-written FP16
  variance overflows at ordinary activation scales: an activation of
  ~300 squares to 90,000, past the FP16 maximum 65,504, so an FP16
  sum-of-squares goes inf and the norm degenerates (the cited study's
  53% token flips). The fix, where needed, is FP32 variance.
- Method: source audit of every norm implementation in core
  (src/families + src/models/qwen + src/models/llama, the F16-129
  core scope) and the gemma4 extension (extensions/gemma4), plus a
  spot sweep of the other model ports. Every row cites file:line for
  the dtype of the value being squared and of the accumulator.
  "Variance dtype" = dtype of the sum-of-squares / variance
  accumulation and of the mean + rsqrt input. Storage dtype of the
  norm's input/output is listed separately where it differs.

## Verdict

**No norm in core + gemma4 extension computes variance in FP16.**
Every variance / mean-of-squares accumulation is FP32 on device and
FP64 in the CPU references. Binary16 appears only as *storage*:
inputs are widened to float before squaring, and normed outputs are
rounded to binary16 only after the FP32 scale is applied. **No fix
was needed and no engine code changed in this slice**; the gate is
closed by the adversarial-scale tests below, which are sensitive to
the defect class (their inputs square past the FP16 maximum).

## Table A — core (device)

| # | Norm | Site (variance computation) | Input | Variance dtype | Verdict |
|---|---|---|---|---|---|
| A1 | Qwen RMSNorm (decode) | src/families/qwen/kernels/norm.hip:23 `float sum_sq`, :50-51 mean+rsqrtf; CachedDim<5120> and generic paths | float* | FP32 | OK |
| A2 | Qwen PerHeadRMSNorm (QK-norm class) | norm.hip:80 `float sum_sq`, :95-96 | float* | FP32 | OK |
| A3 | Qwen BatchedRMSNorm (prefill) | src/families/qwen/kernels/prefill_norm.hip:39 `float sum_sq`, :82-83 | float* (optional BF16 *output* rounding after the FP32 scale) | FP32 | OK |
| A4 | Qwen BatchedPerHeadRMSNorm | prefill_norm.hip:141 `float sum_sq`, :158-159 | float* | FP32 | OK |
| A5 | Qwen FP16-output RMSNorm (HalfNorm / HalfNorm5120, LaunchBatchedRMSNormFp16) | src/families/qwen/kernels/prefill_fp16.hip:653 and :682 `float sum_sq`; inv at HalfNorm's rsqrtf line | float* input, __half *output* only | FP32 | OK |
| A6 | Llama RMSNorm + RMSNormRows | src/families/llama/kernels/llama_ops.hip:94 and :118 `float ss`, rsqrtf scale | float* | FP32 | OK |
| A7 | Qwen DeltaNet L2 norms (k/q) + per-head output RMSNorm | src/families/qwen/kernels/deltanet_decode.hpp:153 `float local_k_sq`, :295 `float val_sq`, :311-312 mean+rsqrtf | float* | FP32 | OK |
| A8 | Qwen vision encoder LayerNorm (true variance, two-pass centered) | src/families/qwen/vision/encoder.hip:168, float `sum[]` shared, mean then centered squares in float | float* (BF16 output) | FP32 | OK |

## Table B — core (CPU references)

| # | Norm | Site | Variance dtype | Verdict |
|---|---|---|---|---|
| B1 | Qwen ReferenceRMSNorm | src/models/qwen/oracles.cpp:15 `double sum_sq` | FP64 | OK |
| B2 | Llama RmsNorm | src/models/llama/forward.cpp:17 `double ss` | FP64 | OK |
| B3 | Qwen ForwardRMSNorm / SSM per-head norm | src/models/qwen/forward.cpp:135 -> B1 | FP64 | OK |

## Table C — gemma4 extension (device)

| # | Norm | Site (variance computation) | Input | Variance dtype | Verdict |
|---|---|---|---|---|---|
| C1 | ScaleRmsNormKernel (scaled embedding -> first norm) | extensions/gemma4/hip/kernels.hip.cpp:197 `float ss`, RmsScale :131-133 | float* | FP32 | OK |
| C2 | RmsNormKernel (plain row norm; vision-token + draft paths) | kernels.hip.cpp:215 `float ss` | float* | FP32 | OK |
| C3 | PostAttentionNormKernel (post_attn_norm + next attn/ffn norm, two variances) | kernels.hip.cpp:321 `float ss`, :330 `float ss2` | float* (optional __half copy of the *output*) | FP32 | OK |
| C4 | PostFeedForwardNormKernel (post_ffn_norm + next norm; also the PLE branch finish with ple_post_norm, executor.cpp:1800-1808) | kernels.hip.cpp:377 `float ss`, :386 `float ss2` | float* | FP32 | OK |
| C5 | NormRopeHead (QK-norm in kernels.hip.cpp path) | kernels.hip.cpp:427 `float ss` | float* | FP32 | OK |
| C6 | QkvPostKernel Q/K/V norms (QK-norm, strict-FP TU) | extensions/gemma4/hip/qkv_post.hip.cpp:186-196 `float total/ss`, RmsScale :79-81; second norm site :463-473 | float* (K/V stored binary16/q8_0 after norm) | FP32 | OK |
| C7 | PLE proj_norm — PleNormCombineKernel + PleNormCombineFusedKernel | extensions/gemma4/hip/ple_proj.hip.cpp:28 `__shared__ float sums[256]`, rms from sums[0]; fused twin :210 same | float* | FP32 | OK |
| C8 | MoeFinishKernel (post_ffn_norm_1/_2, post_ffn_norm, next norm — four variances) | extensions/gemma4/hip/moe.hip.cpp:767-800 `float ss_d/ss_m/ss_f/ss_x` | float* | FP32 | OK |
| C9 | MoE router row RMS (RouterLogit + TopK row scale) | moe.hip.cpp:91 and :228 `float ss` | float* | FP32 | OK |
| C10 | AttnOutputEpilogueKernel (fused PostAttentionNorm reproduction) | extensions/gemma4/hip/attn_epilogue.hip.cpp:137/:154, ss/ss2 via float VirtualBlockSum | float* | FP32 | OK |
| C11 | attention_wmma R3 reproduction of QkvPost K/V norms (D=256 and D=512 paths) | extensions/gemma4/hip/attention_wmma.hip.cpp:468, :559, :590 `float total` | float* | FP32 | OK |

## Table D — gemma4 extension (CPU / host)

| # | Norm | Site | Variance dtype | Verdict |
|---|---|---|---|---|
| D1 | Reference RmsNorm (all layer norms incl. QK-norm at reference.cpp:400-409, PLE post_norm at :486) | extensions/gemma4/reference.cpp:27 `double sum` | FP64 | OK |
| D2 | PLE proj_norm (CPU op) | extensions/gemma4/ple_proj.hpp:84-88 `float sumsq` | FP32 | OK |
| D3 | Vision reference RmsNorm (ln1, q/k/v norms, post norms, pooled) | extensions/gemma4/vision/reference.cpp:70 `double sum` | FP64 | OK |

## Table E — other model ports (spot sweep, outside the F16-129 core scope)

Every norm found computes variance in FP32; binary16 is storage only
(values widened via Bf16ToFloat / __half2float before squaring).

| Port | Sites | Variance dtype |
|---|---|---|
| deepseek_v4_flash | kernels/rocm/detail/ds4_rocm_norm.hip.hpp:25/:56 `float sum`; ds4_rocm_norm_rope.hip.hpp:7/:67/:251/:341 `float sum` (incl. head RMSNorm + QKV RMSNorm rows) | FP32 |
| qwen38_flash_next | kernels/rocm/kernels.hip.cpp:217/:255 `float ss` (RmsNormKernel + RmsNormCachedKernel, float* input) | FP32 |
| minimax_h3 (media) | dit_ops.hip.hpp:423 RmsNormKernel + :463 LayerNormKernel (float local/local_square, FP32 mean/variance, BF16 storage in/out); prompt_encoder_ops.hip.hpp:56 RmsNormKernel + :96 HeadRmsNormKernel (float local); video_vae_ops.hip.hpp:149 RmsNormKernel (float*) | FP32 |
| embedding_gemma2 | hip/ops.hip:51/:304/:472 float accumulators behind LaunchRmsNormToBf16 / LaunchRmsNormResidual / LaunchQkvNormRope (float* input, BF16 output) | FP32 |
| inkling2 | hip/kernels.hip rmsnorm_k (~:390) `float ss` (float* input, optional _Float16 output) | FP32 |
| NPU host ops (not GPU; F16-129 gap G3 territory, listed for completeness) | src/core/npu/host_ops.cpp:516 RmsNormRows / :536 RmsNormRowsBf16 — float Dot() sum-of-squares | FP32 |

## Non-norms excluded (named so the table is closed)

- extensions/gemma4/drivers.cpp:340-341 — a statistics helper (mean/
  stddev over doubles), not a model norm. FP64 regardless.
- extensions/gemma4/campaign/ — kv-harness experiment files, not
  shipped engine code.
- Sampler / top-k reductions and SSM recurrence state — F16-137 /
  F16-129 gap territory, not norms.
- The FP16 *storage* roundings after a norm (HalfOf / RoundActivation
  / BF16 outputs in A3/A5/C3) change the normed values' precision,
  not the variance dtype; format-swap grading is F16-136's slice.

## Adversarial-scale gate (activations x100)

New tests, all graded against FP64 references with inputs whose
squares exceed the FP16 maximum (pattern peaks x100 = ~300, squares
~9e4 > 65,504; an FP16 sum-of-squares would be inf and the outputs
NaN/wrong — the tests prove sensitivity by asserting that premise
on the host):

- gemma4.norm_variance_ops (extensions/gemma4/tests/
  norm_variance_ops_test.cpp, ctest -L gemma4): device RmsNorm,
  ScaleRmsNorm, PostAttentionNorm, PostFeedForwardNorm, QkvPost
  Q/K/V norms, and the PLE proj_norm (PleProjectPerLayerInputs) at
  x100 (PLE also x100 on its proj input class).
- Core: tests/models/qwen/hip/basic/elementwise_ops_test.cpp gains
  TestGpuRMSNormAdversarialFp16Overflow — LaunchPerHeadRMSNorm and
  LaunchBatchedRMSNormFp16 (the FP16-output norm) at x100 vs FP64.
  LaunchRMSNorm / LaunchBatchedRMSNorm already carried scale-100 /
  scale-30 rows in that test before this slice (recorded, not
  re-claimed).

## Fidelity

No engine code changed, so no fixture output can move: A-111
fixture grading is not owed. If a future fix touches a row above,
that row's fixtures take the A-111 treatment per campaign
convention.
