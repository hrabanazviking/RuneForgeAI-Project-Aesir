# C02 — KV tensor indexing, token-major storage, and transpose witnesses

**Sága | RuneForgeAI Research Skald — 2026-12-28.** New mathematical specification and proposed tests; no device execution performed.

## What the external experiment establishes

The most important cache-layout observation in the independent compiler study is that the read and write groups were operating under differing physical arrangements, even though the dimensions and quantization parameters were ostensibly correct. The authors describe an entry-sized rotating ring, a clean self-only control, broad cross-token mixtures from selective column reads, and eventual restoration after consistent conversions on both groups. Applying one-sided conversions made matters worse. See their [cache-read investigation](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tbt-cache-read.md). This is reported evidence about a specific compiled pipeline and runtime. It is not a documented opcode format or proof of native Hailo placement.

The purpose of an Aesir-native layout contract is to prevent the same class of error before lowering. Aesir's [own source-model progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) highlights mathematical-graph binding separate from numerical execution. Make the persistent cache a typed mathematical resource before deciding how to physically lower it.

## Coordinate definition

Consider one layer and one K or V tensor. Let C denote the maximum number of slots, H the number of KV heads, D the per-head dimension, E the bytes per scalar. We choose logical coordinates (s,h,d) with zero-based domains:

- s in [0,C) physical ring slot, obtained from logical position by a separate mapping.
- h in [0,H) KV head, not query head.
- d in [0,D) channel inside one head.

A contiguous token-major layout has element address a(s,h,d) = ((s H + h) D + d). Each token occupies H D E bytes of contiguous state. By contrast a contiguous head-major layout has b(s,h,d) = ((h C + s) D + d). Channel-major and padded variations are possible. These formulas have equal total number of elements and different semantics.

For C=3, H=2, D=2, fill data as u(s,h,d)=100s+10h+d. Token-major flat data is:

    0 1 10 11 | 100 101 110 111 | 200 201 210 211

Head-major flat data is:

    0 1 100 101 200 201 | 10 11 110 111 210 211

If a head-major writer feeds a reader interpreting token-major chunks of length four, the first supposed token contains values from slots 0 and 1; the next contains values from slot 2 and slot 0. Rotation by four elements no longer corresponds to rotating one logical token. Nothing in the total capacity check catches this.

Use stride formulas with explicit byte offset: base + s*T + h*U + d*E, where T is token stride and U is head stride. Both must be nonnegative and calculated in checked integer arithmetic. Padding implies T may exceed H*U; it is never allowed to add padding to a descriptor only on one of the producer-reader sides. A zero-sized unsupported dimension must fail rather than result in a silently aliased map.

## Transpose versus reinterpretation

A view operation adjusts the index map without moving any data. A materialized transpose moves values into new storage so that the consumer's own flat map produces the same logical coordinates. Algebraically, after conversion A to B, new[b(s,h,d)] must equal old[a(s,h,d)] for every valid cell. A plane reshape preserving the flattened order is insufficient when it changes which coordinates map to that order.

Aesir should distinguish three objects: logical cache schema, producer and consumer views, and any materialization needed at group boundaries. The common schema can be token-major even if internal tensor products prefer head-major. Converting locally at each boundary might incur bandwidth cost; optimize later with fusion or alternate compatible layouts, retaining equivalent mathematical indexing. A ring runtime expecting token-contiguous storage cannot be vindicated by equal mathematical dimensions if the conversion has not been established.

A useful round-trip test applies A->B then B->A to sentinel data and checks exact bytes under an identity scalar encoding. Beware symmetric dimensions (C=H) and uniform tensors: many incorrect permutations accidentally pass. Choose co-prime small dimensions such as C=5,H=3,D=2 and inject asymmetric values. For an 8-bit test, simply use unique integer codes from 0 through 29, which fit without clipping; reserve distinct sentinel values for unused slots and padding.

## GQA without expansion

Grouped-query attention reduces storage by storing H KV heads and associating Q query heads with them. For Q divisible by H, the standard contiguous grouping maps query head j to KV head floor(j/(Q/H)). As an example Q=6 and H=2 map query heads 0,1,2 to KV0 and 3,4,5 to KV1. This is a property of the model graph; if a model describes a differing order, the semantic descriptor must record it rather than blindly assuming.

The external compiler author reports both expanded and unexpanded variants. Unexpanded storage alone did not fix the corrupted cache; it reduced redundancy and better matched the expected topology, but consistent layout was still necessary. Do not infer that choosing expanded storage causes incoherence by itself. Expanding six query heads from two KV heads triples the K/V element footprint versus storing only original KV heads. It may be useful for debugging or a primitive lacking native grouping, but any transient expansion has to remain clearly distinct from persistent cache shape.

An independent witness: arrange a single token with KV head 0 values (1,2) and head 1 values (8,9). If every query head attends only that token, query heads 0–2 must return (1,2), heads 3–5 return (8,9), independent of scores. This local invariant validates grouping and value indexing without relying on language logits, although it does not exercise K indexing. For K, vary the query by coordinate and construct a two-token competition with distinguishable keys.

## Selecting witnesses for a write/read boundary

The reported upstream study's selective single-key probes are particularly persuasive because a correct cache should preserve identity rather than yield mixtures. A proposed native logical probe writes one known marker to each slot with distinct channel/heads. In the attention value witness, choose permitted key sets of exactly one slot. The observed output after the value reduction, before output projection when supported, must equal that slot's decoded V vector. The K witness can hold V unique per slot and choose Q that makes one expected key dominant, or observe pre-softmax scores if the documented interface allows it.

No debug path should require reading protected firmware, bypassing validation, or assuming an unpublished physical memory map. If direct tensor observations are unavailable, construct small diagnostic graphs with the same layout semantics and public results, while explicitly limiting their scope. A diagnostic graph that bypasses a physical cache boundary cannot establish integrity of that boundary.

Compare every output across: unpadded storage, boundary alignment padding, C=1, C>H with different odd dimensions, round-robin slot reuse, prefill-to-decode schedule changes, and unexpanded GQA. Record strides, dimensions, encoding, actual byte counts and expected sentinel map. Test both K and V independently. Ensure no read from logically absent slots is admitted, even if their bytes contain valid-looking values.

## Open questions and gate

What layout/striding options can the native documented kernel interface actually represent? Can a native plan share token-major storage, or is an explicit conversion required? Where can a device return trustworthy diagnostic tensor outputs? Until those are established, a passing host index model remains an isolated mathematical result, not device proof. Reject ambiguous conversions and any schedule whose cache entry length cannot be matched to its producer and reader schema. The ordinary source-model objective remains the controlling goal; no CPU inference fallback or externally compiled prerequisite is proposed.

