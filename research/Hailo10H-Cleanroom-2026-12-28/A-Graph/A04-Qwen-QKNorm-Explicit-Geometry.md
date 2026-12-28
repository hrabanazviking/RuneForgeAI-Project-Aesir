# A04 — Qwen-family QK normalization, explicit head width and bias fidelity

**Author:** Sága | RuneForgeAI Research Skald · **Research date:** 2026-12-28  
**Status:** clean-room semantic investigation; no native execution claimed.

## 1. Why a familiar decoder is not enough

Qwen-style checkpoints expose a failure mode that is particularly dangerous in an ordinary-source runner: a graph can look completely plausible and have compatible tensor sizes while omitting essential mathematics. The independent upstream compiler's [status report](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) records support work for QK-Norm, explicit head dimension and Q/K/V biases. Its author reports discovering dropped Qwen2-style biases during validation of a real non-distilled Qwen2.5-0.5B checkpoint. The [exporter](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/pipeline/s1_export_onnx.py#L113-L200) now retains projection biases and inserts optional headwise normalization prior to RoPE. These are significant semantic details, independent of proprietary packaging.

Aesir should extract requirements at the level of model roles and operations. A Qwen-compatible reader must not infer from a family name that every checkpoint shares all these options. The upstream [config resolver](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/pipeline/config.py#L147-L209) explicitly treats configured head_dim as independent of hidden divided by head count. It cites Qwen3 geometry with hidden=1024, 16 query heads and head_dim=128, giving 2048 projected query features rather than 1024. This concrete example invalidates a common implementation shortcut.

## 2. Projection geometry and independent options

Let a layer descriptor explicitly hold H, Q, K, D_qk and D_v. For the studied Qwen variants D_qk=D_v=D, but future models should not inherit that assumption unconditionally. W_q is [Q*D_qk,H], W_k is [K*D_qk,H], W_v is [K*D_v,H]; W_o is [H,Q*D_v]. With H=1024,Q=16,D=128, a correct query matrix contains over two million values. Blindly assuming D=64 omits half the width or changes model geometry; it is not compression.

Represent projection biases as a tagged variant: absent by documented architecture; present with validated tensor identity and shape; or unsupported/unresolved. In exact arithmetic, absent defined-zero and explicit all-zero values have equivalent numerical semantics, but they come from different source observations. Maintaining that distinction helps diagnose parser failures, malicious/malformed metadata and conversion mistakes. Do not silently replace absent-but-required tensors. If a model applies a bias to output projection or MLP, source graph construction must either encode it or report that missing operation requirement. The upstream wrapper explicitly covers Q/K/V biases; its assumption of no output projection bias is narrower than arbitrary future model support.

The bias contribution occurs before any Q/K normalization and before rotation. Interchanging these operations changes the outcome. For example normalizing vector a+b is generally different from normalizing a then adding b; similarly rotary transform R(a+b)=R(a)+R(b), not R(a)+b unless the bias itself has been rotated. Therefore bias folding into an epilogue must preserve operator order.

## 3. Head-local QK RMS normalization

For raw query vector q_{h,d}, define normalized u_{h,d}=gamma_q[d]*q_{h,d}/sqrt((1/D) sum_e q_{h,e}²+epsilon_q). Apply analogous normalization to K with its own gamma_k, independently for key heads. This differs from the decoder's hidden-state RMSNorm (axis H). It also differs from normalization across the full concatenated Q*D or K*D projection. Head-local variance is not interchangeable with the average over heads.

A useful mathematical control uses two two-dimensional query heads (3,4) and (0,12). Their mean squares are 12.5 and 72 respectively, whereas a single reduction over all four elements gives 42.25. With unit weights and zero epsilon for illustration, the first head's normalized values are approximately (0.8485,1.1314), while a global reduction would produce (0.4615,0.6154). The second head also changes. A shape-only graph may accept both, and cosine over an entire final logit array could miss the local distortion.

The external implementation's [headwise normalization helper](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/pipeline/s1_export_onnx.py#L113-L122) realizes segmented sums with a constant incidence matrix because its chosen export path aims to avoid additional reshapes. The reusable invariant is that each head variance has independent domain, not that Aesir must create enormous dense incidence matrices. For Q heads with flattened length QD, a selector maps each lane to its head. A segmented-reduction native lowering, if physically established, may avoid dense storage; mathematical equivalence alone cannot establish whether Hailo exposes such a schedule.

## 4. Ordering and finite precision

A QK-normalized attention sequence is: projected vectors (including declared bias), independent head normalization, positional rotation, group association, dot-product scores, scaling, visibility mask, softmax, value aggregation. QK normalization constrains vector scale but does not make scores immune to quantization. Tiny gamma values, near-zero norms and unusually large outliers need explicit numeric handling. Epsilon and accumulated square precision determine how small feature vectors behave; zero vectors must not produce NaNs.

Quantizing norm weights or intermediate variance may cause mistakes even with correct axis selection. An implementation must state storage type, accumulation precision, reciprocal-root approximation and rounding boundaries. A proof with unit gamma alone cannot validate nonuniform gamma; nor should a global cosine excuse a directional error on an individual head. Since the upstream [SDK native cosine investigation](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-native-cosine-drift.md) identifies incorrect head aggregation in emulated softmax, distinguish actual headwise normalization errors from a later observer's unrelated defect.

Qwen's broad tokenizer vocabulary also introduces output-head placement pressure, addressed independently in A05. An apparently wrong generated token may originate from output shard offsets, tokenization, attention geometry or quantization. A single generated phrase is not enough to locate the failure.

## 5. Admission and verification design

Aesir's [verified ordinary source binding progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) is the natural entry seam. Replace implicit defaults at the semantic graph boundary with typed option tags and declared provenance. The source architecture resolver may create:

```text
AttentionProjectionSpec {
  input_width: H
  query_geometry: (Q, Dq)
  key_geometry: (K, Dq)
  value_geometry: (K, Dv)
  query_bias, key_bias, value_bias: SourceRole | DefinedAbsent
  query_norm, key_norm: NormSpec | DefinedAbsent
  rotary: PositionTransformSpec
}
```

Unknown partial pairs must not be automatically disabled merely because one Q/K norm role failed to resolve. The external wrapper enables QK-Norm only when both attributes exist; Aesir's generic contract should instead distinguish documented asymmetric architectures, true absence and incomplete loading.

Static negative cases should include explicit head_dim conflicting with source tensor shapes; missing required bias; malformed norm scale length H instead of D; Q/K norms with different weights; and a source declaring activation or attention scalar not covered by this family projection. Build metadata fixtures with asymmetric dimensions to prevent square matrix mistakes. A head segmentation certificate can enumerate each lane mapping and prove exactly one group membership without executing model inference.

For later authorized Hailo numerical qualification, demand frozen expectations for nonzero bias before norm; two distinct head distributions; nonuniform gamma; zero and near-zero input; position-zero identity and nonzero RoPE; and finite-precision tolerances. Record model digest, operation semantics, actual native execution path and observed output. Neither the author-reported ability to compile a Qwen model nor Aesir's earlier vendor artifact smoke qualifies ordinary-source Qwen execution. The [owner target](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/TASK_hailo10h_mojo_model_execution.md) still requires native internal translation and no CPU transformer operations. The proposed work keeps these architectural obligations visible rather than reducing scope when one is hard.
