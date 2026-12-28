# A08 — Semantic IR compatibility, evidence ladder and capability matrix

**Author:** Sága | RuneForgeAI Research Skald · **Research date:** 2026-12-28  
**Status:** synthesis specification; proposed study gates, not an implementation or hardware proof.

## 1. Stop treating one green mark as the entire result

The external compiler's [status report](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) makes an important distinction between graph export, parsing, quantization, placement, runtime load and numerical fidelity. Its [README](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/README.md#current-limitations) reports one small coherent model, larger fidelity failures, and several unsupported architectures. Exact external source checkpoint can result in a packaged artifact and served tokens without proving correct semantics. Conversely, an emulator defect can make a correct graph appear wrong. Aesir's engineering ledger must make each stage explicit.

The [owner directive](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/TASK_hailo10h_mojo_model_execution.md) applies stronger constraints than the upstream path. Broad ordinary source loading and Mojo-owned translation remain immutable; DFC, outside compilation and special model artifacts cannot become prerequisites. HailoRT-compatible vendor smoke remains historical evidence of device feasibility, not completion of this objective. CPU inference, proxy inference and CPU shadow paths are excluded. Thus evidence for DFC-to-HEF and Aesir native must use separate ledger columns.

## 2. Evidence levels

Assign every capability a bounded record with source identity, model/architecture configuration, semantic operation, representation and actual execution mechanism. A possible evidence ladder:

E0: documented model semantics identified from pinned primary source.  
E1: ordinary source loading and lifetime verified for this tensor/metadata role.  
E2: typed graph validates dimensions, identity, operator order and rewrite obligations without native execution.  
E3: native backend numerical contract qualified for selected primitive geometry and precision on actual Hailo, with explicit host/device boundaries.  
E4: composition qualified: data and state across connected native operations preserve the declared semantics in both success and failure cases.  
E5: end-to-end ordinary source-model execution on real Hailo, with frozen independent fidelity criteria, tokenizer identity, prefill/decode state and bounded context.  
E6: generalized coverage across separately tested model geometries, quantizations and device/runtime combinations, with explicit limits and comparative reproducibility.

No evidence level follows from code presence alone. For example E2 is strong evidence about a graph, while E3 is a separate obligation to establish the native mechanism. E5 on one checkpoint does not certify another model sharing an architecture label, especially if it changes quantization or geometry. A comparator result can help prioritize a gate without satisfying it for native Aesir. Mark failed, unknown and untested separately; unknown is not impossible.

## 3. Matrix of current evidence and proposed gate

| Capability | External pinned comparator | Native Aesir pinned evidence / missing gate |
|---|---|---|
| Ordinary checkpoint import | Transformers resolves source and model attributes | Owned sealed GGUF/Safetensors plus metadata/collection evidence; extend coverage and global source identity |
| LLaMA RMSNorm/RoPE/SwiGLU/GQA | TinyStories-25M coherent DFC artifact | Retained graph/role work, native numerical primitives and composition unqualified here |
| Tied/untied embeddings | Live exporter/config supports both, documentation partly stale | Verify source alias role and physical ownership independently |
| Explicit head width | Qwen resolver reads explicit width | Validate projection tensor geometry and native operation consumer |
| Projection bias | Q/K/V biases retained by corrected exporter | Check presence/absence and ordered graph semantics; native numeric proof pending |
| QK-Norm | Optional per-head reduction before RoPE | Source norm role, group-local reduction, physical precision proof |
| Uniform sliding attention | TinyMistral compiles; reported cache 24 < window 32 | True boundary untested in comparator; layer policy and window crossing gate needed |
| Alternating local/global | Gemma-2/3 not supported | Per-layer visibility, source-specific operator semantics and backend tests required |
| Shared/derived KV | No established generic result | Typed dependency/ownership representation and source-specific semantics; qualification pending |
| Large vocabulary | 151936-row Qwen head placement workaround; fidelity still gap | Output identity/shard interval proof, compatible native placement and numerical calibration |
| Real cache handoff | TinyStories author reports coherent cached generation | Independent native cache generation/layout/transport and multi-token fidelity proof |
| Larger model reliability | Author reports width-associated and outlier-associated degradation | Do not infer a fixed architecture limit; isolate native finite-precision and placement evidence |

The Aesir-side statements derive from its [source execution progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md), which records verified host-side source and program preparation while explicitly leaving complete coverage, physical numerical execution and source-model running open. This matrix is not an exhaustive classification of every current Aesir module. A narrower demonstrable capability may exist independently, but no equivalent physical claim is made without its exact receipt.

## 4. Contracts between compiler stages

The semantic IR defines operation meaning, named axes, constant provenance and state effects. The numerical IR defines representation, accumulation width, rounding, approximation and tolerance. A layout IR defines physical index mapping, ownership and valid region. A schedule IR defines dependencies, readiness and completion. Separating these concerns permits one verified semantic graph to support alternative layouts and precision plans without mutating the model semantics. It also allows a failed physical strategy to be replaced without reloading or silently rewriting a model.

Each stage should produce a typed artifact with upstream identity and stage version. Record an equivalence certificate or precise obligation for each transformation. Example: semantic GatherHead(j=floor(h/r)) maps to layout view, physical replication or qualified tile-local copy; all produce same logical axis association when proven. A transform cannot mark itself executable on the mere presence of byte fields resembling device configuration. Unknown physical encodings remain unknown. A final plan must cover every graph node, edge and cache state transition without referring to proprietary internals or unsupported host inference.

A plan acceptance type may hold semantic_verified, numerical_qualified, layout_qualified, storage_qualified, schedule_qualified and execution_receipt fields, deliberately keeping diagnostic failures as typed states. For unsupported operations, retain exact graph and obligation; do not drop nodes or relax epsilon/clamping/window semantics. The graph can be preserved for future work even if no executable plan exists.

## 5. Evidence quality and reproducibility

A regression manifest should identify source revision and digest, model geometry, tokenizer identity, requested context, prompt token convention, output comparison contract, backend version, target precision, native physical receipt scope and whether generation was cached. A comparison on final logits alone may miss head-local errors; include local controls, probability-domain checks, output ID ordering and cache transitions. The [SDK softmax finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-native-cosine-drift.md) demonstrates why observer identity matters. The [large checkpoint drift report](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/large-checkpoint-prefill-drift.md) supports measuring single-position logit fidelity before attributing all bad generation to cache state.

Current priority should not be a giant benchmark list. Start by reconciling semantic and source completeness independently of unknown physical encoding, then identify the smallest qualified native operation path feeding a real graph. Static fixtures should falsify shape-only equivalence (square transposes, incorrect head association), stale source artifact reuse, invalid cache ownership, overlapping output intervals and missing per-layer policy. Later approved native experiments establish actual physical numbers with frozen independent expected values; no Pi CPU inference or shadow validation (see [policy](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_NO_CPU_INFERENCE.md)).

The coherent TinyStories artifact is a meaningful breakthrough for scientific direction, not evidence that the unresolved Aesir execution problem has already been solved. Preserve both propositions. The proper next engineering consumer is Aesir's existing retained source-to-mathematical-graph seam, which can express the architecture obligations uncovered by upstream without depending on it operationally. Physical device scheduling, numerical representation and verified transport remain explicit, independently testable dependencies.
