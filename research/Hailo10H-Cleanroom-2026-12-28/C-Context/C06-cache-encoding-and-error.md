# C06 — Cache quantization schema, scale lifetime, and propagated error

**Sága | RuneForgeAI Research Skald — 2026-12-28.** Independent analysis and proposed tests, not a newly demonstrated Hailo quantized cache feature.

## Evidence boundary

The independent compiler's [quantization study](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/quantization-recipe.md) reports that recipe choice, residual fusion and group duplication can interact substantially. Their TinyStories-25M A/B of bias correction on and off yielded very similar measured correlations and top-1 counts for that model; deeper architectures remain unverified. Their [cache-read study](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tbt-cache-read.md) states matching cache quantization parameters on both group edges during diagnosis; layout rather than scale proved decisive in that failure. No general native scalar encoding or undocumented accelerator cache codec follows from those observations.

Aesir's [source-model progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) records source-reader progress for low-bit GGUF formats and continued numerical encoding work. Weight encoding, activation encoding and persistent KV encoding are separate contracts: a reader able to decode Q4 weight blocks does not prove that the accelerator attention path accepts Q4 cache blocks.

## Proposed explicit schema

Define a codec per tensor and layer: scalar representation, signedness, bit order, block shape and axes, scale representation and layout, zero-point convention, rounding, clipping, padding, position of any metadata relative to payload, and whether encoding is fixed or dynamically derived. Include a version and a compatibility fingerprint shared by all writers/readers. An encoded ring entry must represent exactly one token's KV channels under the chosen layout or explicit multi-entry block lifetime rules.

For a simple symmetric b-bit signed quantizer with qmax=2^(b-1)-1, let x have block maximum magnitude m. If m>0, scale s=m/qmax; round to nearest (tie policy explicit), clamp q to [-qmax,qmax], decode y=sq. Zero block needs its own deterministic valid representation; a scale of zero cannot safely be used by a generic input division. A fixed affine codec instead uses y=s(q-z), where z is a specified integer zero point; raw zero bits may decode to a nonzero number. Validity is separate from payload. No code value acts as magic absence unless proven by defined encoding.

Example symmetric int4 qmax=7, block (0.2,-0.9,1.4,0.0), s=0.2. Codes are 1,-4 or -5 under explicitly selected tie-rule on -4.5,7,0; decoded values are 0.2,-0.8 or -1.0,1.4,0. The maximum error is 0.1 in ideal arithmetic. Encoded scale rounding also contributes error. If actual stored scale differs from ideal by delta_s, and q stays constant, extra reconstruction error is bounded by qmax*|delta_s|. Clipping destroys the no-overload error bound; calibration must count saturated values separately.

## Error propagation in attention

Let K_j and V_j denote one retained key/value for a query vector Q. Score z_j = Q dot K_j / sqrt(D). If reconstruction error E_j=K_hat_j-K_j has norm e_j, then by Cauchy-Schwarz |delta z_j| <= ||Q||*e_j/sqrt(D). If every channel error is bounded by epsilon, then e_j<=sqrt(D)*epsilon and the score error is at most ||Q||*epsilon. Near ties, even a small absolute score perturbation can materially change relative attention probability. Strongly separated keys are more stable.

Attention output O=sum_j p_j V_j. With approximate p'_j and V'_j, use the decomposition

    O' - O = sum_j (p'_j-p_j) V_j + sum_j p'_j (V'_j-V_j).

For valid normalized nonnegative probabilities, the second term's norm is bounded by max_j value reconstruction error. The first is bounded by max_j||V_j|| times ||p'-p||_1. This separates key-induced reweighting from direct value error. Quantize K alone, V alone, then both to isolate contributions. A joint quantization trial may obscure cancellation; even good resulting logits cannot prove each tensor is faithfully encoded.

A worked two-key example: D=1, Q=1, K=(0,0.2), V=(0,10). Ideal p1≈0.54983; O≈5.4983. If key reconstruction changes 0.2 to 0, O becomes 5, even with exact V. If value reconstruction also changes 10 to 9, O becomes 4.5. Compensation in a particular model distribution does not guarantee error control elsewhere.

## Scale storage and ring semantics

With 32 channels per block and one f16 scale per block, an int8 encoding occupies 32+2=34 bytes per block; int4 occupies 16+2=18 bytes. Relative to f16 raw 64 bytes, these are 53.125% and 28.125% respectively, before padding and any zero-point metadata. If a layer has H=4, D=64, and C=2048, K+V has per-token 512 values. Across C tokens raw f16 storage is 2,097,152 bytes; int8 block scheme needs 1,114,112 bytes, int4 needs 589,824 bytes, under the stated assumptions. These are illustrative arithmetic, not hardware capacity claims.

Scale and payload must be committed in the same logical transaction. A token replaced during ring wrap must not inherit the evicted token's scale. If block scales span multiple token entries, writing one token may force re-encoding neighboring entries and violate their committed identity. Token-contained blocks are conceptually simpler. If the physical runtime requires a different block geometry, define which cells own the scale, lifetime semantics, and partial-write rules before admitting it. Dynamic scale is part of state, not a static property of the model.

A one-token int8 cache can occupy less memory but consume greater compute and transfer time depending on device support. If decoding requires a temporary high-precision copy, peak simultaneously live memory may exceed raw storage. Capacity validation must include both packed and unpacked temporary regions, alignment, dequantization scratch and device allocator constraints. Compression does not automatically translate into throughput or wider usable contexts.

## Proof gates and open questions

Test all-zero and constant blocks, asymmetric extrema, tie cases, clipping, underflowed scales, NaN/Inf refusal, signed packing, odd final blocks, padding overreads, mismatched producer and consumer codec fingerprints, and actual overwritten scale replacement. Use a backend-independent reference that scores reconstruction error and per-token decoded values. Separately test end-to-end teacher-forced model transitions over long contexts, monitor top-k agreement, absolute error and drift versus an unquantized cache plan using the same source weights. A direct trace of scales is valuable only if supported by documented observation; synthetic instrumented graphs remain limited witnesses.

Use distinct codec IDs for prefill and decode candidates, rejecting mismatch unless a proven conversion is explicitly present. Performance evaluation, if later authorized on appropriate hardware, should report peak memory and prompt/decode throughput separately, with the same model and context policy. The open question is which cache numerical encodings are actually supported through the public native device interface; do not infer support from DFC recipe options or from ordinary weight-reader progress. No host model execution workaround is proposed.


A further regression witness separates quantizer drift from repeated re-encoding: hold a logical key unchanged across multiple decode steps and compare its decoded values after every acknowledged update. The cache scheme should not cause the untouched token's quantization error to compound merely because other slots receive new data. If the backend requires shared scale recomputation, record that behavior as a numerical transformation, and measure the resulting worst-case error under sequential writes. An unchanging token may experience large changes if its shared block contains newly introduced outliers. This test also helps discriminate an erroneous stale scale from intentionally adaptive encoding.
