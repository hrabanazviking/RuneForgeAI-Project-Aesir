# 11 — Allocator Design Across the Three Engines

*Cross-cutting volume. Sources: ninfer at `dc60e8e9…`, Strata at
`7db50583…`, vLLM at `974bded8…` (full hashes in volume 00).*

## 1. The allocator is a hot-path component

In a serving engine, allocation policy decides three performance
properties at once: whether the hot loop ever waits on the allocator (it
must not), whether memory fragments over hours of heterogeneous requests
(it must not grow), and whether addresses are stable enough for graph
capture and cached dispatches (they must be). All three engines converge
on the same master rule — **after startup, the hot loop allocates
nothing** — and differ in the machinery they build to keep that rule:
generational record classes (ninfer), size-classed pools and arenas
(Strata), a preallocated block pool plus a tamed caching allocator
(vLLM). This volume takes each pattern in turn, then the cross-cutting
policies: workspace, growth, fragmentation, and the pinned-memory economy.

## 2. Generational record-class allocation (ninfer's context pool)

The most fully realised allocator in the set is ninfer's context pool
(`src/core/context_pool.h/.cpp`), already introduced in volume 05 §4 as
a KV design; here it is read as an *allocator* design. Its elements:

- **Classes, not sizes.** `RecordSpec` / `RecordClassGeometry` group
  allocations into classes by (bytes, alignment). Each class packs
  records into blocks with a fixed stride and `records_per_block`, the
  geometry planned up front by `describe_context_pool()` from the model's
  record specs. Class packing bounds internal fragmentation by
  construction: a record wastes at most its class's slack, and classes
  are few because state kinds are few.
- **Generational handles.** `AllocationId` is (pool_id, index,
  **generation**). A handle to a recycled record is *detectably stale*
  rather than silently aliasing a new tenant — the allocator's answer to
  the use-after-free class that raw offsets invite, and the property
  that makes graph-node re-pointing after relocation safe: a patched
  parameter names (index, generation), and a stale patch is caught.
- **Lifecycle states beyond live/free.** `reserved`, `pending_retirement`,
  and `future` records are accounted separately in
  `ContextPoolOccupancy`. Pending-retirement is the allocator facing the
  GPU honestly: the host may logically free a record while an in-flight
  kernel still reads it, so retirement is deferred until the stream
  retires it. Any allocator serving asynchronous consumers needs this
  state; most hand-rolled ones discover it via corruption.
- **Assessment-driven maintenance.** `PoolAssessment` reports `Ready`,
  `NeedsMaintenance`, `WaitingForRetirement`, `InsufficientCapacity`, or
  `MaintenanceInProgress`, with `move_bytes`/`move_count` estimates and a
  `reclaim_bytes` bound defined as "whole-block excess after class
  packing; bounds reclaim ranking, not admission". Relocation is a
  first-class operation (`RecordMove`, `RecordBinding` with
  `binding_epoch`), so compaction is a planned maintenance activity the
  scheduler can schedule — not an emergency defragmentation. Admission
  consults the assessment *before* committing, so allocation failure is
  predicted, not experienced.

The design's cost is equally clear: it must be built. Record classes,
generations, epochs, and assessments are a small memory-management
operating system, justified in ninfer because *all* continuation state
(KV, recurrent, speculative) flows through it and because graph patching
needs exactly its guarantees.

## 3. Bump arenas for transient workspace (ninfer, and everywhere in spirit)

Transient scratch has the opposite lifetime shape from state: allocated
and released in stack order, every step, at high frequency. ninfer's
answer is the bump arena (`src/core/arena.h`): `MemoryArena` is a
non-owning bump allocator over a startup-owned buffer — `alloc_bytes`
aligns to 256 by default, `Scope` RAII-rewinds the cursor, `peak_used()`
tracks the high-water mark. Every op that needs scratch takes a
`MemoryArena&` and a precomputed capacity; the op contracts' 
`*_workspace_capacity_bytes()` functions let the *caller* size the arena
for the worst case at startup. Per-step execution is therefore pointer
arithmetic: zero allocator calls, zero locks, zero failure modes mid-step.
Peak tracking closes the loop — arena peaks are observable, so
over-provisioning shows up as permanently low peaks and can be corrected.
Strata's workspaces are the same pattern with a growth policy (§5):
prompt workspace and verify scratch (`row_top_prob_scratch_bytes` and
siblings) are persistent buffers grown monotonically to the high-water
mark and reused forever. vLLM's preallocated metadata buffers and
persistent input batch are the pattern applied to host-side step data.
The general rule: **scratch is a cursor, not a heap.**

## 4. Block pools (vLLM) and size-classed pools (Strata)

**vLLM's BlockPool** (`vllm/v1/core/block_pool.py`) is an allocator whose
allocation unit (the KV block) is also its sharing unit and its eviction
unit. Free blocks live in a free queue; cached blocks are retained with
refcounts and block hashes and evicted LRU-first when the pool needs
space; a block is recycled only when its refcount reaches zero *and* it
is chosen for eviction. Allocation is index bookkeeping over
preallocated tensors — the pool never returns memory to the caching
allocator during serving, so there is no allocator jitter and no
fragmentation growth over time. The hybrid extension (KV groups with
per-group block sizes and counts, coordinated atomically) shows the
pattern scaling to heterogeneous units: several block pools, one
coordinator, all-or-nothing allocation across groups.

**Strata's pools** are size-classed and tier-aware: the expert cache is a
slot pool over packed blobs with a residency table (`(layer, expert) →
slot | −1`); conversation checkpoints use segment pools
(`conversation_segment_pool.hpp`) so parking/unparking many conversations
does not fragment the heap; the pinned staging ring (`pinned_ring.hpp`)
is a cyclic pool for PCIe transfers; the expert RAM copy is one pinned
allocation (a pool of one, deliberately — the RAM tier's unit is the
blob, addressed by the same residency logic). Strata also does the
unglamorous work: `release_free_heap()` (glibc `malloc_trim`) hands freed
checkpoint memory back to the OS when RAM gates are tight — host
fragmentation is managed, not ignored.

## 5. Elastic growth: VMM and grow-only workspaces

Fixed pools fail at the boundary cases: contexts longer than planned,
workspaces larger than profiled. Two growth philosophies appear.
**Virtual-memory elasticity (Strata on HIP):** `vmm.hpp`/`vmm.cpp`
reserve address space up front and commit physical pages on growth — the
mechanism under `--kv-grow` and elastic VRAM (512 MiB segments for the
expert cache, shrinkable between requests via `POST /v1/vram`). VMM
growth keeps addresses stable (the reservation never moves) while
physical commitment follows need — the one growth strategy fully
compatible with graph capture's fixed-address rule. Its race, fixed in
commit `5173db096` ("the elastic K/V maps a pool's chunks before it
zeroes any of them"), is the canonical VMM hazard: publication order of
mapping vs initialisation. **Grow-only workspaces (Strata's Metal
PromptBufs, and Strata workspaces generally):** buffers grow
monotonically to the high-water mark and are never freed on regrow
(PromptBufs' `owned` vector comment: "Buffer has no releasing
destructor. Keep each allocation once for workspace growth."); growth
policy is "grow to the chunk, keep for the session", pinned by the
`prompt_workspace_growth` test that HEAD's commit updates. vLLM's
analogue is at the framework level: PyTorch caching-allocator
**expandable segments** let virtual-address space grow smoothly instead
of fragmenting into unusable holes, and the CUDA-graph memory pool is
shared across graphs rather than per-graph. The shared principle:
**growth must never move a live address.** Every strategy here — VMM
commit, grow-only buffers, expandable segments — is a way of growing
without relocation; relocation is reserved for ninfer's planned,
handle-mediated maintenance (§2), where generational handles make it
safe.
## 6. Workspace policies and the dense arena

Long-lived non-state memory — weights, graph storage, communication
buffers — follows a place-once policy in all three engines. Strata
places all non-expert weights in a **single device arena at load**;
nothing in the hot loop allocates device memory (a precondition for
graph capture). ninfer's startup planning sizes workspaces from the ops'
declared contracts (`*_workspace_capacity_bytes()`), so workspace is a
*computed* quantity with an audit trail back to the op that needs it —
and its arena peaks are observable against the plan. vLLM *profiles*
peak activation/workspace memory at startup (real or dummy weights) and
derives the KV budget from what remains under `gpu_memory_utilization`,
minus the watermark. The three sizing methods — declared contracts,
profiling, rule-based budgets (Strata's `pin_budget.hpp`,
`low_vram_rules.hpp`, and `device_free_bytes()` accounting with its
unified-memory special case, MemAvailable − 6 GiB) — were compared in
volume 05 §9; as allocator policy they reduce to one rule: **workspace is
sized by its owner, once, and the sizing is inspectable.** An engine that
cannot answer "why is this buffer this size" for every large buffer will
eventually OOM on a shape nobody tested.

## 7. The pinned-memory economy

Pinned (page-locked) host memory is a scarce, OS-mediated resource with
its own failure modes, and the engines budget it like money. Strata is
the most explicit: `pin_budget.hpp` governs pinning, reserves are kept
for the driver (Windows ladder 640→160 MiB, `STRATA_PIN_RESERVE_MIB`),
large pages are used where the OS grants them (`SeLockMemoryPrivilege`
path documented in `docs/DETAILS.md`), and exhaustion produces a named
failure (`[pinned-memory-exhausted]`) instead of an OOM crash. Its KV
host pools are a major pinned consumer (~13.7 KB per context token under
streaming) — a cost stated in the design, not discovered in production.
ninfer's pinned discipline is structural: pinned host memory is the only
host endpoint for transfers, host spans carry a `host_pinned` flag, and
`CudaHostView` pairs each pinned range with its device mapping so no copy
ever stages through pageable memory. vLLM's pinned use is narrow and
hot: preallocated pinned buffers for per-step inputs and for KV-offload
promotion (pinned host buffers in `simple_kv_offload/host_buffer.py`),
where promotion speed justifies the pin. The pattern: pin only what is
on a latency-critical copy path, budget it explicitly, and fail by name
when the budget is exhausted.

## 8. Fragmentation: the three defences

Long-running engines die of fragmentation more often than of leaks. The
set shows three layered defences. **Prevention by classing:** fixed-size
blocks (vLLM), record classes with fixed strides (ninfer), size-classed
segment pools (Strata) — variable-size allocation from a general heap is
confined to host-side metadata in all three. **Prevention by lifetime
separation:** weights/arena (immortal), pools (session-lifetime), arenas
(step-lifetime, cursor-rewound), workspaces (grow-only) never share a
heap, so a long-lived allocation can never pin a hole inside a
short-lived region. **Cure, where prevention is not enough:** ninfer's
planned relocation/compaction under generational handles; vLLM's
expandable segments (virtual-space cure for physical fragmentation) and
watermark reserve (the tail-risk buffer that keeps the last bytes
available for transients); Strata's `malloc_trim` on the host and
slot-based expert cache (a fragmented expert cache is impossible — slots
are uniform). The watermark deserves its own sentence: vLLM holds back a
small fraction of device memory from the block pool precisely so that
transient allocations on unusual steps cannot OOM a server running at
99% — the difference, in the corpus's phrasing, between a server that
runs for weeks and one that OOMs on an unusual step. Every engine here
has an equivalent reserve (ninfer's 512 MiB default headroom, Strata's
driver reserves); the names differ, the instinct is identical.

## 9. Allocator-adjacent disciplines

Three neighbouring policies complete the picture. **Bounded queues as
allocation policy:** ninfer's CPU `TaskPool` is a bounded FIFO whose
`try_enqueue` returns `Accepted/Full/Closed` — backpressure is explicit
and queue memory is capped by construction; unbounded queues are
unbounded allocations wearing a friendlier name. **Deferred reclamation
for asynchronous consumers:** pending-retirement records (ninfer),
refcounted blocks that cannot recycle while referenced (vLLM), and
event-joined stream lifetimes (Strata) are the same idea in three
accents — memory is freed when its *last consumer* retires, established
by handles/refcounts/events, never by host-side hope. **Sleep/wake and
elastic return:** vLLM's device allocator supports releasing and
reclaiming GPU memory for co-located training (sleep/wake), and Strata's
VRAM elasticity returns 512 MiB segments between requests — allocators
that can *give memory back* are what let an inference engine be a good
citizen on a shared machine, a property both engines engineered
deliberately rather than emergently.

## 10. Comparison table and the transferable rules

| Pattern | ninfer | Strata | vLLM |
|---|---|---|---|
| State allocation | Generational record classes in one pool | Slot/segment pools per tier | Refcounted block pool(s) per KV group |
| Scratch | Bump `MemoryArena`, contract-sized | Grow-only persistent workspaces | Preallocated buffers; caching allocator + expandable segments |
| Handles | (pool, index, generation) + binding epochs | Slot ids + residency table | Block ids + refcounts + hashes |
| Growth | Maintenance/relocation under handles | VMM commit; grow-only; 512 MiB elastic segments | Expandable segments; graph pool sharing |
| Fragmentation cure | Planned compaction | Uniform slots; `malloc_trim` | Watermark; expandable segments |
| Pinned policy | Only host endpoint; flagged spans | Budgeted, reserved, named failure | Narrow: step inputs + offload promotion |
| Reserve | 512 MiB headroom default | Driver pin reserves; 6 GiB UMA headroom | Watermark fraction |

The transferable rules, distilled: (1) allocate nothing in the hot loop
— preallocate pools, arenas, and buffers at startup; (2) class your
allocations by size *and* lifetime, and never let the classes share a
heap; (3) if consumers are asynchronous, handles must be generational or
refcounted and retirement must be deferred to the consumer; (4) growth
must never move a live address — commit, don't relocate, unless handles
make relocation safe; (5) size every large buffer from a declared
contract, a profile, or a stated rule, and make the sizing observable;
(6) budget pinned memory explicitly and fail by name; (7) hold a reserve
against the tail — the unusual step is a certainty given enough steps.
An engine following these seven rules will not be fast by itself; an
engine violating them will not stay fast for long.

## 11. Deepening: occupancy accounting and sleep/wake

**Occupancy as a published quantity (ninfer).** The context pool's
`ContextPoolOccupancy` accounts reserved, pending-retirement, future,
and live records *separately*, and the engine exposes structured
snapshots of engine/request/resource state through its public
observability API (`Engine::snapshot()`, `include/ninfer/observability/`).
This is allocator design, not merely monitoring: an allocator whose
occupancy cannot be decomposed cannot be tuned, and an admission policy
consulting a `PoolAssessment` is only as honest as the accounting
beneath it. vLLM's equivalent is the request-level metrics and iteration
workload tallies (`vllm/v1/metrics/`) that make its scheduling and
autotuning policies tunable in production; Strata's is the Monitor's
tier statistics (hit rates, blob counts per tier) that make its memory
hierarchy legible to its user. The shared rule: **every allocator in
this set publishes its own state as a product surface** — occupancy,
peaks, hit rates — because memory policy that cannot be observed cannot
be improved, only guessed at.

**Sleep/wake: the allocator as a good citizen (vLLM).** vLLM's device
allocator (`vllm/device_allocator/`) supports sleep/wake: weights can be
offloaded to CPU and GPU memory released, then restored — enabling one
GPU to time-share serving with training or other work without a process
restart. Strata's VRAM elasticity (§5) is the single-user cousin:
512 MiB segments returned between requests so other GPU programs can
run. Both are allocator features with a product consequence — the engine
stops being a memory squatter — and both are only possible because the
allocators in question *own* their memory completely enough to give it
back in known units (blocks, segments) rather than as a heap of
untracked allocations. An engine that cannot enumerate its allocations
cannot release them; enumerability, designed in from the start (pools,
classes, segments), is what these features are built on.

## 12. Deepening: alignment as allocator policy

A small constant recurs across all three trees: **256 bytes**. ninfer
aligns arena allocations, pool records, KV planes and expert placements
to 256 by default; Strata's expert placements are 256-byte aligned and
its `.strata` sections page-aligned; vLLM's block layouts are chosen for
kernel stride preferences at pool allocation time. Alignment is
allocator policy, not kernel trivia: it is what makes allocations
TMA-/DMA-friendly, cacheline-clean, and vector-load-safe *by
construction*, so no kernel ever pays an alignment branch or a
misaligned-access penalty. The figure itself is hardware folklore made
uniform — the largest vector/TMA transaction granularity the targets
use — and the transferable point is the uniformity: one alignment
constant, applied at the allocator, inherited by every consumer. An
engine that lets each subsystem choose its own alignment will spend
kernel effort re-solving boundary cases forever.
