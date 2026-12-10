# 10 — Weight Loading and I/O Across the Three Engines

*Cross-cutting volume. Sources: ninfer at `dc60e8e9…`, Strata at
`7db50583…`, vLLM at `974bded8…` (full hashes in volume 00).*

## 1. Loading is a speed feature

Time-to-first-token starts at process launch, and for large models the
load can dwarf the first minutes of serving: a 70B model is ~140 GB in
FP16; Strata's Flash Next artifact set is 4 files / 101 GiB and GLM's is
6 files / 178 GiB in ninfer's packaging. All three engines treat loading
as an engineered pipeline — format design, reader design, transfer
discipline, and one-time transforms — rather than as `fopen` plus hope.
They disagree, instructively, on the most basic question: whether the
weight file should be memory-mapped at all.

## 2. Artifact formats: four answers

**`.ninfer` v3 — the self-contained deployment unit.** A single logical
file (optionally split into parts that sit beside the entry file)
containing everything: weights in final quantised encodings, model
configuration, tokenizer, chat template, and component resources (vision
tower, MTP/DFlash draft weights, PLE tables). Quantisation, calibration,
layout packing, CSF scale compression, and rank slicing are all
*conversion-time* decisions (`docs/weight-conversion.md`); v2 files
upgrade locally. Model cards record a manifest + hash per component (the
HEAD commit of the studied tree updates exactly such a manifest/hash for
Qwen4 MTP weights). The serving path never sees a source-format
checkpoint.

**`.strata` — the provable layout.** A sectioned file (6 sections)
holding dense weights, experts (`experts.bin` companion in some packs),
the profile, and an engram/PLE hash; 4 KiB-page alignment in v1.x files
up to 0.2.22, 16 KiB layout for newer Inkling packs. The layout header's
job is to *prove* which layout a file is — strict checks on section ids,
alignment, ranges, overlap — and refuse ambiguity rather than guess,
because alignment is what makes direct mmap/pinned registration of
sections possible. Beside it, GGUF is a first-class citizen (native
packs, multi-shard `gguf_split.hpp`, the vendored `strata-gguf-py`
HF→GGUF converter), and safetensors is read directly only where a family
ships it (Inkling, DFlash2). Family and per-tensor layout are detected
(`model_family.hpp`, `family_layout.hpp`) so one loader serves all packs.

**safetensors (vLLM's centre of gravity).** Tensors stored contiguously
with a small header — a format designed for exactly what vLLM's default
loader does with it: memory-map, slice tensors without a parse pass, and
copy through weight-processing hooks. Around it, vLLM's loader registry
(`model_loader/__init__.py`) resolves `load_format` (auto / safetensors /
pt / gguf / tensorizer / runai_streamer / sharded_state / …) so new fast
formats plug in without touching model code.

**GGUF (Aesir's and Strata's shared ground).** GGUF is the local-model
ecosystem's standard: self-describing, mmap-friendly, quantisation
formats (K-quants, I-quants) defined by the format itself. Strata reads
it natively; vLLM supports it as a checkpoint format; ninfer pointedly
does not use it — its bespoke artifact exists because GGUF cannot
express ninfer's per-matrix layout choices, embedded draft weights, and
component manifests in the form its loader wants. The format question is
never "which is best" but "which decisions does the format let you move
offline" — the subject of §5.

## 3. mmap vs pread vs io_uring: the reader disagreement

**ninfer refuses mmap.** Its `Reader` (`src/artifact/reader.h`) "owns the
cold directory and lazily opened files. Runtime views borrow
materialized storage, never this Reader. Encodings are interpreted only
for requested objects." Reads are `ReadSegment` lists (file index, file
offset, destination offset, bytes) so a multi-part artifact reads as one
logical stream. Underneath: **`pread`** into explicit destinations,
including a direct-IO mode — grep for `mmap` in `src/artifact` and
`src/core/io` returns no hits — because the design wants weights copied
into *owned, pinnable, registrable* buffers rather than faulted in.
Bulk reads go through an **io_uring read queue** (`src/core/io/read_queue.cpp`):
the ring is initialised once, files and destination buffers are
registered (`io_uring_register_files`, `io_uring_register_buffers`), and
fixed-buffer reads (`io_uring_prep_read_fixed`) are submitted in batches
— registration removes per-IO syscall overhead on the multi-gigabyte
load path, and batched submission overlaps reads across segments/files.
Laziness is real: optional components (vision, speculative heads,
scoring-only text loads — "Scoring loads Text only") cost nothing when
unused.

**Strata is mmap-first.** Experts are memory-mapped from `experts.bin` or
the GGUF shards *in place*; what happens next depends on the memory mode
(normal: copy all experts into pinned RAM; resident: copy only the
non-GPU ones; budget: copy the hottest N GiB of the missing ones; mapped:
compute from the mapping). The mmap is not naive: startup readahead
(`madvise`/`posix_fadvise` WILLNEED in 128 KiB steps over weights and MTP
files, `STRATA_READ_AHEAD`, `STRATA_FILL_AHEAD=256`) hides cold-drive
latency; the layouts are designed so tensor bytes can be consumed at
their file offsets (GPU uploads go straight from mapped/pinned source to
device); and the Linux cold-overlap path computes CPU experts *directly
from the page cache* when all three tensors' pages are resident, with no
staging copy at all. mmap here is a *tiering* tool: the file is the
coldest tier of the memory hierarchy, and the page cache is its cache.

**vLLM mmaps and streams.** The default loader memory-maps safetensors
shards (page-cache-assisted reads, slice without parsing); the RunAI
streamer loader (`RunaiModelStreamerLoader`) goes further —
multi-threaded, S3/direct-read aware streaming designed to saturate
storage bandwidth and overlap reads with GPU copies. `ShardedStateLoader`
loads per-rank sharded checkpoints so TP workers read only their own
shard; `TensorizerLoader` loads serialized tensor streams optimised for
fast deserialization including from remote storage;
`IpcWeightCacheLoader` serves weights from an inter-process shared cache
so a second engine on the same machine need not re-read disk at all.
Checked absence: **no fastsafetensors loader class** exists in
`vllm/model_executor/model_loader/` at this HEAD (full listing verified).

The disagreement is rational on both sides. mmap's costs — page-fault
latency in unpredictable places, no control over residency, buffers that
cannot be pinned or registered — are exactly what ninfer's startup-
planned, io_uring-registered design refuses. mmap's benefits — zero-copy
consumption at file offsets, the OS page cache as a free tier, compute
directly from the mapping — are exactly what Strata's tiered design is
built to harvest. vLLM, serving from datacentre storage, takes mmap for
the common path and streaming loaders where storage is remote. The
transferable rule: **choose the reader that matches your residency
model** — if loaded weights must land in owned, pinned, registered
buffers anyway, pread+io_uring avoids a copy through the page cache; if
the file itself is a serving tier, mmap is the tier's interface.
## 4. Load-time materialisation: pay every transform once

All three engines concentrate every weight transform at load:

- **ninfer's materializer** (`src/artifact/materializer.*`,
  `src/core/weight_bank.*`, `src/core/weight_view.*`) produces
  `WeightBank`s — laid-out, device-resident (or host-resident for offload
  banks) collections the programs bind against. `WeightView` handles
  submatrix views that "retain the original geometry and a logical row
  origin", so TP slicing and expert sub-ranges are views over one
  materialised bank, not copies. Rank slicing happens *during* loading:
  the complete artifact sits on each node and "rank-specific slicing
  happens during loading" — partitions are cut from the stored layout
  during materialisation, not pre-sharded into per-rank files. Where a
  stored encoding needs a device-side transform (CSF scale expansion,
  layout conversion), it happens once here, at load, on the GPU.
- **vLLM's weight-processing hooks** fuse, shard for TP, transpose, and
  repack for quantized kernels *as tensors arrive* (Marlin packing, FP8
  scale handling) — loading *is* the one-time transform stage, and peak
  memory during load is the sharded size, not the full model, because no
  post-load redistribution pass exists.
- **Strata's packs** are authored kernel-ready by its quant tooling, so
  its load-time transform is mostly *placement*: which tier each tensor
  lands in (device arena, pinned RAM copy, mapping), decided by the
  memory mode and the profile.

The shared invariant (also volume 06 §9): the serving path never detects,
transposes, interleaves, or re-quantises. An engine doing format
archaeology per token has misplaced an offline cost into the hot loop.

## 5. Pinned transfer discipline

Loaded bytes still have to cross PCIe/NVLink, and all three engines apply
the same discipline with local variations. **Pinned (page-locked) host
memory is the only host endpoint for hot transfers.** ninfer's
`CudaHostView` pairs a pinned host range with its address in the device's
mapping; its `CudaCopyBatch` accumulates bounded copies, coalesces
adjacent source/destination runs before submission, and `try_append`
returns false on capacity or an *ordering dependency* — forcing the
caller to submit and start a new batch rather than silently serialising.
Row copies are first-class (`copy_rows_async`, `copy_host_2d_async` with
explicit pitches) because the real workloads are row-shaped: KV/state
record moves, expert rows, PLE gathers — a pitched 2D copy replaces
hundreds of per-row calls. Strata budgets pinning itself
(`pin_budget.hpp`, `pinned_ring.hpp` — a ring of staging buffers reused
for PCIe transfers) with reserves kept for the driver (Windows:
640→160 MiB ladder) and a named failure (`[pinned-memory-exhausted]`)
instead of an OOM crash; large pages are used where the OS grants them.
vLLM keeps per-step inputs (token ids, positions) in preallocated pinned
buffers copied asynchronously on the compute stream's schedule, so input
upload never serialises against kernel execution — and its persistent
input batch reduces most per-step "transfer" to a small in-place update.
Synchronisation avoidance is contractual everywhere: ninfer documents
ordering as the caller's, "through the stream or an event", with the
synchronous overload the exception; Strata joins streams with events only
at layer boundaries; vLLM's frontend↔EngineCore traffic avoids the GPU
path entirely (ZeroMQ + `msgspec`, binary framing instead of HTTP/JSON
near the hot path).

## 6. The file as a serving tier: lazy and demand-driven reading

Two designs in the set read weights *during* serving, deliberately.
Strata's file tier (volume 02 §7) demand-pages experts from the mapping
with I/O prefetch threads doing whole-blob `pread`s, router lookahead
(`STRATA_IO_PREFETCH`, usefulness judged every 16 windows), sequential
readahead, and the zero-copy page-cache compute path — project-measured
as cutting follow-up turns from ~65 s to ~25 s in the fault-bound regime.
Its PLE n-gram table is the extreme case: 28.8 GB that is *never* loaded,
read as a few 90-byte rows per token through the page cache from the
mmap'd shard. ninfer's PLE placement axis (`PlePlacement {Auto, Host,
Disk}`, with `src/models/qwen4/ple/disk/`) makes the same trade for the
same structure: large, sparsely touched, latency-tolerant tables belong
on disk behind the page cache, gathered by rows. The principle: **a
structure's load decision should follow its access pattern, not its
file** — dense weights are read every token and must be resident; sparse
tables are read a few rows at a time and should be demand-paged; and the
boundary between the two is a placement decision the engine should expose
per structure, as both engines do for PLE.

## 7. Disaggregated transfer: when the "load" is another engine's KV

vLLM's KV connector (`vllm/distributed/kv_transfer/kv_connector/v1/` —
`KVConnectorBase_V1`, `KVConnectorRole`, `KVConnectorFactory`) generalises
loading into a runtime transfer: a prefill instance computes KV for a
prompt and ships the blocks to a decode instance, which starts
generating without recomputing prefill. Backends include NIXL-based
transfer and a distributed KV store (`mooncake_store.py`); `ec_transfer/`
does the same for multimodal encoder outputs; `kv_checksum/` guards
transferred blocks' integrity; the scheduler is connector-aware and
tracks connector block state in `SchedulerOutput`. ninfer's distributed
layer makes the analogous choice for *collectives*: a native RDMA
backend (libibverbs, `collective.cu`) preferred over NCCL at two nodes,
because a hand-rolled collective tuned to the exact message pattern
beats a general library's launch and protocol overhead; Strata's mgpu
layer chooses transport per link by measurement (P2P vs staged-by-host,
`transport_choice.cpp`, with PCIe link widths probed, not assumed). The
shared lesson: transfer paths deserve the same measurement-driven,
per-link engineering as kernels — the default library choice is a
starting point, not an answer.

## 8. Startup planning as part of I/O

Loading ends with a budget, and all three engines close the loop before
the first token: ninfer computes the full memory budget in order
(weights per rank slice → execution resources → context pool takes the
remainder under `auto`, 512 MiB headroom preserved) and validates the
artifact's framing/directory and required resources *before* allocating,
reporting in the `StartupReport`; vLLM profiles peak activation memory
with real or dummy weights and derives KV block counts from
`gpu_memory_utilization` minus watermark; Strata's planner binary
(`strata-device`) probes hardware and prints FITS/does-not-fit verdicts
before the engine commits. Downloads and integrity are part of the same
discipline in Strata's product layer: SHA-256-verified, 16-connection,
resumable downloads. The pattern to carry away: **a load that cannot
report what it will cost is not finished** — every engine here can state,
before serving, exactly what its load bought and what remains.

## 9. Summary table

| Dimension | ninfer | Strata | vLLM |
|---|---|---|---|
| Primary format | `.ninfer` v3 bespoke, all-in-one | `.strata` sections + GGUF native | safetensors + loader registry |
| Reader | pread + io_uring registered buffers; **no mmap** | mmap-first; readahead; page-cache compute | mmap default; RunAI streaming; sharded/tensorizer |
| Laziness | Lazy directory; encodings read only when requested | Memory modes decide copy vs map | Shard-during-load; IPC weight cache |
| Transforms | Materializer → WeightBanks; views not copies | Pack-time; placement at load | Weight hooks during load (pack/shard/repack) |
| Rank slicing | During materialisation from full artifact | Per-pack/per-mode | Sharded-state loader or hooks during load |
| Pinned discipline | Copy batches, coalescing, pitched row copies | Pin budget + staging ring + reserves | Preallocated pinned input buffers, async H2D |
| Demand reading | Disk PLE placement | File tier + PLE table never loaded | KV transfer (disaggregated) |
| Integrity/planning | Manifest+hash per component; StartupReport | SHA-256 downloads; FITS verdicts | Weight checksum; profiled sizing |

## 10. Deepening: reload, verification, and the second-engine problem

**In-place weight reloading (vLLM).** The `reload/` subpackage of
vLLM's loader system, together with `vllm/distributed/weight_transfer/`,
supports updating weights *without restarting the engine* — built for
RL training loops, where a trainer produces new weights and the serving
engine must adopt them with minimal downtime. The mechanism matters
beyond RL: it proves the loader is a *runtime subsystem* with a
well-defined weight-swap boundary, not a startup-only script. Neither
ninfer nor Strata carries an equivalent in the studied trees (their
loaders are startup/materialisation systems; Strata's product layer
offers lazy load / idle unload at process granularity instead). For a
single-user engine, process-level reload is usually sufficient; for a
serving fleet, in-place reload is the difference between a weight update
and an outage.

**Integrity as part of the load path.** All three ecosystems verify
what they load, at different layers: ninfer's model cards carry a
manifest + hash per component (and the studied HEAD is itself a commit
updating an MTP weights manifest and hash — speculative weights are
versioned artefacts, not afterthoughts); Strata's downloads are
SHA-256-verified, 16-connection and resumable, and its `.strata` layout
header *proves* a file's layout before a single tensor is trusted;
vLLM carries `weight_checksum.py` among its loader utilities. The
pattern worth copying is Strata's layout proof: structural validation
(section ids, alignment, ranges, overlap) that *refuses ambiguity*
before any bytes are interpreted — most loader bugs and several loader
security issues live in the gap between "parse" and "prove".

**The second-engine problem (vLLM's IPC cache).** `IpcWeightCacheLoader`
deserves a second look as an I/O design: on a machine running two
engines (evaluation beside production, or a restart overlap), the second
engine need not re-read disk at all — weights come from an inter-process
shared cache. Combined with the sharded-state loader (each rank reads
only its shard) and the tensorizer loader (streams built for fast
deserialisation from remote storage), vLLM's registry covers the three
places weights can come from — disk, network, and a sibling process —
behind one interface. ninfer's answer to the same space is narrower and
deeper: one artifact, read by registered batched preads, sliced during
materialisation. The choice mirrors the engines' worlds: a fleet wants
sources; a single machine wants one source read perfectly.
