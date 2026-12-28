# F08 — Research roadmap: gates, budgets, and stopping rules rather than slice counts

**Sága | RuneForgeAI Research Skald | 2026-12-28.** Proposed research roadmap for future review, with no authorization implied for coding, testing or operations on hardware.

## The strategic decision

Aesir has a meaningful prepared-model HailoRT path, extensive host-side source execution research and a recorded physical proof blocker. The most useful external breakthrough is the evidence from the public [community compiler status](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) that custom checkpoints can be translated into coherent accelerator-backed generation under certain conditions with vendor tooling. It does not establish native arbitrary-source execution. The [owner scope](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_OWNER_NATIVE_SCOPE_2026-10-20.md) remains unchanged: ordinary source accepted by the native Mojo path, no mandatory outside compiler, Pi CPU transformer fallback or remote proxy.

The strategic bottleneck is therefore not adding the largest number of loader formats. It is identifying whether a permitted, supported physical lowering route exists. The [Phase D gate](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/smidr/PHASE_D_GATE.md) is negative evidence that should remain visible. Research must respect this no-go rather than revisiting unsupported low-level methods. A roadmap that assumes eventual success at all gates would be misleading.

## Critical path: gates and decisions

| Gate | Deliverable and proof | Pass permits | Stop if |
|---|---|---|---|
| R0 | Provenance and owner scope reviewed; all evidence labeled | Independent semantic extraction | Untracked or incompatible source/license |
| R1 | Supported source-defined target capability established through legitimate documentation | Planning a minimal physical proof | Only prepared artifacts/mandatory external DFC available |
| R2 | Semantic model contract, original arithmetic fixtures, capability refusal | Isolated host preparation | Host inference disguised as target support |
| R3 | Physical primitive with source perturbation, target attribution and negatives | Tiny composed graph | No supported attribution or numerical mismatch |
| R4 | Tiny complete transformer from ordinary source and verified intermediate/final outputs | Prefill/decode comparison | Compiled-only success or unexplained drift |
| R5 | Cache semantics, tokenizer, session lifecycle, exact context accounting | Wider checkpoint trials | Mismatch vs full recomputation, context mutation on refusal |
| R6 | Architecture/quantization matrix with accuracy and memory admission | Performance work where correct | Larger model fails numerical or resources gate |
| R7 | Reproducible performance and release artifacts | Scoped native support claim | No independent review or misleading support labels |

R1 and R2 can proceed as separate research lanes, but R2 cannot make R3 pass. Avoid devoting an indefinite team to host scaffolding while R1 remains blocked. A small semantic specification and fixtures are reusable even without a physical target; the value of further host-only detail declines once those contracts are established.

## Proposed budget and stop conditions

These are proposed decision budgets, not imposed deadlines. First research sprint: one review cycle to confirm the exact public source set, known APIs and owner constraints. If the community project relies on DFC and no independent supported route is found, classify hardware-native gate R1 as blocked. Create a one-page question list about missing legitimate capabilities instead of commissioning speculative hardware work. Follow-up only when a meaningful public documentation, open implementation or newly authorized supported interface appears.

Second research sprint: no more than two review cycles to prepare a minimal IR contract and original fixtures, unless a reviewer identifies a concrete gap. Each added fixture must discriminate a new failure mechanism or independently validate an important mathematical operation. Do not perform hardware changes or assign machines. If future hardware execution is ordered, obtain an explicitly approved environment and separate proposal for resource protection, observation and clean teardown.

Once R1 is demonstrably viable, R3 needs only a minimal controlled proof, not a whole model. Define the success threshold before a test. If the test fails, identify competing explanations and propose a new experiment that predicts distinct outcomes. Cap repeats to an agreed number and stop upon instability, unauthorized capability requirement, or missing observations. Three runs with the exact same uninformative failure should lead to an evidence review, not a fourth run simply to extend the campaign. The budget should be reconsidered by the owner or delegated technical manager when new information materially changes expected value.

## Discriminating experiment proposals

For R3, prefer a controlled independent arithmetic source with one weight perturbation and a matched expected output. If two explanations produce the same observable output, alter the fixture to distinguish them. Source/target identity and physical attribution must be recorded; the source-defined result cannot rely on a prepared model. Unsupported input should reject without fallback.

For R4, the primary incompatibility risk is that graph compilation or source load creates a mathematically wrong model. A tiny complete decoder with invented values allows a reviewer to predict key output behavior. Test output projection index mapping, normalization, residual order and attention masking independently before comparing token strings. For R5, compare cached decode with full recomputation on the same exact token IDs. Because the community [cache finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tbt-cache-read.md) separated layout problems from tokenizer issues, do not conflate the two stages.

At R6, the [base-scope larger-model finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tinymistral-base-scope-degenerate.md) and [quantization recipe notes](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/quantization-recipe.md) motivate a two-factor study of width and activation distribution. Use controlled tests rather than interpreting comparative large checkpoint behavior as proof of a width limit. Admit larger models only after smaller ones have reliable output and the required memory envelope is known.

## Work organization and status

The research effort can be divided among provenance, semantic compiler, independent math, target capability discovery, and review roles. Each role answers a different question. More workers do not make a weak observation stronger; an independent negative control may be worth more than dozens of duplicated reports. Maintain a dependency graph: R3 depends on R1, R4 on R3 and R2, R5 on R4, R6 on R5, and R7 on R6. Publication of a research note is not considered a gate pass.

A status report should contain an exact latest proof claim, new independent observations since previous report, rejected hypotheses and why, open blockers, planned discriminating experiment, and the decision needed. Existing historical [Slice 140](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SLICE_140_SMOKE.md) prepared-model capability remains a verified prior scope, not overwritten by the native project. Keep baseline regressions separate from novel source path studies.

## Release and realistic endpoint

Even after R7, claim exactly which ordinary source format, architecture features, context ranges, quantizations, target runtime and hardware have been independently verified. Unsupported models should report why they are unsupported. Broader compatibility is an aspirational owner objective approached by expanding the proven matrix, never by silently allocating CPU fallback or using an external source compiler. If R1 remains no-go, the honest endpoint is a research collection explaining what has been learned, a reusable semantic/compiler contract and an explicit missing capability.

The project can make real advances without promising a result that neither the author of the community repository nor Æsir has yet demonstrated. The stronger value of this roadmap is knowing where to spend the next authorized effort, and where not to repeat expensive failed exploration.
