# D05 — Context identity, persistence and a single active generator

**Sága | RuneForgeAI Research Skald · 2026-12-28 · research only**

## Public contract and observed evidence

The public HailoRT [LLM header][llm] documents context management and generator constraints. A model can receive successive prompt writes; they concatenate before generation rather than supplying an implicit textual separator. Only one generator/completion can be active at a time for an LLM object; prior generator lifecycle matters. Clearing context is not an operation to perform during generation. Context can be saved and loaded, with documented constraints on system/tool/template changes following load. The interface also describes a recovery sequence after abort or maximum-token termination that may alter context without appearing within the ordinary generated-token count. Exact behavior must be bound to the runtime version and model.

Aesir's [slice 140 smoke][smoke] records valuable direct compiled-model tests including recall, rejection of excessive input, preserved context and reset. The independent project's [tokenizer study][tok] leaves multi-turn behavior unverified for its resource adjustment. Together these suggest that context semantics deserve a formal, separate proof protocol. A compiled artifact reference demonstrates context behavior under that configuration only; it cannot establish the native-source objective.

## State has an epoch

Assign each loaded model an identity and each confirmed context reset or replacement an epoch. Logical request identity is a tuple of immutable model fingerprint, epoch, request sequence number and app-level idempotency identity. A context must not be shared between separate callers merely because their model names agree. A stale completion from epoch 3 after resetting to epoch 4 should be rejected with no mutation to current state. Artifact identity includes its tokenizer and effective context configuration, not just weights.

Model states can be reasoned about without hardware. New has no attached context; ready has a known empty or explicitly restored context; prepared has validated input admitted but not submitted; generating has a single owned generator; completion acknowledged has an adjudicated terminal result; uncertain indicates a potentially changed context without definitive acknowledgement. Resetting transitions to a new epoch only when the documented operation confirms success. Closing destroys the ownership contract rather than implying that other model handles remain valid.

Use a per-model serialized actor or lock around documented context-mutating operations. The model object need not hold a global lock for all independent work, but never infer that the vendor permits multiple active generators merely because two host threads can call it. A queue can accommodate multiple callers in a controlled order. Each queued request must be cancellable before admission, whereas an accepted request may need the documented generation abort path. The queue only proves serialization; it does not prove isolation between different accelerator sessions or throughput under concurrency.

## Logical occupancy

For a straightforward model, accepted context count is a sum of effective prompt tokens, generated tokens and any model/runtime-added sequence elements. A robust representation separates those three quantities and distinguishes them from rendered characters and reserved capacity. Where the public API provides only partial counts, record the unknown terms and treat the observed bound conservatively. Do not advertise a source model's nominal training context as the compiled model's usable maximum. The public interface states that the maximum is configured at compile time for a supplied artifact.

For example, suppose an admitted context has 180 tokens, its next exact formatted prompt adds 27, and a prepared generation reserves 30. A nominal capacity of 256 leaves 19 tokens before accounting for implicit completion or recovery elements. That is an illustrative admission arithmetic example, not Hailo-specific token overhead. If a possible recovery sequence is not measurable through the documented interface, the adapter must reserve according to documented constraints or reject uncertain admission. Blindly equating rendered tokens with all occupied positions can cause incremental drift.

## Persistence

Treat saved context as an artifact specific opaque payload, not as a portable KV cache. Store metadata separately: exact source/artifact digest, runtime build, tokenizer and framing identity, effective context limits, epoch, trusted ownership identifier, and snapshot integrity digest. Do not assume saved bytes can be read across changed runtime or model versions. The public header describes a binary context mechanism, but it is not a general format specification. An adapter should use the documented save/load APIs as intended; it should not edit unexpected contents.

The host metadata is useful even with opaque persistence. An application may reject mismatched snapshots before opening an accelerator session. Snapshot creation may fail halfway; commit a new metadata or pointer record only after the complete authorized operation and data write have been confirmed. Pending and rejected snapshots must not be selectable as restored contexts. Sensitive conversation content should not be included in general diagnostics or published research. If context storage is enabled, it needs an explicit retention and access policy.

## Proposed tests and proof classification

Build a deterministic fake-model actor for offline lifecycle tests. Send two requests at the same simulated instant and assert that only one is active. Cancel the second queued request and assert that no context epoch changed. Attempt reset during the first and confirm that it waits or errors according to adapter policy. Inject a late completion after a simulated replacement and verify it is ignored. Create two context identities with identical model hash but different owners and verify that their snapshots cannot cross.

Use a synthetic sequence-accounting fixture with separate prompt, generation and extra-recovery counts to check exact overflow rejection. Include boundary at capacity, capacity−1, capacity+1 and invalid token-budget inputs. A refusal before submission must leave context unchanged. A refusal after ambiguous completion must not claim unchanged state. For unknown context, require explicit reset or compatible restored snapshot before proceeding.

For a later authorized supported-artifact test, record the exact artifact and runtime, start from a fresh context, perform controlled multi-turn prompts, exercise public context save/load and clearing, and confirm that a fresh context receives no previous-turn data. Record observable counts and terminal causes. If the model cannot provide exact token IDs or internal positions, this establishes behavioral context parity only. Numerical context equivalence requires comparable documented numeric outputs at selected positions and an exact same sequence.

The native model lane needs these invariants independently, including a model translator and supported accelerator execution surface. The Pi host may manage session state, tokenize and orchestrate. It must not fill gaps by running decoder inference on a CPU. A coherent conversation through a compatible HEF remains useful baseline evidence but is not proof of loading arbitrary ordinary source files.

### Agent-facing semantics

A queued client should receive a stable request identity, a separate context identity and the terminal reason, allowing it to ask whether a context is ready before retrying. The adapter should report context ownership independently of whether a user-facing response was successfully delivered.

[llm]: https://github.com/hailo-ai/hailort/blob/e7727f7482477e448f4c93b33dc62f9e5a30c3e7/hailort/libhailort/include/hailo/genai/llm/llm.hpp
[smoke]: https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SLICE_140_SMOKE.md
[tok]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tokenizer-bos-mismatch.md
