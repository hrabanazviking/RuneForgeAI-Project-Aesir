# F04 — Native Mojo translation architecture and an independently typed IR

**Sága | RuneForgeAI Research Skald | 2026-12-28.** Architecture proposal. No unsupported hardware encoding, private compiler code, or claimed implementation.

## Goal, constraints and the seam between semantic and target compilation

An inference compiler translates an ordinary model format into a device-executable representation, but the hard problem is twofold. It must know exactly what the model computes, then use a supported means of representing that computation on the physical target. Semantic knowledge is necessary and insufficient. A parser that correctly recognizes every tensor cannot conjure an unavailable accelerator execution interface. Conversely, having a functioning prepared-model runtime does not ensure correctness of ordinary source-model translation.

Æsir's [owner native scope](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_OWNER_NATIVE_SCOPE_2026-10-20.md) should govern the separation. The target is a Mojo-native model runner accepting ordinary unmodified compatible source, no external compiler prerequisite or inference proxy; a Pi host may handle source parsing, scheduling and resource bookkeeping, but not silently perform the transformer operations. This proposal is an internal semantic compiler design independent of the DFC-dependent [community workflow](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md). It does not falsely assume a usable target backend exists.

## Staged representations

Define six artifact types as conceptual records, not hardware formats.

1. **Source manifest**: source bytes digest; model config digest; architecture identity; source quantization declarations; tensor name, logical shape, byte range and integrity for every entry. Unknown mandatory fields cause refusal, not best-effort guessing.
2. **Semantic model IR**: operation DAG with named tensor axes, types, shape constraints, declared constants and exact algorithm version. Tokenization contract is separate but bound by digest.
3. **Numerical model IR**: storage and computation types distinct; rounding, saturation, normalization epsilon, attention scaling and accumulation semantics explicit; every lossy transform reports its error eligibility.
4. **Execution-plan IR**: partitions, resource lifetimes, ordering and logical input/output bindings. This is an owner-independent planner representation, not a hardware command description.
5. **Target candidate**: supported compiler/loader capability interface only; known ABI and target identity, operation support claims, target artifact digest if one exists. Unavailable is a valid result.
6. **Validated handle**: plan proven as appropriate for the requested mode, source and target generation bound; resources reserved; errors observable; lifetime state tracked.

Each transition should be a total function over valid semantic input or return a meaningful failure code. Do not pass raw source file descriptors down to numerical kernels or alter global state while discovering unsupported shapes. A successful semantic validation must never set a device-ready flag by itself.

## Axis and type system

The IR should make placement mistakes hard even when shapes match. Distinguish Head, KvHead, QueryPos, KeyPos, Feature, Hidden, Token, Vocab and Batch as logical axes, not just integer dimensions. A transpose operation declares an axis permutation and an output layout. For example, standard attention scores have axes Batch × QueryHead × QueryPos × KeyPos; normalization is across valid KeyPos independently for each other coordinate. A tensor with QueryHead extent two and QueryPos extent two can be accidentally transposed without changing shape. Named axes disambiguate exactly where generic size validation fails.

Tensor storage dtype, accumulation dtype and mathematical logical dtype should not be conflated. A quantized 4-bit block is not a matrix of mathematical integers; interpretation needs scales and zero points or other encoding semantics. Dequantization should produce a named logical tensor or a documented exact equivalent in a fused path. The type checker verifies storage alignment, block dimensions, and bounds independently of any hardware assumptions. Where device representation is undisclosed, return a target capability failure rather than infer formats from source quantization.

Support symbolic dimensions validated at model load. If G=Hq/Hkv for grouped-query attention, require integer G and an explicit query-to-KV mapping. The type system should reject an ambiguous mapping even if the total count of scalar elements matches. Distinguish physical storage capacity from accessible logical token positions in cached attention.

## Numerical IR, legal transformations and proof obligations

Graph rewrites preserve semantics only relative to explicit contracts. In exact arithmetic, a dot product projected onto disjoint vocabulary columns is equivalent to computing one combined projection; in finite precision, reordered accumulations may introduce quantifiable effects. The IR should record which rewrite path is exact, bounded approximation, or experimental. The default accepted native path should not silently add approximate transformations outside the user's fidelity requirements.

Define a reference rewrite invariant: for each valid input x, all valid named outputs of original graph G and lowered graph G' agree within a test-specific tolerance, except where declared quantization error applies. A rewrite log should preserve the original operation IDs and reason for each replacement. Tests use invented vectors and semantic reference mathematics, not a copied exporter. For negative controls, inject an incorrect head permutation and confirm the test rejects even though the shape remains valid.

Community findings motivate this general principle. The [cache finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tbt-cache-read.md) suggests logical cache layout must be part of the semantics. The [SDK normalization finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-native-cosine-drift.md) implies that a scalar fidelity metric is insufficient. The [large vocabulary head result](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/large-vocab-lm-head-sharding.md) suggests a legitimate mathematical graph partition might unlock placement without changing semantic outputs. None of these findings specifies an authorized native representation.

## Capability contract and fail-closed target

The target interface should answer precisely which operations, shapes, types and resource constraints are supported by the particular runtime/device version. A capability claim is accompanied by evidence level: documented, host-tested, device-tested on a pinned configuration, or unknown. A device accepting one prepared model does not imply a general compile interface. For uncovered operations, return native-target-unavailable with diagnostic context. No CPU transformer fallback. A separate research-only oracle may be used offline for mathematical validation; it never supplies live serving results.

Version the target ABI and avoid exposing undecoded native pointers or opaque device structures as general abstractions. Document boundaries of the supported public API. Reject unknown layout contracts, target-version mismatches and unsupported graph partition semantics. Never use IR serialization success as proof that a target can execute the plan.

## Memory and lifecycle obligations

Each semantic tensor has logical liveness, storage bytes and intended ownership. Plan physical resource allocation separately, after admission. If the compiler transforms a source, distinguish temporary host storage, stable source mapping, device-resident weights, activation workspace and session KV cache. For an independently derived example, T cached positions per layer with Hkv heads and dimensionality d at b bytes per scalar require approximately 2*T*Hkv*d*b logical bytes for that layer, ignoring metadata/alignment. It is a capacity bound, not a device-layout assertion.

Model unload and failed compilation must leave unrelated existing sessions unchanged. An admission record should state exact upper-bound host residency estimates, context and configured limits; device plan availability must be independently confirmed. If a target cannot provide a credible resource admission check, reject the unsupported native request rather than risking the larger operating system.

## Implementation order and evidence

First implement source manifest and semantic validation in isolation if future authorization arrives. Then test numerical rewrites with original fixtures, and define the target capability interface without pretending it is usable. A target is enabled only once a legitimately available interface has demonstrated a physical primitive with predicted results. Next add a tiny complete transformer contract and split prefill/decode proof. Larger checkpoint support grows only through tested shapes and architectures with transparent admission.

This architecture contributes useful groundwork even when the physical target remains no-go. Its purpose is to make newly verified hardware capabilities plug into a correct mathematical pipeline, not to disguise unknown device semantics beneath a polished API. The design prevents the two most costly forms of false progress: growing host-only scaffolding without a new hardware observation, and accepting an artifact as device-ready solely because it loaded.
