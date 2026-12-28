# F05 — The smallest useful primitive proof, and explicit no-go boundaries

**Sága | RuneForgeAI Research Skald | 2026-12-28.** Research-only proof criteria; no physical experiment has been performed.

## Problem statement

The earlier Aesir source execution campaign accumulated many valid host-side artifacts without solving its central physical-execution requirement. [Phase D Gate](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/smidr/PHASE_D_GATE.md) and [source execution progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) distinguish that history from proof of physical arithmetic. [Slice 140](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SLICE_140_SMOKE.md) separately established a prepared-model runtime path. Community compiler [status](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) demonstrates one small coherent custom model through a vendor compilation chain, not a native Mojo path.

The highest information-gain milestone now is to demonstrate the smallest source-defined mathematical operation on the device through an authorized, supported interface, and document provenance sufficient to distinguish this from a host simulation or replay. If there is no such interface, this is no-go rather than an invitation to probe undocumented internals. The intended target is not an exercise in bypassing firmware, driver, OS or entitlement controls.

## First gate is feasibility, before attempting execution

A candidate execution interface is admissible only if a public supported description or authorized ordinary SDK contract establishes that a native source expression can reach a target execution plan without mandatory outside compilation. List the exact ABI and parameter semantics, including which types and operations are allowed, resource bounds, error states and target identity. Distinguish between an interface capable of loading an already compiled artifact and one capable of lowering new source-defined computation. Do not infer undocumented capabilities from the existence of public libraries or from a prepared model working.

A reviewer should confirm the interface permits the particular primitive and native path under the owner's [scope](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_OWNER_NATIVE_SCOPE_2026-10-20.md). No speculative probing, device encodings or raw hardware access are part of this plan. If public interfaces require vendor compilation and no permitted native alternative exists, record a precise blocker and return to architectural research. This protects both project fidelity and engineering time.

## Minimal mathematical fixture, created independently

For a conceptual vector sum, define vectors x=(3,-2,0,4) and y=(-1,5,9,-4). The expected z=(2,3,9,0) follows from elementwise addition. A second input pair x'=(3,3,0,4), y'=(-1,5,9,-4) should produce z'=(2,8,9,0). Zero in a different lane and overlapping magnitude signs detect stale input or index mishandling. For a matrix-vector product, choose A=[[2,0,-1],[1,3,1]], u=(4,-2,5). The expected result is (3,3): first row 8−5=3, second row 4−6+5=3. Perturb the final source weight to two, giving (3,8). These tiny known-integer examples avoid rounded arithmetic ambiguity; choose an actually supported representation and compare exact logical values where appropriate.

The point is not the operation's complexity. It is that expected output emerges from controllable source semantics and changes predictably with an independent weight or input perturbation. A device report should bind the source digest, semantic IR digest and target plan identity to observed outputs. A prepared-HEF fixture can serve as a baseline to verify the established runtime connector, but cannot pass the source execution gate if it required externally prepared compilation. For a future supported interface, the reviewer specifies which physical attribution is possible using legitimate observability; this research does not invent telemetry unavailable on the platform.

## Attribution and negative controls

Evidence is a set of independently checkable observations rather than trust in one status string. Numerical correctness alone is insufficient for physical attribution; a CPU reference implementation could compute the same vector. A device-active counter alone is also insufficient; the accelerator might execute a different workload. Correlate arithmetic output, source-derived executable identity, authorized target submission/completion provenance and host orchestration records. Confirm there was no CPU transformer inference or fallback path. If no legitimate independent physical observation is available, the attribution remains incomplete.

A negative control intentionally changes the input, with the expected change declared before executing. A second negative control supplies an unsupported dtype or shape and expects a structured reject before any submission. A third control verifies that disabling the target path causes native execution to refuse, not produce a correct-looking CPU result. All controls are conceptual future tests; design them before hardware authorization. A successful output without these controls is a useful exploratory result but not a completed gate.

Table for recording results:

| Observation | Evidence requirement | Fails if |
|---|---|---|
| Source-specific | Input and source weight perturbation both yield predicted outputs | Cached/replayed output unchanged |
| Physical attribution | Supported target execution identity bound to request | Only host arithmetic or generic activity record |
| Numerical fidelity | Exact simple arithmetic or predeclared rounding-bound tolerance | Mismatching lane, stale result or hidden substitution |
| Capability honesty | Unsupported shape/dtype refused before mutation | Fallback or generic success |
| Control recovery | Authorized clean teardown leaves baseline unaffected | Session leaked or unrelated service disturbed |
| Reproducibility | Independent reviewer compares fixture and actual receipt | Evidence relies solely on author's narration |

## From primitive to model: don't skip the bottleneck

The primitive is necessary but not sufficient. A source-defined sum does not establish matmul, attention, normalization, rotary positions, residual ordering, quantized storage interpretation or cached decode. Extend only after the earlier gate passes. The next proof is a tiny composition of operations with known intermediate vectors and input perturbations. For each addition, record the newly added semantic class and unsupported class. This enforces monotonic knowledge rather than merely increasing code volume.

A one-token decoder graph then requires separate input token ids, embedding lookup, representative attention/normalization/MLP structure and final logit output. A difference in output alone leaves many plausible explanations; observe supported intermediate states or use output-sensitive synthetic fixtures that isolate one operation at a time. Cache equivalence and tokenizer fidelity follow, before any larger checkpoint. The external findings make this ordering particularly important: even compiled larger models had degraded no-cache results, so making cache faster would not address those defects.

## No-go conditions

Stop if the only path requires proprietary DFC as an end-user prerequisite, undocumented device encodings, unapproved access, firmware alteration, CPU transformer fallback or a remote inference proxy. Stop if the candidate target cannot be attributed physically, if the session reports corruption, if resource admission is absent, or if the proposed test requires a machine/configuration not explicitly authorized. Report a missing capability rather than weakening the acceptance criterion. An experiment proposal is not permission to execute on any user's machine.

Another no-go is repeated rework that does not produce a new falsifying observation. A second host serializer or more host-vector counts can improve code, but count separately and cap development until the physical gate has a viable supported path. The research contribution is the precise boundary and the evidence needed to cross it.

## Outcome language

Use “host fixture verified” for mathematical unit tests; “prepared model serving verified” for the historical smoke; “source-to-target physical primitive verified on configuration X” only after the differentiating evidence exists. Avoid “arbitrary models” until a tested architecture/format matrix and explicit capability rejection semantics exist. Publishing a clear no-go reason is valuable because future developers can wait for a documented interface or a legitimately available new capability rather than repeating an inaccessible path. The goal is a good native source runner, not a success label.
