# D07 — Cancellation and ambiguous completion in the documented runtime

**Sága | RuneForgeAI Research Skald · 2026-12-28 · research only**

## Evidence

The independent compiler's [runtime README][runtime] describes a subprocess-per-attempt approach motivated by reported interrupted model sessions. Its [SDK notes][sdk] attribute one observed failure to host acceptance errors and record a workaround specific to its environment. This demonstrates the value of host-side lifecycle containment; it is not proof that arbitrary failures can be retried without impact on context. The public [LLM interface][llm] describes read deadlines and a blocking abort operation, as well as context effects of certain stop conditions. In an application, transport interruption, model completion and context mutation must be distinct facts.

Aesir's [mission][mission] requires accelerator inference for this native path. Recovery must not redirect a request silently to host CPU inference. It must not change firmware, drivers, or resident system services automatically. This investigation proposes only public-interface error handling and local control-flow tests.

## Request transactions

Define durable request state with admission, accepted submission, observable stream, confirmed completion and delivery. Admission validation can fail with no accelerator side effects. Submission may succeed from the device's perspective while a host acknowledgement is lost. A stream can deliver some generation before an error. Completion can occur but delivery to the application can fail. A retry across these boundaries has different effects.

Every request has an immutable idempotency identity, context epoch, request digest and model fingerprint. A local journal may record transitions but cannot guarantee device-side idempotency unless the public interface offers that exact contract. A duplicate request after uncertain completion should receive an explicit uncertain result rather than advancing the same context twice. An application may choose to restart from a separately confirmed snapshot or empty context, but that is a new logical attempt with a distinct epoch and explicit reason.

The distinction mirrors a distributed transaction: a sender knows it submitted a request; it cannot know whether the operation committed solely from a lost response. For autoregressive state, generated tokens can be retained in device context without all rendered text reaching the app. If a request is simply replayed on that same context, both the semantic conversation and position accounting can diverge. An accepted failure must never be labeled a pre-submission refusal.

## Deadlines are budgets

Use a monotonic clock to measure a caller's total allowed work time. A deadline covers queue delay, preparation, submission, generation reads, and terminal reconciliation. Do not reset the entire budget for every underlying read. Suppose total requested time is 45 seconds; queue waiting uses 30, preparation 3 and earlier stream work 8. The remaining budget is 4 seconds, not another 45. Example values are illustrative, unrelated to observed Hailo latency.

Cancellation should be stage aware. Before accepted submission remove the request from the queue or discard the prepared bindings. Once accepted, request cancellation through the documented public method, retain ownership until that operation is resolved, and report whether cancellation was confirmed. The LLM public API documents that abort waits for termination; a wrapper cannot promise a stricter synchronous deadline than the actual underlying call. A worker may isolate a potentially long operation from an application thread, but the application should still report uncertain completion and avoid reusing the affected context or buffers before documented resolution.

A timeout during read is not itself evidence that the generator stopped. A failure during abort is not a successful cancellation. A process exit does not necessarily prove all shared physical resources are immediately reclaimable. The conservative result is locally quarantined uncertain state until the authorized public lifecycle mechanism establishes a clean one. Do not attempt raw device recovery in the adapter.

## Error taxonomy

Publish structured statuses with stage, public runtime status, retriability and uncertainty. Invalid source format, incompatible model architecture, invalid tokenizer, and unsupported requested tensor shape are admission failures. Device busy and documented temporary unavailability may permit bounded retry before accepted submission. Transport interruption, timeout after acceptance, and missing completion may yield uncertain state. Numerical mismatches are separate reproducible failure evidence and should not be hidden by runtime retry. An artifact that produces invalid output is not fixed by repeatedly asking until a plausible answer appears.

Use backoff with bounded attempts only where both the stage and public contract permit retry. A scheduler can use jitter to avoid synchronized reconnect storms across clients. Log the exact number of attempts, admission failure and effective elapsed time. A retry policy must not multiply the user-requested maximum generation budget or conceal resource exhaustion. An unavailable accelerator yields an honest availability status. The source-native goal remains intact rather than substituting another engine without explicit selection.

## Offline fault fixtures

Create a deterministic fake public runtime with stateful token counter and optional acknowledgement loss. Test rejection before submission, accepted submission followed by read timeout, streamed prefix followed by error, abort confirmed, abort timeout, completed request whose response delivery fails, duplicate logical request after uncertainty, and late completion after epoch replacement. Assert that local context state is never declared unchanged without evidence. Ensure buffer ownership persists and queued requests cannot run while the same mutable context remains uncertain.

Inject a fake monotonic clock to advance queue and work stages deterministically. Verify no new read is scheduled when budget has expired. Test bounded retries for a definitely pre-submission temporary error and assert no retry for accepted ambiguity. Stop cleanly without affecting unrelated jobs. Distinguish caller disconnect from explicit cancellation, and avoid logging input text or tokens in operational error reports unless the user has approved a specific diagnostic dataset.

For an authorized supported-artifact experiment later, begin with public runtime operations and a bounded workload. Record documented terminal behavior under normal completion and cancellation; do not intentionally disrupt the driver or firmware. Existing historical findings can motivate which public behavior to observe but do not substitute for evidence from the current version tuple. If the implementation provides no way to confirm an ambiguous generated context, expose this as a capability limitation.

## Integration principle

The host's job is ownership and orchestration, not invisible inference assistance. Native Mojo translation and documented accelerator execution will require distinct proof beyond robust session control. A context-aware cancellation layer can be independently validated before that proof is available, benefiting both the existing compiled artifact adapter and future source-native backend. Do not make a failed accelerator appear to work by running another inference engine. Durable request identity and honest uncertainty preserve the caller's ability to choose the proper recovery.

### Delivery boundary

A client acknowledgement is distinct from runtime completion. If the conversation manager disconnects after generation ends, the service should retain the terminal identity and expose a bounded result-retrieval operation according to its retention policy. It should not start a second generation to reconstruct a lost response.

[runtime]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/runtime/README.md
[sdk]: https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-behavior-notes.md
[llm]: https://github.com/hailo-ai/hailort/blob/e7727f7482477e448f4c93b33dc62f9e5a30c3e7/hailort/libhailort/include/hailo/genai/llm/llm.hpp
[mission]: https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_MISSION.md
