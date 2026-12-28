# B03 — RMSNorm, square precision and reduction contracts

**Sága | RuneForgeAI Research Skald · 2026-12-28 · Mathematical clean-room proposal**

## Evidence and distinction from attention faults

The external compiler's [SDK emulation finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-native-cosine-drift.md) reports that tapping the full weighted first RMSNorm on a Felladrin model yielded an SDK-native versus PyTorch cosine about 0.999999999998. Later norms diverged after a block boundary; this was evidence against blaming first-layer RMSNorm for that particular emulation failure. A separate [NanoLM investigation](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) identifies square precision as one candidate for a real quantization problem. These findings coexist. Correct float normalization in one architecture does not prove correct low-precision square and reduction across other checkpoints. Similarly, failure after a normalization tap does not identify the norm operation if the input itself was corrupted.

The authors also note that their graph expresses normalization and the following learned multiplication separately. A trace taken between those operations should never be compared to a reference that includes the learned gain. This is a general semantic issue, not dependent on those graph operation names.

## Mathematical reference

For vector x in d dimensions and gain gamma, RMS normalization is

    r² = (1/d) Σ x_i² + epsilon
    y_i = gamma_i x_i / sqrt(r²).

This differs from LayerNorm: no subtraction of the mean. Some checkpoint architectures store a gain offset or define a final multiplier differently; the loader must preserve the exact configuration. The value and placement of epsilon are equally important. Putting epsilon outside the square root changes the behavior particularly for small vectors; converting it prematurely into integer codes may reduce it to zero. A zero vector with positive epsilon yields all-zero output, never NaNs. Reject nonfinite values at planning or reference boundaries.

If x is approximately encoded as s(q-z), the squared terms are s²(q-z)², not s(q-z)². If x has differing scales per channel or group, factoring out one s² is incorrect. An accumulator holding squared codes needs a bound d A², where A is the maximum magnitude of centered codes. At d=1536 and centered signed INT16 magnitude 32767, the upper bound is approximately 1.649×10^12, requiring 42 signed bits. Actual activations can be less extreme but the mathematical worst case must be addressed by a verified split or sufficiently wide intermediate. Saturating before dividing by d cannot be repaired by increasing epsilon later.

One numerically stable technique for a nonzero vector chooses m=max_i |x_i| and computes

    u_i = x_i/m
    r = m sqrt(mean(u_i²) + epsilon/m²).

Then y_i = gamma_i u_i/sqrt(mean(u_i²)+epsilon/m²). This avoids an intermediate square of m while keeping u bounded by one. It is an algebraic identity over reals; extreme tiny m can produce overflow in epsilon/m², so choose a scale based on both m and sqrt(epsilon). A zero m requires a defined separate branch. On hardware, extra rescaling may introduce quantization and inference cost; only use if operations exist with documented semantics and the altered sequence passes numerical and timing tests.

## Precision sensitivity

The derivative of unweighted normalized output f_r(x)=x/r is the matrix J=I/r - xx^T/(d r³). Perturbing x by small e produces approximately J e. Along a radial direction high-amplitude x, the terms partly cancel; orthogonal error scales approximately 1/r. For small vectors with positive epsilon the amplification can reach 1/sqrt(epsilon). Multiplying by gamma can amplify or suppress each coordinate further. This explains why an accurate normalization reciprocal alone is insufficient: quantization of x may remove small but important directions before the reciprocal is applied.

A square error delta to the mean-square reduction changes inverse RMS by approximately -delta/(2 r³), provided |delta| is much smaller than r². Relative error is about -delta/(2 r²), so errors are particularly harmful when the true variance is tiny. A single extreme residual may dominate the sum: for d=1024, 1023 entries of magnitude 1 and one value 600, mean square is roughly 352.56. If the large value is clipped to 127 by an incorrectly interpreted scale, the corresponding mean square becomes 16.75. The ratio of correct to mistaken denominators is about 4.6. Every channel is scaled wrong even though only one was clipped. If instead the quantizer preserves 600 but loses all small entries, the denominator can be almost correct while the direction of the output becomes distorted. This motivates inspecting both reciprocal error and complete vector error.

## Decompose deliberately

A backend-neutral norm plan should treat range reduction, centered square, square-sum, mean, epsilon addition, reciprocal square root and learned multiplication as named semantic stages. The plan may fuse compatible stages under proven equivalence, but diagnostics should preserve the boundaries. The external report mentions a norm-decomposition and token-equalization path in a production-style recipe, with no measurable TinyStories improvement in the tested ablation. That is plausible on a model without extreme outliers but not evidence of universal benefit or absence of benefit. The future Æsir equivalent need not reproduce any proprietary transformation. A native Mojo planner can instead choose amongst mathematically defined strategies verified for its supported operations.

Splitting a reduction into groups requires a global denominator. Suppose four values [1,1,3,3] are split into two groups; averaging each group's mean squares weighted by group size gives global mean 5. Normalizing each group by its own RMS would map all four to 1, whereas the correct output is approximately [.447,.447,1.342,1.342] with unit gain and negligible epsilon. This is a useful fixture for catching accidental group-local normalizations. Tail groups require correct weight in the mean. A tiled implementation that averages tile means equally when the last tile is shorter biases the sum.

The learned gain should be applied in the model-defined orientation. A channel map crossing between residual and backend physical layout must carry gamma with the same permutation. If the transformation changes feature basis non-diagonally, gamma is not generally diagonal in the new basis unless the scaling is algebraically folded into a consumer as part of a consistent transformation. See B06 for rotation boundaries.

## Proposed proof fixtures

Produce vectors of zeros, all constants, one giant outlier, near-zero values around sqrt(epsilon), alternating signed values, odd dimensions and dimensions spanning plausible tile boundaries. Include gain patterns [1,2,-1,0.5] and a permuted version. Verify against an independent scalar high-precision reference at named stages. Use exact binary fractions where possible to distinguish finite rounding from layout errors.

Perform metamorphic tests: a positive global scaling x→c x approximates scale invariance only when epsilon is negligible; with fixed epsilon and small x it is not exact. Force both regimes and calculate the expected difference. Permuting x and gamma together must permute y. Flipping all signs of x must negate y. Replacing x by a vector with same absolute coordinates changes the sign pattern but leaves the RMS denominator invariant. A failed identity identifies a mathematical or layout mismatch without needing generated text.

Establish separate thresholds for sum, reciprocal and output; use relative tolerances when the reference is far from zero, absolute tolerances otherwise. Capture saturation rates, rounding mode and all stage scales. A modest denominator error may leave cosine near one because positive scalar multiplication leaves direction invariant; include magnitude reconstruction. A stage trace is admissible only if pressure and supported buffer paths allow it; do not change device state to obtain an unsupported tap.

## Æsir action and primary reference

Add a normalization semantic contract to the proposed native Mojo diagnostic layer at [pinned Æsir](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/60c0f8a24fab9b19002f7d0edddc997ff3728229), including epsilon, gain convention, reduction axis, supported precision and bounds. Require known mathematical behavior for every imported architecture. Tests in this document are proposals, no implementation or hardware proof. The ordinary source checkpoint remains the goal; no SDK/compiler prerequisite or CPU model fallback.

Primary mathematical source: [Zhang and Sennrich, Root Mean Square Layer Normalization (2019)](https://arxiv.org/abs/1910.07467). All examples and inequalities here independently derived.
