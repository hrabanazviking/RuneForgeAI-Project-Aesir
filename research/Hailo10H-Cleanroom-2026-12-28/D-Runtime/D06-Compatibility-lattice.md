# D06 — Compatibility is a lattice of public versioned contracts

**Sága | RuneForgeAI Research Skald · 2026-12-28 · research only**

## Version drift is a distinct failure class

The independent [device setup][setup] and [SDK behavior record][sdk] document a specific environment and a number of version-dependent limitations. The latter reports emulator failures for cache graphs and an interrupted host session-accept path, plus observed compiler limitations. These are reports tied to the independent authors' tested versions, not a guarantee that every installation has the same defect. Aesir's [historical smoke][smoke] likewise must be read as evidence for a particular stack and compiled artifact. Version differences should be modeled explicitly, not treated as loose environmental background.

The public HailoRT source and GenAI zoo are useful release evidence. The [official release page][release] publishes runtime release information, and the [GenAI zoo changelog][zoo] documents catalog changes. They do not promise that all source models can be run by loading any GGUF. A new model in the vendor catalog establishes that an appropriate artifact exists, not that native Aesir has implemented the same architecture. The production objective remains ordinary source ingestion and native Mojo translation to a documented accelerator-facing representation.

## Tuple, not version number

Define an execution environment identity as a tuple: board/device family, publicly reported firmware release, installed driver release, HailoRT user-space version, public API availability, host architecture/OS ABI, artifact digest, source identity, translator revision, and enabled capability flags. A tuple may contain unknowns. Unknown must be distinguishable from missing, incompatible and explicitly unsupported. Never infer compatibility from a comparable-looking semver or driver filename.

A tuple is not a security token and must contain no credentials, machine hostnames, private network identifiers, or unrelated hardware inventory. For public documentation report only the environment facts necessary to reproduce a candidate result.

Think of compatibility as a lattice of sets of known capabilities. At the bottom an installed library can expose a symbol. A higher evidence set has a compatible artifact and actual model-open result; another has shape metadata; another has validated single-token numeric output. There can be incomparable branches: one release handles GenAI text but lacks public raw numeric output; another supports a typed artifact but not GenAI chat. One is not universally above the other. Addition of a catalog model does not monotonically improve native translator compatibility.

Define an exact tuple predicate for each proof record. If only API version changes, mark any dependent behavioral result as needing verification. Source parser unit tests independent of runtime may remain applicable. If a new artifact has identical source but distinct effective context or tokenizer, do not inherit session persistence proof. If firmware changes, previously observed successful accelerator results remain historical evidence rather than current measurements.

## Public discovery and operational restraint

A compatibility inventory can be assembled from documented package metadata, public version/release notes and existing authorized records. If an implementation exposes official device enumeration methods, they can be used only as allowed for a separately authorized future run. This study does not install, upgrade, query, reset or exercise any physical machine. Do not inspect raw registers, reconstruct an undocumented device wire protocol, or attempt to override driver state. The absence of a publicly supported execution interface is a real blocker to report, not an invitation to bypass.

The current native Aesir project should have separate requirements: supported source model family, valid shape and memory resource assumptions, independently specified translator contract, supported compute interface and numerical evidence. The compiled artifact lane instead admits the artifact and validates supported public interfaces. Both share capability representation, but only the native lane has the source-to-execution translation requirement.

## Compatibility decisions

For each requested operation, evaluate all necessary evidence fields before admitting it. Example: a request asks to load an ordinary quantized source model. A tuple with supported compiled GenAI and a compatible Qwen catalog artifact does not satisfy that predicate. The response should state that native translation is unavailable for the requested architecture or representation. It should not silently substitute a catalog HEF or host CPU inference.

Another request asks to compare output scores against a fixture. A text-only GenAI response is not a valid numeric comparison surface. The response should explain that numeric output is unavailable via the selected supported interface. The model may remain usable for text inference while this particular test is blocked.

A context snapshot restore request must require exact compatible model/artifact identity and supported snapshot semantics. Compatibility is stricter than merely opening both artifacts. A successful restore of opaque bytes in a new version without numerical or behavioral verification is not enough to advertise interchangeability. Mark results as exact-tuple, broader-family tested, or unverified only when evidence supports those classifications.

## Proposed regression tests

Use an offline mock version/capability table. Include missing runtime, known runtime without GenAI feature, compatible compiled artifact, ordinary source with no supported translator, unsupported numeric output, and a candidate native translation with no accelerator proof. Check the stable reason emitted for each rejection. Increment only firmware, then only runtime, then tokenizer digest and verify that the appropriate proof records become stale without deleting their historical timestamps.

Check that multiple capabilities can coexist without falsely implying one another. A compiled artifact's successful text response should not enable ordinary-source requests. A model parser passing should not enable device execution. Numeric test parity for a synthetic toy operator should not enable arbitrary architecture. If the caller asks for a more restricted feature than the available state, accept it only when the exact required contract is satisfied.

A later authorized physical-device test should start from a known supported tuple. Record public release and model information, obtain the already approved artifact identity and run a bounded public API experiment with predefined success criteria. No installation changes or unapproved troubleshooting should be performed. If the result contradicts the historical evidence, preserve both tuples and investigate the changed variable before attributing the difference to firmware, model or runtime.

## Why this improves the native engine

A compatibility lattice turns historical work into durable knowledge without overgeneralizing. It allows Aesir to move rapidly on independently validated source parser, translator and host contracts while containing device-specific unknowns. It also helps upstream users understand whether the tool runs their model or merely recognizes their hardware. No production DFC prerequisite or CPU fallback is hidden in the capability policy. A documented blocked operation is vastly more informative than a misleading success result that runs the wrong engine.

### Matrix maintenance

Keep one canonical record per exact tuple and append new observations instead of overwriting previous measurements. This makes regression reports reproducible and allows eventually proving that an upstream release resolves an issue without treating the appearance of that release as the proof itself.

[setup]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/device-setup.md
[sdk]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-behavior-notes.md
[smoke]: https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SLICE_140_SMOKE.md
[release]: https://github.com/hailo-ai/hailort/releases
[zoo]: https://github.com/hailo-ai/hailo_model_zoo_genai/blob/e4ab0ff8d9fb08735f1c71ab80ba691ed5b38a91/docs/CHANGELOG.rst
