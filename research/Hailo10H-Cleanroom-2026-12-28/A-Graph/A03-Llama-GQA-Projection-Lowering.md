# A03 — LLaMA-shaped grouped-query attention and projection lowering

**Author:** Sága | RuneForgeAI Research Skald · **Research date:** 2026-12-28  
**Status:** mathematical design; native Hailo execution not established.

## 1. An unusually valuable baseline

The external compiler reports coherent generation on a 25M-parameter LLaMA2-style TinyStories checkpoint containing grouped-query attention, RMSNorm, rotary positional embeddings and SwiGLU. That gives Aesir a representative small decoder geometry, rather than an artificial single linear layer, for reasoning about model-family coverage. The evidence is explicitly tied to the author's DFC-to-HEF path and particular checkpoint; [README current limitations](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/README.md#current-limitations) warns that larger models have a separate fidelity gap.

Read the upstream [GQALayer implementation](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/pipeline/s1_export_onnx.py#L125-L200) as a concrete witness to the mathematical operation sequence. It stores transposed projections, applies RMSNorm, computes Q/K/V, optionally normalizes Q/K, rotates, expands key/value heads, performs score matrix multiplication, masks, normalizes over keys, aggregates values and applies the output projection. A gated feed-forward residual block follows. That is a narrow reusable architecture definition, not a description of undocumented device instructions.

## 2. The projection map

Let x be a row vector with H dimensions. Write N(x)=w.*x / sqrt((sum_i x_i²)/H+epsilon). Define q=x'W_q^T+b_q, k=x'W_k^T+b_k, v=x'W_v^T+b_v, where x'=N(x). Source weights are [Q*D,H], [K*D,H], [K*D,H]; source biases exist only when declared. The projected vectors have different lengths for grouped attention. Let r=Q/K, an integer. View q_{h,d}, k_{j,d}, v_{j,d} with head h assigned to j=floor(h/r). For Q=8,K=2,D=4, queries 0–3 attend using KV head 0 and queries 4–7 use KV head 1. Modulo mapping h mod K would instead alternate heads and is wrong.

For positions p and s, use the checkpoint's rotary transform R_p on q_{p,h}, R_s on k_{s,j}. The score is a_{p,h,s} = alpha dot(R_p(q), R_s(k)) + mask_{p,h,s}, with alpha = 1/sqrt(D) for the particular LLaMA form. Normalize each independent (p,h) across allowed s. Context c_{p,h,d}=sum_s prob_{p,h,s}v_{s,j,d}. Concatenate c by h then d into Q*D features, project [H,Q*D] to return hidden width H, and add x residual. The next norm feeds gate/up projectors of width I; elementwise SiLU(gate)*up followed by down projector returns H features. An architecture descriptor must distinguish these norms and residual positions.

The operation sequence follows the named mathematical model. Weight orientation is a transport-layout choice: one could represent a [H,Q*D] transpose but the exact logical index maps must remain the same. A mixed orientation bug may survive dimension validation when H equals Q*D, because a square transpose retains shape. Thus source binding evidence must include tensor role and indices, not shape alone.

## 3. GQA layout options and pressure consequences

The external [matmul helpers](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/pipeline/s1_export_onnx.py#L66-L90) describe a matrix expansion of KV heads. This is a parser-friendly way to convert a narrow set of heads into equal Q dimensions; it is not proof that an efficient native device implementation has to allocate expanded keys and values. Compare three semantic alternatives:

1. Physical explicit expansion: one copy per query head, simple identical-head layout, memory growth approximately r-fold for persistent cache if storing expanded state.
2. Logical expansion with repeated head references: use one logical KV head and gather/reuse during attention; requires device-supported addressing and scheduling evidence.
3. Tile-local expansion: materialize only the KV slice for a query-head tile when needed; transient workspace may trade bandwidth for less persistent cache.

All can represent the same GQA mathematics if labels and mask indexing are preserved. Do not infer physical support from an attractive memory estimate. For hypothetical L=16,K=4,Q=16,D=128,T=2048,b=2-byte K and V elements, compact cache is 2*16*2048*4*128*2 = 67,108,864 bytes (64 MiB), while expanded cache is 256 MiB. This calculation excludes alignment, quant scale data, allocator overhead and persistent model parameters. It illustrates why layout choices matter even for source models that appear small relative to device memory.

## 4. Attention and norm are separate proof domains

A robust lowering contract records the accumulation width and reduction axis independently of input dtype. Low-bit weights need not mean low-bit accumulators. RMS reductions contain squares that can amplify outliers; attention scores contain signed products; softmax requires normalization independently per head. The [upstream softmax emulation finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-native-cosine-drift.md) is particularly instructive: cross-head aggregation is mathematically wrong even if final logits cosine happens to be close to one. Independent head dimensions are not merely a scheduling suggestion.

The scalar attention factor must apply before softmax. Scaling masks along with scores is not automatically equivalent when masked locations use finite negative sentinels. A positional transform has model-defined pairing and frequency schedule, and only transformed K or a faithfully specified representation of it should populate persistent cache. If K is rotated again during reuse, decoded logits will diverge even though isolated prefill works.

## 5. Lowering seams for Mojo

Model role bindings and source ownership already exist in the [Aesir source progress record](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md). A narrowly bounded independent IR expansion would consume those bindings and output typed projection, grouped-head association, positional rotation, score normalization, value aggregation and output projection nodes. Each record carries layer ID, source tensor identity, logical axes, padding map, numerical obligation and intended device consumer. Separate true absence of a bias from present zero-valued bias for provenance.

A backend must either resolve every numerical operation to an independently qualified Hailo lowering or return named unqualified-operation evidence. Host-side graph construction does not implement transformer inference. Aesir's [no-CPU rule](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_NO_CPU_INFERENCE.md) means missing head expansion support cannot be handled by moving attention evaluation to a host tensor library.

## 6. Acceptance and negative controls

Before physical work, verify index maps with synthetic asymmetric dimensions. Use H=6,Q=4,K=2,D=2, so query width eight differs from six, and K width four is distinct. Label q head 2 and ensure it binds KV head 1. Q=K fixture must reduce to identity. Q=1,K=1 must remain legal. Nondivisible geometry must fail before lowering.

For future native physical numerical proofs, specify exact frozen expected output for small projection blocks with non-symmetric weights and asymmetric head inputs, chosen so orientation swap, wrong grouped-head map and missing bias are independently detectable. Include separate softmax fixtures with two heads having dramatically different score distributions; denominator checks within each head defeat the observed emulation bug. For position mapping, compare p=0 identity and p>0 rotated coordinate expectations; for cache, preserve valid absolute cursor and independently labeled K and V roles. Compare expected native prefill/decode traces only in approved bounded experiments, not CPU inference or shadow deployment.

The decisive progression is: correct mathematical graph, qualified native primitive, qualified composition, then ordinary source-model generation. A single successful linear tile or an imported tiny model cannot cross all those gates. Conversely, verified projection lowering would be useful across dense LLaMA, Qwen and related decoders even before the entire backend is ready. Preserve reusable proof rather than a model-specific special-case artifact.

One additional review constraint is to bind each projection certificate to its layer, not just its geometry. Two successive layers can have identical shapes and different parameters; substituting the first for the second may still produce finite logits. A certificate therefore names the sealed source tensor identity and its exact logical role, and invalidates when either changes.
