# B04 — Per-head softmax and the emulation defect

**Sága | RuneForgeAI Research Skald · 2026-12-28 · Research specification**

## An unusually useful negative result

The public compiler project documents a specific software simulation discrepancy in [its SDK-native cosine drift investigation](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-native-cosine-drift.md). Its authors reconstructed intermediate attention results from raw QK scores and found normalization spanning combined attention heads instead of each head's keys independently. Its [status report](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) states this was present in SDK_NATIVE and SDK_BIT_EXACT even for the working TinyStories baseline; coherent on-device base-scope generation contradicted the idea that the same defect was necessarily present on silicon. The lesson is that software simulation can misrepresent the numerical contract rather than simply approximate it. The exact SDK behavior is an author observation tied to the pinned revision and version, not a claim about all future releases or every silicon softmax kernel.

The reported author ablations on TinyStories additionally identified degradation with a fused attention-mask choice, especially beyond single cached token attention. That is a different question from the head-axis normalization failure. Rendering one good paragraph is useful evidence, but cannot prove every mask and position behaves correctly. A general model backend needs independently defined attention semantics and a controlled proof harness.

## Define axes before layouts

For batch b, query head h, query token t and key position k, scores are

    S[b,h,t,k] = dot(Q[b,h,t,:], K[b,g(h),k,:]) / sqrt(d_head) + M[b,h,t,k].

The map g(h) selects the appropriate key head in grouped-query attention. Score scaling and position/mask operations must match the model exactly. Compute P[b,h,t,:] = softmax(S[b,h,t,:]) over k only. Context output uses V of the same selected key head and key index: C[b,h,t,:] = Σ_k P[b,h,t,k] V[b,g(h),k,:]. Head mixing occurs later in the output projection, not in softmax's denominator.

A physical tensor may tile keys, flatten head×key, or interleave feature lanes. None of that changes the mathematical reduction axis. A typed layout descriptor should explicitly map physical coordinates to b,h,t,k and validity, including padding. The reduction may span multiple physical blocks corresponding to one logical key axis, but may never include a different h. Grouping multiple query heads with one K/V head does not merge their score normalization because their Q values differ.

For a minimal two-head, two-key example scores of head zero are [0,0] and head one [ln(3),0]. Correct head probabilities are [1/2,1/2] and [3/4,1/4]. An incorrectly global softmax produces [1/6,1/6] and [1/2,1/6] because the combined exponentials total six. Head sums become 1/3 and 2/3 instead of one. The outputs are scaled per head by these factors. If the final projection happens to amplify dominant heads or later normalization masks overall magnitude, final cosine may look deceptively normal. Inspect head sums directly.

## Numerically stable normalization

For each nonempty valid key set U, let m=max_{k∈U} S_k. The stable formula is

    P_k = exp(S_k-m) / Σ_{j∈U} exp(S_j-m) for k∈U,
    P_k = 0 otherwise.

Subtracting m bounds every exponential by one and leaves denominator positive with at least one term one. At low precision, quantization of score differences near zero changes attention allocation; if the maximum is computed using a different scale than the other scores, subtraction itself is invalid unless converted. Reduction maximum must respect the logical per-head set and mask. An additive finite negative sentinel may fail when valid logits are very negative or the sentinel is saturated; a validity predicate is safer at the semantic level. Fully masked rows require an explicit model-defined policy, often zero output or unsupported invocation, rather than silently dividing zero by zero.

For a long key list, streaming softmax can combine tile summaries with stable rescaling. A tile has maximum m_j, sum l_j=Σ exp(S-m_j) and numerator vector o_j=Σ exp(S-m_j)V. To combine tiles a and b, set m=max(m_a,m_b); then l=e^(m_a-m)l_a+e^(m_b-m)l_b and o=e^(m_a-m)o_a+e^(m_b-m)o_b. The final context o/l equals full stable softmax in exact arithmetic. Empty invalid tiles need identity handling; subtracting negative infinity from itself creates NaN. The formula is a useful mathematical specification and candidate if a documented backend offers the required operations, not a claim about any native device instruction.

The local derivative of softmax with respect to input scores is J=diag(P)-P P^T. If all scores in a given head are shifted by the same constant, softmax is unchanged. This invariance is an excellent experimental oracle: shifting only one head should not affect any other head or itself. Under accidental global normalization it does. Shift per row and head by large positive and negative offsets while preserving representability; avoid introducing expected input quantization changes unnoticed.

## Validation ladder

Build a small synthetic attention fixture with two heads, two queries and three keys, each value vector a distinct coordinate basis. Then the output directly exposes each probability without requiring intermediate taps. Choose scores through simple dot products, e.g. Q=[1,0] and corresponding K first coordinate target score multiplied by sqrt(d_head). For GQA tests, two Q heads share the same K/V but receive different query vectors; explicit duplication can serve as a mathematically equivalent comparator. One head can use all equal scores while the other is concentrated on one key. Test expected sums, probability order and the exact value-basis context.

For masking, place a very large positive score on an invalid key. It must contribute exactly zero. Shift that invalid score across orders of magnitude and observe no change. Check causal t=0 has only one valid key and output equals its value; t>0 exercises multiple keys. Use sliding-window start and end boundaries where model support requires it. If position arithmetic is wrong, an attractive final result can still attend outside its intended context. Compare valid-mask trace digest and position IDs across all references.

For each head, compute L1 probability difference, KL divergence with a declared near-zero policy, max difference, sum residual and masked-mass leak. Context reconstruction must compare both relative L2 and cosine; a uniform scale discrepancy often escapes cosine. For a black-box attention graph, choose diagnostic values that separate heads before output projection. If output boundaries cannot expose enough information, mark the claim unverified instead of inferring exact internal state from a final logit.

A test matrix should separately isolate pure attention, mask fusion and cached versus recomputed prefixes. Recomputed full-prefix control is essential; a cache fault cannot explain a no-cache failure. Teacher-force identical token IDs so divergent earlier token selection does not change attention inputs. Check software references against the mathematical fixture independently, and hardware only in an authorized later pass. DFC emulation may be an optional comparison but is neither truth oracle nor mandatory dependency.

## Æsir design commitment and sources

Propose logical axis-aware attention descriptors and explicit evidence records in native Mojo, on [Æsir baseline](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/60c0f8a24fab9b19002f7d0edddc997ff3728229). Ordinary checkpoint metadata drives head dimensions, GQA, attention masks and scaling. No proprietary operations or device formats are assumed. Missing verified capabilites mean unsupported, never a hidden CPU LLM fallback.

Primary mathematical sources: [Vaswani et al., Attention Is All You Need](https://arxiv.org/abs/1706.03762); [Milakov and Gimelshein, Online normalizer calculation for softmax](https://arxiv.org/abs/1805.02867); [Ainslie et al., GQA](https://arxiv.org/abs/2305.13245). Pinned external findings linked above. This study contains derived examples, not adapted third-party source code.
