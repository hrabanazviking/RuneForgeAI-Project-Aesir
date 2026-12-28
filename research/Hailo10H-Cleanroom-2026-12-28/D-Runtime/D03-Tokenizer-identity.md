# D03 — Tokenizer identity, positional correctness and streamed text

**Sága | RuneForgeAI Research Skald · 2026-12-28 · research only**

## The breakthrough and what it did not establish

The independent [tokenizer investigation][observed] identified two separate issues in the custom compiled artifact pipeline: beginning-of-sequence handling and whitespace removal at piece boundaries. The authors report that inserting a literal BOS in a single test yielded the first four continuation tokens observed in their direct comparison, and that per-token decoding erased expected spaces for their LLaMA-family case. They adjusted their packaged resources, but explicitly left multi-turn behavior unverified. This does not establish a universal tokenizer repair. It is evidence that otherwise functional accelerator computations can look incoherent when the host and server disagree on semantics. Aesir needs a general identity and framing design, not TinyStories-specific hard-coded BOS or space logic.

The public [LLM header][llm] distinguishes raw text submission from structured-message input, where the model's packaged template may participate. It documents that successive writes concatenate without inserted separators, and that system/tool configuration is constrained by context state. Therefore the caller must know whether it supplies fully framed text or semantic chat turns. Applying the same template twice can inject duplicate special tokens without changing the apparent message text. Applying no template when the model requires one can be just as destructive.

## Sequence is a typed object

Represent prompt construction as a conversion from request to framed bytes to token IDs. Preserve the revision and configuration of the tokenizer, template, special-token mapping, normalization rules, and detokenization strategy. A hash of model weight bytes is not enough. If a tokenizer is wholly owned by a supported compiled artifact and its internal mapping is not exposed, identity remains bound to that artifact and the observed behavior must be described as such. A source-native model should record these resources explicitly and implement the semantics in Mojo.

Define a canonical token sequence T of length N with each ID an integer in the vocabulary domain. A positional model receives positions p(i), attention visibility M(i,j), and cache history C(i) consistent with T. If a BOS is inserted at the start, positions of original semantic content change from i to i+1 in the simple contiguous case. The number of visible preceding positions changes as well. Position-sensitive relative transformations, attention and cache indexing must consume the same effective sequence. There is no general transformation that can reconstruct a correct sequence from scrambled rendered text alone.

Do not infer IDs by assuming all models use 1 for BOS and 2 for EOS. That was the particular reported convention. Some architectures use no automatic leading special token; others include reserved delimiters inside an instruction template. Tokenizer implementations may strip text, perform Unicode normalization, segment bytes, and apply special-token processing in different order. Preserve order and exact UTF-8 bytes at every stage.

## Streaming detokenization

A streamed token sequence should satisfy two different obligations: the final concatenated rendering agrees with canonical full-prefix decoding, and each emitted chunk is a valid externally consumable piece of the stream. Some token boundaries do not align to complete Unicode characters. Some decoder behavior is prefix-sensitive, for example a leading whitespace convention. Decoding each token in isolation and blindly appending strings can lose separators or mishandle bytes.

A robust streaming adapter can keep a minimal undecoded suffix until the decoding boundary is known, then emit only stable text. If the tokenizer API offers an incremental decoder with defined semantics, use that rather than redesigning arbitrary decoding. If the API only yields canonical text, preserve it; do not reinterpret it as a token stream. Where an implementation decodes the full prefix to establish correctness, measure its cost and avoid quadratic work on the production path, but retain the simple canonical reference as an offline oracle. A completion reason and token accounting should remain separate from rendered chunks.

One important counterexample: a stream with tokens corresponding to space-prefixed words may emit apparently valid letters at every step, yet the final sentence lacks word separators. Another: a byte-level token for the first portion of a Unicode scalar cannot necessarily be displayed immediately without substitution. An implementation may either buffer bytes or use the documented incremental decoder. It should not replace incomplete bytes on every step and then count substitutions as generated text.

## Fixture design

Construct small synthetic tokenizers and known sequences offline, without invoking inference. A user message containing literal angle-bracket characters that resemble a reserved token should be tested against explicit special-token policy. Include repeated spaces, initial and trailing spaces, newline pairs, non-Latin scripts, accented composed and decomposed characters, emoji and embedded template delimiters. Test both raw pre-framed input and structured messages with deliberate differences; require explicit selection.

Include a fresh single-turn request, a continuation after EOS, a reset followed by an unrelated prompt, and a sequence of two user messages with an assistant reply in between. Assert that BOS occurrence and message terminators follow the pinned tokenizer and template, not a blanket rule. For each case capture the framed-byte digest, exact token IDs, positions, reserved-token occurrences, and final decoded bytes. A model whose runtime exposes tokenization can be checked through its documented method in a later authorized experiment. Do not pretend that this gives access to internal effective token IDs when the API does not supply them.

Compare token identity before numerical parity. If the reference has N tokens and the candidate N+1, classify the numerical comparison as invalid rather than reporting cosine drift. If IDs match and positions differ, classify the first positional mismatch. If IDs and positions match but the displayed string differs, investigate decoding policy. This staged process prevents spending scarce accelerator time chasing a renderer defect as an attention-kernel bug.

## Acceptance and integration

Proposed minimum gates for each known model family: exact tokenizer identity, explicit template ownership, single and multi-turn sequence agreement, no double BOS, stop-token policy tied to the model, UTF-8 completion behavior, and documented reset treatment. Record unobserved surfaces by name. Tokenizer parity is necessary but not sufficient; it must never be promoted to accelerator numerical proof.

This clarifies where the custom TinyStories demonstration is useful to native Aesir. It reveals boundary failures that a Mojo implementation can design out before any hardware experiment. The native goal remains ordinary source files translated and executed on accelerator hardware; parsing and tokenization are allowed host work, whereas running model layers on the Pi CPU is outside the mission. Reusing the conceptual insight from this study does not require reproducing the independent project's patched resource contents or depending on DFC.

### Cross-client compatibility criterion

A useful interoperability fixture feeds two adapters identical canonical framed bytes and pins the framing mode. It checks that any difference is localized to the first observable conversion stage. The comparison must preserve original whitespace in its fixture; normalizing output before comparison would specifically hide the defect demonstrated by the independent investigation.

[observed]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tokenizer-bos-mismatch.md
[llm]: https://github.com/hailo-ai/hailort/blob/e7727f7482477e448f4c93b33dc62f9e5a30c3e7/hailort/libhailort/include/hailo/genai/llm/llm.hpp
[mission]: https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_MISSION.md
