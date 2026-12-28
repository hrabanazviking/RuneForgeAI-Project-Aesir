# C07 — Context sizing, reset isolation, snapshot eligibility, and admission accounting

**Sága | RuneForgeAI Research Skald — 2026-12-28.** Independent design research; no live capacity or snapshot feature demonstrated.

## Public comparison evidence

The external compiler [configuration-key finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/kv-cache-config-key.md) reports a runtime reading the wrong prefill shape when the expected configuration key was missing. The documented silent fallback was a default length of 96. This demonstrates that compiled dimensions and runtime declarations can disagree without a direct error. Their [cache-read finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tbt-cache-read.md) also distinguishes a narrow 24-entry test and a default 128-entry build. Do not extrapolate a large usable context from a small coherent sample or an apparent physical ring capacity.

Aesir's [progress document](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) states that physical numerical execution remains open despite substantial host preparation and ownership work. This research proposes capacity and lifecycle contracts that remain meaningful before the final device backend is available. A snapshot here is a logical state representation, not a claim that direct export of accelerator state is supported.

## Three distinct context limits

A mathematical context limit is determined by source architecture and validated position/masking rules. A plan limit is the shape or bucket the compiled internal schedule can represent. A physical limit is the actual available and supported device allocation, placement and temporary storage. Effective admission is bounded by all three, not their maximum. Additionally the application may choose a smaller administrative cap. Query attention policy and saturation range can constrain useful context even where memory fits.

Let L layers have head counts H_l, head dimensions D_l, and resident history capacities C_l. For a model using same scalar byte width E for K and V without padding or scales:

    KV_bytes = 2 * E * sum_l(C_l * H_l * D_l).

Per-layer local windows may reduce C_l when the model permits exclusion of historical keys, but global layers must retain their required history. Example 12 layers, 4 KV heads, D=64, f16 E=2, C=4096 each: 12*4096*4*64*4 = 50,331,648 bytes, or 48 MiB. If six layers are global at 4096 and six local at 512, under ideal local storage KV bytes are 28,311,552 = 27 MiB. This is arithmetic under defined assumptions, not a device feasibility judgment. Packed encodings need scale and stride overhead; a model can have layer-specific K/V dimensions and position rules.

A prefill chunk of P broadens temporary key sets in local-window attention if all its rows require old keys simultaneously. The persistent cache may hold W slots, yet the transient union at mature positions is W+P-1. The plan must include this temporary geometry, in addition to Q vectors, activations, logits, fused operation workspace, weights, resource descriptors, transfer buffers and ownership overhead. Peak memory is the maximum sum of concurrently live allocations, not simply the total number of graph tensors or the resident weight footprint.

## Admission example

For a hypothetical device budget of 100 MiB, assume weights reserve 55 MiB, persistent per-session cache 27 MiB, fixed device workspace 8 MiB, and safety reserve 5 MiB. This leaves 5 MiB for transient prefill/decode additions. A chunk schedule requiring 7 MiB cannot be admitted despite its persistent cache fitting. Another schedule requiring 3 MiB could fit per arithmetic, but documented device placement and validated physical limits are still required. No absolute hardware number is claimed here.

If a second session independently needs 27 MiB cache, summing resident state would exceed the same budget even though both model identities are identical and weights could be shared. Deduplication of immutable weights is distinct from mutable cache ownership. A planner that counts one cache because the model fingerprint matches risks corruption or overcommit.

Use checked multiplication and addition with bounds on dimensions before allocating. Verify exact plan capacities against source limits and runtime-declared capacities. Unknown or inconsistent capacities are explicit errors. A length field should name whether it refers to total absolute model position, number of valid retained rows, physical ring slots, prompt-block shape or requested output budget. An identical number in two fields does not make their meanings interchangeable.

## Snapshot contract, if ever supported

A logical snapshot would contain model/content fingerprint; architecture position rule and precision version; committed absolute position; valid retained positions per layer; local/global policy; cache schema and storage or verified content handles; immutable backing owner; device firmware/runtime compatibility identifier where meaningful; and an integrity digest over logical metadata and contents. It should not contain secret host data, unrelated request contents or borrowed pointers valid only in a prior session.

A snapshot is eligible only at a proven completed state, not an in-flight or possibly partially mutated transition. Loading requires same model and compatible schema, context/window rules, position origin and precision semantics. Do not use a snapshot on a different device solely because its byte length matches. If the supported physical interface provides no export or import, reject that feature and use a new session when appropriate; replaying a prefix through the same proven accelerator path is different from CPU-model fallback. Replay costs must be visible and not assumed inexpensive.

A prefix cache is a special case of immutable completed state sharing. A descendant request may extend a prefix, but two branches must not mutate shared cache pages unless copy-on-write semantics or isolated backing has been validated. Source prompt token identities and tokenization rules belong in cache-key derivation. Raw text equality is insufficient when templates, BOS/EOS insertion or model revision differ.

## Reset and reuse

Reset means the old logical history is unavailable to the new session. A new generation, empty valid map and correct position origin are required. The representation of invalid physical bytes need not be mathematically zero for correctness if masks enforce non-observability, but session isolation may additionally require clearing or supported secure reclamation before cross-user reuse. Distinguish numerical reset from confidentiality cleanup.

Reset cannot free or reuse backing while an earlier operation may still access it. If completion is unknown, quarantine the old resource by retaining ownership and refuse session reuse until supported close/cleanup proves it safe. As Aesir's host progress notes, successful mapping alone cannot prove DMA completion or coherence. The proposed lifecycle contract preserves that distinction.

## Tests and acceptance gates

Test lengths zero, one, prefill limit minus one, exactly limit, above limit, cache capacity boundaries, and integer-overflow inputs. Force shape declarations and valid-row counts to disagree and confirm admission refuses them. Vary mixed-window models, block precision metadata, and multiple sessions. Check peak accounting explicitly across overlapping allocations, canceled operations and quarantined resources. Record expected and actual ledger evolution rather than relying on reported free memory alone.

For reset isolation, run distinct synchronized histories A and B. Reset the first state, then feed identical B inputs, comparing to genuinely fresh B device state. Where snapshot support exists later, compare replay versus snapshot restoration at matching positions, corrupted snapshot rejection, incompatible model refusal, branch independence, and cancellation during snapshot work. A host-only test demonstrates state semantics but cannot establish physical release, zeroization or transfer. Open questions are the public interface's actual state export support, residency and placement accounting, and trustworthy completion evidence. Native Mojo source execution remains the goal; neither a precompiled prerequisite nor CPU inference fallback is part of this design.

