# D08 — Evidence maps: separate transport, semantics and numerical proof

**Sága | RuneForgeAI Research Skald · 2026-12-28 · research only**

## Evidence from both projects

The independent compiler's [status][status] records coherent TinyStories 25M generation as well as larger compilation and service experiments. Its [large checkpoint prefill drift][drift] reports that a real Qwen2.5-0.5B-Instruct checkpoint compiled and served, but hardware numerical comparison diverged. Its [SDK numeric drift][sdk] documents the need to distinguish reference execution from the real hardware path. These reports are particularly valuable because they contain negative evidence alongside successes. A successful accelerator call does not establish that it computes the intended transformer.

Aesir's [source execution progress][progress] records parser and map-only boundary achievements, and its [slice 140 smoke][smoke] a successful public compiled artifact test. These are different kinds of proof. The [mission][mission] preserves the native source objective, which needs direct supported accelerator execution from ordinary source files through a Mojo implementation. The independent compiler's DFC lane is a research reference, not the intended production prerequisite. CPU inference is excluded from the deployed Hailo path.

## Evidence grades are independent dimensions

Use a record with separate fields for source parsing, source semantics, translation, accelerator-interface compatibility, execution acknowledgement, numeric result parity, context semantics, application behavior, and resource stability. A record has a specific version tuple, artifact/model digest, configuration and test definition. There are meaningful combinations, not a single universal maturity score.

For example, an offline parser can reach full source-schema coverage for a specific architecture before any supported device submission exists. A public compiled artifact can establish end-to-end coherent text while lacking exposed numeric outputs and source-native translation. A numerical toy fixture can verify a supported operator but not full autoregressive model behavior. A context test can verify public reset behavior without proving that a larger source-native checkpoint consumes exact KV semantics.

A gate may require multiple dimensions at once. Advertising general source execution requires source validation, native translation, supported compute interface and numerical proof, plus an explicit tested architecture/context/quantization range. That range cannot expand by analogy alone. A test of a model with 25 million parameters is not proof of all larger checkpoints, nor is a working Qwen family artifact evidence of support for arbitrary MoE or Gemma variants.

## Numerical comparisons

Select a reference output and candidate output at the same stage, shape, position, model identity and numeric interpretation. Let vectors r and y have the same number of elements. Maximum absolute error is max absolute(y_i−r_i). Relative L2 error is norm(y−r)/max(norm(r), epsilon), where epsilon handles a zero reference and the chosen value is disclosed. Cosine similarity is dot(r,y)/(norm(r)×norm(y)) for nonzero finite norms. Report undefined cosine rather than substitute a perfect score for zero vectors or invalid numbers.

Cosine captures angle but not scale. If y equals 10r then cosine is one, yet absolute error can be enormous and logits' softmax distribution significantly altered. An exact top-token match also hides ranking errors elsewhere. For logits compare top-k agreement and logit margin; for example if reference top values are 1.001 and 1.000, a small perturbation can change top-1 while cosine stays close to one. Record both numerical and behavioral effects, along with the quantization policy. Do not invent universal thresholds for all models.

If logits are not available through a documented interface, text samples can provide behavioral evidence, but not cosine or exact logit proof. An offline mathematical fixture should be prepared separately through an authorized reference environment. It does not justify deployed host shadow inference on the Pi.

## Attribution

Use a causal order of controls: source identity, token sequence, position/frame assumptions, public I/O shapes and scaling, then numeric output. A mismatch at an earlier stage invalidates a downstream comparison. For example, if different BOS conventions create different input lengths, the corresponding logits cannot be compared as the same forward pass. The independent tokenizer finding demonstrates just such a confounder. If tokenization agrees but outputs diverge, report the earliest comparable failing stage; do not claim a specific hardware execution defect purely from an aggregate end-to-end score.

Transport proof consists of a documented admission/submission operation and a completion acknowledgement with the expected metadata. A transfer of bytes or map-only payload does not prove device computation. A numerical proof needs observable comparable outputs and a valid provenance chain. Readiness, acknowledgement and fidelity should never overwrite one another in a shared status variable.

## Practical proposed evidence record

For each experiment, the record should identify source repository commit, model and artifact digest, license/provenance, runtime and translator version, exact input fixture digest, shape and type, public execution entry point, completion semantics, observed result digest where appropriate, reference digest, metric definitions and values, elapsed time, memory facts, limitations, and untested branches. Redact unrelated machine or account identifiers. Do not include model secrets or private conversations.

A record with absent metrics should include a reason, such as public interface exposing only text, reference fixture unavailable, or inconsistent input sequence. The test outcome should fail or remain unverified according to its intended objective, not default to success because it did not throw an exception. Distinguish a failed requirement from an unexecuted test. Both matter to future research.

## Offline test matrix and next steps

Create evidence reducer tests using synthetic claims: transport only; parser pass but no translation; compiled text pass but numeric unknown; numeric failure with successful completion; source translation generated but unsupported compute interface; exact numeric parity for a tiny supported fixture but broader architecture untested. Require that each record leads to appropriately narrow capability advertisement. Check that changing artifact, context or runtime identity invalidates proof portability, while preserving historical records.

Include a negative-control vector with same top-1 but substantially wrong remaining scores. Include another candidate proportional to the reference with cosine one but wrong magnitude. Include empty, NaN and shape-mismatched vectors. These mathematical tests require no physical accelerator. A separate future experiment with an authorized existing compiled artifact can establish a version-pinned reference lane. A future native source experiment must not be authorized by this report alone.

The benefit of this structure is momentum without exaggerated claims. Banking each verified subsystem exposes the missing dependency: when a public supported compute representation is unavailable, it is a precise engineering question. The typed input and context work can continue independently, and evidence can be shared across RuneForgeAI tools without making them believe a model runs natively when it does not.

### Review handoff

An independent reviewer should be able to reproduce the comparison from the record without guessing which implementation stage the numbers represent. A gate should require review of input comparability and output interpretation before accepting numeric thresholds. The reviewer must label a proposed test distinctly from an observed result.

[status]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md
[drift]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/large-checkpoint-prefill-drift.md
[sdk]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-native-cosine-drift.md
[progress]: https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md
[smoke]: https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SLICE_140_SMOKE.md
[mission]: https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_MISSION.md
