# 07 — Scheduling and Continuous Batching Across the Three Engines

*Cross-cutting volume. Sources: ninfer at `dc60e8e9…`, Strata at
`7db50583…`, vLLM at `974bded8…` (full hashes in volume 00).*

## 1. What a scheduler is actually deciding

Strip away the APIs and every inference scheduler answers the same
question once per step: *which tokens get computed now, under simultaneous
budgets of compute, memory, and latency?* The budgets differ in kind.
Compute is per-step (tokens per forward pass). Memory is cumulative (KV
and state for everything resident). Latency is per-request and
asymmetric: a delayed decode token is user-visible stutter, while a
delayed prefill token is merely a slower time-to-first-token. The three
engines' schedulers are three different crystallisations of this
question — a token-budget scheduler serving many tenants (vLLM), a lane
scheduler serving a planned resident set (ninfer), and a serial window
loop serving one user (Strata) — and comparing them is the fastest way to
see that "continuous batching" is not one technique but a family of
answers to it.

## 2. vLLM: the token-budget scheduler

`vllm/v1/core/sched/scheduler.py :: Scheduler` re-forms the batch at
every token step. Each step starts with budgets — `max_num_batched_tokens`,
`max_num_seqs`, per-request caps — and walks **running requests first**
(decode must never starve), granting each its needed tokens, then spends
the *remaining* budget on waiting requests' prefills. Running requests
are communicated to the worker as *cached deltas* (`CachedRequestData` —
only what changed), new requests in full (`NewRequestData`), inside the
typed `SchedulerOutput` contract. Scheduling is a joint allocation: the
scheduler's constructor receives the KVCacheManager, the
StructuredOutputManager, the multimodal registry and budget, encoder
cache managers, KV-connector factories, and encoder-transfer connectors,
so a step is never emitted that the worker cannot execute — token budget,
KV blocks, encoder cache, grammar state, and transfer state are allocated
in one pass. Queueing is policy-pluggable (`request_queue.py`:
`RequestQueue`, `SchedulingPolicy`, FCFS by default); a
`WaitingPrefillEstimator` lets admission weigh queueing delay;
`PrefillHold` and `PPMicrobatchCap` coordinate data-parallel prefill
balancing and pipeline-parallel microbatch caps. Structured output is
scheduler-driven: grammar compilation happens ahead for waiting requests
off the critical path, and a request whose grammar is not compiled can be
held without blocking unconstrained requests. Speculative decoding is
scheduler-accounted: draft tokens inflate a request's grant, and
accept/reject outcomes adjust `num_computed_tokens`.

**Chunked prefill** is the budget system's natural consequence: a
32k-token prompt is admitted for a slice of the budget per step (the
chunk size derives from `max_num_batched_tokens`) across many steps,
interleaved with decodes. The GPU sees a steady, well-shaped workload
instead of alternating prefill spikes and decode trickles; long-prompt
latency stops poisoning short-request latency. Prefix-cache hits shrink
the remaining prefill before chunking begins, and the KV manager
allocates blocks incrementally as chunks advance.

**Preemption is recompute.** When KV blocks run out mid-decode, the
lowest-priority running request is preempted: blocks freed, request back
to the waiting queue, recomputed later. The reasoning is recorded in the
design: with prefix caching and fast prefill, recomputation is typically
cheaper than swapping gigabytes to CPU and back, and the worker stays
free of a swap code path. Preemption is whole-request and allocation is
all-or-nothing per decision, so the scheduler can always make progress
with at least one request — no partial-allocation deadlock.

**Async scheduling** removes the scheduler itself from the critical path:
`sched/async_scheduler.py` plus the EngineCore busy loop schedule step
*N+1* while the GPU executes step *N*, speculatively assuming the common
case (running requests continue), and process step *N−1*'s outputs in the
same overlap. At large batch sizes the Python scheduling cost is
milliseconds — hidden entirely behind GPU execution. Microbatching
(`ubatching.py`, `gpu/ubatch_utils.py`) extends the overlap inside the
step for pipeline/data-parallel setups.

## 3. ninfer: the lane scheduler

ninfer's scheduler (`src/runtime/engine/scheduler.h`) is deliberately
narrow: "Membership and fairness only. Native stores own every physical
reservation." It manages a fixed array of **lanes** — the resident set
whose capacity was planned at startup (volume 01 §4) — and builds three
kinds of membership per round from preallocated, per-round-cleared
vectors:

- **Decode membership** (`build_round_membership`): lanes whose request
  `is_decode_ready()`, not capture-pending, and eligible — each with a
  `RoundBudget` of remaining generated tokens. Recovery-pending requests
  are limited to exactly 1 token, so a recovering request cannot
  monopolise a round.
- **Control membership** (`build_control_membership`): lanes ready for
  control operations (admission-side work, speculative control, state
  transitions).
- **Prefill membership** (`build_prefill_membership`): lanes with pending
  prefill, each with a `PrefillGrant` — how many tokens of prefill this
  lane may run this round — and an `is_replay` flag distinguishing
  replay-prefill (restoring a paused request) from first prefill.

This is continuous batching in the strict sense — the batch is rebuilt
every round from whichever lanes are ready; requests join at admission
and leave at completion without waiting for batch boundaries — but the
resident set is *bounded by plan*, not by arrival pressure. Excess
requests queue at admission (`wait_for_admission()` makes the queueing
visible to callers) instead of overcommitting memory. Chunked prefill
uses `engine.prefill_chunk` (multiple of 128; 4096 default on
Qwen4/GLM/Inkling2/offload paths, 1024 elsewhere): the published Qwen4
long-prefill figure — 260,107 tokens, 37.14 s TTFT, 7,009.8 tok/s — is
~64 granted chunks interleaved with other lanes' decode rounds.

**Preemption is restore-or-replay, chosen by cost.** Under pool pressure
the order is: stop admitting → reclaim cached prefixes by ranking → run
pool maintenance if the assessment says `NeedsMaintenance` → pause active
requests, chosen by the recovery-cost model so the cheapest-to-restore
requests pause first. A paused request's state already lives in pool
records, so checkpointing is bookkeeping (plus possibly a
device→pinned-host copy); on resumption the manager chooses **restoration**
(copy state back) versus **replay** (re-prefill from retained tokens — or,
for hybrid models, fold GDN transition records, which is far cheaper than
either) by the recovery-cost model. Where vLLM has one preemption verb
(recompute), ninfer has three (reclaim, restore, replay) and a cost graph
(`recovery_cost.h`, `recovery_precedes` ordering) to choose among them.
The difference is affordable because ninfer's state is unified records
(volume 05 §4): restore and replay are both cheap enough to be worth
modelling. Fairness is structural — rounds iterate lanes in order,
budgets cap per-lane consumption per round, prefill grants bound how
much prefill can displace decode — and there are deliberately no priority
classes or SLA tiers.
## 4. Strata: the serial window loop — and the case against a scheduler

Strata has, by design, almost none of the above. Its primary regime is
one interactive conversation; the default serve loop is serial per
request with a published timing breakdown (`STRATA_DECODE_TIMING`: adapt
wait + verify + commit/emit + draft + adapt join + other). Its "batch" is
the **speculative verify window** (volume 08): up to `STRATA_VERIFY_MAX_T`
rows (8 CUDA default, 16 HIP, 64 Blackwell) verified in one pass, so the
amortisation that vLLM gets from many requests Strata gets from many
draft tokens of one request. On top of that, `--serve` adds **batch slots**
(`--batch N`): N independent sequences, each owning its session state,
windows formed per slot, per-slot sampling — on Metal, slots swap buffer
*contents* because cached dispatches point at fixed buffers — and **batch
groups** (`--batch-groups`): slots grouped so their rows form one wider
window (up to the compiled maximum; "four pipelined groups of 16 slots =
64 slots on a four-card split", `docs/BATCHING.md`), amortising
dense-layer cost across users.

Checked and absent: no priority queue, no preempt-and-recompute, no
chunked-prefill scheduler thread. Preemption exists only as **prefill
yielding** (`engine/src/program/prefill_yield.hpp` — a long prompt yields
between chunks to decode work) and request-level unload/load. Adaptation
(expert-cache swaps) is scheduled *between* windows, optionally on a
helper thread (`--adapt-async`), so cache maintenance never blocks a
token — the same "maintenance off the critical path" instinct as vLLM's
async grammar compilation, applied to a different subsystem. Strata's
position is a genuine design argument, not an omission: for a single-user
desktop engine the latency target is one user's token stream, continuous-
batching machinery taxes exactly that stream (metadata, bookkeeping,
fairness overhead per step), and the verify window already provides the
amortisation that matters. An engine builder should read this as a
boundary marker: below some concurrency, the best scheduler is a loop.

## 5. Prefill scheduling compared

All three engines chunk prefill, for three different stated reasons.
vLLM chunks to protect *other requests'* decode latency under a token
budget. ninfer chunks to protect *other lanes'* decode rounds under
prefill grants (and its chunks double as hybrid-recurrence state
boundaries — the chunked GDN form exists precisely so a 4,096-token chunk
has a well-defined state-in/state-out). Strata chunks to bound *memory
and streaming*: up to 8,192 tokens per chunk, with a host-memory planner
choosing chunk and ring sizes from page-cache size, drive class and PCIe
link (`STRATA_PREFILL_HOST_PLAN`), expert streaming overlapped with
attention, a CPU share of expert rows, preemptible chunks with mid-prompt
checkpoints (`prompt_checkpoint_grid.hpp`), and yielding to decode
between chunks. Chunk sizes — ~2,048 (vLLM budget-derived), 1,024/4,096
(ninfer, multiple of 128), up to 8,192 (Strata) — scale with how much
else shares the machine: the more tenants, the smaller the chunk.

## 6. Admission: where backpressure lives

Each engine places admission at a different layer, and the placement is
the backpressure story. vLLM admits into a waiting queue and lets the
scheduler's budgets decide; overload shows up as queueing delay, with
priority policies available. ninfer admits into lanes only when the
context-pool assessment says the trajectory is feasible — admission *is*
the memory check, performed before commitment, with startup having
already refused impossible capacities; overload shows up at
`wait_for_admission()`. Strata admits one conversation at a time into a
session, with lazy load / idle unload and `min_free_vram_mib` gating at
the product layer; overload shows up as a refused or unloaded model. The
pattern generalises: **the closer admission sits to the memory allocator,
the fewer mid-flight failures the system needs a preemption story for** —
and ninfer, whose admission consults the pool assessment directly, has
the most elaborate preemption story anyway, because its pressure valve
(pause) is cheap enough to be a normal operation rather than an emergency.

## 7. Overlap: hiding the scheduler itself

The most modern theme in this volume is schedulers hiding their own
cost. vLLM's async scheduling overlaps the *entire* scheduling pass with
GPU execution (schedule N+1 during N). ninfer achieves a similar end by
opposite means: scheduling is so cheap (preallocated membership vectors,
lane iteration, single-owner worker thread, device-resident batch
metadata) that there is little to hide — the worker thread *is* the
scheduler, and host work per round is pointer arithmetic and graph
parameter patching. Strata hides maintenance instead of scheduling:
adaptation, profile learning, and I/O prefetch run on helper threads
between windows, synchronised by events/futures at window boundaries
only. Three answers to "the CPU must not stall the GPU": overlap it
(vLLM), shrink it (ninfer), move it off the token path (Strata). An
engine that does none of the three will be CPU-bound at small batch no
matter how good its kernels are.

## 8. Comparison table

| Dimension | ninfer | Strata | vLLM |
|---|---|---|---|
| Unit of scheduling | Lane + round budgets/grants | Verify window; slots/groups in serve mode | Token budget per step |
| Batch formation | Rebuilt per round from ready lanes | Per window; per slot/group | Rebuilt per step (continuous) |
| Resident set | Startup-planned capacity | One conversation (slots optional) | Arrival-driven, budget-bounded |
| Prefill chunking | Grants; 1024/4096, ×128 | ≤8192, planner-sized, preemptible | Budget-derived chunks |
| Preemption | Reclaim → maintain → pause; restore-or-replay by cost model | Prefill yield; unload | Preempt + recompute |
| CPU/GPU overlap | Cheap single-owner worker; graph patching | Helper threads between windows | Async scheduling (N+1 during N) |
| Fairness | Lane order + budgets | N/A single-user (slots share windows) | FCFS default; priority policies plug in |
| Grammar/spec interplay | Masks inside sampling scan | Draft admission control | Scheduler-driven grammar compilation |

## 9. The tensions

Two tensions deserve plain statement. First, **fairness vs latency**: 
every fairness mechanism (budgets, grants, priorities) is per-step CPU
work and per-step constraint; Strata's refusal to pay it is rational at
concurrency 1 and untenable at concurrency 1,000, and the crossover is an
empirical property of a deployment, not a principle. Second, **preemption
philosophy follows state representation**: recompute is cheap when
prefill is fast and prefixes are cached (vLLM); restore is cheap when
state is records in a pool (ninfer); degradation is cheap when the engine
already tiers everything (Strata). Choosing a preemption policy before
choosing a state representation gets the causality backwards — the
representation decides which policies are affordable, and the policy
should be chosen after.

## 10. Deepening: control work, microbatches, and the recovery budget

**Control membership is a scheduling class of its own (ninfer).** Most
scheduler descriptions recognise two kinds of work — prefill and decode
— and smuggle everything else (admission transitions, speculative
control, state maintenance) into whichever is running. ninfer's third
membership kind (`build_control_membership`) makes control work a
first-class, separately budgeted citizen of the round. The consequence
is subtle but real: control operations cannot be starved by decode
pressure (they have their own membership pass), and they cannot ambush a
decode round either (they are bounded by the same round structure). Any
engine whose "miscellaneous" work — cache maintenance, checkpointing,
adaptation — runs inside its token loop will eventually discover a
latency spike with this shape; Strata solves the same problem by moving
adaptation *between* windows onto a helper thread, and vLLM by compiling
grammars ahead in the scheduler. Three mechanisms, one rule: **house-
keeping must have a scheduled home that is not the token path.**

**Microbatching: overlap inside the step (vLLM).** Async scheduling
overlaps steps; microbatching (`vllm/v1/worker/ubatching.py`,
`gpu/ubatch_utils.py`, and the pipeline cap `PPMicrobatchCap` in
`sched/pp_utils.py`) overlaps *within* a step for pipeline/data-parallel
deployments: a step is split into microbatches so communication for one
microbatch is in flight while compute for another proceeds. This is the
scheduler reaching below its own abstraction — the step is no longer
atomic — and it is only worth its complexity where inter-device
communication is a first-order cost. For single-device engines (ninfer's
single-device deployments, Strata, and Aesir's verified profiles) the
same overlap instinct is better spent at kernel level (PDL, streams,
CPU/GPU expert overlap) than at scheduler level.

**The recovery budget (ninfer).** A detail worth lifting out of the lane
scheduler: recovery-pending requests are limited to exactly **1 token**
per round. A request being restored or replayed back into the resident
set is, from the other lanes' perspective, a burst of catch-up work
waiting to happen; capping its per-round consumption converts that burst
into a bounded tax spread over rounds. It is a one-line policy with a
general shape — *any* re-entrant work (resumed requests, long-prefill
lanes, adaptation) should re-enter under a budget, or the system's
latency is hostage to its own recovery paths. vLLM's all-or-nothing
allocation is the complementary half of the same wisdom: re-entry is
budgeted (ninfer) or atomic (vLLM), but never unbounded.

## 11. Deepening: what the timing breakdowns teach

Both Strata and ninfer publish their step timing as structured data
rather than treating it as profiling exhaust — Strata's
`STRATA_DECODE_TIMING` splits a window into adapt wait, verify,
commit/emit, draft, adapt join and other; ninfer's measurement API
(`begin_measurement`/`end_measurement` as synchronous boundaries on the
execution thread) and observability snapshots do the same for rounds.
The scheduling lesson is that a scheduler's *own* cost centres —
waiting on adaptation, joining helper threads, building membership —
only become governable when they are named line items. vLLM's async
scheduling exists precisely because its breakdown showed Python
scheduling as a line item worth hiding. An engine adopting any
scheduler from this volume should adopt its breakdown too: budget the
scheduler's time in the same report that budgets the GPU's, or the
scheduler will quietly become the bottleneck it was built to remove.
