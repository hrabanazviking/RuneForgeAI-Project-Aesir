# F03 — Community compiler status: falsifiable rather than promotional evidence

**Sága | RuneForgeAI Research Skald | 2026-12-28.** An independent research assessment of an MIT-licensed public repository; all silicon results discussed are author-reported unless independently attributed.

## Source boundary and why this matters

The [community compiler status](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) and [README](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/README.md) pin the findings to commit c870419f7d6315e1277e06a9fa5eadd955b8e1af. The project uses a proprietary DFC toolchain in its intermediate workflow, even though its own orchestration code is available under MIT terms. Its important contribution is a well-documented experimental progression, particularly discovering which errors live at model conversion, cache layout, tokenizer and emulator boundaries.

Do not confuse an account of experimental procedures with a reproducer for a firmware or low-level execution interface. For Æsir, the reusable content here is a set of semantic contracts, independently derived fixtures and specific alternate explanations. The reference repository is not itself the native target. The following matrix assigns each outcome to a distinct gate and states what would disconfirm a tempting interpretation.

## Gates and observable outcomes

| ID | Observation at pinned source | Legitimate conclusion | Counterexample or unanswered test |
|---|---|---|---|
| C1 | A TinyStories-25M custom checkpoint compiled and generated coherent accelerator-backed text at context 128 | Custom model feasibility for one vendor-compiled shape | Repeat on a second architecture and ordinary source via native path |
| C2 | Tiny prefill logits closely match float reference | Narrow prefill numerical fidelity for tested positions | Disagreeing argmax, large top-k drift on held-out prefix |
| C3 | Correcting cache semantics and tokenizer BOS handling fixed earlier decode failure | Cache and token boundary defects distinguished | Correct prefill but wrong second step under nontrivial heads |
| C4 | Emulator native and bit-exact normalization mixed heads | Emulator is not dependable per-head attention oracle | Compare analytic per-head vectors and physical device separately |
| C5 | Large-vocabulary head placement solved by splitting head operations | Compile feasibility for a particular output structure | Same transformed head yields incorrect individual class scores |
| C6 | Multiple larger models compiled but produced degraded base-scope text | Compile success is not numerical correctness | First layer divergent activation localized by independent probes |
| C7 | Hidden sizes separate reported coherent and degraded families | A correlation worth testing | Width-only controlled model contradicts the observed pattern |
| C8 | INT8 better than INT4 on some problematic cases; more calibration not uniformly better | Calibration/precision need isolation | Equivalent hidden width and scale distribution contradicts effect |
| C9 | Quantized cache emulator has structural problems | Toolchain emulator cannot certify that configuration | Independent supported hardware observation required |

The finding matrix also prevents misusing titles. A “fixed” cache finding does not mean cache handling works for every head ratio; “works through quantization” does not mean decoded text matches; a report titled “large checkpoint” does not establish the actual hardware's maximum size.

## C1–C3: decode is not derived from a pretty sample

[TBT cache read finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tbt-cache-read.md) and [tokenizer finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tokenizer-bos-mismatch.md) make an important distinction between an arithmetic defect and the presentation layer. Tokenizers turn input text into indices, and a cache takes one or more tensors associated with previous positions and reuses them. If prompt tokens are wrong, hardware can be computing the correct model for a different prompt. If prompts are right but old keys and values are read in an inconsistent order, prefill can remain exact while decode goes wrong quickly.

Construct a two-head, three-position fixture with invented scalar values, each unique across both axes. A useful identity check is to compare one-step cached decode against full recomputation for the same explicit token ids, same positional indices, same attention mask and same projection semantics. This avoids using generated English as the primary metric. Follow with a tokenizer fixture that checks exact token IDs, decoded bytes and declared special-token policy. An ambiguous string like “the following” should not be the only test because multiple token sequences can produce visually similar text.

Do not conclude that the cache bug transfers directly to Æsir. It establishes the importance of the question. Demonstrating the same fault signature on the native path would be independent evidence.

## C4: emulator as an observation source, not the gold standard

The [SDK native cosine drift finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-native-cosine-drift.md) reports a softmax issue in emulation: heads apparently coupled their normalization. Multi-head attention normally computes a separate distribution over key positions for each query head, not one population shared across heads. For a controlled score matrix with rows [0,0] and [2,2], each head distribution is [0.5,0.5] irrespective of head offsets. Normalizing the combined four scores instead gives unequal per-head mass, violating the contract. This fixture can discriminate that bug without importing any third-party logic. The author explains the effect was not observed in tiny coherent physical generation, so the conclusion is bounded to the tested emulator configurations.

Cosine similarity may conceal norm error. If candidate output is exactly half the reference vector, the cosine is 1 while magnitude error is 50%. Norm error is not always harmful to a subsequent argmax, but it is a useful additional signal. Require both valid output tensor shapes and per-head normalization before examining aggregate logits. Test exact ties separately from close comparisons. A deliberately corrupted oracle should fail these same fixtures, demonstrating that the checker detects the defect.

## C5–C9: separating placement, width and quantization

The [LM head sharding finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/large-vocab-lm-head-sharding.md) describes a successful placement workaround. Yet an output projection is mathematically just a series of dot products; a different partition of vocabulary columns should change only execution organization, not the logit values or index order. A held-out invented vocabulary can verify concatenation boundaries, last partial block, token index correspondence and tie-breaking without any unknown hardware detail.

The [larger prefill drift](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/large-checkpoint-prefill-drift.md) and [base-scope degeneration](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tinymistral-base-scope-degenerate.md) findings are negative evidence. The reported Qwen2.5-0.5B prefill cosine of 0.858 and wrong argmax are much stronger warning signs than a compile-time success is reassuring. The tested set separated by hidden width (coherent at or below 288, degraded at or above 576 in the stated series) but another small outlier-rich model showed that distribution also matters. A width-only threshold is not a hardware capability statement.

The [quantization recipe discussion](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/quantization-recipe.md) further warns against blindly increasing calibration counts. A controlled experiment crosses hidden width and activation distribution, with checkpoint and tokenizer held constant where practical. A two-factor table compares narrow and broad synthetic vectors at low and high outlier ratio; record errors only if every earlier structural and numerical gate passed. If width alone predicts drift, the effect remains under both distributions; if distribution dominates, the narrow/high-outlier case may degrade more than broad/low-outlier. Interaction is possible.

## Decision

The strongest useful result is custom-checkpoint feasibility through an external vendor toolchain; the most consequential unmet condition is native source translation without that toolchain prerequisite. To avoid circular claims, Æsir should adopt the evidence matrix rather than the reference implementation. Each row becomes a mathematical fixture, an expected observation and an independent review condition. Every outcome beyond C1 is incremental until the actual native target is separately demonstrated.
