# B02 — Outlier diagnosis and adaptive precision budgets

**Sága | RuneForgeAI Research Skald · 2026-12-28 · Original design study**

## Why tiny models can still break

Parameter count predicts storage roughly, but it does not bound intermediate dynamic range. The external compiler team's [status report](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) identifies NanoLM-25M-Instruct as a revealing counterexample to its previous width-only story. At hidden size 312, its reported float emulation correlation against Hugging Face was about 0.98, quantized emulation 0.42, and silicon 0.52. A residual channel reached around 600, approximately one hundred times the median; the gated MLP products reached around 760 in a distribution with median 0.1. The authors localized severe losses to 8-bit gating products, softmax maximum reduction and RMSNorm square; the residual stream diverged substantially after layer six.

These figures are the author's hardware and emulation observations, not new measurements by Æsir. Pearson correlation here is not the same as uncentered cosine. The numbers alone do not prove that every later numerical fault has identical origin, but they justify a dedicated outlier investigation independent of shape, cache or tokenizer issues. A robust general loader must discover sensitive tensors rather than hard-code a few known model names.

## Statistics that expose the hidden risk

An activation tensor X indexed by layer, token, operation and channel needs more than global minimum and maximum. Compute finite count, zero fraction, mean, RMS, median absolute value, high quantiles of absolute magnitude, maximum and location. Summarize by channel and by token. A layer can have low global mean but systematic spikes concentrated in one channel. For channel j, let R_j = max_t |X_tj| / max(median_t |X_tj|, eta). Use an explicitly defined small eta and report denominator zeros separately: a channel mostly zero but occasionally important can otherwise produce meaningless infinite ratios. Also measure robust scale such as the median absolute deviation, avoiding arbitrary deletion of outliers.

At the tensor level, define concentration C_k = sum of squared magnitudes of the k greatest elements divided by overall squared energy. A tiny number of entries holding most squared energy is a warning that an energy-weighted metric may hide corruption in the remaining entries. Record top-k channel identifiers consistently across prompts and token positions. A stable outlier channel suggests equalization or offline basis change; transient outliers limited to a few tokens may justify a different scale granularity or operation-specific promotion. A widespread broad distribution suggests promoting a whole sensitive tensor rather than chasing individual channels.

Example: activation values [0.1, 0.12, -0.09, 760] with symmetric INT8 range [-127,127] yield scale 760/127 ≈5.984. The first three entries all round to zero although the largest entry survives. Even symmetric INT16 scale 760/32767 ≈0.0232 introduces roughly 0.0116 maximum nonclipped absolute error, significant near 0.1. Clipping at 1 would improve normal-entry precision to ≈0.00787 steps at INT8 but destroy 759 units of the outlier. Neither extreme is reliably acceptable without proving the outlier's downstream contribution. A useful precision decision therefore asks not just whether the tensor saturates, but whether important terms are annihilated.

## Quantify error by consequence

For X and its reconstruction Q(X), report normalized reconstruction error ||Q(X)-X||_2/(||X||_2+eta), absolute maximum error, nonzero-to-zero rate, clipped fraction, and disaggregated small-value error. Evaluate error by magnitude buckets and channel. The denominator can be dominated by outliers, so normalize bucket-wise as well. Report absolute error for near-zero signals rather than percentage only. A tensor may earn 0.999 cosine with a large shared component while its small but informative channels have vanished.

The next projection W translates input error e into output error W e. Thus ||W e||₂ ≤ ||W||₂||e||₂, but a cheap practical measure is the exact operator-sized reference on observed error fixtures. A frequently occurring error direction approximately in the null space of W can be less damaging than a smaller error aligned with one of its high-gain directions. Rank candidate promotion or transformations by actual downstream delta whenever a reference exists. Do not approximate ranking with maximum activation alone.

Residual blocks compound disturbances. If x_{l+1}=x_l+F_l(x_l), and the numerical error of F_l at x_l is d_l, local perturbation obeys e_{l+1}≈(I+J_l)e_l+d_l. A single error may propagate for many layers even if each subsequent layer is locally faithful. Useful experiments compare teacher-forced layer inputs (local damage) with the candidate's free intermediate propagation (accumulation). If layer seven looks wrong when given a damaged layer-six input but matches on a reference input, do not promote layer seven blindly.

## Precision allocation as a constrained problem

Let each semantic operation o have available verified configurations P_o, measured or conservatively estimated memory M(o,p), latency T(o,p), and fidelity loss L(o,p). The planner seeks a feasible assignment minimizing aggregate measured degradation subject to budgets on concurrent memory and latency. Loss is not rigorously additive, so consider a simple search schedule instead of an optimistic knapsack solution: start from the highest proven path, lower one class at a time, measure held-out error at intermediate taps and logits, then check combinations. Or begin from the smallest memory-preserving verified path and promote the operation with largest measured loss reduction per added byte. Neither greedy method guarantees a global optimum; retain a Pareto set and report blocked configurations.

An initial proposal is to keep small sensitive reductions, squares, and fused-product intermediates in a higher documented numerical precision while leaving broad weight matrices quantized if their decoded output passes tests. Do not assume hardware offers independent control for all tensors. If the backend exposes only combined input/weight/output formats, account for conversion boundaries and reject invalid combinations. A mixed precision path that changes the residual scale or substitutes an undocumented rounding operation is not automatically equivalent.

Estimate memory high-water as live input, live outputs, accumulators, temporary conversions, alignment and persistent weights, not sum of tensor sizes read sequentially. Promotion can double one buffer while leaving lifetime unchanged; it can also require simultaneous intermediate representations. Device capability, allocation and timing evidence is required before claiming acceptable throughput.

## Falsifiable experimental program

1. Build deterministic synthetic tensors with the same RMS but different tail distributions: Gaussian-like, one stable large channel, rare large token, and mixed signed/positive-only heavy tail. Construct them independently using a fixed generator seed and bound sizes to operator fixtures.
2. Quantize each tensor under hypothetical symmetric and affine scales at several granularities. Freeze the expected representation. Record the metrics above and product errors after a known projection.
3. On ordinary source-model diagnostic fixtures, compare high-precision intermediate snapshots with lowered output. Calibrate on one prompt set and evaluate another. Include unusual punctuation, repetition, numbers and short/long prefixes. Do not equate fit to a calibration collection with generalization.
4. Hold weight precision, input, layer count and activation layout constant while switching one verified sensitive operation class. Later test pairwise interactions. If promotion of the gate product restores the next residual but not logits, localize the next divergence rather than claiming victory.
5. Require token-by-token teacher-forced agreement and free-generation behavior before broader capability claims.

No device test is performed for this paper. Proposed hardware measurements require authorized access and a known supported interface. Missing taps, unsupported configurations or invalid calibration are explicit blocked states.

## Æsir plan and provenance

At [Æsir's pinned source baseline](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/60c0f8a24fab9b19002f7d0edddc997ff3728229), propose a model-specific precision ledger keyed by model hash, operator role, scale granularity, trace dataset hash and documented backend capability. The native Mojo model path should import an ordinary checkpoint, retain its provenance and record numerical transformations without rewriting the source file. Use tiny host-side mathematical references for proof, never full CPU LLM fallback. Operational readiness must fail closed if a critical tensor is unknown. Runtime memory discipline takes precedence over attempts to fit by indiscriminately reducing precision.

Primary related research: [SmoothQuant, Xiao et al.](https://arxiv.org/abs/2211.10438) and [LLM.int8(), Dettmers et al.](https://arxiv.org/abs/2208.07339) describe activation outlier challenges and mitigation in specific software settings; no Hailo implementation claim follows. The pinned [external quantization report](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/quantization-recipe.md) further reports architecture-dependent bias-correction results, reinforcing the need for independent held-out checks.
