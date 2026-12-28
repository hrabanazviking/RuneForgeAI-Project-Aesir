# C01 — The paired prefill/decode semantic contract

**Sága | RuneForgeAI Research Skald — 2026-12-28.** Independent specification study; proposed acceptance criteria, no newly executed tests or hardware capability claim.

## Evidence boundary

The independent compiler authors describe two separately scheduled graph groups, one for a block of prompt rows and one for continuation one row at a time. In their TinyStories-25M experiment, prefill remained close to the float32 reference while cached continuation initially failed badly. A cache-free continuation control passed; fixing the shared layout on both graph groups restored coherent generation. One narrower configuration achieved eight matching continuation IDs out of eight, whereas the standard export with the repair yielded coherent but different text. These are distinct reported experiments, not evidence of universally exact output. See [cache-read finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tbt-cache-read.md) and [group/input terminology](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/terminology.md).

Aesir's [source execution progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) establishes host representation and ownership work and explicitly leaves physical/numerical source execution open. The objective is native Mojo internal translation of ordinary source models, not a two-group external compiled-artifact requirement. The upstream DFC experiment can serve as comparison evidence without becoming an Aesir dependency.

## Semantic interface, independent of execution schedule

Define a model identity M comprising architecture, weights, tokenizer conventions, position function, attention policy and precision plan. The state S at committed logical position n includes per-layer values K and V, valid-position records, and any backend-specific handles associated with them. A mathematical transition T_M(S_n, X) consumes a **nonempty ordered** list X of token IDs. It produces S_(n+|X|) and one logit vector for each valid row of X. The public native model API can expose only the requested last row, but the semantic contract should describe all rows for purposes of validation. This distinction matters because a compiler may remove intermediate logits for performance without changing state production.

A prefill step consumes multiple X entries; a decode step consumes exactly one. Given joined lists A and B, there is a composition relation:

T_M(S, A || B) = compose(T_M(S, A), T_M(S_after_A, B)).

Equality here is exact in ideal arithmetic for the same causal architecture and same retained history, and approximate within measured tolerance for different numerical paths. It does not imply that an accelerator must execute variable-shaped physical graphs: a backend can plan for a fixed bucket of P rows if it represents the actual number of rows separately and proves that padding has no state effect.

The output row index is logically the position of the consumed token, not the position of the token that its logits predict. For prompt tokens t0 through t4, row 4 predicts t5. Selecting t5 is not itself a write into KV memory; feeding t5 to the model is. Recording n=6 immediately after sampling t5 but before executing the step would confuse position, allocation and validity. Keep sampling state separate from committed model state.

## Worked handoff example

Suppose P=4, C=9, and a seven-token prompt with three continuation tokens requested. A possible schedule is:

| Transition | Valid consumed positions | Committed n after successful completion | Last predictive row |
|---|---|---:|---:|
| Empty | None | 0 | none |
| Prompt block 0 | 0,1,2,3 | 4 | 3 |
| Prompt block 1 with physical padding | 4,5,6 | 7 | 6 |
| Continuation 0 | 7 | 8 | 7 |
| Continuation 1 | 8 | 9 | 8 |
| Continuation 2 | 9 | 10 | 9 |

For a global-attention model with a strict C=9 context limit, the final line must be refused unless the model declares a supported history truncation or sliding-cache policy. For a local-window model whose full attention receptive field fits C, eviction is permissible according to that layer's declared window. Physical ability to rotate a ring is not semantic permission to discard a token.

Prompt block 1 may use a four-row storage buffer, but row 7 is invalid there. This is testable: replace padding IDs with maximally different tokens, use a separately selected valid output row, and compare both final predictive logits and later decode outputs. If padding perturbs KV validity, future decoding exposes a more persistent defect than prefill error alone.

## Descriptor boundaries at each transition

Each transition should carry a semantic descriptor containing model fingerprint; device session generation; n before; row count; positions; per-layer cache schema; logical key span; mask policy; precision plan; and an output row map. A separate allocation descriptor can hold resource capacities and transfer sizes. The semantic fields must be identical when two transitions refer to an unchanged shared cache.

In particular, if a compiler chooses different tensor padding or strides for block and scalar schedules, the shared persistent representation must be specified independently from either schedule's local scratch representation. Both plans can convert to that representation, or one can be explicitly negotiated as the common representation. The common schema cannot simply be inferred from identical total buffer length. Different axis orderings can produce the same length and corrupt every token after the handoff while leaving prefill correct.

The writer must own the state update until completion. On an error before an execution has started, abandon the tentative transition without increasing n. After an error during execution, treat potentially mutated state as uncommitted and non-reusable unless the supported interface provides a proven rollback. The next inference should not begin on stale handles merely because the host knows the length. This prevents a partial multi-layer write from creating a hybrid state where some layers see a token and others do not.

## Two-group control matrix

A minimal semantic comparison suite should test the following independent cases:

- Full prefill without any historical cache. Confirm the last valid row matches an independent reference.
- One-token execution from empty state. Confirm the scalar plan has the same local computation as a one-row prefill.
- Prefill followed by one forced token, no sampling. Compare the forced next step's logits across the shared-cache path and a fresh full-prefix reference.
- Prefill followed by a masked historical cache control. One-token attention should reduce to its own V row; comparing against the full-context reference would be invalid.
- Partition invariance. Feed the identical prompt with multiple block boundaries, including a one-token final block, and compare predictions after each committed position.
- Duplicate reset. Reset the state twice, then feed prompt A; compare with the clean initial session state and ensure none of A's output depends on a previously run prompt B.
- Error injection during transition preparation and completion; demonstrate that no incomplete shared state becomes eligible for the next request.

The comparisons involving text generation must use teacher-forced IDs first, then free-running decoding. One early argmax disagreement in a quantized model yields different future input tokens and confounds stepwise error localization. The source-model proof needs tokenizer-controlled input identities, tolerances based on tensor differences, validation of all boundary metadata, fixed supported context geometry and an explicit native device completion receipt; an exported comparison HEF alone is not that proof.

## Acceptance and open questions

A passing native plan must record the precise schedule(s) tested, model and precision fingerprints, expected and actual n, one digest per selected logical tensor observation, and per-step logit metrics. Logit cosine and top-k intersection are useful but cannot establish layout equivalence if values or absolute magnitudes differ. Logit margin and worst absolute error make argmax differences interpretable. Any unsupported state format or unresolved device capability is an explicit refusal, not silent CPU model inference.

Unresolved questions include whether the public device capabilities support different plan shapes sharing persistent storage within one native session, whether all required cache representations can be expressed through documented mechanisms, and what completion observability is available for a native graph. Specify the mathematical contract before making those hardware claims.

