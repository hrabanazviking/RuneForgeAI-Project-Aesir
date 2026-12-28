# F02 — Slice 140 and the actual native-source execution gap

**Sága | RuneForgeAI Research Skald | 2026-12-28.** Documented evidence and proposed tests, not a new hardware result.

## Existing milestone: what was already accomplished?

The Æsir project has a substantial Hailo-10H development history, so the external compiler should not cause it to forget existing achievements. At the pinned baseline [60c0f8a24fab9b19002f7d0edddc997ff3728229](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/60c0f8a24fab9b19002f7d0edddc997ff3728229), read the [Slice 140 smoke record](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SLICE_140_SMOKE.md) beside the [engine integration document](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/aesir_engine/HAILO10H.md). They describe the direct bridge from the Mojo-facing engine into installed HailoRT, with a prepared accelerator model. A successful smoke across that bridge is a real achievement: the documented interface, runtime connection and session state are not merely an aspirational README.

The cited test had a Qwen2.5-1.5B HEF of 2,464,582,493 bytes, a fixed 2048 context window and artifact SHA-256 0856a10c2b804cfe1590b80aa5e28369eb7169a9b36de836420a0b8cdf5b8d05, as recorded in the public smoke receipt. The recorded context sizes moved from zero through 73, 108 and 142 tokens, the oversize request was refused without mutating context, and reset returned it to zero. A basic arithmetic prompt gave the expected result five. The evidence includes boundary tests, but exact word-only recall was not successful and some output handling remained imperfect. It is not a broad language-understanding or throughput benchmark. The test does not establish arbitrary native model-loading because the input was already compiled. The same record reports four hosted CI calls that omitted an enable_gpu_realm argument in test_inference.mojo; preserve that historical baseline integration gap until a new pinned test resolves it. The physical smoke demonstrates the scoped bridge, not a clean hosted release gate.

Treat Slice 140 as a nonregression reference. Do not report that native source execution was completed simply because a precompiled artifact generated text. Conversely, do not discard the working bridge; preserve its failure modes and API contract while investigating the new gap.

## Owner goal and boundary

[The owner scope](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_OWNER_NATIVE_SCOPE_2026-10-20.md), [source execution task](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/TASK_hailo10h_mojo_model_execution.md) and [no-CPU inference policy](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_NO_CPU_INFERENCE.md) define the objective more precisely than an ordinary accelerator compatibility claim. The input is a normal unmodified compatible source model, not a specially packaged artifact chosen from a vendor catalog. The native translation path should not require DFC or an outside compilation service at the user's discretion. Host-side parsing, validation, movement of data and internal compilation are conceptually distinct from CPU transformer inference. The latter is excluded from live serving, including shadow inference and fallback. Unsupported models should return a clear rejection. The requirement is not to make unbounded promises about all architectures before the numerical evidence exists.

These constraints differ from many general LLM runner benchmarks. A runner that delegates every projection to CPU except one operation is not a successful accelerator-native path. A proxy to a remote runner is not the local path. A test-only independent reference run on a separate machine can be legitimate research if authorized and clearly not part of the live path.

## Current evidence map

| Area | Historical source | Claim allowed | Claim forbidden |
|---|---|---|---|
| Direct HailoRT bridge | Slice 140 smoke | Specific compiled model and lifecycle exercised | Arbitrary source models compiled |
| Source loader | Source execution progress | Source parsing and retained semantic model structures | Physical graph execution |
| Host numerical tests | Source execution progress | Independent arithmetic fixtures exercised | Device numerics observed |
| Device path | SMIDR phase D gate | Historical raw transport no-go, proof frontier | Undocumented execution solved |
| External compiler | Community status | Author demonstrated one coherent custom model via DFC | Native Mojo replacement established |

The [source execution progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) records genuine source-intake work, including quantization formats, semantic structures and host-side fixture activity. Later arithmetic or serialization counts can prove incremental improvements, but they must not be conflated with a numerical device result. The historical [Phase D gate](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/smidr/PHASE_D_GATE.md) is especially important as a negative result: host validation did not yield a verified physical vector addition. Do not re-open old transport experimentation without a legitimate supported entry and a new empirical reason.

## The minimal differentiating experiment

Suppose we compare pipelines A and B. A accepts an ordinary toy source with explicit tensor semantics and makes an internal native model artifact; B takes a compiled model from a legitimate external pipeline. The same text output alone cannot distinguish A from B because the answer can be identical. For a differentiating experiment, change exactly one source weight by a controlled amount, regenerate only A through its intended path, and predict the corresponding change in device output. Prepare a pair of invented sources with a shared architecture but different numerical weights. Use a held-out input that cannot be answered from metadata. Assert that A's new result differs in the known direction, record target execution provenance and verify no pre-existing artifact corresponds to the changed source.

An independently authorized vendor-compiled path could be a comparator, but never an acceptance dependency. An offline CPU oracle could compute the expected result, but never supply outputs to the live path. A content digest binds source bytes to semantic graph and resulting artifact records; a digest alone does not prove what ran. Compare outputs with multiple test cases, including a negative input, and demand a supported observable means to attribute operation execution to the physical accelerator. Inadequate attribution means the gate is still pending.

## Admission contract example

For a source model header with context length T and stated width D, model loader first verifies that the declared shapes determine all required operations. It should reject unknown, ambiguous or missing operators before reserving accelerator resources. A model with context 32 and supported width or activation may be admitted to a synthetic test tier; a model with arbitrary context size that exceeds verified capabilities must not silently set a smaller context. Return accepted parameter ranges or a structured rejection.

Record source format and revision, config revision, tensor inventory, quantization tag, total weight bytes, target runtime ABI, context ceiling and each required capability in a model report. The report should identify whether source intake, host semantic checking, target compilation or target execution is unavailable. Do not expose a generic “supported” boolean unless all requirements for the claimed mode are satisfied. Separate precompiled HEF serving capability from native source execution capability.

A regression case should attempt to load an unsupported operation in a model that would otherwise parse correctly. The expected result is a useful capability error, no partial device session left open, no CPU fallback, and no alteration to an existing healthy session. The precise structure of that error can be formalized in the project's native API without changing already supported HEF paths.

## Measuring completion rather than activity

Define a narrow progress milestone: known mathematical primitive physically validated through the authorized route; then a deliberately small model with reproducible numerical output; then cached generation equivalent to recomputation; then supported ordinary checkpoints and architecture matrix. Each claim may be independently published with concrete evidence. The Slice 140 smoke remains an established historical baseline; no need to invalidate it to articulate the missing goal.

The external repository changes the quality of hypotheses available to the project, not the facts of Æsir's own hardware history. It suggests where the cache and quantization issues tend to appear and supplies author-reported counterexamples to superficial success. It does not provide a native compiler by itself. The useful next action is to distill its strongest behavioural findings into independent acceptance gates without reopening or replacing the entire existing engine.
