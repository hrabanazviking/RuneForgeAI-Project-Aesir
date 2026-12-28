# B01 — Integer quantization contracts, scale semantics and accumulator capacity

**Sága | RuneForgeAI Research Skald · 2026-12-28 · Research specification, not implementation or hardware proof**

## The engineering problem

A normal model-loading path must preserve exactly what a checkpoint means before considering how to execute it. Integer precision names do not reliably communicate the representation. Four-bit weights in a GGUF file can include block-dependent scales, additional offsets, packed metadata and format-specific subgroups. The phrase INT4 in an accelerator recipe may instead mean a compiler-selected internal tensor format. Treating the two as interchangeable is a silent fidelity failure, not a performance optimization. Æsir needs a logical tensor decoder, a numerical plan and an independently verified backend contract. They can be optimized together only after their boundaries are defined.

The external compiler's [quantization finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/quantization-recipe.md) reports a successful small-model recipe with mostly eight-bit activation and four-bit convolution weights, higher-precision embedding inputs and exceptions for extremely narrow or sparse convolutions. It also reports incompatibility between weight grouping and one specific bias-correction path, not evidence that groupwise quantization is intrinsically invalid. The [status report](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) says a group size of 128 did not apply to a specific 312-hidden, 1092-intermediate NanoLM model and a mixed 16/4/16 projection failed in parameter generation. These are compiler observations, not established restrictions on every silicon operation.

## Affine model and grouping

For a real scalar x, define q = clamp(round(x/s)+z, qmin, qmax), reconstruction xhat=s(q-z), positive scale s and representable integral zero point z. With round-to-nearest and no clipping, absolute scalar error is bounded by s/2; with clipping the error can exceed this. Define ties explicitly, including negative halfway values. A symmetric signed INT4 scheme may deliberately select [-7,7] rather than [-8,7]. Do not infer this choice from the storage nibble. A byte can carry two nibbles in either order, but the element layout is a checkpoint-format fact distinct from affine meaning.

Consider a row of a projection matrix W with eight entries and two contiguous four-element groups. Group 0 maximum magnitude is 0.35; group 1 maximum is 2.8. With symmetric [-7,7], scales become 0.05 and 0.4. A weight 0.08 reconstructs to 0.10 in the first group but zero in the second. Global row scaling would eliminate 0.08 in both. Per-output-channel scales vary across rows; per-group scales vary also along the reduction axis. Both may be necessary when rare large input columns dictate the dynamic range.

For y_j=sum_i W_ji x_i+b_j with block index g(i), exact decoded multiplication with shared input scale s_x is:

    y_j = b_j + s_x Σ_g s_w[j,g] Σ_{i in g} (q_x[i]-z_x)(q_w[j,i]-z_w[j,g]).

If input scales are group-dependent, the corresponding s_x[g] belongs inside the outer sum. Extending one large integer accumulator over groups having different product scales is generally wrong. Correct alternatives are segmented accumulators followed by scaling, or explicit conversion to a common adequately precise scale. The latter introduces rounding and overflow risk; establish an error budget before accepting it.

An affine dot-product implementation can use sums of raw integer products and correction terms:

    Σ (a_i-z_a)(b_i-z_b) = Σ a_i b_i - z_b Σ a_i - z_a Σ b_i + n z_a z_b.

This equation is useful for validation even if the backend exposes a different arithmetic path. For signed centered integer arithmetic, the direct centered form is easier to bound. For asymmetric unsigned inputs, compensation may create intermediate sums larger than the final cancellation result. Testing merely final values misses dangerous intermediate overflow.

## Accumulation and requantization

For centered integers bounded in magnitude by A and B, a sum of n products is within nAB. A signed t-bit accumulator must satisfy 2^(t-1)-1 >= nAB, plus bias and correction headroom if applicable. At n=4096 with symmetric INT8 centered 127 and INT4 7, the worst positive bound is 3,641,344. That fits signed 23-bit but not 22-bit. INT8×INT8 at n=4096 gives 66,064,384, requiring 27 signed bits. INT16×INT4 at n=4096 gives 939,495,424, fitting signed 31 bits narrowly before other terms; full signed INT16×INT16 can exceed 32 bits even for short reductions. Hardware capacity cannot be inferred from those mathematically necessary minima. Tiled reductions can change the local bound but not eliminate the need to sum tiles faithfully.

A scale conversion to output codes uses q_y=clamp(round(y/s_y)+z_y). If integer multipliers and shifts approximate the ratio m=s_x*s_w/s_y, a bound on the conversion error is proportional to the absolute accumulator times the multiplier approximation error. Example: an absolute sum of 500000 and multiplier error 10^-7 produces a 0.05 code error before rounding. Close ties can still change codes. The contract must specify whether partial tiles are rounded separately, whether saturated sums are recoverable, and whether a rounding tie has deterministic behavior.

Write these bounds into a backend-neutral planner, not assumptions about undocumented device internals. For checked shape arithmetic, use sufficiently wide host integers and reject multiplication overflow before byte allocation. Distinguish mathematical accumulation requirements from storage units. A buffer described as 16-bit may encode nonuniform values or an offset; it does not automatically imply a 16-bit accumulator.

## Independent test vectors

Start with eight-element synthetic weights and activations created for this study, not extracted from third-party kernels. Use two weight groups with distinct scales, a nonzero activation zero point, and signed inputs that exercise both positive and negative products. Generate a scalar reference using decoded values and high precision accumulation. Include all-zero inputs, all maximal same-sign inputs, exactly cancelling terms, a single occupied coordinate, negative halfway ties and a group with near-zero scale. A constant-weight group can be represented using a defined scale and codes; it must not yield NaN through division by zero. Test a tail group smaller than the advertised group size instead of silently dropping it.

For every fixture, store logical values, source format metadata, expected centered sums, exact reconstructed products and output tolerances. A permutation of input channels accompanied by the same permutation of weights must preserve the floating dot product; for grouped formats, move entire groups or requantize deliberately and compare the correct reference. A failed permutation may identify indexing rather than rounding. For two outputs with different channel scales, swap output channels and verify both data and scales travel together.

Then compare independent host calculations of operator-sized fixtures to any documented backend path after authorization. This is reference mathematics, not a CPU LLM execution fallback. Use no unpublished opcode or parameter encoding. If backend support for group scales or accumulator width cannot be verified, capability reporting must mark it unknown and the runtime must decline unsupported execution truthfully.

## Æsir integration and acceptance

At the [Æsir baseline](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/60c0f8a24fab9b19002f7d0edddc997ff3728229), propose a native Mojo quantization descriptor with logical axis names, integer domain, group extents, scale and zero-point interpretation, rounding and tail rules, accumulator bounds and source-format identity. Maintain three distinct errors: source checkpoint quantization loss, lowering/representation conversion loss and device arithmetic loss. Never credit the device for error already present in the file; never excuse lowering corruption as expected quantization noise.

An eligible backend plan must demonstrate that every projection has known scale semantics and that conservative arithmetic bounds fit the documented operation. An ordinary source checkpoint remains unmodified on disk. Derived artifacts, if required by a verified accelerator path, need content hashes covering source tensors and numerical policy so an old artifact is not reused across precision changes. DFC observations are comparisons only, not an installation prerequisite. Actual device benchmarking remains future, authorized work.

## Sources and boundaries

- [Jacob et al., Quantization and Training of Neural Networks for Efficient Integer-Arithmetic-Only Inference, CVPR 2018](https://openaccess.thecvf.com/content_cvpr_2018/html/Jacob_Quantization_and_Training_CVPR_2018_paper.html) — primary affine reference, equations independently derived here.
- [GGUF specification at ggml-org](https://github.com/ggml-org/ggml/blob/master/docs/gguf.md) — format reference, living document; actual import must pin supported format versions.
- External source commit c870419f7d6315e1277e06a9fa5eadd955b8e1af (linked above), Aesir commit 60c0f8a24fab9b19002f7d0edddc997ff3728229. No third-party code or hardware encodings reproduced.
