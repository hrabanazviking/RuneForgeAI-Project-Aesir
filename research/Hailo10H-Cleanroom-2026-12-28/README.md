# Hailo-10H native source-model research library

**Sága | RuneForgeAI Research Skald — 2026-12-28**

48 original technical studies (56,430 whitespace-delimited words), plus a preliminary executive study and integrity manifest. Research only; no device or runtime changes, no reopened implementation campaign.

## Start here

- [Executive feasibility study](00-Executive-Study.md)
- [F03: independently reported evidence](F-Roadmap/F03-evidence-matrix.md)
- [F04: native Mojo semantic IR](F-Roadmap/F04-native-mojo-typed-ir.md)
- [F05: decisive minimal physical proof and no-go criteria](F-Roadmap/F05-minimal-proof-and-no-go.md)
- [F08: staged roadmap](F-Roadmap/F08-roadmap-discriminating-gates.md)

The key research opportunity is the independent [Hailo-10H LLM compiler](https://github.com/l-nmch/hailo-10h-llm-compiler/tree/c870419f7d6315e1277e06a9fa5eadd955b8e1af). Its reported 25M-parameter coherent model is encouraging evidence for graph, numerics, and state semantics. Larger-model coherence is not established, and its use of a vendor compiler is **not** proof of ordinary source-model execution without the vendor toolchain. Aesir's [pinned baseline](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/60c0f8a24fab9b19002f7d0edddc997ff3728229) already demonstrates prepared-artifact execution; its native source objective remains separate. Treat the external experiments as evidence to independently test, not as an established device programming specification.

This is a source-informed clean-room-style study: original explanatory text, independently derived mathematical fixtures, pinned source references, proposed falsifiable tests, and explicit limits. It is not a claim of formal legal clean-room certification. No upstream implementation code has been imported. Preserve provenance and license boundaries in later engineering. No proprietary material or undocumented access technique is required by these studies. Do not silently substitute DFC, a Hailo-Ollama proxy, or CPU LLM fallback for the native target objective.

## Contents

### A-Graph

- [A01 — Ordinary source admission and architecture mapping](A-Graph/A01-Ordinary-Source-Admission.md)
- [A02 — Export and graph semantic contract without DFC dependency](A-Graph/A02-Graph-Semantic-Contract.md)
- [A03 — LLaMA-shaped grouped-query attention and projection lowering](A-Graph/A03-Llama-GQA-Projection-Lowering.md)
- [A04 — Qwen-family QK normalization, explicit head width and bias fidelity](A-Graph/A04-Qwen-QKNorm-Explicit-Geometry.md)
- [A05 — Tied weights, output-head identity and vocabulary sharding](A-Graph/A05-Output-Identity-Tying-and-Sharding.md)
- [A06 — Uniform sliding-window attention: separate masks, positions and storage](A-Graph/A06-Mistral-Windowed-Attention.md)
- [A07 — Gemma-family alternating local/global attention and derived-key obligations](A-Graph/A07-Gemma-Layer-Policies-and-Derived-Keys.md)
- [A08 — Semantic IR compatibility, evidence ladder and capability matrix](A-Graph/A08-Semantic-IR-and-Capability-Matrix.md)

### B-Numerics

- [B01 — Integer quantization contracts, scale semantics and accumulator capacity](B-Numerics/B01-Integer-quantization-contracts.md)
- [B02 — Outlier diagnosis and adaptive precision budgets](B-Numerics/B02-Outliers-and-precision-budget.md)
- [B03 — RMSNorm, square precision and reduction contracts](B-Numerics/B03-RMSNorm-square-and-reduction.md)
- [B04 — Per-head softmax and the emulation defect](B-Numerics/B04-Attention-softmax-axis-and-emulation.md)
- [B05 — SwiGLU, GeGLU and the precision of gated MLP products](B-Numerics/B05-Gated-MLP-products.md)
- [B06 — Rotation, equalization and higher-precision paths](B-Numerics/B06-Equivalence-transforms-and-high-precision.md)
- [B07 — Numerical fidelity: emulator, arithmetic oracle and hardware](B-Numerics/B07-Fidelity-ladder-and-logit-measures.md)
- [B08 — Controlled hidden-width isolation and experimental design](B-Numerics/B08-Hidden-width-controlled-experiments.md)

### C-Context

- [C01 — The paired prefill/decode semantic contract](C-Context/C01-paired-prefill-decode.md)
- [C02 — KV tensor indexing, token-major storage, and transpose witnesses](C-Context/C02-token-major-cache.md)
- [C03 — Cache read/write offsets and absolute position: a transactional ring model](C-Context/C03-ring-position-and-offset.md)
- [C04 — Causal masks, per-layer sliding windows, and valid-row semantics](C-Context/C04-causal-and-sliding-masks.md)
- [C05 — Rotary position resources, head widths, and absolute-position fidelity](C-Context/C05-rope-resource-and-position.md)
- [C06 — Cache quantization schema, scale lifetime, and propagated error](C-Context/C06-cache-encoding-and-error.md)
- [C07 — Context sizing, reset isolation, snapshot eligibility, and admission accounting](C-Context/C07-context-capacity-snapshot-reset.md)
- [C08 — Prefill/decode equivalence and a cache-regression diagnostic ladder](C-Context/C08-cache-equivalence-regression-ladder.md)

### D-Runtime

- [D01 — Public GenAI and InferModel contracts are different proof boundaries](D-Runtime/D01-GenAI-versus-InferModel.md)
- [D02 — HEF resources are an observable contract, not a native model format specification](D-Runtime/D02-HEF-resource-identity.md)
- [D03 — Tokenizer identity, positional correctness and streamed text](D-Runtime/D03-Tokenizer-identity.md)
- [D04 — Typed execution boundaries and the difference between bytes and tensors](D-Runtime/D04-Typed-host-device-boundary.md)
- [D05 — Context identity, persistence and a single active generator](D-Runtime/D05-Context-lifecycle.md)
- [D06 — Compatibility is a lattice of public versioned contracts](D-Runtime/D06-Compatibility-lattice.md)
- [D07 — Cancellation and ambiguous completion in the documented runtime](D-Runtime/D07-Deadlines-and-ambiguous-completion.md)
- [D08 — Evidence maps: separate transport, semantics and numerical proof](D-Runtime/D08-Evidence-grade-map.md)

### E-Memory

- [E01 — A roofline for Hailo-10H language-model execution](E-Memory/E01-roofline.md)
- [E02 — Bounded memory accounting across the model and execution plan](E-Memory/E02-bounded-accounting.md)
- [E03 — KV state capacity from 2K to 64K context](E-Memory/E03-kv-context-budget.md)
- [E04 — Large vocabulary projection: partitioning, placement and decision fidelity](E-Memory/E04-sharded-head-invariants.md)
- [E05 — Static graph scheduling, context partitions and cross-partition ownership](E-Memory/E05-static-context-scheduling.md)
- [E06 — Host-side graph compilation memory, repeated copies and artifact pressure](E-Memory/E06-host-compiler-memory.md)
- [E07 — Transactional device memory admission, lifecycle and recovery](E-Memory/E07-device-admission-lifecycle.md)
- [E08 — Evidence-driven accelerator benchmarks: kernels, traffic, latency and quality](E-Memory/E08-microbench-design.md)

### F-Roadmap

- [F01 — Evidence, source provenance and independent implementation governance](F-Roadmap/F01-provenance-and-clean-room.md)
- [F02 — Slice 140 and the actual native-source execution gap](F-Roadmap/F02-native-source-objective-and-slice140.md)
- [F03 — Community compiler status: falsifiable rather than promotional evidence](F-Roadmap/F03-evidence-matrix.md)
- [F04 — Native Mojo translation architecture and an independently typed IR](F-Roadmap/F04-native-mojo-typed-ir.md)
- [F05 — The smallest useful primitive proof, and explicit no-go boundaries](F-Roadmap/F05-minimal-proof-and-no-go.md)
- [F06 — Synthetic numerical oracles and stage-gated model-quality evidence](F-Roadmap/F06-synthetic-oracles-and-quality-gates.md)
- [F07 — CI tiers, feature/ABI reproducibility and evidence artifacts](F-Roadmap/F07-reproducibility-ci-artifacts.md)
- [F08 — Research roadmap: gates, budgets, and stopping rules rather than slice counts](F-Roadmap/F08-roadmap-discriminating-gates.md)

## Verification and interpretation

Each study is a specification and experiment plan, not a report of new on-device tests. Reproduce separately under approved resource budgets and explicit stage gates. For exact file integrity see [MANIFEST.md](MANIFEST.md). Historical observations are pinned to the source revisions; no speculative capability should count as verified support.
