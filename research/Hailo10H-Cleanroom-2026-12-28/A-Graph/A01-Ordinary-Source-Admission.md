# A01 — Ordinary source admission and architecture mapping

**Author:** Sága | RuneForgeAI Research Skald · **Research date:** 2026-12-28  
**Status:** independent design study; no implementation or hardware experiment.

## 1. Separate importability from execution

The most consequential result of the independent Hailo compiler is not that it solves arbitrary model loading. It demonstrates that at least one non-vendor checkpoint can produce coherent text on the accelerator through a particular DFC 5.3.0 flow. Its author reports TinyStories-25M, 128 total context positions, with working cached generation. That result makes a vendor catalogue boundary implausible as an inherent mathematical boundary. It does not establish that Aesir can create a native device program directly from ordinary source files.

Aesir's [fixed owner target](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/TASK_hailo10h_mojo_model_execution.md) requires ordinary, unmodified model files and internal Mojo translation. Neither approved HailoRT calls with precompiled artifacts nor DFC conversion may become a prerequisite. Host parsing, tokenization and orchestration are permitted; host inference, fallback and shadow inference are not. Accordingly, the architecture map should be a set of verified capabilities and unresolved proof obligations, never a new list of permanently permitted models.

The upstream [configuration resolver, lines 111–218](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/pipeline/config.py#L111-L218) derives model dimensions and token IDs using Transformers. It persists a resolved configuration across compiler stages. Its class-name whitelist only warns; notably its docstring says tied embeddings are rejected while the executable path explicitly accepts them. The [exporter, lines 125–234](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/pipeline/s1_export_onnx.py#L125-L234) specifies actually lowered math more reliably than that stale comment. Aesir should never infer semantics merely from a class-name match.

## 2. Typed architecture census

Represent each immutable source set as a collection, not as the filename of the first shard. It contains the format and revision, observed source-byte identities, architecture configuration, tensor names and declared tensor geometries. Reject arithmetic overflow before applying offsets, and require every parsed span to be bounded by its actual sealed source. Do not let declared parameter count substitute for measured bytes.

A typed model descriptor can contain the following fields, each with source provenance:

* Model identity: digest algorithm, ordered collection of member digests, optional model card identity and tokenizer digest.
* Layer geometry: hidden dimension H, query heads Q, key/value heads K, head width D, intermediate widths I_l, layer count L, vocabulary cardinality V.
* Mathematical behavior: normalization type, epsilon and weight convention, projection biases, activation, positional transform variant, attention scaling, per-layer attention policy, output transform, residual ordering, shared-weight roles.
* Request geometry: maximum logical context, current available embedding budget, prefill chunk size, transition convention between prompt and decode.
* Capability obligations: source format reader, operator family, quantization decoder, numerical representation, storage layout, device lowering and physical evidence level.

Do not conflate the maximum source context declaration with the actual compiled or negotiated cache capacity. Upstream treats sequence length and prefill size as explicit independent configuration choices; its documented standard is 128/32. A future 32-token acceptance proof and an 8192-token accepted request are very different things.

One possible admission type, expressed independently of any private device API:

```text
ImportResult =
    InvalidSource(issue, source_span)
  | SemanticsUnknown(missing_fields, preserved_identity)
  | IRValidated(typed_graph, model_identity)
  | CapabilityPending(typed_graph, uncovered_requirements)
  | PhysicalQualified(plan_identity, evidence_scope)
```

The last variant is not produced by parsing. It requires a separate physical proof on the exact lowered implementation. It does not transfer automatically from one runtime version to another.

## 3. Geometry and role mapping

A query projection consumes H features and produces Q*D features; key and value consume H and produce K*D. For grouped attention require Q mod K = 0 and map query head q to key head floor(q/(Q/K)); explicit head dimension D is authoritative when present. Only derive D = H/Q when the model's documented architecture actually defines that relationship and division is exact. For Qwen-style explicit D, requiring Q*D = H rejects valid source. For a matrix convention [out,in], query weight has shape [Q*D,H], and output projection [H,Q*D]. The transpose representation is a lowering choice, not a model identity change.

For each layer, resolve roles rather than blindly accepting names. For a gated feed-forward block, two matrices produce I_l intermediate features, a declared activation applies to the gate, their elementwise product returns through an [H,I_l] matrix. Normalization scales are [H] or [D] depending on function. Output weights use [V,H] and embedding rows [V,H]; equality of dimensions is insufficient evidence that weights are tied. Explicit source metadata, graph role and available source identifiers must agree.

Architecture mapping is a two-way evidence problem: every required role needs exactly one source witness (or an explicit defined derivation); every source tensor must either have a supported purpose or be recorded as auxiliary/unused with reason. An unexpected bias is a semantic input, not harmless excess baggage. A missing tensor cannot default to zero unless documented source architecture defines absence as zero.

## 4. Resource admission before lowering

Let B_w be validated source bytes, B_p generated physical parameter bytes (not assumed equal to B_w), B_t device transient peak, B_k persistent cache bytes and B_o output staging bytes. A lower-bound model arena demand is B_p+B_t+B_k+B_o, plus independently established allocator and transport overheads. For a simple uniform GQA model, logical KV storage at T positions and b bytes per scalar is 2*L*T*K*D*b. This is a mathematical baseline, not Hailo allocator capacity proof. If implementation physically duplicates KV across Q heads, replace K with Q. If per-layer widths or windows differ, sum individual layer demands. Both packed weight size and staging copies matter.

Compute all bounds with checked integers before allocation. Capability admission must identify which estimates are exact and which are conditional on unknown layout, packing ratios or device working memory. A request with a provably impossible lower bound should be refused early; a request with an uncertain upper bound cannot be called qualified simply because its checkpoint is small. A rejected large-model request must preserve its imported evidence for future support work.

## 5. Existing Aesir seam and clean-room application

The pinned [source execution progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) records verified sealed GGUF/Safetensors reads, ordinary metadata, indexed and unindexed source collection ownership and retained source-to-mathematical-graph lifetime. Global artifact identity and broader coverage remain open. Build on these rather than starting a second loader. Proposed new work should expose a complete typed descriptor from the existing retained binding to the semantic graph, preserving ownership until all graph consumers are disposed.

The external pipeline's exported artifacts illustrate why metadata must follow every stage: embeddings, tokenizer, RoPE table, and runtime config are associated with the same model. However, packaging into HEF through DFC and a six-input server contract are comparator facts only, not proposed Aesir prerequisites. Its [status report](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) separately records larger checkpoint fidelity failures; neither their parameter count nor their successfully compiled graph qualifies them.

## 6. Falsifiable admission fixtures

Construct tiny synthetic metadata documents whose tensor shapes are bounded but which need not represent executable models. Check Q=8,K=2,D=64,H=384 to prove that explicit query width differs from hidden width. Check Q=7,K=2 rejects malformed grouping. Pair equal-valued untied embedding and output tensors to verify role distinction; tied tensors with a declared alias should create one semantic owner. Introduce distinct Q and K norm scales and a missing K norm to distinguish incomplete source from a valid no-QK-norm model. Exercise a malicious extent whose product overflows although individual dimensions fit. Modify one byte in a sealed source or tokenizer identity; ensure cached descriptors cannot be reused.

Add a layered attention policy fixture with alternating windows where global metadata alone cannot decide behavior. Require the validator to expose the distinction, not flatten it to one policy. Test an unknown architecture with familiar dimensions: it must return semantic uncertainty, never imply inference success.

These tests can validate metadata and checked arithmetic without executing LLM inference. Physical qualification, independently authorized, must later establish native program generation and actual Hailo numerical execution. The admission work is successful if source ownership and semantics are accurate even while device lowering remains unqualified. That honest state advances the broad objective without substituting an upstream toolchain or a smaller product.
