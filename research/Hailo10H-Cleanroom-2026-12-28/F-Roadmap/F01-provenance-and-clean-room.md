# F01 — Evidence, source provenance and independent implementation governance

**Research Skald: Sága | 2026-12-28.** Research specification only; no runtime implementation, deployment, redistributable hardware artifact or claim of measured silicon behaviour.

## 1. What a clean room must actually preserve

A.E.S.I.R. is not merely seeking another way to run a vendor-supplied model. Its owner's specification is a native Mojo model execution workflow on an accelerator from ordinary compatible source weights: an individual should not need to maintain an external compilation project or download a specially prepared model, and the Raspberry Pi host must not perform the transformer inference as an invisible workaround. An independently written compiler may eventually do translation internally, provided that the translation is accountable and compatible with the project's license. This is different from calling the community compiler, embedding vendor-produced HEFs, or reporting a CPU reference run as success.

The community repository is useful precisely because it turned several formerly opaque operations into observable results. It is also a different project with a different objective. Its pipeline invokes DFC, a separately provided proprietary compiler. An MIT license on Python orchestration does not make DFC itself MIT-licensed, does not convey a right to repackage the software, and does not establish that every downloadable checkpoint or resulting artifact is redistributable. The clean-room library should convert public findings into behavioural specifications and independently formulated hypotheses, not into copied implementation instructions.

## 2. Pin the source set before arguing about it

The external research snapshot for this document is commit [c870419f7d6315e1277e06a9fa5eadd955b8e1af](https://github.com/l-nmch/hailo-10h-llm-compiler/tree/c870419f7d6315e1277e06a9fa5eadd955b8e1af). Its [license](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/LICENSE), [status report](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md), [README](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/README.md) and [findings index](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/index.md) form the public reference set. The observed findings are author-reported rather than independently reproduced in this work.

The Æsir baseline is commit [60c0f8a24fab9b19002f7d0edddc997ff3728229](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/60c0f8a24fab9b19002f7d0edddc997ff3728229), particularly the [source execution task](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/TASK_hailo10h_mojo_model_execution.md), [owner scope](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_OWNER_NATIVE_SCOPE_2026-10-20.md), [no CPU inference specification](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_NO_CPU_INFERENCE.md) and [decision log](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_DECISION_LOG.md). The pinned sources determine what fact is known, not the latest wording of an unpinned branch. If any location changes, the commit link remains the provenance of this study.

## 3. Three layers of claims

Create a structured record for each research assertion with fields: claim ID, natural-language statement, source link, source revision, source class, test environment, observations, inference, alternatives, disproof criterion, dependency implications, permission/licensing questions, reviewer and state. No claim gets an upgrade merely because another document repeats it.

| Class | Example | How to qualify |
|---|---|---|
| Source fact | Status report names DFC 5.3.0 | Direct source line or pinned heading |
| Author observation | TinyStories result remains coherent over multiple tokens | Recorded toolchain/checkpoint/context; no independent proof |
| Local hypothesis | A cache axis mismatch might produce later-token divergence | Matched sentinel fixture plus specific counterexample |
| Verified independently | Same fixture resolves on a known compatible hardware configuration | Preserve actual environment, result and negative controls |
| Proposed design | Layout-typed IR prevents ambiguity | Unit tests establish contract only |
| Unknown | Native backend can compile all supported architectures | Remains unknown until proof establishes physical execution |

The status report's published inference on TinyStories-25M is valuable but narrow. The reported softmax emulator issue is an SDK observation, not an abstract truth about NPU silicon. The broad claim that arbitrary sources work is contradicted by documented larger-model degradation. A three-way evidence split is especially important: source parsing, graph compilation, and actual model computation.

## 4. Information flow and independent authorship

A practical clean-room workflow separates the research ledger from implementation ownership. The research side may read public documentation and repository findings under their applicable conditions. It writes testable mathematical semantics, cross-source comparisons, failure signatures, fixtures using invented values, and an evidence map. It does not share proprietary code, copy source fragments, inaccessible diagnostic material, redistributable binary blobs, device-level execution encodings or instructions for bypassing access controls.

The implementation side receives the research specification and original fixtures. It derives interfaces from the model mathematics and legitimate supported APIs. Each implementation patch records its design provenance, author, test, and source dependency set. The reviewer compares the patch with the requirements and evidence ledger, checks for unaccounted third-party material, and explicitly asks which features are only host-verified. A strict two-team clean room cannot be established retrospectively by calling one agent's source inspection clean-room implementation; if the same person authored a specification after reading code and later implements it, record that fact honestly. A research-only collection does not retroactively establish independent development.

A permissible record is “for a tensor with head and token axes, serialization and reconstruction must preserve their distinct strides.” An inappropriate record for this library is a transcription of upstream routines or undocumented hardware encodings. In the former case the mathematical rule follows ordinary tensor semantics; in the latter, copying implementation details would defeat both independence and maintainability.

## 5. License and redistribution matrix

The repository's MIT notice pertains to its licensed contents. Independent research can refer to its observations and attribute the authors' results. Should a later contributor choose direct MIT reuse rather than independence, that is a separate workflow with retention of notices and source provenance. It should be explicitly authorized rather than smuggled into a nominal clean-room patch. Verify the project's own licensing intent before adopting any source. Do not guess the governing terms of an entire toolchain.

| Asset category | Treatment in this research | Before distribution |
|---|---|---|
| Original mathematical fixture | Authored here; provenance record | Check project contributor/license policy |
| External source finding | Paraphrase and link | Preserve attribution |
| MIT code excerpt or port | Not included | Separate licensing and authorship review |
| DFC software and outputs | Reference context only | Verify entitlement, output terms, redistribution rights |
| SDK/firmware | Describe documented public contract | Never assume firmware or proprietary SDK rights |
| HF model checkpoint/tokenizer | Reference model identity and reported result | Check checkpoint, tokenizer, derivative and weight rights separately |
| Hardware results and logs | Redacted observable evidence | Remove host identities, credentials, private paths and proprietary material |

This is engineering process guidance; it is not a legal opinion on any license or jurisdiction. A project's public availability does not itself establish redistribution rights.

## 6. Versioned retrieval and review

Keep the ledger as Markdown tables plus optional machine-readable data only if the project later needs them. Each table entry should name an instrument and the canonical revision. Preserve the original hash of any downloaded open-source documentation used to generate the ledger, without redistributing the document wholesale. A later reviewer should be able to compare a finding against an exact upstream version without needing a private archive.

Define three review questions before admitting new sources: is the information legitimately public; does the source actually support the asserted behaviour; and does the proposed experiment stay within owner scope? If the answer to any is uncertain, label the record pending. A claim about unsupported physical execution should require an independent reviewer to check capability and numerical evidence, not just a code review.

Synthetic test vectors have a particular advantage here: they are original regardless of how an issue was discovered and are easy to reproduce without model licensing complications. Publish test seeds, literal invented tensors and independent expected values. Avoid using a downloaded checkpoint as a third-party hosted test artifact unless its rights and size are explicitly accounted for.

## 7. Acceptance and resulting deliverable

Accept the clean-room library when each document has a source revision, an evidence classification, a concrete proposed falsification, an owner-boundary section or reference, and no dependence on inaccessible internals. The output can advance the architecture even if native execution remains blocked. A reviewer should reject any document that calls an unverified backend “working,” promises universal support, includes an externally compiled artifact as the accepted source workflow, or treats an emulator as a substitute for device proof.

The distinctive engineering gain is a public, independently checkable knowledge base that lets future teams avoid rediscovering known mistakes while remaining honest about what they have not solved. Preserving that distinction is more useful than a large volume of unsupported tactical detail.
