# D02 — HEF resources are an observable contract, not a native model format specification

**Sága | RuneForgeAI Research Skald · 2026-12-28 · research only**

## Evidence and limits

The independent [status report][status] records a coherent custom TinyStories 25M demonstration on the Hailo-10H and a path to larger compiled checkpoints, with fidelity problems remaining. Its [runtime documentation][runtime] describes consuming the compiled HEF via GenAI and an Ollama-compatible layer. Its [tokenizer finding][tokenizers] describes a mismatch between embedded resources and the way the server applied them. These are strong reasons to treat resources as first-class model identity. They are not evidence that the public compiler independently implements a general supported native execution representation.

Aesir's [source-execution progress][progress] describes its own earlier parser and sealed source payload work. A validated manifest, parser output or transfer representation is also not computation. Preserve both independent achievements and their limits. The project can use public HEF inspection and supported artifacts as compatibility references without requiring HEF generation via external proprietary DFC in the desired production path. Do not copy the independent compiler source, undocumented container internals or proprietary artifacts. Its published observations can guide independently designed public-contract requirements.

## Separate the three model identities

Source identity includes weights, architecture metadata and tokenizer files or equivalent embedded data. A source fingerprint should be deterministic: hash canonical source bytes, identify shard count and order, and verify model type and required tensors. For GGUF, metadata and tokenizer records are often integrated into the model file. For other source layouts the fingerprint should explicitly bind associated resources. File names or a model family string do not suffice.

Translation identity includes the source digest, translator revision, declared architecture contract, target backend and numeric policy. It should also name the supported minimum and maximum context and any specialization needed for shape. It is a property of an Aesir-generated immutable representation, not a claim that the representation can already be consumed by hardware.

Execution resource identity is the combination of the executable artifact or supported backend representation, tokenizer, template, special token mapping, sampling defaults, context configuration and other documented metadata. When these disagree with source identity, treat that as a translation or packaging mismatch. The important question is not whether each individual resource parses but whether all belong to the same model.

A useful public manifest can record these identities independently. A human should be able to read which item is being tested. An automated agent should receive a stable capability identifier and an explicit proof grade, not scrape verbose text logs.

## Resource closure

Define resource closure as the invariant that all public components required to interpret input and output are pinned. This includes architecture metadata, expected vocabulary, BOS/EOS convention, context bound, model template, stop conditions and sample policy. Some may be inaccessible through a particular public API. In that case the resource is opaque but bound to the artifact digest; its content must be recorded as not independently observed. A source-native implementation can instead bind known model resources precisely.

The closure test asks whether changing any independent input invalidates the identity or creates a distinct model. Consider three artifacts with the same nominal source and context: one changes tokenizer, another changes context length, and a third changes sampling defaults. All must receive distinct effective identities. A cache entry keyed only by source weights would incorrectly reuse context or validation data. The danger is particularly acute for persisted conversation state: the same token number instruction can refer to a different subword under another tokenizer.

The closure model is useful even where a supported runtime owns all resources. Public GenAI LLM creation refers to a compiled HEF; the [public header][llm] does not promise that arbitrary combinations of resource files can be supplied independently. Use the documented API as exposed. If a requested feature requires a resource not supported by that API, mark it unsupported. Never manufacture compatibility by claiming two unrelated payloads are interchangeable.

## Metadata admission is not a compute claim

All source models should first enter a static admission pipeline. Validate file kind, length and shard closure; derive tensor rank, dimensions, data type, and declared byte ranges using checked arithmetic; reject duplicates and unsupported variants. Cross-check model architecture, tokenizer cardinality, and resource consistency. A model parser reading billions of quantized values proves only that it can interpret their storage format. A translator generating a descriptor proves only that a descriptor exists. A supported runtime accepting an artifact demonstrates the documented admission contract, not numerical fidelity.

The accelerator execution proof then needs a declared compute submission, completed inference and output interpretation that agrees with a reference. If a publicly supported representation can only be generated by a proprietary tool, record that limitation honestly. The engineering research question is to find an available documented execution surface that native Mojo can target; it is not to claim that static parsing solves it.

## Test methodology

A compact synthetic source fixture can cover arithmetic checks and graph metadata. For instance, a declared tensor with shape 3 by 5, storage type 16-bit and dense layout occupies 30 bytes before any documented alignment. A validator must reject an input range ending after the mapped file or an overflowing product of dimensions, without asking the accelerator to infer anything. For block quantization the calculation must be defined from the actual source format's block size and bytes per block, including a documented tail rule. Do not guess packed device encoding from source format.

Resource identity tests should mutate one metadata element at a time while keeping tensor bytes fixed. Swapping tokenizers, changing the template revision, or changing effective context should prevent a match to an old execution proof record. A missing tokenizer or an invalid vocabulary dimension should fail early. The output report should explain which invariant failed and not leak source prompt or credential information.

For a supported compiled artifact reference, inspect only documented public metadata surfaces. Record artifact hash, runtime release, model classification, available resource descriptors and limitations. A behavioral probe on such an artifact belongs to a later authorized test, not this study. If an API only reveals an effective context bound through its documented LLM methods, record exactly that rather than silently taking the model card's maximum as the compiled maximum.

## Desired production shape

The source-native path is an internal continuum: source accepted, source semantics validated, execution representation generated, compatibility established, accelerator operation completed, numeric proof banked. Each state is cumulative for a specific identity, not universally inherited by other models of the same family or size. Keep externally compiled artifacts supported through the existing path without confusing them with the general source goal. The attached compatibility manifest can be a common language between the two, with explicit proof boundaries.

When an unsupported architecture is requested, the correct result is a useful explanation and a clear next implementation requirement. CPU inference or mandatory external DFC would change the user's stated objective; neither is an appropriate workaround.

[status]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md
[runtime]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/runtime/README.md
[tokenizers]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tokenizer-bos-mismatch.md
[progress]: https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md
[llm]: https://github.com/hailo-ai/hailort/blob/e7727f7482477e448f4c93b33dc62f9e5a30c3e7/hailort/libhailort/include/hailo/genai/llm/llm.hpp
