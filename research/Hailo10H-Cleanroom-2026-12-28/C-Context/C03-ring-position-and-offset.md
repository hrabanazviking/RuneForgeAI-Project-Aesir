# C03 — Cache read/write offsets and absolute position: a transactional ring model

**Sága | RuneForgeAI Research Skald — 2026-12-28.** Proposed independent semantic specification; no hardware runs performed.

## Findings and why offset errors are deceptive

The authors of the independent Hailo compiler investigated shared cache offsets using the public runtime interface. Their report distinguishes entries yet unwritten from valid prefill entries, and found an early decode view with the unwritten part first, followed by earlier tokens. A wrong layout turned those empty entries into distributed zeros and made the result look like missing feature columns. The layout finding also records that changing the mask orientation alone failed. Consult [Finding 9](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tbt-cache-read.md) and [runtime input helpers](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/runtime/diagnostics/runtime_inputs.py). That reported ring rule describes the comparison runtime, not a mandate to use the same physical representation in Mojo.

Aesir source progress distinguishes sealed host program bytes and driver mapping compatibility from working DMA and numerical execution. See [pinned progress document](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md). Explicitly accounting for mutation and position at a mathematical level is necessary regardless of which documented physical resource representation eventually works.

## A canonical logical model

Let P be the next logical absolute position of a committed sequence; initial P=0. Let C be a positive capacity in tokens for one layer, and W be its permitted attention history length including the query row. For full global attention W is unbounded semantically, and a finite C is an admission bound unless a declared truncation policy exists.

Define slot(s) = s mod C for nonnegative logical position s. Each physical slot stores a value plus a logical position stamp, session generation, and validity. At committed P, the retained historical interval is [max(0,P-C), P). The stamp in slot(s) must equal s before the slot can represent position s. An epoch stamp alone is insufficient: after wrap, both the old and new token belong to the same epoch.

For a single next token, the attention operation needs its own newly computed K/V and the prior positions prescribed by its mask. It can treat the new K/V as a separate row until commit, or overwrite an old slot if it has proven that no query needs that old position. The logical model allows either implementation. It does not specify actual device memory instructions.

Example C=4 with logical positions 0 through 3 committed. At P=4 the physical array of stamps is [0,1,2,3]. To append position 4, overwrite slot 0 only if token 0 is no longer needed. If W=4 inclusive, positions 1 through 4 are sufficient. Afterward stamps become [4,1,2,3], P=5. The chronological order is slots [1,2,3,0]. At P=6 after append 5, order becomes [2,3,0,1], not the physical memory order. A valid-length mask indexed by raw slot without its position map will be wrong, even if the slot values are correct.

## Chunked prefill hazards

Consider C=4, W=4 and P=3 after committing positions 0,1,2. A chunk appends positions 3,4,5. Their separate needed spans are respectively [0,3], [1,4], [2,5]. If the backend writes all three new entries first, old positions 0 and 1 are overwritten before the attention for row 3 and row 4. Yet row 3 needs both. Calling this chunked execution equivalent to three scalar steps would be incorrect.

A simple sufficient requirement for an atomic chunk with single persistent ring is to stage new entries separately and retain old entries until their last consumer completes. The union of key spans needed for the chunk is [max(0,P-W+1), P+B-1] for a B-row chunk, provided all queries are valid and W is constant. At mature sequence lengths this spans W+B-1 positions. C=W by itself is not enough storage for that union if all rows execute concurrently with a single writable region. Either the planner allocates transient staging, orders execution to preserve last use, uses a larger history region, or refuses the unsupported chunk shape. No claim is made about how a physical Hailo group implements these choices.

A hand-check table for C=4, P=3, B=3:

| Query row | Needed key positions | Earliest destructive overwrite |
|---:|---|---|
| 3 | 0,1,2,3 | Writing 4 destroys 0 |
| 4 | 1,2,3,4 | Writing 5 destroys 1 |
| 5 | 2,3,4,5 | None required before completion |

A host planner can compare a documented backend read/write schedule against this table. A successful prefill where P=0 does not validate the same group in a wrapped case.

## Transaction protocol

A proposed native state machine has five conceptual states: Empty, Committed, Reserved, InFlight, Unknown. Reserving a transition calculates proposed new positions, key spans, checked capacity and resource ownership without mutating the old committed state. InFlight means the completion may update some layers. Committed advances P only if all necessary layer outputs and logits have completed and been validated. Unknown is mandatory if completion and mutation status cannot be proven. Such a state is never used as cache for another request.

Metadata must not be increased before actual completion for the sake of reporting progress. A low-level offset resource might require a tentative offset before submission; that is a distinct control value, not the model's committed position. On failure, both the tentative offset and the state mutation status must be reconciled. If the documented interface cannot support rollback, recreate a fresh owned state through the supported lifecycle after no outstanding use of the old resources can occur.

Cancellation between reservation and submission is harmless only if no mutation began; cancellation after submission may leave the device writing. A timed-out host future and a verified quiescent device are not equal. This follows Aesir's existing principle of retaining uncertain backing rather than prematurely declaring release, as described in the progress document.

## Diagnostic design

Encode position markers independent of actual model inputs. Inject distinct values at positions surrounding p=C-1, C, C+1 and compare observed semantic positions after each acknowledged transition. Probe valid spans for P=0,1,C-1,C,C+1,2C+1. Use cases where C is not a power of two; a bitmask substituted for modulo will fail there.

Also deliberately use a stale stamp with the correct session generation; a well-formed descriptor detects the mismatch. Test an inconsistent declared logical P against an otherwise plausible set of stamp values. Test two sessions with the same P but distinct generations. Require that a zero-row request is rejected or defined as a no-op without advancing position; a position close to the maximum representable integer should produce overflow refusal, not wrap.

For real model equivalence tests, report the exact grouping and absolute positions, along with read and write interval metadata. Compare teacher-forced logits to a fresh run for supported global attention, and to a reference explicitly using the local window for finite W. With no physical result, preserve records as host-model validation only. Do not infer support from nominal capacity or a successful graph parse.

## Open proof obligations

Does the supported native interface expose trustworthy completion ordering for cache writes? Can chunked updates preserve a union larger than the persistent ring? Does its representation allow independently sized local and global layers? Can the logical stamp map be verified without undocumented physical reads? These are required evidence gates, not reasons to guess. Clear refusal of unsupported combinations protects the validity of native device execution while allowing incremental Mojo implementation without external compiler dependency.

