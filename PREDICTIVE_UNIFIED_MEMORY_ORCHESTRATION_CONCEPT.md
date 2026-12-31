# RuneForgeAI — Predictive Unified-Memory Orchestration

**Concept specification:** Workload-aware admission, asynchronous residency preparation, and survival of legitimate GPU allocation bursts  
**Date:** 2026-12-30  
**Version:** 0.1 — shared engineering concept  
**Origin:** Volmarr Wyrd's design direction; elaborated with Véyrúnn Mímisdóttir  
**Primary implementation authority:** RuneForgeAI-MimirAlloc  
**Target:** Shared-memory AI workstations, initially AMD Strix Halo (Ryzen AI Max+ 395 / Radeon 8060S, gfx1151), Linux  
**Status:** Architectural proposal and investigatory program. No kernel fix, benchmark result, or live deployment is claimed by this document.

## 1. Founding principle

**A sudden, extremely large GPU allocation is a normal event on a unified-memory AI workstation. It is not, by itself, a memory leak, a misbehaving application, or a reason to lose the system.**

MimirAlloc was conceived as a workload-aware unified-memory orchestration system, not merely a memory monitor. Observation is an input to orchestration. The job of the system is to understand legitimate workloads, anticipate their resource requirements, prepare memory residency ahead of demand, coordinate CPU and accelerator allocations, and enforce safe admission and graceful degradation.

Static limits are a useful temporary guardrail and an emergency fallback, not the desired permanent architecture. The goal is to maximize **verified usable memory and completed useful work**, without sacrificing system responsiveness, correctness, or recoverability. This does not mean physically unlimited capacity or the removal of hardware and kernel safety constraints. It means replacing unnecessarily rigid policies with measured, adaptive resource governance.

Volmarr's central proposal is to prepare selected CPU pages for rapid release by maintaining valid backing copies asynchronously, while they can still remain resident when useful. When a GPU allocation burst is approaching, the system should already have a combination of free physical pages, reclaim-ready pages, and a bounded plan for reclaiming additional memory. It should not first begin expensive memory management work exactly when the GPU needs the allocation.

This document names the capability **Predictive Unified-Memory Orchestration (PUMO)**, within MimirAlloc. The backing-preparation component is **Asynchronous Residency Preparation (ARP)**. These names are working design labels.

## 2. The showstopper and the evidence boundary

The initial motivating workload is local AI inference on a 128 GB shared-LPDDR5X Strix Halo system. AI engines can request large amounts of GPU-accessible memory rapidly during model load, model changes, KV-cache allocation or extension, prefill workspace growth, batch admission, and concurrent session changes.

The reported failure pattern includes apparent system-wide loss of responsiveness or shutdown during sustained AI work, with prior incident reports implicating the amdgpu/KFD user-pointer/SVM restoration path, notably `svm_range_restore_work`. Earlier owner-reported diagnostics did not support an ordinary thermal shutdown or simple exhaustion of all physical RAM as the sole explanation for the examined incidents. These are leads, not a complete causal proof. The exact kernel revision, logs, event chronology, allocation types, fault path, and recovery mechanism need to be reproduced and correlated.

Possible causes include:

- CPU/GPU mapping invalidation, queue eviction, migration or restoration churn.
- GPU memory-domain or translation-table exhaustion despite available aggregate host memory.
- Pinned/non-reclaimable allocations, fragmentation or failed reclamation in the required domain.
- Memory-accounting divergence between userspace, the GPU driver and Linux VM.
- Workqueue starvation, lock contention, invalidation storms or fence waits.
- GPU hang/reset failure, watchdog action, kernel panic, OOM behavior, or another platform issue.
- A power or firmware problem independent of the leading software hypothesis.

The proposition that the kernel is mistaking legitimate bursts for a memory leak is an **investigatory hypothesis**, not an established explanation. Linux generally does not classify every large allocation as a leak. Establish whether any watchdog, policy, timeout, driver recovery path or OOM mechanism is actually responsible. Preserve alternative explanations until the evidence distinguishes them.

The ASUS Z13 Linux Fixes repository already documents a separate verified GTT/TTM pool-ceiling adjustment and a successful 80 GB single-allocation experiment. That evidence shows an earlier capacity limit was lifted in the reported configuration; it does not prove the sustained mixed CPU/GPU workload is stable. Do not stack additional kernel parameters solely to make a larger reported pool number. A driver limit is not a measurement of safely available physical memory.

**Target behavior:** even if a requested workload cannot fit, the engine should defer, negotiate a smaller supported workload, release resources, or return a recoverable error. The failure of a particular AI request should not routinely disable the entire computer.

## 3. Why unified memory needs a different operational model

CPU and GPU share physical backing memory on an APU, but their allocations are not universally interchangeable:

- Physical capacity, GPU-accessible apertures/domains, BIOS-reserved memory, GTT/TTM, virtual mappings, pinned pages, memory cgroups and device-specific limits must be measured separately.
- An application may have both CPU and GPU views of the same backing pages; never add both blindly as separate physical bytes.
- Conversely, a model load may genuinely create temporary duplicate host/device representations or staging buffers.
- CPU virtual addresses do not need to be globally moved to one end of memory when the GPU asks for more. Reclaim, page migration, mapping invalidation, and device residency are distinct operations. Which operation is necessary depends on the allocation domain and driver.
- An SSD swap area increases backing capacity for eligible pages; it does not turn SSD into GPU-addressable RAM or solve every driver mapping constraint.
- Pages pinned for DMA, actively accessed by a device, wired kernel memory or other unevictable memory cannot safely be discarded merely because a saved copy exists.
- A clean file-backed page with an intact accessible original file may already be cheaply reclaimable; writing a duplicate copy to swap is generally unnecessary.
- Reserved address space is not identical to resident or committed physical memory. Record all three where available.

An AI-aware orchestrator therefore needs a **multi-dimensional resource ledger**, not one total-RAM percentage.

## 4. Architectural laws

| ID | Requirement |
|---|---|
| PUMO-01 | Large and rapid allocation changes are expected workload behavior. Size or growth rate alone must not trigger a leak diagnosis. |
| PUMO-02 | Physical memory, reclaimability, GPU-accessible domain capacity, pinning, driver health and I/O pressure are separate dimensions. |
| PUMO-03 | Prepare for both announced and unexpected allocation bursts. |
| PUMO-04 | Maintain a dynamic, measured reserve available for burst absorption and essential system functions. |
| PUMO-05 | Prefer preserving useful active data in RAM; asynchronously prepare or reclaim cold data with low interference. |
| PUMO-06 | Never count a stale, unverified or inaccessible backing copy as immediately releasable memory. |
| PUMO-07 | Never reclaim pages still needed by an active device or violate mappings, fences, pin contracts or coherency. |
| PUMO-08 | Admit work using atomic, bounded resource promises and revalidated live evidence. Avoid overselling the same capacity. |
| PUMO-09 | Prevent unbounded reclaim, migration, retry and restore loops. Backpressure is normal. |
| PUMO-10 | Adaptive budgets must improve real throughput and resilience, not simply increase nominal allocation limits. |
| PUMO-11 | Application-level mitigation and root-cause driver/kernel repair proceed in parallel; neither substitutes for the other. |
| PUMO-12 | Correctness, owner-defined limits, security and host survival take precedence over admitting a request. |
| PUMO-13 | Workload and platform capabilities must be measured and feature-gated; do not claim unsupported KV formats, GPU memory behaviors or kernel interfaces. |
| PUMO-14 | The orchestration decision path is deterministic, inexpensive, inspectable and independent of an LLM. |

## 5. Proposed system decomposition

```mermaid
flowchart TD
  U[Ugla / Aesir / strixite / other workloads] --> I[Allocation intents and phase forecasts]
  V[Vaettir inference broker] --> I
  I --> M[MimirAlloc orchestrator]
  T[Host VM and pressure telemetry] --> M
  G[GPU domain and driver telemetry] --> M
  S[Storage and swap health] --> M
  M --> B[Atomic admission and reservation ledger]
  M --> A[Asynchronous Residency Preparation]
  M --> R[Bounded pressure and recovery governor]
  A --> K[Supported Linux reclaim and residency interfaces]
  B --> U
  R --> V
  K --> T
  G --> R
  R --> E[Evidence and incident reports]
```

Logical subsystems:

1. **Workload intelligence:** model/session phase knowledge, predicted allocation requirements, workload ownership and priority.
2. **Resource ledger:** reconcile host physical budget, memory domains, reservations, reclaimability, driver state and storage pressure.
3. **Admission control:** transactional reservation, lease, release and revalidation.
4. **Residency preparation:** low-overhead selection and backing of eligible cold pages; proactive reclaim only with measurable value.
5. **Burst absorption:** reserve, throttling of new allocations, and response to unannounced growth.
6. **Application cooperation:** chunked loads, cache eviction, supported quantized KV, checkpointing, session suspension/resumption where implemented.
7. **Kernel integration:** safe existing interfaces first; narrowly scoped kernel improvements after reproducing the issue.
8. **Recovery and observability:** reliable logs, bounded failure recovery, independent health signals and offline replay.

Start with an ordinary low-overhead native service plus library/adapters, not an intrusive monolithic rewrite. Existing MimirAlloc allocator APIs and experiments remain valuable inheritance. An allocator interposer alone cannot see or reliably control all HIP, Vulkan, GPU driver or kernel memory, so explicit engine contracts are necessary. Do not claim a universal drop-in allocator solves the unified-memory problem.

## 6. Workload intelligence: predict the shape of memory demand

An integrated inference engine should provide allocation intent before initiating operations whose resource consequences can be estimated.

### 6.1 Allocation classes

| Class | Typical behavior | Preferred management |
|---|---|---|
| Immutable model weights | Large load; relatively stable residency until unload | File-backed or reloadable where backend permits; minimize copies and staging peaks. |
| KV cache | Growth with context and concurrent sessions; potentially large | Model-specific byte estimator; cap admission by actual support, reclaim/compact only at valid boundaries. |
| Scratch/prefill workspace | Burst-oriented and often temporary | Predict peak, reuse pools where safe, bound batch/concurrency. |
| CPU staging buffers | Temporary duplicates during transfer/load | Chunk and pipeline where beneficial; release at verified fence completion. |
| Prefix/session cache | Useful but potentially eviction candidates | Explicit cost-to-recompute, checkpoint/evict through owning runtime. |
| Display/OS/control plane | Critical latency and recovery requirements | Protect an independently measured operating reserve. |
| Generic CPU anonymous data | Variable, possibly cold or compressible | Age-informed reclaim/backing preparation under budgets. |
| File cache | Often cheap to discard if clean | Account for refault cost; avoid evicting hot model files indiscriminately. |
| Pinned/device-active memory | May be non-reclaimable until driver/owner releases it | Track conservatively; never force release by userspace. |

Predict phases: model load/unload, prefill, decode, context extension, speculative decode, batch change, save/restore, model-switch overlap and exceptional cleanup.

A model file's size is not its peak memory footprint. Estimates must include backend representations, scratch buffers, metadata, fragmentation, concurrent sessions, current-to-target overlap, staging, host overhead, and the cost of allocation itself. Where tensor layout or cache implementation differs, measure instead of using a universal per-token formula.

### 6.2 Proposed workload-intent contract

Illustrative versioned record; not yet an existing API:

```yaml
schema_version: 1
request_id: unique-id
workload_id: authenticated-engine-instance
operation: model_load
priority: interactive
model_profile_id: versioned-profile
requested_memory:
  physical_peak_increment_bytes: estimated
  gpu_domain_increment_bytes: estimated
  host_staging_peak_bytes: estimated
  pinned_increment_bytes: estimated_or_unknown
  kv_growth_bytes: estimated
  duration_estimate_ms: estimated_or_unknown
  confidence: measured_or_estimated
allocation_shape:
  alignment_bytes: backend_specific
  chunkable: true
  minimum_increment_bytes: backend_specific
  predicted_deadline_ms: optional
capabilities:
  supports_backpressure: true
  supported_cache_formats: runtime_reported
  supported_eviction: runtime_reported
  supports_safe_cancel: runtime_reported
```

The fields describing physical and domain estimates are not additive unless they refer to distinct backing. Unknown estimates reduce confidence and may require a conservative staged probe, not fake precision.

Proposed calls: register workload, report model/phase, request reservation, poll/subscribe for a decision, commit actual allocation, extend or split reservation, report release, cancel, query evidence and observe global pressure. Provide adapters for C/C++, Mojo and other integrations using stable language-neutral contracts.

## 7. Multi-dimensional accounting and admission

### 7.1 Ledger

Maintain source, timestamp, validity and uncertainty for:

- Host available physical memory, protected floor, reclaimable vs unreclaimable estimates, dirty/writeback pages and memory-pressure stalls.
- Per-domain GPU memory capacity and usage, relevant backend budgets, mappings, pinned/unmovable regions where observable, and driver health.
- Live runtime allocations, actual physical backing where knowable, outstanding reservations, pending release and transient peak estimates.
- Swap total/free/used, compressed-pool resident cost, swap-in/out rates, storage latency and disk write budget.
- Workload state, root ownership and correlated allocation lifecycle.

Do not treat `MemAvailable` as an exact GPU-admittable value. It already estimates some reclaimable memory; adding that same reclaimable estimate again would double-count. A safe calculation must explicitly define what each term covers and select conservative established bounds.

### 7.2 Admission model

For each independent resource dimension d, obtain an empirically validated lower bound on additional usable capacity C_d. Subtract existing unconsumed promises R_d and the required reserve H_d. The candidate's worst-case increment W_d must fit.

```text
eligible_d = max(0, C_d - R_d - H_d)
admit only if W_d <= eligible_d for every required dimension
and driver, workload, I/O and freshness preconditions pass
```

This is a conceptual inequality, not a plug-in formula for /proc/meminfo. C_d needs domain-specific accounting and must not count uncertain future reclamation, or count already-reserved bytes twice. Use realized reclaim before committing when needed. Pool/domain capacity is further constrained by actual physical memory and mapping feasibility.

Operations must reserve atomically across affected dimensions, check generation/freshness at the commit boundary, expire unused leases, and reconcile actual allocations. If an allocation consumes a portion of its reservation, move it into committed state so it is not subtracted twice. Release only after confirmed completion, including asynchronous backend use.

Decision vocabulary: GRANT, GRANT_STAGED, DEFER_PREPARE, RETRY_LATER, DOWNGRADE_OFFER, UNSUPPORTED, DENY_LIMIT, DRIVER_UNHEALTHY, UNKNOWN. Never report success based solely on requested bytes.

### 7.3 Dynamic reserve

Reserve size must respond to observed allocation-burst distributions and measured reclaim lead time, not just percentage of RAM.

Candidate design:

- A non-negotiable, tested minimal control-plane/OS floor, plus a variable burst margin.
- Forecast next workload phase using declared peak estimates and observed historical errors.
- Estimate plausible unannounced burst demand over the measured preparation latency window; use a conservative empirical high quantile with an explicit uncertainty margin.
- Cap reclaim speed by host and I/O responsiveness; protect active performance.
- Increase the margin promptly when allocation growth becomes unpredictable or reclaim slows.
- Shrink it gradually only after sustained stability, with hysteresis to avoid thrashing.
- Restrict new admission when forecast confidence is poor or health degrades.

No fixed numerical system-wide headroom should be permanently embedded without evidence. An experimental initial setting needs a documented safety envelope, fallback, telemetry and explicit owner authorization. A reserve is a policy budget, not necessarily wired or permanently pinned physical pages.

## 8. Asynchronous Residency Preparation (ARP)

### 8.1 The central idea

When a cold CPU page will probably be displaced soon, and safe mechanisms support it, prepare a valid backing copy before the urgent allocation. Keep the page resident if remaining resident is useful; if it subsequently becomes eligible for reclamation, release it without an unnecessary new storage write.

This is **selective asynchronous pre-backing**, not a continuous full-memory mirror. A snapshot of all 128 GB on every change would waste bandwidth, wear storage, consume CPU and provide little benefit for hot pages. No design can promise absolutely zero performance cost; the target is negligible or bounded interference under a measured budget.

Stock Linux swap and reclaim already contain related machinery. Some clean swap-backed pages can avoid redundant writes when their backing remains valid. However, there is no general userspace contract to maintain arbitrary resident pages permanently mirrored in the swap area, or to reclaim them on demand while CPU/device users continue to modify them. Existing Linux mechanisms should be used first; deeper pre-backing requires careful kernel-level research if it is not available through supported interfaces.

### 8.2 Eligibility state machine

```mermaid
flowchart TD
  A[Resident page or region] --> B{Eligible cold candidate?}
  B -->|No| H[Keep resident]
  B -->|Yes| C{Existing valid backing?}
  C -->|Yes| D[Reclaim-ready candidate]
  C -->|No| E[Asynchronous bounded preparation]
  E --> F{Writeback and coherency confirmed?}
  F -->|No| H
  F -->|Yes| D
  D -->|Write or invalidation| A
  D -->|Pressure or intent| G{Still cold and safe to reclaim?}
  G -->|No| H
  G -->|Yes| I[Kernel-mediated release]
  I --> J[Refault/reload on demand]
```

Logical state categories: hot; cold unbacked; preparation queued; writeback in progress; backing valid; invalidated/dirty; reclaim-ready candidate; evicted; pinned/unmovable; unknown. These describe desired accounting, not a promise that arbitrary Linux pages expose each state through a public API.

### 8.3 Consistency invariants

- Backing validity must be maintained by the VM or the owning runtime with correct synchronization. Never infer cleanliness merely because a previous write completed.
- Concurrent writes, mapping changes, copy-on-write, dirty tracking, DMA/device accesses and lifetime changes must invalidate or prevent unsafe reclamation.
- Do not copy random process memory to an untrusted application-managed swap file. Use the kernel VM for anonymous paging and explicit runtime-owned spill for supported data.
- Never expose stale copies or reuse another process/tenant's data.
- A swap copy is an eviction backing, **not** a crash-recovery guarantee or a durable backup of live process state. Application checkpoints are separate.
- Device-active and pinned regions are out of scope until proper driver synchronization and release mechanisms prove they are reclaimable.
- Account for compressed cache memory consumed by zswap or zram; these use RAM and are not free extra physical memory.
- Select source-file-backed clean weights for discard/reload where the engine and VM actually permit it; do not duplicate recoverable file data to swap.

### 8.4 Selection and bounded work

Candidates gain priority when cold, stable, reclaimable, likely to be displaced, relatively low refault cost and inexpensive to prepare. Deprioritize hot or dirty-intensive pages, essential services, critical GPU-facing ranges and model-file cache with frequent refaults.

Use bounded background work, including:

- CPU time, I/O bandwidth, writeback bytes and concurrency quotas.
- A pause or reduced pace during latency-sensitive prefill/decode, congested storage, high memory/IO stalls or thermal constraints.
- A total byte-written/endurance accounting budget, with actual SSD telemetry where available.
- Candidate cooling and hysteresis to prevent repeated eviction/refault ping-pong.
- Deduplication of preparation already in progress; short-lived promises reconciled against reality.
- Dynamic lead-time planning before an announced burst.
- A no-op when benefits are not established or the subsystem is already healthy.

A preparation process that causes heavy swapping or starves model-file reads has defeated its purpose.

## 9. Linux implementation ladder — use what is already available

References in Section 15 are starting points. Verify features against the exact running kernel, distro config, permissions and backend.

| Mechanism | Candidate use | Important limitation |
|---|---|---|
| kswapd and kernel page reclaim | Existing asynchronous reclaim and pressure handling | Reactive watermark behavior alone may not anticipate engine-specific peaks. |
| Swap-backed clean-page reuse | Avoid redundant writes where backing is still valid | Not an arbitrary userspace pre-mirroring API; backing can be invalidated/freed. |
| DAMON_RECLAIM | Evaluate low-interference proactive cold-region reclaim with time and size quotas | Feature/config dependent; proactive pageout may evict rather than merely pre-back; not proof of GPU mapping stability. |
| cgroup v2 memory controller | Isolate and observe workload groups, protect/control eligible memory, request targeted reclaim | Kernel/driver memory charging coverage varies; do not assume cgroup limits account for every GPU allocation. |
| PSI | Measure memory/I/O/CPU stall behavior and trigger bounded adaptation | A stall symptom is not a classification of a memory leak or driver root cause. |
| Zswap | Evaluate compressed swap-cache tradeoff and reduced SSD I/O | Resident compression pool consumes RAM/CPU; cap and measure, not automatically beneficial. |
| AMDGPU/TTM/KFD and HMM | Track actual memory-domain constraints, mapping, invalidation and residency | Kernel changes require correct lock/fence/pin ordering and test evidence. |
| Engine-owned spill/checkpoint | Preserve evictable prefix/cache/other reconstructible data with explicit ownership | Must support format integrity, privacy and restore; not interchangeable with kernel swap. |

Start read-only and trace-only. Verify available features; simulate decisions; then run scoped reversible A/B tests. Avoid global forced reclaim, indiscriminate cache drops, aggressive swappiness changes, disabling safety mechanisms, or uncontrolled swapoff on a loaded host. Swapoff may force pages back into RAM. Never attempt it as an emergency memory-pressure remedy.

Research a kernel extension for selective asynchronous pre-backing **only if** supported mechanisms cannot achieve the desired behavior. Such an extension must respect VM page locking, dirty tracking, swap lifetime, reverse mapping, asynchronous writeback, concurrent faults, device pin/invalidation and reclaimability. Do not implement a parallel userspace shadow of kernel-managed anonymous pages.

## 10. Announced and unexpected allocation bursts

### 10.1 Announced path

1. Engine publishes phase intent with an estimated peak and required domains.
2. MimirAlloc assesses fresh telemetry and checks whether the request fits.
3. If needed, prepare/reclaim eligible cold memory and request optional engine-owned cache eviction.
4. Re-evaluate actual available capacity; reserve in an atomic transaction.
5. Engine allocates in a bounded stage or chunk, if supported, and reports actual increment.
6. Maintain safety margin through staging and final commit, releasing transient allocations only after use completes.
7. If preparation cannot finish in time, defer or return recoverable refusal; never keep retrying blindly.

Example: a declared 30 GiB upcoming allocation must not begin merely because the swapfile has more than 30 GiB free. The necessary actual physical and GPU-accessible capacity must exist, including transient peaks and protected reserves.

### 10.2 Unexpected path

Not every third-party application can declare intent. Maintain a burst margin and react to system/driver signals coupled with observed allocation velocity, while recognizing telemetry delay and uncertainty.

- Freeze or defer new cooperative low-priority requests promptly.
- Preserve essential control-plane resources and interactive responsiveness.
- Invoke only bounded documented reclamation against eligible cold memory.
- Request cooperative release/cancellation of restartable workloads where authorized.
- When the driver is unhealthy, reduce demand and stop initiating new migration/reclaim operations likely to aggravate the failure.
- Do not infer malicious behavior or a leak from burst size, and do not automatically kill unrelated applications.
- Escalate when the orchestrator cannot safely contain a noncooperative allocation; no userspace daemon can guarantee control of all GPU/kernel allocations or recover an already-wedged kernel.

### 10.3 Governing states

| State | Response |
|---|---|
| NORMAL | Low-cost measurements; demand-driven preparation; admit validated work. |
| PREPARE | Anticipated peak: make bounded reclamation/eviction plans. |
| BURST | Admit validated stages; reduce concurrent new allocation promises. |
| PRESSURE | Defer optional work, preserve protected resources, apply bounded reclaim. |
| DEGRADED | Stop admitting large increments; prefer cooperative checkpoint/unload and health diagnosis. |
| RECOVERY | Reconcile actual memory, queues, grants and allocation lifecycle; verify before gradual reopening. |
| DRIVER_UNHEALTHY | No optimistic admission, forced migration or repeated driver reset loops; record evidence and follow a separately authorized recovery path. |

Use hysteresis, timestamps, watchdogs that report and bound operations rather than needlessly power off the system, and clear escalation. Physical resource exhaustion remains possible; the target is controlled interruption and recovery, not impossible allocations.

## 11. Distinguishing legitimate growth from leaks

Growth rate alone is not a fault classifier.

For each registered workload correlate allocation and release events with model, session, context, phase, cache, allocator pools, thread lifecycle and backend completion.

- A model load may have a huge step and a stable plateau.
- KV growth can continue with context; the relevant model/layout and configured context bound explain expected slope.
- Prefill workspaces can expand and then be reused or released.
- An allocator pool may keep reserved bytes after freeing individual objects; reserved capacity is not necessarily leaked live allocations.
- A leak candidate is unexplained retained memory persisting beyond its expected lifecycle or growing over repeated bounded identical cycles. Verify with allocation ownership and repeated workload tests.
- Unexpected growth is **unclassified** until evidence exists; control resource admission conservatively regardless of its cause.

Define model/phase-specific measured envelopes and residuals, not a universal maximum growth rate. Track known allocations, pending frees/fences, pool slack, mapped vs resident memory, and unexplained residuals with confidence. Classify EXPECTED_BURST, EXPECTED_GROWTH, PRESSURE, UNKNOWN_GROWTH, POSSIBLE_LEAK, VERIFIED_LEAK, and DRIVER_FAULT as independent or appropriately combined states, rather than making ordinary pressure imply a defect in the application.

A pressure governor may defer work without declaring the workload buggy. A verified leak requires an ownership/lifetime defect and reproducible evidence.

## 12. Kernel/driver root-cause investigation

Treat the amdgpu/KFD restoration lead as a serious independent investigation. An apparently successful mitigation that merely reduces occurrence of a kernel bug does not close it.

### 12.1 Evidence before invasive changes

Capture a baseline with exact hardware, firmware, kernel package/revision and configuration, command line, ROCm/HIP/Vulkan versions, model/quantization/context, engine commit, relevant pool limits, active workloads, swap configuration, and driver health. Redact credentials, private paths, user data and process contents before publication.

Collect synchronized timestamps around allocation intent, actual resident bytes, kernel workqueues/driver events, migration/reclaim, PSI, memory/domain statistics, swap/IO rates, temperatures and power readings when available. Use bounded, documented tracing and avoid causing the very stalls being measured. Preserve prior-boot logs and, if supported/configured and authorized, investigate persistent crash capture or remote log collection appropriate to the failure. A sudden true power cut may leave no final journal event.

Distinguish:
- App allocation failure vs process OOM.
- Host memory pressure vs a GPU domain/mapping shortage.
- Driver wedge vs machine-wide kernel lockup.
- GPU reset attempts vs watchdog reboot/panic vs firmware/power loss.
- Normal queue delay vs restoration churn or failed forward progress.

Do not infer failure category from absence of a log. Record UNKNOWN when necessary.

### 12.2 Narrow research questions

- Is restoration work triggered by repeated invalidations of the same range? What conditions make it requeue?
- Is a work item spending time runnable, sleeping, stalled on a lock/fence, or redoing work after a new invalidation?
- Is pressure on one memory domain provoking repeated migrations/evictions without forward progress?
- Are necessary pinned or device-active pages mis-accounted, excessively retained, or released too late?
- Does the problematic path have bounded retry/backoff and a route to safely abort or defer the affected workload?
- Are multiple threads, processes or queues amplifying restoration events?
- Does the same workload reproduce across supported backends, kernel versions, and allocator configurations?
- Does proactive reclaim reduce or increase invalidation/restore activity? Compare rather than assume.

Inspect the actual kernel source/config corresponding to a reproduced incident, including AMDGPU/TTM/KFD, HMM/MMU-notifier interactions and relevant upstream changes. Review lock ordering, fence dependencies, migration invariants, error propagation, workqueue behavior and teardown. Develop the smallest correct fix with regression tests; do not suppress diagnostic assertions, disable watchdogs as a blanket measure, force unpin, ignore failed coherence steps, or patch out protections just to avoid a symptom.

Candidate remedies might include coalescing redundant restoration work, bounded retries/backoff, correct synchronization, preventing new conflicting allocations during recovery, or returning a recoverable error at a valid boundary. These are hypotheses for code review and testing, not a patch prescription. Any kernel change needs a bootable fallback, owner-approved test procedure and rollback.

## 13. Repository-specific responsibilities

The same concept is intentionally shared across six repositories. Keep MimirAlloc as the canonical orchestrator implementation while maintaining compatible independently useful engine and experimental code. Repository README files were consulted to identify scope; current source compatibility and implementation details still need audits.

| Repository | Responsibility |
|---|---|
| **RuneForgeAI-MimirAlloc** | Implement the native ledger, prediction, reservation/admission API, ARP policy, bounded governor, telemetry, workload registry, replay simulator, tests and integrations. Preserve existing allocator compatibility boundaries and avoid universal interposition claims. |
| **RuneForgeAI-Ugla** | Add model-loading and KV/prefill intent, peak estimates, chunk/staging accounting, actual allocation and release receipts, pressure-aware admission, recoverable deferral, and cache-management hooks subject to actual supported kernels/layouts. Coordinate with existing Ugla memory-governor work rather than duplicating or contradicting it. |
| **RuneForgeAI-Project-Aesir** | Add compatible engine-side intents and accounting for native CPU/CUDA and other supported backend paths; verify actual AMD backend capability before claiming support. Share estimator, lifecycle, quantization/KV and error-handling lessons where transferable. Keep model/backend feature gates honest. |
| **RuneForgeAI-ASUS-z13-Linux-Fixes** | Own hardware-specific evidence, configuration compatibility, driver/kernel incident classification, supported reclaim/proactive experiments, rollback instructions, and reproducible engineering reports. Publish this as a concept—not an already verified fix. Preserve prior proven configuration and test changes independently. |
| **strixite-RuneForgeAI-Hacks-and-Mad-Data-Science-Experiments** | Build comparable experimental traces on the HIP/gfx1151 workload; exploit its existing model/session/cache knowledge. Test staging, long-context growth, cache/SSD I/O contention and admission behavior without claiming generic model compatibility. Respect project licensing and separate experiments from stable results. |
| **RuneForgeAI-Project-Vaettir-Implementation** | Consume MimirAlloc health/admission signals for personality-first resident scheduling and distributed inference coordination; restrict background concurrency before a predicted burst, prioritize permitted interactive work, preserve task state when deferred, and recover without token-heavy polling. Never let a model override resource enforcement. |

No existing hardware assignment, machine configuration, production service deployment, or code modification is authorized by this concept itself. Integration is explicit and versioned; diverse engines should not require changes to their entire architecture merely to expose resource intents.

## 14. Evidence-driven implementation roadmap

| Slice | Deliverable | Acceptance gate |
|---|---|---|
| PUMO-001 | Inventory exact current interfaces and incident evidence; baseline capability matrix | Separate verified facts, hypotheses and unavailable metrics. |
| PUMO-002 | Read-only host/domain/IO/PSI telemetry with timestamps | Cross-check actual measurements; no double-counting. |
| PUMO-003 | Workload lifecycle event schema and replay fixtures | Recorded and synthetic announced/unannounced bursts; known expected phases distinguish from unexplained retention. |
| PUMO-004 | Multi-dimensional accounting and atomic reservations | Competing claims cannot oversell capacity; stale/expired grants fail safely. |
| PUMO-005 | Dynamic reserve and pressure-state simulator | Bounded actions, hysteresis, no positive feedback loop, safe behavior on stale telemetry. |
| PUMO-006 | Engine intent prototype in one supported backend | One staged model load, peak estimate, actual receipt and safe rejection. |
| PUMO-007 | ARP baseline comparison with existing supported VM mechanisms | Controlled A/B under cold and hot CPU memory; measure reclaim time, refaults, SSD traffic and interference. |
| PUMO-008 | Cgroup/PSI/DAMON and zswap evaluation where configured | Isolate the tested mechanism; prove benefit or reject it; no blanket settings changes. |
| PUMO-009 | Burst governor with cooperative backpressure and release | Normal burst admitted where capacity exists; infeasible requests defer without host loss. |
| PUMO-010 | Kernel/driver forensic reproduction and minimized test case | Correlate exact failure class with evidence; preserve UNKNOWN if unresolved. |
| PUMO-011 | Targeted driver/kernel fix investigation | Small reviewable patch or upstream candidate with regression and rollback; separate from workaround. |
| PUMO-012 | Ugla/Aesir/strixite compatibility campaign | Each supported path publishes real measured behavior and limitations. |
| PUMO-013 | Vættir scheduler integration | Mixed chat/background work remains bounded; no needless inference for resource control. |
| PUMO-014 | Repeated mixed and long-context qualification | No observed host failures in the declared test envelope; detailed failures and negative evidence retained. |
| PUMO-015 | Release/operations documentation | Opt-in defaults, recovery steps, known limits and reproducible evidence; no unsafe automated machine modifications. |

### 14.1 Test matrix

Use trace replay and synthetic tests before live high-load tests. Begin within a known stable operating envelope and increase incrementally only with owner-approved safeguards. Include:

- Model load, unload and reload; a model switch with old/new overlap.
- Small and large announced allocation bursts, then unexpected bursts.
- Cold anonymous CPU pages with and without backing; hot working sets; clean file-backed pages.
- Swap disabled or unavailable in a test environment, ordinary SSD swap, optional zswap, supported proactive reclaim variants.
- Concurrent model sessions; long-context growth; temporary peak during prefill; repeated bounded load/unload cycles.
- Pinned or non-reclaimable memory accounting; unavailable GPU domains; stale telemetry.
- Storage saturation, faulted swap, IO timeout, high memory pressure, and low confidence prediction.
- Engine crash, outstanding reservation, cancellation, restart, uncertain asynchronous release, telemetry failure.
- Driver-unhealthy signal and controlled failure injection; no deliberate system-wide wedge on a production device.
- Recovery and restart, accounting reconciliation, and continued responsiveness of essential services.

### 14.2 Measurements and acceptance

Record configuration, reproducible workload trace, success/failure, model fidelity, measured prompt-processing and generation throughput separately, interactivity latency, memory and IO PSI, actual peak/residency by resource dimension, reclaim-ready capacity where valid, misprediction, reservation conflicts, burst admission time, reclaim duration, refaults, write bytes, SSD latency, energy/thermal effects, driver recovery events, and host uptime.

Compare at equal workload and quality against stock behavior, current static safety limits, and individual mitigation variants. Compare on the same kernel and backend before testing cross-version effects. Report several repetitions and variance; do not treat one successful allocation as proof of a fix.

Provisional acceptance goals:
- Preserve data correctness, coherency and model outputs within established numerical tolerance.
- No unbounded background writes, reclaim, retries, restoration loops or allocation queues.
- Explicitly reject infeasible requests while continuing host and control-plane operation in test fixtures.
- Demonstrate reduction in burst-related stalls/failures where a baseline reproducibly exhibits them.
- Avoid meaningful regression in useful inference throughput, interactive latency or SSD longevity; agree numeric thresholds after baseline.
- No observed host crash in a declared qualification campaign; do not generalize this to all workloads or hardware.
- Demonstrate root-cause repair independently of workload-specific mitigations before closing the kernel showstopper.

## 15. Technical reference starting points

The following primary Linux documentation establishes existing semantics and research mechanisms. It does not establish that any feature is enabled on the target host or fixes the reported incident. Use the matching installed/kernel-source version during implementation.

- [Linux VM concepts: reclaim, anonymous memory, compaction and OOM](https://docs.kernel.org/admin-guide/mm/concepts.html).
- [Linux heterogeneous memory management (HMM): shared address spaces, mappings and migration](https://docs.kernel.org/mm/hmm.html).
- [AMDGPU core driver infrastructure: memory domains and buffer objects](https://docs.kernel.org/6.19/gpu/amdgpu/driver-core.html).
- [Linux pin_user_pages and device/DMA pinning semantics](https://docs.kernel.org/6.19-rc7/core-api/pin_user_pages.html).
- [DAMON-based reclamation: cold-region reclamation, watermarks and quotas](https://docs.kernel.org/admin-guide/mm/damon/reclaim.html).
- [Control Group v2: memory controller, memory.high, memory.reclaim and memory.swap controls](https://docs.kernel.org/admin-guide/cgroup-v2.html).
- [Pressure Stall Information: resource contention and event monitoring](https://docs.kernel.org/accounting/psi.html).
- [Zswap: compressed swap cache, resident pool and writeback tradeoffs](https://docs.kernel.org/admin-guide/mm/zswap.html).
- [Linux source tree: AMD KFD implementation](https://github.com/torvalds/linux/tree/master/drivers/gpu/drm/amd/amdkfd). Inspect the exact relevant kernel revision; this moving tree is not the incident's source fingerprint.
- [RuneForgeAI Z13 unified-memory parameters: documented earlier capacity-limit experiment and rollback](https://github.com/hrabanazviking/RuneForgeAI-ASUS-z13-Linux-Fixes/blob/main/fixes/unified-memory-params/NOTES.md).
- [MimirAlloc existing project scope and engineering record](https://github.com/hrabanazviking/RuneForgeAI-MimirAlloc).
- [Ugla](https://github.com/hrabanazviking/RuneForgeAI-Ugla), [Project Aesir](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir), [strixite experiment fork](https://github.com/hrabanazviking/strixite-RuneForgeAI-Hacks-and-Mad-Data-Science-Experiments).

## 16. Final development directive

The task is not to keep an AI workstation artificially small so its memory manager never sees demanding work. The task is to make the memory manager anticipate the demands for which the hardware was purchased.

Large legitimate allocations should be normal. Cold CPU data should be prepared for rapid reclamation where safe. Hot and critical data should remain protected. GPU and CPU workloads should cooperate through explicit, measured intent and reservation contracts. Resource failures should remain local and recoverable. And the actual Linux/driver defect, if demonstrated, must be repaired rather than permanently hidden beneath restrictive application settings.

**MimirAlloc is workload-aware unified-memory orchestration. The prediction, allocation, residency and recovery machinery belongs at its core.**

**Intelligent orchestration, not artificial scarcity.**
