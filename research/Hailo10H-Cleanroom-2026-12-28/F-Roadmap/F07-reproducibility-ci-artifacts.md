# F07 — CI tiers, feature/ABI reproducibility and evidence artifacts

**Sága | RuneForgeAI Research Skald | 2026-12-28.** Proposed verification workflow; no CI edits, runner invocation, hardware access or deployment.

## Why general CI does not establish accelerator support

The historical [Æsir Slice 140 smoke record](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SLICE_140_SMOKE.md) describes a prepared-model lifecycle test. Its value lies in what it actually exercised, not merely the number of passing tests. The [source execution records](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) record a long path of host and semantic work. Meanwhile, the community [status](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) makes clear that compiler success and even emulator output can differ from physical model fidelity. A robust CI program keeps these proof classes separate.

A release summary should not say “Hailo tests passed” if only host code ran. Similarly, a physical smoke of a prepared HEF cannot satisfy the owner goal of unmodified-source native execution. The distinction should exist in both naming and machine-readable release metadata so that another agent or human can interpret a green status accurately.

## Proposed CI tiers

| Tier | Environment and task | Required output | Does not prove |
|---|---|---|---|
| T0 | Public host-only format and spec validation, no credentials | Source manifest and fixtures syntactically valid | Numerical correctness |
| T1 | Pure Mojo host semantic tests, independent math fixtures | Numeric residuals and validation decisions | Device execution |
| T2 | Feature/ABI mock lifecycle, fault injections | Correct error codes and rollback behavior | Genuine driver compatibility |
| T3 | Authorized supported runtime integration | Real target identity and prepared-model smoke receipts | Arbitrary source support |
| T4 | Separately authorized native target primitive evaluation | Source-bound target evidence and negative controls | Full model correctness |
| T5 | Native tiny model and cached decode | Per-step numerical evidence and session equivalence | Broad checkpoint support |
| T6 | Supported checkpoint matrix and performance | Exact architecture, context, dtype and environment ranges | Untested configurations |

Default public hosted CI may legitimately run T0–T2. T3–T6 should run only in an explicitly approved environment, and target tests should be reported skipped/unavailable if none exists. No test suite should silently substitute an emulator or CPU provider and retain the same claim label. Authorized physical work must not change the assignment or configuration of existing machines.

The owner [no CPU inference constraint](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_NO_CPU_INFERENCE.md) remains in scope. Host tests can verify independent arithmetic in offline CI, but the production path must reject native accelerator requests if unavailable. A build matrix must exercise feature disabled, feature enabled but dependency unavailable, and genuinely enabled target configurations separately.

## Model deployment and runtime ABI matrix

Version pinning should include source commit, compiler language/toolchain version, operating system and architecture, supported HailoRT version/API contract, target device family and publicly reported firmware/driver compatibility identifiers when available. Record model source format, architecture config digest, weights digest (or per-shard digest), tokenizer digest, quantization scheme, requested and admitted context, and execution mode. A prepared model's digest is not interchangeable with the digest of ordinary source. One cannot use a precompiled model produced at a conflicting toolchain version merely because its filename matches.

Build feature manifests should distinguish compile-time bridge included, runtime dependency available, target visible, physical supported interface known, and model operation class verified. Require actual contextual capability checks on requests; a configured feature switch is not an assertion of device availability. Report separate states for unsupported device, incompatible runtime, absent feature, unsupported model architecture, unavailable native compilation, and resource admission denied. Avoid one generic error making triage difficult.

For ABI evolution, make version boundaries explicit and test valid previous versions only where compatibility is promised. Unrecognized operation metadata should fail closed rather than be interpreted as a default shape or dtype. Version fields visible in exported reports should be canonical, not inferred from an ambient system installation. An API compatibility check can test documented sizes and function signatures; it must not infer undocumented raw device structures.

## Evidence record and reproducibility bundle

A future result bundle should contain a small Markdown summary, manifest, exact fixture identity, environment record, test decisions, numeric residuals, test log with private details removed, and artifact digests. The manifest can have fields:

- study identifier, revision and previous baseline;
- claim class (host proof, prepared model runtime, native physical proof, model fidelity, performance);
- target and ABI identity as publicly reportable;
- source artifact hash, semantic graph digest, tokenizer and fixture digests;
- input dimensions, dtype, context and determinism parameters;
- expected values, tolerances chosen in advance, actual values and pass/fail;
- execution attribution evidence, negative controls and cleanup status;
- limitations and reviewer state.

A cryptographic digest tells readers whether bytes are identical. It does not establish that the bytes encode the expected model, are correct or were executed. Bind hashes to a recorded causal chain and independent output perturbation. If target output changes predictably under a source change, the experiment contributes stronger evidence than replaying matching hashes. Still require legitimate physical attribution.

Artifacts accompanying a public pull request should be minimal and reviewable. Proprietary toolchain binaries, firmware, full restricted model checkpoints, private service URLs, credentials and unnecessary host information should not be published. Source attribution of external findings should reference the pinned original repository, whose code license does not automatically license other toolchain artifacts or checkpoint weights. Where model resources cannot be redistributed, include stable identifiers and checksums rather than unauthorized copies.

## Numerical regression policy

Record baseline test failures independently. If an unrelated baseline failure exists, record it, its originating commit and why the planned test set excludes or includes it. Do not reclassify a new failure as pre-existing without evidence. Require an intentionally wrong fixture to demonstrate that the harness genuinely detects a bad result. A result passing a mock implementation should never be counted as a physical proof. A reference implementation verified against itself is not independent; compare against analytical fixtures or a separately derived mathematical process.

Performance gates must use the same admitted context, dtype, model, prompt and target configuration between baseline and candidate. Variability, warmup and memory admission should be recorded. Report prefill and decode separately, with latency distribution and maximum resource observations if supported. A throughput improvement obtained by lowering accuracy or reducing actual context is not a like-for-like win.

## Failure classification and review

If T0–T2 pass but T4 is unavailable, summarize “native host compiler fixtures passed; physical path not established.” If T3 passes, add the specific prepared-model scope, not support across all formats. If a device test times out or becomes unstable, stop and preserve the preceding records; do not add retries that make an unstable condition difficult to reconstruct. A successful re-run does not erase the first result.

A separate reviewer should inspect evidence, rerun independent tests only when authorized, and compare claims against test tiers. Their review outcome can be approved, blocked, needs more evidence, or unavailable. A code merge alone is not an independent validation of physical behavior.

The practical goal is an evidence trail accessible to both developers and agent reviewers. It prevents accidental false claims even as the library grows, supports reproducibility months later, and lets the project celebrate genuine host progress without blurring it into accelerator proof.
