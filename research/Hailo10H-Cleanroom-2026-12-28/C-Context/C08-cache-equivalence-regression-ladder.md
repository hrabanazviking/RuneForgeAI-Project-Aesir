# C08 — Prefill/decode equivalence and a cache-regression diagnostic ladder

**Sága | RuneForgeAI Research Skald — 2026-12-28.** Proposed research and controlled experiment specifications; not executed.

## Why a diagnostic ladder is more useful than a text demo

The independent compiler project found a specific discontinuity: reported prefill cosine in approximately 0.998–0.9996, one-token self-only control at 0.9975, and a cached continuation comparison around 0.84–0.86. Its diagnosis depended on controls that separated basic numerical operation from history handling. It reports selective key-column tests whose outcomes represented mixtures of prompt tokens, not a consistent permutation, and consistent cache-edge conversions that restored coherent continuation. A narrow configuration matched eight greedy continuation IDs with the float32 reference, while a standard export yielded coherent but nonidentical text. See the [cache-read report](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tbt-cache-read.md).

The same source describes simulation discrepancies that do not necessarily track silicon, and tokenization defects independent of cache layout: [SDK-native cosine drift](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-native-cosine-drift.md), [BOS mismatch](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tokenizer-bos-mismatch.md). A convincing Aesir native experiment must distinguish model ingestion, mathematical lowering, encoding, device execution, history semantics, postprocessing and tokenizer. Aesir's [pinned source progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) is careful not to equate host control receipts with numerical execution; preserve the same boundary.

## One sequence, many valid executions

Define reference per-position logits R(p|t0..tp) for forced tokens t0 through tp, under the same architecture, source model, precision objective and legal retained history. Choose a short asymmetric token sequence with repeated and unique tokens, such as numeric IDs [17,3,17,9,4,22]; actual selected IDs must exist in the model vocabulary and the tokenizer contract recorded separately. Use the same sequence in the following schedule families:

- A: one full-prefix block per comparison position, fresh state and no cache reuse.
- B: initialize a block, then append one forced token at a time.
- C: split the same input into two or more blocks of distinct lengths.
- D: begin with one scalar, then use a legal chunk scheduler.
- E: repeat B through a legal ring-wrap boundary using local attention if supported.

If a scheduler does not support variable blocks, restrict trials to legal shapes, explicitly selecting valid rows and padding. Never count an unavailable schedule as passing by substituting a different backend. At each committed position the proposal compares native logits across schedules and against an independent mathematical reference. That reference can run offline on a suitable separate research environment; it is not a replacement inference engine on the Pi or a native product fallback.

A scenario for p=5: A fresh run of six tokens, B four-token prefill then positions 4 and 5 individually, C two chunks of three. All should see the same prior logical keys and produce logits at row 5. If A and B agree at row 4 but B fails row 5, examine the first scalar write's state and its subsequent read before blaming entire decoder math. If every B row after the block fails, check the first cached read and group schema. If C differs on the second block but scalar B passes, investigate chunk staging, position and mask valid-row assumptions.

## Numerical metric stack

For reference logits r and actual logits a, record maximum absolute error, RMS error, cosine similarity and centered correlation. Cosine alone is invariant to multiplying logits by a positive constant; a model with altered temperature-like scale may retain cosine 1 yet produce very different sampling distribution. Centered correlation also ignores a constant offset, which is irrelevant to plain softmax but not necessarily to other postprocessing.

Record top-1 match, top-k intersection and reference margin between top two logits. If ||a-r||_infinity <= epsilon, and reference winning margin >2 epsilon, winner provably cannot change. Example reference top logits 5.0 and 4.95 with epsilon=0.04: the 0.05 margin is less than 0.08, so a swapped argmax can be consistent with stated error bounds. For logits 5.0 and 4.8 the margin 0.2 is sufficient. Report margin-conditioned agreement rather than classifying every changed top-1 as corruption. Conversely, clear mismatches at high margin imply unacceptable deviation relative to that error model.

For attention-level probes record actual permitted key identities, probabilities if supported, sum of valid probabilities, blocked-key leakage, and selected decoded value rows. These observations must derive from documented result interfaces. If unsupported, use explicit mathematical probe graphs with outputs exposed through ordinary supported graph outputs; do not infer access to hidden hardware state.

## Proposed metamorphic matrix

| Mutation | Expected invariant | Failure localization |
|---|---|---|
| Replace masked padding IDs only | Valid logits/state unchanged | Invalid row/write mask |
| Change key-slot permutation with associated K/V and mask together | Same attention output within arithmetic tolerance | Index/layout mismatch |
| Reuse logical prefix in a new valid schedule | Equivalent forced logits | Shared cache schema or position map |
| Disable all historical visibility | One-token reference equivalence | Core local numerical path |
| Include exactly one legal key in a probe with known V | Output equals selected V before projection | Layout, key visibility, normalization |
| Shift positions equally under fixed linear RoPE | Dot-product invariance | Position or pairing rule |
| Try C=5 rather than C=4 | Correct modulo/wrap semantics | Hidden power-of-two assumption |
| Modify masked future token | Earlier causal logits unchanged | Causality violation |
| Distinguish two legal KV heads in GQA | Correct query grouping | Head expansion or indexing |
| Reset after unrelated prompt | Same as clean session | Residual state, isolation |
| Swap codec fingerprint deliberately | Admission refusal | Shared representation validation |

The position-shift invariant concerns the specified rotary suboperation, not arbitrary complete architectures. Permutation invariance of ideal summation permits measured floating-point order differences. Disabled historical visibility produces an intentionally different semantic reference from normal full-context decoding. Distinguishing these test domains prevents false failures.

## Failure ladder and proof record

First verify parsed source identities and reference token IDs including template/BOS conventions. Then compare math-level graph outputs and source-bound tensor layout. Next validate explicit precision conversions on diagnostic tensors. Then require actual supported device completion and correct cache-free numerical output. Next compare first shared-cache read, second decode involving a newly written token, chunk boundaries, and finally legal wrap and window boundaries. Only afterward attempt sampled prose; use teacher forcing before free-running comparisons. Capture the first divergent position, expected and observed metrics, schedule descriptors, state generation, source/plan digest, precision policy, backend version and device receipt. A negative result remains valuable and should be recorded with unchanged controls.

Any test reporting a simulator, mocked transport or host mathematical run must label that environment. Successful DFC comparison artifacts are useful optional references, not the native execution goal or prerequisite. Numerical fidelity, resource stability and model breadth each require independent gates. Open questions include exact physical output observation granularity, feasible fixed-shape native schedules, and supported cache representation for differing model architectures. Do not declare arbitrary ordinary-source execution from passage of a TinyStories-only trace; grow capability coverage by measured model architecture and exact features, and refuse unknown combinations honestly.

