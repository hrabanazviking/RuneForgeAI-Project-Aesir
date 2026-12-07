# F16-126 — NUMA / affinity check (Phase 7)

**Date:** 2026-12-07. **Machine:** purpleraider (ROG Flow Z13, gfx1151,
AMD Ryzen AI MAX+ 395). **Base:** Ugla main @
`0ba6109c7d526dffb07d64504549723e9357bb57`. **Evidence:**
`~/src/gufo-f16-bench/numa126/` on purpleraider (`topology.txt`,
`measure.py`, `placement.json`, `serve.log`, `ab.py`, `ab.json`).
Measurement binary: the F16-125 build of this same base
(sha256 prefix `657b3d5262721183`); this slice changes no engine code,
so the measured binary is byte-identical in every engine path.

## Verdict — CONFIRMED NON-ISSUE. No change made.

CPU-side thread placement of the serve's CPU stages is already good
on this machine, and forcing affinity buys nothing measurable:

- tg128 pinned-to-one-L3 vs unpinned: **1.0005x** (medians 21.77 vs
  21.76 tok/s, 4 alternating reps each after a discarded warm-up).
- pp128 pinned vs unpinned: **0.992x** (medians 1134.9 vs 1143.9
  tok/s) — pinning is, if anything, a hair *worse* on prefill.
- The one hot host thread under serve load settles inside a single
  L3 domain on its own (below). No adjustment is warranted; adding
  affinity calls would add a platform assumption for zero gain.

## Topology (proven, not assumed)

`lscpu` / `numactl --hardware` / `/sys/devices/system/node`
(`topology.txt`): **1 NUMA node** (node0, CPUs 0-31, 124,410 MB,
distance 10 to itself), 1 socket, 16 cores x 2 SMT threads.
There is no second node, so no cross-NUMA memory penalty can exist.
The only sub-node locality boundary is L3: 64 MiB in **2 instances**
— logical CPUs 0-7 + SMT siblings 16-23 share one L3 (cores 0-7),
8-15 + 24-31 the other (cores 8-15). Cross-L3 migration is the
only placement hazard this slice could have found.

## What the engine does today

Tree-wide grep over core + `extensions/gemma4` at the base commit:
**no affinity or NUMA calls at all** — no `sched_setaffinity`,
`pthread_setaffinity_np`, `numa_*`, `taskset`, or OpenMP/BLAS thread
settings. The only `numa` hits are diagnostics code that *counts*
NUMA nodes for the system inventory. Serve CPU stages (HTTP workers,
the text-generation scheduler worker + stall monitor, sampling/host
submission) are plain `std::thread`/`std::jthread` workers the OS
scheduler places freely. The resident supervisor (pid 3453405,
read-only check) likewise runs with affinity `0-31`.

## Placement under load (side instance only; resident never touched)

Side serve (E4B F16, `-j 2 -c 8192`, port 18747) under the GPU
flock, driven by 2 concurrent greedy clients: **14 requests
completed, 0 errors** in the 75 s sampling window. Per-thread
sampling of `/proc/<pid>/task/*/stat` (processor field) at 100 ms,
747 rounds, 11 threads seen (`placement.json`):

| thread | CPU ticks in window | distinct CPUs | CPU changes | cross-L3 changes |
|---|---|---|---|---|
| hot host thread (`gufo`) | 7,487 (~74.9 s) | 5 | 14 | **0** |
| light worker (`gufo`) | 163 | 19 | 156 | 52 |
| HTTP workers (`gufo-http`) | <=4 each | 3-14 | <=29 | <=3 |

The thread that does essentially all host-side CPU work (the
decode host loop: kernel submission + sampling) used only CPUs
{3, 4, 7, 19, 23} — cores 3 and 7 and their SMT siblings, i.e.
**entirely inside one L3 domain**, with 14 CPU changes in 75 s and
zero cross-L3 moves. The scheduler already keeps it settled. The
one migratory thread is a light poller (~2% of one core); its 52
cross-L3 samples carry no measurable cost, as the A/B below shows.

(An earlier sampling attempt with a wrong model name produced a
404 error-spin in the HTTP workers and was discarded; the numbers
above are the corrected run with the served model name discovered
from `GET /v1/models`.)

## A/B timing (bench, flock-held, resident-quiet window)

`gufo bench -p 128 -n 128 -r 1`, E4B F16, alternating
unpinned / `taskset -c 0-7,16-23` (single-L3 pin), warm-up
discarded (`ab.json`): tg128 medians **21.76 unpinned vs 21.77
pinned** (ratio 1.0005); pp128 medians **1143.9 vs 1134.9**
(ratio 0.992). Both inside run-to-run noise; no measured evidence
supports any affinity change, so per the slice gate none is made.

## Battery

Doc-only slice: the banked tree differs from base main only by
this file, so no battery re-run is owed (engine tree byte-identical;
the F16-125 pattern). The measurement legs above ran the base
binary end-to-end (serve + bench) as the functional proof.

## Resident & machine state

Resident supervisor pid **3453405** alive before and after, never
touched (no signals, no config change; only a read-only
`taskset -pc` query). Side serve terminated cleanly (exit 0).
GPU flock free at close; MemAvailable 121,094,780 kB at close.
