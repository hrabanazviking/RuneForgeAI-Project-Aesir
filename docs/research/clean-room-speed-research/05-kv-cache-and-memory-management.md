# 05 — KV Cache and Memory Management Across the Three Engines

*Cross-cutting volume. Sources: ninfer at `dc60e8e9…`, Strata at
`7db50583…`, vLLM at `974bded8…` (full hashes in volume 00).*

## 1. Why KV is the central resource

The KV cache is the only major structure in an inference engine that
grows with *conversation length × concurrency*, and it competes for the
same memory as the weights themselves. Every design decision in this
volume is a way of answering four questions: How is KV laid out? How is
it allocated? How is it reused across requests? And what happens when
there is not enough of it? The three engines answer all four differently,
and the pattern of their answers is the pattern of their whole designs:
ninfer pools everything into one startup-sized byte pool with records;
Strata tiers everything across VRAM, pinned RAM, and disk with elastic
boundaries; vLLM pages everything into blocks behind a manager hierarchy.

## 2. Paged KV: three flavours of paging

**vLLM — blocks and block tables (the original PagedAttention).** KV is
split into fixed-size blocks; each request owns a block table translating
logical token positions to physical blocks (`vllm/v1/core/block_pool.py ::
BlockPool`, `kv_cache_manager.py :: KVCacheManager`). Blocks are allocated
on demand, freed blocks return to a shared pool instantly, and the
physical tensor layout is decided once at startup
(`vllm/v1/kv_cache_layout.py`, `resolve_kv_cache_layout`) in the form the
chosen attention backend's kernels prefer. Waste is bounded by the last
partially-filled block per request. Paging here is the *enabling*
abstraction for everything else vLLM does with KV: prefix sharing,
hybrid groups, offload, and disaggregated transfer all speak block table.

**ninfer — pages as records in a pool.** A page holds 64 tokens
(`kPagedKVPageSize = 64` in `src/core/paged_kv_geometry.h`) and is a
*record* in the context pool (§4), containing several *planes* (K, V, and
optional K-scale/V-scale planes) that are "dense in [feature, row, head]
order on Device and Host alike" with 256-byte alignment. Pages are
addressed through an I64 byte-offset table shared by all planes of a
layer; attention kernels take the table row per batch lane
(`kv_table_rows`) and resolve pages on-device — there is no host-side
block-table walk per step. `tokens_per_row` exposes sub-row granularity
so compressed/pooled planes (scale planes, KPool entries) share the page
machinery with a coarser ratio instead of needing a second allocator.
The same-layout-on-host-and-device choice is deliberate: host-tier context
storage becomes a plain copy, not a transcode.

**Strata — cells and page tables.** KV lives in per-layer pools addressed
through a page table (`page_table` + `step` index arrays in every KV
kernel signature, e.g. `kv_append_q4_step`). The unit is the *cell* — one
token × one layer — and kernels never assume contiguity of a sequence's
cells, which is what enables prefix sharing, streaming residency (§6),
and elastic growth (§7). Hy4 and Inkling carry their own KV variants
(`hy4flash_gguf/kv_cache.hpp`, `docs/INKLING_KV.md`) inside the same
philosophy.

The three pagings differ in *granularity of management*: vLLM manages
blocks as the unit of sharing and eviction; ninfer manages records as the
unit of a generational allocator shared with non-KV state; Strata manages
cells/pools as the unit of a tiered residency system. All three agree on
the foundational move: **never require a request's KV to be contiguous.**

## 3. The ring alternative: cyclic KV for window layers

Paging has costs — indirection, append scatter, bookkeeping — that are
wasted on layers whose architecture guarantees a bounded horizon.
ninfer's cyclic KV (`src/core/cyclic_kv_cache.h`, `plan_cyclic_kv_cache()`)
is the cleanest statement of the alternative: "absolute position p
resides at p % capacity", one dense `[D, capacity, H]` field per layer
(plus optional `[D/128, capacity, H]` UE8M0 scale fields for FP8 storage),
built inside a `StateImage`. A ring needs no page table and no eviction
logic; the write position is arithmetic. vLLM reaches the same economy
from the other side: its sliding-window single-type manager allocates a
bounded, rolling block set, so window layers stop growing — paging
machinery, but with a capped footprint and permission to drop blocks that
fall out of the window. Strata's window machinery on Metal binds session
cells directly (`window.cpp` `bind_session`: "kq/vq cells×512 B, scales
cells×16 B, pooled rows×512 B"). The lesson for any engine with window
layers: the cheapest page table is the one the layer's semantics let you
delete.

## 4. One pool for all continuation state (ninfer's context pool)

ninfer's context pool (`src/core/context_pool.h/.cpp`, 1,290 lines) is the
most ambitious allocator design in the three trees, because it refuses to
allocate KV separately at all. At startup the engine sizes **one byte
pool per rank** (whatever budget remains after weights and execution
resources are planned, minus the 512 MiB default headroom). Everything
that lets a request continue — paged KV records, cyclic KV records,
GDN/KDA recurrent state, QSA tail state — is carved from this pool as
*records*.

The pool is a **record-class allocator**: `RecordSpec` /
`RecordClassGeometry` group allocations into classes by (bytes,
alignment); each class packs records into blocks with a fixed stride and
`records_per_block` (`describe_context_pool()` plans the geometry from
the model's record specs). Handles are generational — `AllocationId` is
(pool_id, index, **generation**) — so a stale reference to a recycled
record is detectable rather than silently aliasing a new tenant.
`RecordBinding` carries a `binding_epoch`; `RecordMove` describes
relocations. The pool supports maintenance/compaction: `PoolAssessment`
reports `Ready`, `NeedsMaintenance`, `WaitingForRetirement`,
`InsufficientCapacity`, or `MaintenanceInProgress`, with
`move_bytes`/`move_count` estimates and a `reclaim_bytes` bound ("whole-
block excess after class packing; bounds reclaim ranking, not
admission"). Admission consults the assessment *before* committing — a
request is admitted only when the pool can hold its trajectory, or can be
made to hold it by maintenance/reclaim. Records have lifecycles beyond
live/free: `reserved`, `pending_retirement`, and `future` records are
accounted separately in `ContextPoolOccupancy`; pending-retirement lets
asynchronous GPU consumers finish reading state the host has already
logically freed — retirement is deferred until the stream retires it,
never freed under an in-flight kernel.

The payoffs compound: one fragmentation problem instead of many; zero
device allocation in the hot loop; a hybrid model's memory mix that
adapts to the actual request mix instead of being statically partitioned;
and generational handles that make CUDA graph patching safe — a graph
node parameterised by a record offset can be re-pointed after maintenance
moves the record (volume 09). Volume 11 returns to this design as an
allocator pattern in its own right.

## 5. Prefix caching: three designs for the same prize

Prefix reuse is worth more than any single kernel optimisation in this
set: a hit removes *all* prefill compute and KV writes for the shared
prefix. The three engines build it three ways.

**vLLM — hashed blocks.** Each full block's content is identified by a
hash chained from the previous block's hash and the block's token ids
(plus extra keys such as LoRA identity or multimodal hashes;
`kv_cache_utils.py :: BlockHash`, `get_request_block_hasher`). Chaining
makes sharing correct by construction: two requests share a block only
if their entire prefixes match. On arrival the manager walks the
request's blocks, touches the longest matching prefix (refcount++, LRU
refresh), and schedules the request with `num_computed_tokens` advanced
past the hit. Eviction is LRU over unreferenced cached blocks only; an
evicted block's hash mapping is removed. Hit-length alignment
(`resolve_cache_hit_alignment_tokens`) rounds the reusable prefix to
legal boundaries for partial blocks and per-kind constraints. Sharing is
by refcount — no bytes are ever copied to share a prefix.

**ninfer — exact semantic prefixes with continuation state.**
`PrefixIndex` (`src/runtime/engine/context_cache/prefix_index.h`) maps a
`PrefixId` to retained entries; its comment is explicit: "Runtime indexes
cache visibility. Native owns exact semantic prefix matching and
lifetime." Matching is over the actual token/multimodal prefix identity
computed during `prepare` — a hit is bit-exact continuation. The decisive
difference from vLLM: a retained prefix keeps *everything* needed to
continue — KV pages **and** the recurrent/linear-attention state image at
the frontier, QSA tail state, and positions — because for hybrid models
the GDN state at token N cannot be reconstructed from KV alone. The
index tracks per-prefix statistics distinguishing *shared* prefixes
(multiple requests) from *continuation* prefixes (one request resumed),
and the resource manager combines these with per-prefix costs
(`context_cost.*`) and a recovery-cost graph (`recovery_cost.h`, with
`recovery_precedes` ordering) to decide what is worth keeping, what to
reclaim first, and whether restoring a paused request beats replaying it.
Placement is scored (`placement_policy.h`: "prefer local prefixes, then
lighter loads") for the two-Spark case; on RTX 5090 retained context can
spill to pinned host memory, on Spark it stays in unified device memory.

**Strata — conversation checkpoints.** Strata's unit is the *conversation*,
not the request stream. A hit requires exact token-prefix equality plus
image identity plus steering mode (`conversation_cache.hpp`).
Checkpoints (`ConversationCheckpoint`) snapshot KV as byte prefixes of
the cell-major pools **plus** GDN recurrent state, PLE history, QSA
indexer tails and block positions — the same "state, not just KV"
principle as ninfer, arrived at independently. Segment pools
(`conversation_segment_pool.hpp`) share unchanged message-boundary
segments across branches (`docs/MESSAGE_BOUNDARY_CACHE.md`); periodic
checkpoints *inside* long prompts (`prompt_checkpoint_grid.hpp`) let an
interrupted 200K prompt resume mid-prefill; spill to disk
(`conversation_spill.hpp`) parks cold conversations; a shared-prefix pin
(`pin=N`) makes a checkpoint unevictable for fan-out queries; eviction is
LRU over parked conversations with pinned exemptions (`window_evict.hpp`,
`park_pool_policy.hpp`).

The comparison teaches one sharp lesson: **for hybrid models, prefix
caching is a state-checkpointing system that happens to include KV, not a
KV system.** Two of the three engines learned this independently; the
third (vLLM) handles it by giving state-space layers their own manager
kind inside the block framework (§8).
## 6. Quantised KV and offload tiers

Quantised KV is covered as a format question in volume 06; here it is a
*memory* question. The storage formats on offer: ninfer's `KvCacheStorage`
(BF16, FP8-E4M3FN group-128 with UE8M0 scales, INT8, NVFP4, K8V4 — scale
planes living inside the same page records); Strata's INT8 (1,056 B/cell),
Hadamard-rotated Q4_0 (576 B/cell), K8V4, and FP8; vLLM's FP8 KV
(`quantization/kv_cache.py`, per-layer scales) plus the experimental
TurboQuant line. In every engine the arithmetic is the same: halving KV
bytes doubles the tokens a fixed pool holds, and at long context — where
attention is bandwidth-bound — it also roughly halves attention's read
time. The costs are also shared: an append-side codec (quantise, and for
rotated formats rotate, at write) and in-kernel dequantisation at read.
All three engines pay both inside fused kernels (volume 04 §3), so the
codec never becomes a separate pass over the cache.

**Offload tiers** extend the same logic across the memory hierarchy.
Strata's KV streaming is the most developed single-user version: the full
KV lives in a pinned host copy (`KvHostPools`); only blocks attention is
about to read are VRAM-resident (`--kv-resident N`, default 32768);
append kernels write through to the host copy and to VRAM only if the
block is resident. Cost ≈13.7 KB of pinned RAM per context token (1.7 GB
at 128K); benefit: VRAM that would hold cold KV holds thousands more
experts. vLLM's offload is a serving-scale version: `vllm/v1/kv_offload/`
(tiered CPU/filesystem design with `async_lookup.py` so lookups never
stall scheduling) and `vllm/v1/simple_kv_offload/` (pinned host buffers,
`copy_backend.py`, `disk_backend.py`) demote evicted prefix blocks to CPU
RAM or disk instead of dropping them, extending effective prefix-cache
capacity by an order of magnitude at PCIe/NVMe latency instead of
recompute cost. ninfer's version is placement-scored retention: retained
context spills to pinned host memory on RTX 5090 under the
placement/reclaim policies of §5. And vLLM's KV *transfer*
(`vllm/distributed/kv_transfer/`, volume 10) is offload's logical
extension — the "tier" is another engine.

## 7. Elastic growth and the KV/expert boundary

Fixed partitions waste memory in both directions: reserve too much KV and
expert capacity starves; too little and long contexts fail. Two engines
make the boundary *move*. Strata's `--kv-grow` lets the KV pool take VRAM
only for cells actually reached while the expert cache holds the rest and
gives slots back as the context grows (`kv_grow_rules.hpp`); on HIP it is
implemented over VMM — reserve address space, commit pages on growth
(`vmm.hpp`/`vmm.cpp`) — and the HEAD-adjacent race fix ("the elastic K/V
maps a pool's chunks before it zeroes any of them", `pool_grow`) shows
the subtlety: growth must publish mappings before initialisation touches
them. Strata's `--vram-elastic` generalises the idea to the whole expert
cache in 512 MiB segments, shrinkable between requests via
`POST /v1/vram` so the engine can coexist with other GPU programs. ninfer
reaches elasticity differently: because KV, recurrent state and
speculative state share one pool with an assessment-driven admission and
maintenance/compaction machinery (§4), the *mix* is elastic even though
the pool's total size is fixed at startup. vLLM fixes the split at
startup by profiling (§9) but makes the *contents* elastic: blocks flow
between free, live, cached, and offloaded states continuously. The three
positions — elastic boundary, elastic mix, elastic contents — are
complementary, and a mature engine arguably wants all three.

## 8. Hybrid and recurrent state management

Hybrid models break the assumption that "state" means "KV". The three
engines' answers: **ninfer** unifies — GDN/KDA recurrent state, cyclic KV,
paged KV and QSA tails are all records in one pool, addressed through
`StateFieldView` / record byte offsets in the same state-image layout
used for checkpoint/restore, so prefix retention, pause/resume and
graph patching cover recurrent layers with no extra machinery; GDN
replay records additionally make recurrent state *reconstructible* by
folding transitions (volume 08's sibling technique, detailed in volume
01 §11). **vLLM** categorises — KV cache *groups* by spec
(`kv_cache_interface.py`), per-kind managers behind a coordinator
(`FullAttentionManager`, `MambaManager`, sliding-window and
chunked-local managers in `single_type_kv_cache_manager.py`), memory
divided between groups at planning time in proportion to per-token
footprint, allocation across groups atomic from the scheduler's point of
view. A Mamba manager treats state as a fixed-size object; a window
manager may drop out-of-window blocks; the coordinator reconciles cache
hits across groups. **Strata** checkpoints — recurrent state is bytes in
the conversation checkpoint (§5), GDN decode is a fixed-size state update
in a megakernel, and prefill reconstructs state with the chunked WY scan.
Unify, categorise, checkpoint: the same problem at three binding times
again.

## 9. Startup sizing: profiling vs planning vs budgeting

How much memory the KV system gets is decided before the first token, by
three different methods. **vLLM profiles**: the worker loads the model,
runs a profiling pass to measure peak activation/workspace memory, and
computes the KV budget from `gpu_memory_utilization` minus a watermark
reserve (`gpu_worker.py`, `startup_plan.py`, `kv_cache_planning.py`).
Profiling measures the truth for arbitrary models — necessary when the
engine cannot know a model's activation footprint in advance. **ninfer
plans**: startup computes the full budget arithmetically in order —
weights per rank slice, execution resources (workspaces sized by the
ops' `*_workspace_capacity_bytes()` contracts, graph storage,
communication buffers), then the context pool takes what remains
(`startup_memory.*`, `context_capacity.*`) — and refuses impossible
configurations at startup. Planning is exact because the model list is
closed and every op declares its workspace. **Strata budgets by rule**:
`device_free_bytes()` sizes the expert cache from free VRAM after dense
weights, KV plan and reserves, with unified-memory systems using
MemAvailable − 6 GiB headroom instead of `cudaMemGetInfo` (which ignores
the page cache there) and policy headers (`pin_budget.hpp`,
`low_vram_rules.hpp`) encoding the measured reserves. All three converge
on the same invariant, which volume 11 generalises: **after startup, the
hot loop allocates nothing.** vLLM preallocates the block pool; ninfer
preallocates pool + arenas; Strata preallocates arenas, workspaces and
pools. Allocator behaviour in the hot loop is treated by all three as a
bug class, not a cost.

## 10. Pressure behaviour, compared

When memory runs out mid-service, the engines' personalities show.
**ninfer**: stop admitting → reclaim cached prefixes by ranking → pool
maintenance/compaction → pause active requests (cheapest-to-restore
first, by the recovery-cost model) and resume by restore-or-replay.
Nothing is dropped; pause is exact because state already lives in
records. **vLLM**: preempt the lowest-priority running request, free its
blocks, return it to the waiting queue to be **recomputed** — no swap
path in the worker at all; offload tiers catch evicted *prefix* blocks
but running requests are never swapped. **Strata**: shed load at the
tier boundaries — KV grows into expert slots, experts fall back to CPU or
file tiers, conversations spill to disk, and in the limit the engine
unloads — because for a single-user desktop engine, degrading along the
memory hierarchy *is* the pressure strategy, and there is no second
request whose fairness must be protected. Volume 07 takes up the
scheduling side of these choices.

## 11. Summary table

| Question | ninfer | Strata | vLLM |
|---|---|---|---|
| Layout | 64-token pages, planes, I64 offset table | Cells, page tables, per-family pools | Blocks, block tables, startup layout |
| Allocator | One record-class byte pool for all state | Tiered pools + VMM elastic growth | Preallocated block pool |
| Prefix reuse | Exact semantic + full continuation state | Conversation checkpoints incl. all state | Chained block hashes, refcount sharing |
| Quantised KV | BF16/FP8/INT8/NVFP4/K8V4 in-page | INT8/Q4-Hadamard/K8V4/FP8 | FP8 (+ TurboQuant experiments) |
| Offload | Pinned-host spill, placement-scored | KV streaming to pinned host copy | Tiered CPU/FS offload, async lookup |
| Window layers | Cyclic ring cache | Window cell machinery | Rolling bounded block set |
| Recurrent state | Pool records + replay folding | Checkpoint bytes | Mamba manager kind in KV groups |
| Sizing | Arithmetic planning, refuse at startup | Rule-based budgets from free VRAM | Profiled, `gpu_memory_utilization` + watermark |
| Pressure | Reclaim → maintain → pause/restore-or-replay | Degrade along tiers | Preempt + recompute |

## 12. Deepening: append/materialise ops and the host-tier copy

Two ninfer op families deserve explicit notice because they are where
its KV design meets the kernels. The **append** family
(`include/ninfer/ops/kv_cache_append.h`, `src/ops/kv_cache/append/`,
`kernels/write/`) is where the persistent codec is applied: incoming
BF16 K/V rows are quantised into the cache's storage format (per-group
scales computed and written to the scale planes), rotated where the
format requires it, and scattered into pages via the offset table. The
**materialise** family (`include/ninfer/ops/context_kv_materialize.h`,
`src/ops/kv_cache/context_materialize/`) handles the inverse direction —
gathering a retained context's pages into the dense layout a
restore/replay or a different kernel profile needs — as a bulk device
operation rather than per-page host copies. The pair illustrates a
general rule for paged systems: *the layout conversions a paging scheme
makes necessary must themselves be bulk device ops*, or the paging tax
reappears at every restore boundary. Strata's host-tier design makes the
complementary point: because its KV layout is identical in the host copy
and in VRAM (the same choice ninfer makes for its planes — "dense in
[feature, row, head] order on Device and Host alike"), promotion and
demotion between tiers are copies, never transcodes. Layout equality
across tiers is a decision made once, in the geometry headers, that pays
at every tier crossing for the life of the engine.
