# RESIDENCY.md - F16-121 two-model residency: resident Q8 26B + F16 E4B side instance

**Slice:** F16-121 (Phase 7). **Date:** 2026-12-06.
**Machine:** purpleraider (homelink-775910, ROG Flow Z13, gfx1151,
128 GB unified LPDDR5X, up 22 days). **Tree:** Ugla, base main
`246827f2`, worktree `~/src/gufo-f16-residency121`, branch
`yrsa/f16-121-two-model-residency`. **Fidelity: measurement only -
no inference numerics touched.** Evidence:
`~/src/gufo-f16-bench/residency121/` (`results.json`, `samples.csv`,
`logs/bench_*.log`, `logs/fidelity_*.log`, `ctest.out`,
`resident_before/after.txt`).

## Method

The resident is the live Gufo supervisor (pid 3453405, never
touched, killed or restarted; identical pid before and after).
Its resting state is supervisor-alone: `/api/ps` empty, GTT used
91,029,504 B (0.085 GiB). The resident model
(`gemma-4-26B-A4B-it-heretic.Q8_0`, 26,859,855,008 B file) was
loaded, pinned (`keep_alive: -1`), measured and unloaded purely
through the resident's own HTTP API on 127.0.0.1:11435 - its
normal service path. The side instance is the F16-121 build's
`gufo bench` on `gemma4-e4b-heretic-housetuned.F16.gguf`
(p2048/n256), run under the GPU flock, as in F16-120. Resident
generation rates are the API's own `eval_count/eval_duration`
(temperature 0, same prompt every leg; generation stopped at EOS
after 233 tokens of the 256 cap in every leg). The supervisor
reports `load_duration: 0`, so resident load is priced by wall
clock: 5.95 s for the load request including child start, model
load and a 16-token generation (0.43 s of eval), i.e. ~5.5 s of
load path - stated as wall-derived, not engine-reported.

## Co-residency table

| state | GTT used | MemAvailable | side load | side pp2048 | side tg256 | resident tg |
|---|---|---|---|---|---|---|
| resident unloaded (resting) | 0.085 GiB | 115.3 GiB | - | - | - | - |
| side solo (resident unloaded) | 15.71 GiB peak | 99.3 GiB min | 5.37 s | 2761.65 | 21.67 | - |
| resident loaded alone | 31.97 GiB plateau | 80.8 GiB min | - | - | - | 50.10 |
| **both resident (concurrent)** | **47.61 GiB peak** | **65.1 GiB min** | **7.92 s** | **1222.51** | **20.87** | **16.86** |
| resident solo again (after side exited) | 31.97 GiB plateau | 80.8 GiB | - | - | - | 52.30 |
| after unload (resting restored) | 0.085 GiB | 115.3 GiB | - | - | - | - |

GTT budget is 100 GiB (107,374,182,400 B, F16-117 admission), so
co-residency peaks at 47.61 GiB and leaves **52.39 GiB of GTT
headroom**; system MemAvailable never fell below 65.1 GiB.
Memory is not the negotiation: both models fit together with
half the GTT budget to spare. The resident's loaded GTT
footprint (31.97 GiB plateau) exceeds its 25.02 GiB file by
~6.9 GiB of KV, scratch, MTP draft and runtime allocations.
The side solo line reproduces F16-120 (tg 21.91 there, 21.67
here; load 5.37 s in both).

## Interference verdict - NAMED REMAINDER (>10% gate crossed)

| metric | solo | concurrent | delta |
|---|---|---|---|
| resident tg | 50.10 | 16.86 | **-66.3%** |
| side pp2048 | 2761.65 | 1222.51 | **-55.7%** |
| side load time | 5.37 s | 7.92 s | **+47.6%** |
| side tg256 | 21.67 | 20.87 | -3.7% (within gate) |

Interference is real, asymmetric and phase-shaped. The
resident's decode collapses while the side instance loads and
prefills; the side's decode is nearly untouched (-3.7%) but its
prefill halves and its load stretches by half. Once the side
instance exits, the resident recovers completely (52.30 t/s,
no lasting effect). One GPU serves both: prefill-class work is
the contended resource, decode-vs-decode overlap is mild for
the E4B side but the resident pays for the side's prefill.

**Scheduling recommendation (the named remainder's remedy):**
serialize load and prefill across instances - admit a side
instance's load/prefill only in resident idle windows (or cap
the side prefill chunk while the resident is decoding), and
never overlap two prefills. Decode may overlap freely at this
size pairing. Filed as a remainder for the serving-scheduling
slices; no scheduler code changes in this measurement slice.

## Fidelity & battery

Greedy prompt (`The capital of France is`, 16 tokens, t 0):
generated text byte-identical between the F16-121 build and the
F16-118 base build (log timestamps and load-time lines aside).
Battery: see the campaign record for the ctest result of this
branch (`ctest -L gemma4` in `ctest.out`).
