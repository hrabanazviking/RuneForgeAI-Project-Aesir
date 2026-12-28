# C04 — Causal masks, per-layer sliding windows, and valid-row semantics

**Sága | RuneForgeAI Research Skald — 2026-12-28.** Original mathematical analysis and proposed tests; no experimental results claimed.

## Public evidence and limits

The external compiler authors report that implicit mask expansion repeated elements rather than entire head blocks, causing a fidelity regression. They avoided the ambiguous expansion by supplying a mask already laid out at its final head width. Their simulated comparison improved from about 0.951 cosine to 1.0. See [mask broadcast finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/attention-mask-broadcast.md). Their [sliding-window study](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sliding-window-attention.md) notes that their Mistral example had window 32 and cache 24; that test did not exercise the removal of positions beyond the window. The source also describes other independent errors in that model's output. Do not promote a compiled graph or successful API response to verified window behavior.

In Aesir the target is ordinary source model execution under Mojo's own translation, where attention policy must derive from source architecture rather than a special external graph. The [source-model progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) separates verified host capabilities from numerical execution. This proposed mask contract belongs near semantic graph admission.

## Formal policy

Let the query row have absolute position p and a candidate key column represent absolute position q. Let Vq denote key existence/validity and Vp denote query validity. For a causal global layer, allow(p,q) = Vp AND Vq AND (q <= p). For a causal local layer of positive inclusive window W, also require (p-q < W). A layer's declared special behaviors must be additional explicit policy terms; do not add a sink-token exception, local window, bidirectionality or padding convention because a model name suggests it.

For allowed pairs, the additive mask value is zero; for blocked pairs, conceptual negative infinity. A finite negative sentinel is an engineering approximation. Let raw unmasked scores be z_j, blocked sentinel additive value -M, and let max allowed score be a. If all blocked raw scores are bounded by b, the total blocked exponential numerator relative to the largest allowed numerator is at most Nblocked * exp(b-a-M). For M=100, b-a=20, 128 blocked entries, this upper bound is approximately 2.31e-33. But if an unsupported score path yields b-a=120, the same M is no longer sufficient. Quantized score saturation and addition order must also be accounted for. The bound is a proposed analytical requirement, not proof of the device's mask implementation.

In a correctly normalized row, sum of allowed probabilities is 1 minus leakage. If there are no allowed keys, softmax over mathematical negative infinities is undefined. Rather than allowing a padded row to propagate NaNs, define that invalid queries are discarded and cannot produce committed cache values, or establish a proven inert numeric representation that does not leak into other rows. A valid causal row should normally include its own valid key.

## Head broadcast as coordinate map

Choose logical attention-score coordinates (r,h,k) for row r, query head h and candidate key index k. If C candidate columns exist, a flattened vector representation with key contiguous within head maps index h*C+k. A shared mask row [0,blocked,0,blocked] with H=3 would flatten as three whole copies:

    0 X 0 X | 0 X 0 X | 0 X 0 X

Element repetition instead yields:

    0 0 0 X | X X 0 0 | 0 X X X

Only the former matches the stated map. If the score tensor uses different strides, mask layout must match those strides or the runtime must supply a verified conversion. Shape agreement at total width H*C does not establish score correspondence.

The upstream diagnostic helper [runtime input code](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/runtime/diagnostics/runtime_inputs.py) constructs a head-tiled mask and a byte representation for its runtime path. Those reported wire values are specific to that interface; they are not general native Hailo encoding rules. Aesir should keep an explicit logical policy distinct from whichever documented numerical representation supports it.

## Worked irregular geometry

Imagine a chronological candidate list of six keys: [invalid,4,5,6,7,8], and a three-row query block [6,7,8]. For full causal attention, the boolean mask rows are:

| p | invalid | 4 | 5 | 6 | 7 | 8 |
|---:|---:|---:|---:|---:|---:|---:|
| 6 | 0 | 1 | 1 | 1 | 0 | 0 |
| 7 | 0 | 1 | 1 | 1 | 1 | 0 |
| 8 | 0 | 1 | 1 | 1 | 1 | 1 |

For local W=3 inclusive, rows instead become [0,1,1,1,0,0], [0,0,1,1,1,0], [0,0,0,1,1,1]. This example is deliberately asymmetric: it exercises both causal and window restrictions and left-side invalidity. It also shows why a single shared local mask cannot serve every layer of a model alternating full and local attention. Rows for the first query agree; later ones differ. If the current backend can supply only a shared mask, such hybrid architectures must be refused or implemented through a mathematical plan able to distinguish layers. Treating a local layer as global is not approximate optimization; it changes the function.

The physical ring may list candidate columns in nonchronological slot order. One can permute the mask and associated K/V data identically: attention output is invariant to permuting key/value pairs and masks together because summation is permutation-invariant in ideal arithmetic. A plan that permutes only masks changes which token is visible.

## Proof matrix and numerical witnesses

A key mask test should not just compare language quality. Define a synthetic two-key context with equal scores and V0=0,V1=10. If both keys are visible output is 5, if only the first is visible output is 0, and if only the second is visible output is 10. Repeat with distinct head value pairs to detect broadcast defects. Add a future key with arbitrarily large raw score, and demonstrate that masking prevents its value from changing the output within the selected tolerance. Perturb a blocked key and V independently; with exact masking the result cannot depend on either.

Use W=1 (self only), W=2, W=C-1, W=C, W>C; a real window test must include p>=W and distinct historical values. Vary physical padding, ring wrap, and mixed-layer mask plans. For teacher-forced end-to-end models, compare logits around the first excluded key boundary. A query position just before the window threshold cannot discriminate a correct local path from an incorrect global one.

For invalid padded query rows test that output-row selection stays on the final valid input, cache valid length excludes padded rows, and future decoding cannot observe their values. A native compiler should report unsupported masks at admission rather than silently substitute a different policy. Any proposed mask compression must prove round-trip reconstruction in the correct coordinate map.

## Open questions

The actual public native numerical mechanisms for score masking, finite sentinel precision, and separate layer policies need physical qualification. What granularity of observation can a device offer? Can masks be generated natively without redundant buffer writes? Which architectures require model-specific mask exceptions? The host contract and synthetic examples make these gaps falsifiable. They neither demonstrate hardware execution nor prescribe an external compiler or host CPU inference fallback.

