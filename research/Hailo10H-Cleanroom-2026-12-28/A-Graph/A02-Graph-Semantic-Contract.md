# A02 — Export and graph semantic contract without DFC dependency

**Author:** Sága | RuneForgeAI Research Skald · **Research date:** 2026-12-28  
**Status:** clean-room design study; no code or device changes.

## 1. What the upstream graph actually represents

The [pinned upstream exporter](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/pipeline/s1_export_onnx.py#L125-L234) expresses a decoder in a carefully selected collection of matrix products, elementwise operations, normalization reductions, transposes, reshapes and attention softmax. It supplies embeddings, mask and four positional-angle components as explicit inputs. Output is one position's vocabulary logits. Its [pipeline description](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/pipeline/README.md) documents ONNX opset 17 to parsed HAR, graph repair and resource attachment, quantization/cache duplication, convolution fix and HEF generation. These observations support extracting a small semantic contract; they do not require Aesir to implement ONNX or HAR or to acquire the proprietary DFC.

The strongest proof is the upstream author's TinyStories-25M end-to-end on-device result. Earlier software emulation was misleading; the [status report](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) says SDK attention emulation normalizes across all heads together, while real tiny-model hardware behaves coherently. A graph which passes one emulator's check need not preserve all semantic axes, and one which fails an emulator need not be wrong on hardware. Device execution qualification cannot be inherited from graph-shape acceptance.

## 2. Logical values and axes

Define a graph value by named axes and dimension expressions. Hidden state is [B,T,H], query projection [B,T,Q,D], key and value projections [B,T,K,D], score [B,Q,T_q,T_k], mask [B,1 or Q,T_q,T_k], attention context [B,T_q,Q,D]. Batch, head, position and lane are separate identities even if they happen to have equal lengths. A physical packed representation might combine dimensions, but logical indexing remains the mathematical reference.

Every node declares operation kind, operand list, result axes, dtype and precision policy. An edge includes a semantic tensor ID and ownership reference. Add operations require legal explicit broadcast, never a product-of-dimensions heuristic. Reduction nodes state axes and accumulation semantics, such as RMS over lane H or per-head lane D, softmax denominator only over visible key positions. Matrix multiplication states contracted axis pair, even with identical sizes.

Define a layout transform as a mapping f from each logical index to a physical offset and a valid index set. Padding is not a real logical value; only mapped valid indices participate in reductions. For example, logical flattening of [Q,D] with contiguous lane order maps (q,d) to q*D+d. A layout transform may be implemented as view or copy when verified, but cannot change head identities. A transpose on a packed score tensor is an axis permutation, not arbitrary byte reuse.

## 3. Exact algebraic rewrites

The upstream exporter uses matrix representations of some rotations and duplications to fit parser constraints (see [helper definitions, lines 46–103](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/pipeline/s1_export_onnx.py#L46-L103)). Aesir should model those operations semantically before choosing a physical form.

For an even-width vector split into halves a,b, the RoPE rotation is R(a,b)=(-b,a). The composed rotation is x*cos(theta)+R(x)*sin(theta) with paired angles. A sparse signed-permutation matrix realizes exactly that operation in exact arithmetic. It need not be materialized as a dense matrix in a native implementation. Duplicating K heads for Q queries can similarly be written with an incidence map, but whether the hardware must physically duplicate or may gather is a backend question.

With X=[x0,x1,...], RMSNorm(x)=gamma*x/sqrt(mean(x²)+epsilon). Association of epsilon and averaging is part of the model semantics. Moving epsilon inside sum before dividing changes behavior unless its scale changes accordingly. A mathematical rewrite should include stated preconditions and exact identity, plus numerical proof requirements under the chosen quantization. It cannot certify a device opcode or encoding.

Use three independent node properties:

* Exact equivalence in real arithmetic, proven by index substitution or known identity.
* Finite-precision equivalence, tested or bounded under a declared accumulation and rounding contract.
* Physical implementation availability, supported by actual documented or measured native device behavior.

A lowering must meet all three before being deemed qualified. A failed third property is open implementation work, not permission to run a host transformer.

## 4. Mask and positional resource boundaries

Upstream's [mask finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/attention-mask-broadcast.md) documents a parser repeat/tile mismatch: element repetitions AABBCC are not the whole-block repetitions ABCABC needed for head replication. Its successful graph surgery establishes a useful invariant: a runtime-provided tiled mask must match score indexing exactly. Do not manually duplicate a discovered DFC graph repair; model explicit axis broadcasting so that the illegal variant cannot be represented as equivalent.

Define visibility predicate Visible(layer,query_position,key_position,segment). Generate additive masks from it when needed, never reconstruct visibility from a numeric mask's shape alone. For softmax, invalid keys contribute exactly zero probability independent of additive encoding. If the device supports only a finite negative sentinel, its adequacy depends on representable score magnitudes and probability quantization; a value once shown effective in one quantized artifact is not a universal proof. All-invalid rows must be defined as invalid or specially ignored for padding; never silently yield NaN or attend to padding.

RoPE tables are functions of absolute position, frequency schedule, scaling and head layout. These may be ordinary host-generated metadata/control resources, but actual application of rotation to model tensors is a Hailo inference operation under Aesir's mission. The logical IR must preserve separate query/key positional transforms, including identity transform on layers whose model declares none.

## 5. Output and cache state

The final output projection consumes the last relevant hidden position. The [output-shape finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/output-shape-last-position.md) associates that restriction with resource placement and runtime contract. Do not confuse last physical position with last valid logical token in padded prompts. A graph may expose only one projection row for ordinary generation, but the selected valid position must be explicit. A graph intended for another mode (e.g. all-token likelihood) cannot silently reuse that output contract.

Cache effects require stateful SSA-like semantics rather than a pure tensor graph. A token-step consumes prior cache generation g at logical cursor t and produces cache generation g+1 plus logits. Failure must not expose the proposed generation as committed. Prefill and sequential decode must consume the same model identity, positions and cache logical indexing regardless of their physical schedules. A cache-layout conversion is an edge mapping with explicit token, head and lane axes, not simply a reshape with matching byte size.

## 6. Proposed proof plan

Extend the retained ordinary mathematical graph described in Aesir's [progress record](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) using a verification ledger: node semantic contract; producer identity; proof of rewrite; backend capability requirement; precise missing dependencies. Reject an edge that claims logical shape preservation while permuting sentinel labeled offsets incorrectly.

Static tests should inspect graph metadata and symbolic shapes, using uniquely labeled synthetic components, not a CPU model execution. For the mask test, map two distinct head blocks with three key positions and prove the expected offset order. For RoPE, use two coordinate labels with independently signed permutation mappings. For cache state, stale generation and orphaned outputs should be impossible to mark committed. For output selection, demonstrate that final valid position differs from final padded slot and only the former is eligible.

Later separately authorized physical proofs must measure actual native outputs and compare against independently established frozen expectations, with no Pi CPU shadow inference (see [Aesir prohibition](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_NO_CPU_INFERENCE.md)). Do not use DFC's proprietary internal graph or firmware as an implementation target. Aesir's own logical semantics, backed by its already retained model sources and publicly supportable transport, are the transferable part of the research.
