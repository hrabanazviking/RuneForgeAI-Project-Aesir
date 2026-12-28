# F06 — Synthetic numerical oracles and stage-gated model-quality evidence

**Sága | RuneForgeAI Research Skald | 2026-12-28.** Independently authored examples and experimental plan, not actual benchmark results.

## A reference must be independent of the implementation it judges

The [community SDK native finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-native-cosine-drift.md) reports incorrect normalization across heads in emulation despite some near-perfect aggregate logit cosines. The [larger prefill finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/large-checkpoint-prefill-drift.md) reports a compiled checkpoint with substantial physical fidelity loss. The [cache](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tbt-cache-read.md) and [tokenizer](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tokenizer-bos-mismatch.md) findings then show how independent mistakes compound. A single test of plausible English or high cosine may therefore be false reassurance.

This plan takes standard transformer mathematics as the reference, with original small fixtures that reviewers can compute by hand. Offline reference computation is not serving inference and must be explicitly separated from the live path. The [Æsir no-CPU policy](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_NO_CPU_INFERENCE.md) remains a binding constraint. Do not perform a CPU shadow or fallback on the Pi.

## Fixture A: output projection and vocabulary indexing

Let hidden vector h=(2,−1) and output projection rows W0=(1,1), W1=(−1,3), W2=(0,4), W3=(2,−2), W4=(−2,−1). The logits are (1,−5,−4,6,−3). Argmax is token index 3. Splitting these five rows into partitions of sizes two, two and one should return exactly that ordered vector. If the final partial partition is padded, padding must never appear as a real token. This example tests both numerical projection and ordered concatenation.

Now define a second input (−1,2) yielding (1,7,8,−6,0); independently verify class 2 is top. If the two outputs are transposed or vocabulary labels are reordered, token index may be wrong even if sorted logits match. The fixture is deliberately small, with negative values and a partial vocabulary block, to discriminate axis mistakes rather than benchmark speed.

## Fixture B: per-head attention normalization

For one query position and two valid keys, let head zero scores (0,0), head one scores (ln 3,0). Reference softmax distributions are (1/2,1/2) and (3/4,1/4). Choose values for head zero (2,6) and head one (10,2). Expected attention outputs are 4 and 8. Suppose a faulty emulator normalizes combined score exponentials (1,1,3,1) to (1/6,1/6,1/2,1/6): its head outputs become 4/3 and 16/3, and both violate per-head mass. The differing head offsets create a strong signal. Require both the output and normalization invariant where legitimately observable.

A second fixture masks the second key in head one. Reference output changes to 10 for that head, while head zero remains 4 if its mask is unchanged. Masked logits contribute zero probability, not merely a smaller normalized value. Test all masked separately: the model's declared policy determines whether that row is invalid or has a defined sentinel output. Never accept unexplained NaN or infinity simply because it appears in a reference emulator.

## Fixture C: cache axis integrity and future-token contamination

Let a logical cache contain two heads, three positions and scalar values. Define V(h,t)=100h+10t+1. Thus the first head values are 1,11,21 and second head 101,111,121. Uniform attention across valid positions yields (11,111). For a next-token step extend the sequence with values 31 and 131, and choose mask excluding position zero; expected averages are (21,121). This is a semantic cache example; no device representation or serialization encoding is assumed.

Three metamorphic properties follow: cached and recomputed outputs agree on identical logical history; a future position not admitted by the mask has no effect even if filled with a conspicuous sentinel; appending a valid position affects only the declared sequence. If a layout accidentally exchanges head and time, unique sentinel values make the error visible. A cache validator should also assert token-count and position metadata before and after a rejected request. State preservation is as significant as correct output.

## Fixture D: independent normalization and quantization

For a vector a=(3,4), mean square is (9+16)/2=12.5. RMS normalization with scale vector s=(2,1) and declared epsilon ε gives output (6/sqrt(12.5+ε),4/sqrt(12.5+ε)). A test at a=(0,0) requires the documented epsilon convention; omission can yield a division problem. Test nonuniform scales and choose ε explicitly. The expected values can be constructed in high precision. Do not compare downstream natural-language output alone.

For an invented symmetric scalar quantizer with step q=0.25, values (−0.5,0.75,0,1.12) map to integers (−2,3,0,4) under nearest rounding and reconstruct (−0.5,0.75,0,1.0). Absolute errors are (0,0,0,0.12), within half a step for representable nonsaturated values. This is not a claim about GGUF block formats or Hailo quantization. It is a check of independently declared rounding semantics. Test a boundary tie with specified rounding rule, saturation separately, and a scale change only when that transformation is actually authorized.

## Metric suite and thresholds

For corresponding reference r and candidate c vectors, define absolute error e_i=|c_i−r_i| and normalized L2 error ||c−r||₂/max(||r||₂,ε). Cosine is informative only when norms are nonzero. A positive scaled candidate p*r can give cosine one but wrong norm; track norm ratio too. For logits report argmax agreement, margin between best and second-best reference indices, top-k overlap and rank disruptions. A near-tie may legitimately flip because of declared quantization. A large reference margin flipping is strong evidence of a numerical problem.

Predeclare tolerance per fixture and dtype before inspecting results. Exact integer synthetic operations should use exact equality where specified. Float reference tolerance should account for independently chosen rounding and accumulation bounds; do not tune the threshold after seeing a failure. Quantized execution may have larger model-specific error, but it must remain within a validated accuracy baseline and not simply “look coherent.” Track loss of normalized attention mass, finite-value violations, cache invariants and deterministic greedy token agreement separately.

## Stage gates

1. Source/tokenizer invariants and exact token ids.
2. Float semantic IR math using tiny fixtures and deliberately wrong controls.
3. Quantized math with documented error bounds and controlled scales/outliers.
4. Authorized physical primitive proof (separate from host validation).
5. Tiny complete source-defined transformer, per-layer or isolated semantic verification.
6. Prefill, cached decode and repeated-session state equivalence.
7. Held-out ordinary checkpoints with measured increasing widths and context lengths; reference and device mode labels.
8. Speed and memory benchmark only after the required numerical gates pass.

No stage may silently inherit proof from an emulator or a vendor-compiled prepared model. [Æsir's historical source progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) already has host fixtures. Their value increases with explicit separation rather than inflated totals. This suite offers concrete discriminators for future authorized studies, not a promise that the native target can run them today.

## Test the test harness

For each fixture, retain at least one wrong candidate known in advance to fail. Examples include moving the final vocabulary weight to the wrong token index, admitting a masked future value, or using a single softmax denominator across heads. These mutation controls are independent of target behavior and show that a green test is not just an accidental constant comparison. The harness should report the first violated contract and the complete residual vector, not discard the details as soon as one scalar exceeds tolerance. Keep seeds, fixture versions and expected values under revision control; independently recompute reference values during review rather than trusting cached golden outputs. This small discipline matters more than adding thousands of practically identical cases.
