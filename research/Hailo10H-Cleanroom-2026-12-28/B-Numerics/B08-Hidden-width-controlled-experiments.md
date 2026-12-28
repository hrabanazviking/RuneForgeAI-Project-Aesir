# B08 — Controlled hidden-width isolation and experimental design

**Sága | RuneForgeAI Research Skald · 2026-12-28 · Research plan, no hardware runs**

## Separating a correlation from a boundary

The public compiler's [base-scope degradation investigation](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tinymistral-base-scope-degenerate.md) describes successive hypotheses considered through hardware tests. Forcing LM-head sharding on an otherwise coherent small model did not reproduce degradation. A pure multi-head checkpoint at hidden width 768 still generated repeated tokens, contradicting a grouped-query-ratio explanation. A combined table of previous results revealed that layer depth also did not partition the dataset. The authors' [status](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) places coherently generated examples at hidden ≤288 and degraded observations at ≥576 across that set. An important counterpoint is the reported availability of an official model at hidden 1536 and the later NanoLM failure at hidden 312 with outlier-related quantization problems. A clean-room plan must not confuse an observed interval in one project's sample with a silicon-imposed ceiling.

The source studies use several checkpoints of different architecture, weight distributions, tensor dimensions and tokenizer characteristics. Even their carefully chosen comparisons cannot fully isolate a causal variable across different trained networks. Their experiments are valuable precisely because the authors revise hypotheses when contradictory evidence arrives. Æsir should extend that method through controlled mathematical fixtures before costly model-scale trials.

## Design the variables explicitly

A transformer hidden width d influences input/output channel counts, projection reduction lengths, possible head count/head dimension pairs, MLP expansion, normalization reduction length and memory live-set. Varying d in a full model often changes several of these simultaneously. Factor them:

- Operator reduction extent and channel output extent.
- Head count, head dimension and grouping ratio.
- Intermediate expansion width and ratio to hidden.
- Tensor padding, tail extents and aligned tile counts if documented.
- Quantization scale granularity, precision, accumulator range and activation distribution.
- Layer count, residual connectivity, context length and cache usage.
- Vocabulary size and output partitioning.
- Runtime/backend and compiler versions, allocation policy and device memory state.

The first experiments should keep all unrelated dimensions fixed through operator-sized tensors. To study projection reduction width, choose a fixed number of output channels and vary only reduction dimension n. Use a deterministic distribution scaled as 1/√n for weights when desired so expected output variance remains roughly stable for independent input components. Also run a bounded fixed-value stress distribution deliberately increasing the sum with n. This creates a factorial axis for arithmetic size versus activation statistics. A sudden failure only when sums become large suggests range handling; a failure in sparse one-hot fixtures independent of numeric magnitude more strongly suggests indexing or layout.

For attention, separate h and d_head rather than merely comparing d=h*d_head. A factor grid can hold d_head fixed and vary h with independent fixtures; a second series holds h fixed and varies the reduction dimension. GQA ratio tests preserve query and score semantics by using mathematically equivalent duplicated K/V heads as controls. The physical memory layout may differ, providing useful evidence when a candidate and equivalent reference disagree. Do not assume undocumented alignment restrictions; exploratory sizes can suggest an effect but the actual capability remains unknown until independently verified.

## Candidate grids

Start with width values 256, 288, 312, 384, 448, 512, 576, 640, 768, 1024 and 1536 for relevant operator extents; these quantify the reported interval, not supported sizes. Add neighbors near any transition using ±1 and plausible legal dimensions when the interface permits. Separate unsupported shape from incorrect arithmetic: rejection with a clear shape error is a distinct result from accepted wrong output. For complete model architectures, honor divisibility constraints instead of contriving invalid configs.

At each extent test three or more controlled distributions: simple uniform magnitude with mixed signs; random-like bounded distribution with fixed seed and variance; sparse diagnostic coordinates; heavy-tail single-channel or token outliers. Test exact representable values separately from values near rounding boundaries. Compare an independent high-precision dot product and the plan-defined integer dot product before later device access. Hold logical expected output equal under a padding transformation: extend a vector and matching weight row with zero entries, using unchanged scales and appropriate weight metadata. Output should remain equal. This is a useful isolation experiment for linear projections; padding hidden channels in RMSNorm changes the divisor and is not equivalent without compensating for it, so do not generalize blindly.

Test chunked accumulation partitions and shuffled chunks in reference arithmetic. Floating-point sums may differ by finite roundoff, so compare to high-precision expected values within declared error. In integer centered sums exact addition is associative if capacity suffices; a failure when chunk count changes could point to saturation or chunk scaling. Use sentinel patterns with one occupied input coordinate stepped across indices to identify a boundary-specific mapping defect. Use small magnitude probes before large tasks. Record whether the candidate's documented operation accepts dimensions and what numerical policy it reports.

## Sequential experiments and stop conditions

Phase 1 establishes pure mathematical fixture generation and reference implementation. Phase 2 studies candidate logical lowering on tiny shapes without any device. Phase 3 is future authorized execution of minimal proof graphs following documented interfaces. Only then extend to one-layer and multi-layer source-defined experiments with resource budgets. A complete ordinary model trial is expensive and confounds many dimensions; stop at first failed prerequisite and characterize it rather than spending hours generating text.

A minimum paired comparison should use identical input tensors, logical weights, precision policy, backend and execution mode, changing one variable or transformation. Run a known-good control at every session; failure in the control invalidates the new comparison until explained. Randomize condition order where repeated timing is possible and report warm versus cold context separately. For numerical repeatability, record bitwise equality when deterministic or a distribution when not. Preserve negative findings and failure classification instead of retrying until a pass.

Predefine acceptance thresholds for each operation based on the actual expected arithmetic and edge cases, not a universal cosine. Track correctness of shape, nonfinite status, saturation count, absolute/relative error, output distribution and representative runtime scaling. Log status as PASS, FAIL, BLOCKED or NOT TESTED. A compilation failure may give valuable capability information without implying that the hardware itself lacks the operation. Record memory pressure and device identity without publishing private machine details. Any actual physical run needs separate approval and a bounded test budget; this document assigns none.

## Model-level interpretation

After operator proof, compare two existing ordinary source checkpoints at similar hidden width but distinct outlier behavior. Use each checkpoint's own decoded reference, not output equivalence between different learned weights. Then compare a larger control known to run through a supported vendor path as independent evidence against an absolute capacity claim, without treating its proprietary artifact as a specification. Include base-scope no-cache prefill first, then teacher-forced cached decode versus full-prefix recomputation, then free generation. Gate higher context lengths on correct shorter ones.

To estimate uncertainty, sample multiple fixtures per condition and summarize worst-case and median errors with confidence intervals across independent seeds. For paired reference/candidate cases, use the paired error difference; repeated token positions within one sequence are not independent trials. Statistical averages cannot excuse deterministic counterexamples such as wrong axis normalization. A single exact sparse fixture failure is sufficient to block a specific logical operation.

## Æsir proposal and evidence limits

Integrate a width-isolation manifest into a native Mojo diagnostic harness at [Æsir's pinned baseline](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/60c0f8a24fab9b19002f7d0edddc997ff3728229). It should record randomized seed, shape, precision descriptor, tensor hashes, mathematical reference, memory estimate and supported-interface evidence. Ordinary model compatibility remains the target; no CPU LLM fallback and no mandatory DFC. Never guess proprietary tile limits from one accepted size. No device test, hardware modification or unsupported interface exploration was attempted.

Primary background for the mathematical reference: [Vaswani et al., Attention Is All You Need](https://arxiv.org/abs/1706.03762) and [Jacob et al., integer-only inference](https://openaccess.thecvf.com/content_cvpr_2018/html/Jacob_Quantization_and_Training_CVPR_2018_paper.html). The factorial design, isolation fixtures and numerical counterexamples here are new proposals linked to pinned external observations above.
