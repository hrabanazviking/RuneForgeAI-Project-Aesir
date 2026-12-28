# D01 — Public GenAI and InferModel contracts are different proof boundaries

**Sága | RuneForgeAI Research Skald · 2026-12-28 · research only**

## Observed baseline

The independent Hailo-10H compiler's [runtime README][runtime] separates its serving front end, direct GenAI invocation, and diagnostic network inference. These are importantly different experiments. The first two consume a compiled HEF containing LLM resources. They are not a demonstration of a general model engine accepting ordinary GGUF directly. Aesir's [mission][mission] instead calls for model source ingestion, native Mojo translation and accelerator execution. Its existing [slice 140 smoke][smoke] is a valuable reference for the compiled-artifact lane, not a substitute for the native lane. Preserve these lanes as independent capabilities.

The public [LLM interface][llm] describes high-level model creation, text or structured-message submission, a generator object, generation reads and context operations. The public [InferModel interface][infer] is a different abstraction: a configured model has typed named inputs and outputs, bindings, and asynchronous inference. An application supplies and owns the data boundary rather than asking the runtime to accept text. Neither interface documents a universal function that accepts arbitrary weights and executes an arbitrary graph. The native source goal must remain explicitly dependent on producing a supported accelerator execution representation from validated inputs.

## Two contracts

A text-oriented generator has context state and text policy. A request may include template framing, tokenization, sampling and hidden state transitions as part of its documented operations. A successful text response proves that a supported artifact and those operations interacted sufficiently to produce that response. A named-input inference call, by contrast, can expose a precisely defined numeric output when the artifact declares it. A corresponding experiment could compare that output to a saved reference vector. It need not demonstrate an application-level conversation, and successful completion does not establish that tensor values were correct.

For Aesir, define separate typed objects. The compiled-LLM adapter owns an immutable artifact identity plus a public runtime version, context lifecycle, and one active generator. The numerical adapter owns an immutable execution contract plus input/output descriptions and a submission completion identity. A model selection object sits above both. In the native lane it accepts normal source model bytes, validates architecture, tensors and tokenizer, and delegates translation to Mojo. It must not simply ask an external compiler to produce an artifact behind the scenes and relabel that operation native. Host orchestration, parsing, tokenization and sampling are distinct from CPU transformer evaluation, which is excluded from the deployed Hailo lane.

## Model of state ownership

A generator owns a logical sequence of accepted tokens and mutable accelerator context. Its state cannot be inferred safely from visible output string length. A numerical operation owns input and output lifetimes until completion acknowledgement. Neither object should share a mutable backing buffer across outstanding requests by accidental alias. Define the interface transitions in terms of ownership transfer: model ready means only that the artifact and documented runtime are compatible; prepared means all request metadata and limits passed validation; submitted means the implementation handed off the operation; completed means the documented interface acknowledged success and returned output; validated means caller invariants are satisfied. Numerical proof is a further grade.

The distinction prevents a subtle API problem: a method returning successfully after scheduling work may leave buffers in use. Configuration readiness is not execution completion. Conversely text completion can occur without the caller having access to logits. These properties should appear in interface names and status telemetry, not remain implicit in adapter source.

## A portable capability matrix

Aesir should select a required capability, not a brand of API. Useful dimensions are artifact class, request format, context state, exposed numeric surface, cancellation semantics, supported batch policy, and accelerator attribution. An adapter may advertise compiled chat when a specific supported HEF works. It should not automatically advertise ordinary source, raw logits, concurrent sessions, or native quantization.

A manifest should include source model digest, source revision, expected engine/backend, precision and effective context bound, and observed validation grade. For a prebuilt HEF the manifest may identify an externally compiled artifact and vendor provenance. The native lane should record its translator revision and contract digest, and reject unsupported source layouts before any submission. These values are metadata, not an instruction to reinterpret undocumented device internals.

The independent study's [large checkpoint finding][drift] illustrates the importance of grades: the authors report a large-vocabulary Qwen2.5 checkpoint compiling and serving while hardware prefill diverged in numerical comparison. The request pipeline worked, but numerical quality did not reach its criterion. A single aggregate capability flag would have hidden this distinction.

## Test design using recorded and fake contracts

The first suite can be entirely offline in Mojo adapter tests. A fake GenAI interface can accept a text request, produce several bytes at a time, and report completion. A fake numerical interface accepts declared tensors and returns a deterministic small vector. These fakes prove orchestration, not accelerator execution. Tests should assert that a fake compiled adapter cannot satisfy a native-source request; an artifact loader cannot prove inference; and a text response cannot upgrade a model to numerical parity.

The second suite is a proposed authorized reference artifact test. Pin compiled artifact, runtime and tokenizer identity before using the direct public API. Record structured prompt, resulting text, terminal reason and context continuity. Choose qualitative and exact assertions separately; the historical smoke's arithmetic and recall are useful behavioral checks.

The numerical suite requires a supported named-tensor artifact or public interface, declared shapes and types, reference input fixture and expected output. A test should distinguish exact integer equality from floating-point tolerances. A model returning the correct first token may still rank all other candidates incorrectly. Record top-k agreement, maximum absolute error, normalized error and finite-value checks only on comparable outputs at the same stage. If numerical output is not exposed, report that metric as unavailable rather than inventing evidence from sampled text.

An end-to-end native-source experiment is the final distinct gate: ordinary model bytes, validated internal translation, documented compute submission, output proof and provenance showing no deployed host inference. No other test implies it has passed.

## Operational interpretation

GenAI and InferModel are useful precisely because their boundaries differ. GenAI reduces the burden of application-level text semantics when a compatible artifact exists. InferModel gives more direct ownership of typed execution requests only when its model representation permits that. Neither API description proves generality. Treat unsupported shape, unsupported artifact and unavailable output as honest diagnostics, not reasons for a hidden CPU fallback. Aesir should publish a compact capability report for both human and agent users, so an automated client can decline an incompatible task before consuming scarce memory or opening a session.

[runtime]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/runtime/README.md
[drift]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/large-checkpoint-prefill-drift.md
[mission]: https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_MISSION.md
[smoke]: https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SLICE_140_SMOKE.md
[llm]: https://github.com/hailo-ai/hailort/blob/e7727f7482477e448f4c93b33dc62f9e5a30c3e7/hailort/libhailort/include/hailo/genai/llm/llm.hpp
[infer]: https://github.com/hailo-ai/hailort/blob/e7727f7482477e448f4c93b33dc62f9e5a30c3e7/hailort/libhailort/include/hailo/infer_model.hpp
