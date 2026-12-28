# D04 — Typed execution boundaries and the difference between bytes and tensors

**Sága | RuneForgeAI Research Skald · 2026-12-28 · research only**

## Independent evidence

The independent compiler's [output shape finding][shape] and [RoPE width finding][rope] document that semantic tensor expectations did not trivially follow from convenient host shapes. Its [cache finding][cache] identifies a difference in effective cache behavior between prefill and one-token generation. The reported larger-checkpoint [numeric drift][drift] is a reminder that a tensor can be present and populated but not faithfully represent its intended operation. These observations warrant an independently defined typed execution boundary for Aesir. They do not document a general device payload encoding, and the study makes no assumptions about any undocumented format.

The public [InferModel API][infer] separates configured model I/O, binding and inference. For the supported operations and artifacts it exposes, obtain shape, type and layout from the actual public contract. Aesir's native source design must generate a compatible representation through its own Mojo translator, not conflate a valid source buffer with a valid device input. Host-side parsing and formatting is acceptable; executing transformer layers on the Pi CPU is excluded.

## A semantic descriptor

A tensor descriptor needs logical name, semantic role, rank, dimensions, logical element type, storage element type, layout, strides where documented, quantization domain, ownership, and valid extent. Two tensors can both contain 1024 bytes while describing very different operations. A one-dimensional int8 vector of 1024 elements, a 16×32 float16 matrix, and a 2×128 float32 tensor have equal dense byte lengths. Only the declared semantics disambiguate them.

For dense storage with dimension list d, element width b bytes and no padding, storage requirement S=b×product(d). Compute the product using checked arithmetic before allocation. For non-dense storage the maximum addressed offset is the sum over axes of (dimension−1)×stride plus element width where all strides are positive and the layout explicitly permits that interpretation. Zero dimensions, unsupported negative strides, or incompatible storage bounds should be rejected under the relevant public interface's rules. Do not generalize this formula to proprietary compressed representations or assume that logical shape determines wire size.

For quantized values, a contract may define real x approximately equal to s(q−z), with positive finite s, integer stored value q and zero point z. This is the affine quantization abstraction, not a statement about Hailo's unpublished layout. A per-axis calibration needs a scale array that matches the documented axis and shape. If the public interface supplies already converted floating-point output, record that fact and avoid applying conversion twice. Quantization metadata must agree with the exact artifact and stream. A compiler recipe's scale cannot safely be substituted for the runtime artifact's metadata simply because both are called int8.

## Binding identity and lifetime

Use an immutable binding plan compiled from the public model description. Generate it at model admission rather than guessing shapes at every request. Its contract hash binds model identity, semantic role and declared I/O format. Distinguish host storage and device execution lifetime. On asynchronous submission retain all referenced memory until the documented completion permits reclamation. Avoid aliasing input/output if the interface does not explicitly allow it; reject partial overlaps before completion. A buffer from an earlier session must not be reused while cancellation is unresolved.

A transparent example: a numeric test expects a float32 output vector of length 16. A candidate returns 64 bytes. Before assessing quality, validate that the public output declares float32 vector length 16 and matches the expected layout. The same byte count could represent 64 uint8 values. Even interpreting a byte vector as floats can yield finite numbers by chance. Conversely a valid typed response may legitimately be quantized and require a documented conversion to compare with a float reference. A successful binding and valid extent is not the same as the correct numeric domain.

## Shape-sensitive autoregressive operations

Autoregressive inference often exposes conceptually distinct prefill and decode phases. Prompt position count, mask extent, attention head count, cache length and next-token selection need distinct semantic variables, not one repeated context integer. If a reference outputs token logits at all positions while another only at the final valid position, compare equivalent slices. If the returned vector is vocabulary-sized, verify the dimension against the actual declared vocabulary, not a padded implementation width. Any padding must be interpreted only when its public contract identifies valid elements.

Keep position computations independent of physical buffer dimensions. For sequence length P and generation history G, the next logical position is determined by the model's positional convention and exact effective tokens. A physical capacity C may exceed P+G, but unused allocated slots are not logically valid tokens. Do not imply that a buffer's full capacity extends attention visibility by itself.

## Proposed tests

All initial checks can be simulated entirely offline with deliberately small descriptors. Exercise equal-byte unequal-type cases, rank swaps, unexpected axis ordering, mismatched quantization array lengths, zero/NaN scales, checked-overflow products, buffer underflow and unsupported aliasing. Use a mock asynchronous completion delayed until after caller scope ends to verify that lifetime ownership remains valid. Inject failure before submission and after accepted submission; only the first unambiguously permits immediate retry from the original buffer state.

A supported artifact numeric verification, when separately authorized, should pin its actual public metadata and a known input value domain. Compare results at the same semantic stage against a saved reference. For quantized output include saturation counts and per-axis error statistics when applicable. Test a non-symmetric shape so an axis transposition does not accidentally pass. For example, a 2×3 matrix with distinct row and column patterns provides more orientation evidence than a square identity matrix. Test earliest appropriate observable stage first; a downstream argmax can hide large error in other dimensions.

A later source-native proof requires the same typed contract and numerical verification, together with provenance demonstrating actual accelerator execution. If there is no publicly supported submission surface for a desired representation, report that as the blocked requirement. Artifact loading, map-only validation and successful transport are valuable intermediate evidence but cannot replace computation. This preserves both the native Mojo objective and the user's prohibition on production CPU fallback or mandatory external precompilation.

### Distinguishing shape change from data error

A shape validator should produce a structured incompatibility record containing the expected descriptor hash and the observed public descriptor, with no inference bytes attached. For an offline adapter test, permute axes and then permute data separately. If the contract rejects the former and accepts the latter with a numeric mismatch, the two tests demonstrate different layers of checking. A shape mismatch must prevent numerical evaluation altogether. A numeric mismatch with matching shape must remain a measured result rather than being discarded as malformed input. This discipline is especially important for later comparison of prefill versus decode because their logical meanings need not match even when output storage size agrees.

[shape]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/output-shape-last-position.md
[rope]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/rope-input-widths.md
[cache]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tbt-cache-read.md
[drift]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/large-checkpoint-prefill-drift.md
[infer]: https://github.com/hailo-ai/hailort/blob/e7727f7482477e448f4c93b33dc62f9e5a30c3e7/hailort/libhailort/include/hailo/infer_model.hpp
