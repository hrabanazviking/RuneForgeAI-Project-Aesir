# UMA_CENSUS.md - F16-115 UMA traffic census

**Slice:** F16-115 (Phase 7, first slice). **Date:** 2026-12-06.
**Machine:** purpleraider (homelink-775910, ROG Flow Z13,
gfx1151, 128 GB unified LPDDR5X). **Tree:** Ugla main
`e13c6704` (integrated F16-109..112 tip), worktree
`~/src/gufo-f16-uma115`, branch `yrsa/f16-115-uma-census`.
**Fixture:** E4B F16 rung, `gemma4-e4b-heretic-housetuned.F16.gguf`
sha256 `b1945ca2...` (14,942,970,048 B file; engine prints
13.92 GiB), vocab 262,144, hidden 2560, 42 layers, PLE dim 256
x 42 = 10,752. **Fidelity: instrumentation/measurement only -
no production code changed by this slice.**

## Method

Three legs, all on the device, all under the GPU flock
`~/src/.gufo-sr-gpu.lock`, resident-quiet window (resident
supervisor pid 3453405 alive, no active child serve observed;
MemAvailable ~121 GiB at every check):

1. **Copy inventory from source** at `e13c6704`: every
   production `hipMemcpy*` / readback site in the gemma4 path
   (`extensions/gemma4/engine.cpp`, `hip/executor.cpp`,
   `hip/device_model.cpp`, `continuation_adapter.cpp`),
   with byte formulas read from the code.
2. **Copy-ceiling microbench** (`copybench.hip.cpp`, evidence
   `~/src/gufo-f16-bench/uma115/copybench.log`): pinned host
   buffers, synchronous `hipMemcpy`, sizes 4 B .. 256 MiB,
   H2D and D2H timed separately.
3. **End-to-end bench** on the integrated-main binary
   (`~/src/gufo-f16-integ114/build-gpu/gufo`, the e13c6704
   build): `bench -p 128 -n 128 -r 2` greedy / candidates /
   full-row at d0 and greedy at d2048 (logs in the same
   evidence folder). Prior filed measurements are cited where
   used (F16-033 PLE gather, F16-060 sampler profile) and are
   never re-invented.

## The copy ceiling, measured (vs the roadmap's 84 GB/s)

| size | H2D GB/s | H2D us | D2H GB/s | D2H us |
|---|---|---|---|---|
| 4 B | 0.0005 | 8.71 | 0.0004 | 9.96 |
| 512 B | 0.052 | 9.80 | 0.051 | 9.97 |
| 768 B | 0.086 | 8.94 | 0.081 | 9.44 |
| 1 MiB | 54.76 | 19.15 | 58.44 | 17.94 |
| 16 MiB | 77.84 | 215.5 | 78.96 | 212.5 |
| 256 MiB | **83.97** | 3196.8 | **68.39** | 3925.3 |

**The roadmap's ~84 GB/s is the large-copy H2D ceiling and
it is confirmed exactly (83.97).** Two refinements the
roadmap number hides: (a) large D2H tops out lower, at
**68.39 GB/s**; (b) below ~1 MiB every copy is latency-bound
at **~9-10 us per synchronous transfer**, so per-token small
flows must be priced in microseconds, not GB/s.

## Denominator - token time

Fresh on the integrated main: greedy tg128 **21.76 t/s at
d0 = 45.95 ms/token**, 21.66 t/s at d2048 (46.17 ms/token).
All % of token time below use 45.95 ms. (F16-060's older
binary measured 46.06 ms/token and a 1.42 ms/token total
non-kernel host gap; consistent.)

## Per-token boundary flows (steady-state decode, E4B F16)

Boundary = an explicit host<->device copy (`hipMemcpy*` +
stream sync) in the production path. Device-internal kernel
traffic is censused separately below - on this UMA machine
it draws on the same LPDDR5X pool but it is not a copy.

| # | Flow (site) | Bytes/token | Copy GB/s (measured class) | Copy time | % of token time | >1%? |
|---|---|---|---|---|---|---|
| 1 | Token id H2D, decode forward (`executor.cpp:1127`, graph mode: pinned staging, same size) | 4 B | latency-bound | 8.71 us sync-equiv | 0.019% | no |
| 2 | Greedy argmax D2H (`executor.cpp:2345` ReadArgmax, rows x 4 B) | 4 B | latency-bound | 9.96 us sync-equiv | 0.022% | no |
| 3 | Bounded-sampling candidates D2H (`executor.cpp:2407` ReadCandidates: 256 B header + rows x 64 x 8 B LogitCandidate) | 768 B | latency-bound | 9.44 us | 0.021% | no |
| 4 | Candidate extras H2D (penalty tokens only, `executor.cpp:2395`, <= 1024 ids) | 0..4096 B | latency-bound | ~9.8 us when present | <=0.021% | no |
| 5 | MTP draft candidates D2H (`executor.cpp:2292`, per draft row: 256 B ids + <=64 x 4 B logits = <=512 B) | <=512 B per draft step (amortized per accepted token: less) | latency-bound | ~9.9 us per step | <=0.022% per step | no |
| 6 | **Full-row logits D2H** (`executor.cpp:2377` ReadLogits; also CopyCacheLogits :2363 and the serve logprobs path) | **1,048,576 B** (262,144 x F32) | **58.44** (1 MiB class, D2H) | **17.94 us copy** | **copy 0.039%; END-TO-END +3.4% - NAMED, see below** | **YES (end-to-end)** |
| 7 | Logit-row index H2D (`executor.cpp:1765`, prefill/verify rows) | 4 B/row | latency-bound | ~8.7 us/row batch | <0.02% | no |

**Flow 6 is the only steady-state per-token flow above 1%
of token time, and its cost is NOT bandwidth.** The raw copy
is 17.94 us (0.039%). The end-to-end price, measured fresh
today: full-row sampling (temp 1.0, top-p 1.0) tg128 =
21.04 +- 0.46 t/s = 47.52 ms/token vs greedy 45.95 -
**+1.57 ms/token (+3.4%)**; F16-060 measured the same leg at
+1.35 ms (2.9%) on its binary and priced the host
distribution build at 0.55-0.65 ms of it. The remainder is
the stream-synchronize stall: ReadLogits syncs the stream
and the next forward cannot start until the host has the
row. The candidates path (flow 3) avoids both: fresh bench
temp 1.0 / top-k 64 / top-p 0.95 = 21.78 t/s, delta vs
greedy inside noise (0.00 ms). This is the measured case
for F16-116 (keep logits on device).

**Greedy total boundary traffic: 8 B/token** (flows 1+2).
**Preset-sampled total: ~776 B/token** (flows 1+3).
**Full-row total: 1,048,580 B/token** - 135,000x the greedy
figure, for a copy that costs 0.039% in bandwidth and 3.4%
in stall+host time. Every other per-token copy is a
latency-class transfer of <= 768 B whose sync-equivalent
time is <= 0.022% of a token; in the engine they are
async on the forward stream and overlap the kernels, so
these are upper bounds, not additive costs.

## Per-request / per-load flows

| Flow (site) | Bytes | Rate / time | Notes |
|---|---|---|---|
| **Weight load H2D** (`device_model.cpp` Uploader::Copy via WeightUpload stager, per tensor) | **14,942,970,048 B** target (F16 file bytes = sum of tensor bytes 14,927,148,200 + header) + 98,653,248 B MTP drafter when loaded | pure-copy floor at ceiling: 14.94 GB / 83.97 GB/s = **0.178 s**; **end-to-end [Model Load] measured 5.32-5.35 s** across today's 4 bench runs = **2.79 GB/s effective** | Once per load, never per token. The 30x gap vs the copy ceiling is file I/O + GGUF staging + prefill weight packing, NOT the copy engine - a load-path finding, named for Phase 7. Of the target bytes, the PLE table alone is 5,637,144,576 B (37.7%). |
| Prompt token ids H2D (prefill batch, `executor.cpp:1127`) | 4 B x prompt tokens, one batch | latency-class | 512-token prompt = 2048 B, ~10 us. |
| Key-ends H2D (image/prefill batches, `executor.cpp:1232`) | 4 B x rows | latency-class | Only on batches that carry key ends. |
| **Session snapshot save D2H / restore H2D** (`engine.cpp` SessionSnapshot::Stream via 64 MiB pinned staging; RestoreSnapshot :2753/:2765) | **~57,344 B per token of context** (KV, derived below) + 1,048,576 B logits tail + 10,240 B hidden + 4 B/token token list. At 8192 ctx: **~471 MB per direction** | at large-copy rates: ~6.9 s D2H at 68.39 GB/s, ~5.6 s H2D at 83.97 GB/s (derived from the measured ceilings, not directly timed - method stated) | Per snapshot EVENT (prefix-cache / continuation), not per token. The largest single boundary movement in the engine when it fires. |
| Continuation transfers (`continuation_adapter.cpp:603`, CopyRun batches, hipMemcpyDefault) | same KV + hidden payload class as snapshot, per migrated session | copy-engine rates by size | Direction depends on migrate-in/out; D2D legs also exist and are not boundary traffic. |
| Image embeddings (`executor.cpp:1224`) | rows x hidden x 4 B, **device-to-device** | - | NOT boundary traffic; listed so the census is complete. |

## Device-internal traffic (NOT boundary copies - censused for completeness)

These flows never call the copy engine; the GPU kernels
read/write device allocations directly. On gfx1151 UMA
they consume the same physical LPDDR5X bandwidth as copies
(device roofline 242.2 GB/s per F16-063), which is why the
roadmap asks for them in one census - but no optimization
that removes a copy would touch them, and vice versa.

| Flow | Bytes/token | Achieved rate (filed) | % of token time |
|---|---|---|---|
| **PLE gather** (`hip/ple_gather.hip.cpp`, F16 kernel; table device-resident after load) | 21,504 B read (10,752 x F16) + 43,008 B FP32 gathered row written | **1.24 GB/s decode** (21,504 B in 17.38 us, one workgroup, latency-bound; F16-033 rocprof) - 0.51% of the 242.2 GB/s roofline; prefill batched: 79.7 GB/s @512 rows, 82.7 @2048 | **0.035%** of decode kernel time (F16-033). NOT >1%. |
| KV write (StoreKv in the forward, per generated token) | **57,344 B** - derived from the F16-015 census shapes: 24 own-KV layers; 20 layers x (K 512 + V 512) x 2 B (F16 stored) + 4 layers x (K 1024 + V 1024) x 2 B = 40,960 + 16,384. The 18 shared-KV layers store nothing (they read a source layer's rows). | device write bandwidth, inside the forward kernels | inside kernel time; not separately priced |
| KV attention scan read | up to depth x 57,344 B per decode token (sliding-window layers are ring-capped at the window, so this is an upper bound; at d2048 <= 117.4 MB/token) | this IS the decode bandwidth story: at 21.76 t/s and d0 the weight stream already runs at ~90% of roofline (F16-065: blended 219.19 GB/s) | the dominant device traffic by far - and entirely copy-free |
| Verify-step / speculative extra rows | flows 5+7 above scale by rows per step, still latency-class per transfer | - | <0.1% aggregate |

Derivation note (estimation method, per the gate): the
57,344 B/token KV figure and the ~471 MB snapshot figure
are **shape arithmetic** from the F16-015 GGUF census
(tensor shapes x stored dtype bytes), cross-checked
against the snapshot code's own accounting shape
(`engine.cpp` Session::SnapshotBytes :2424 - header +
n x 4 token list + per-layer KV runs + hidden + logits
tail). No snapshot was triggered in this slice's bench
runs, so the snapshot row is derived, not directly timed;
every other number in this census is either measured
today (copybench, bench) or cited to its filed slice
(F16-015 shapes, F16-033 gather, F16-060 sampler,
F16-065 roofline).

## Gate verdict

**CENSUS COMPLETE - gate PASS.** Every production boundary
flow in the gemma4 path is inventoried with bytes, a
measured GB/s class, and a % of token time. Findings:

1. **Named >1% flow: full-row logits D2H (flow 6)** -
   +3.4% of token time end-to-end when full-row sampling
   or logprobs force ReadLogits per token; only 0.039% of
   that is copy bandwidth - the rest is host distribution
   work + the stream-sync stall. F16-116's premise is
   confirmed with fresh numbers.
2. **Named per-event flow: session snapshot / continuation
   KV movement** - ~57,344 B per token of context per
   direction (~471 MB at 8192), the largest boundary
   movement in the engine; it fires per event, not per
   token, and its derived transfer time is seconds-class.
3. **Named per-load flow: weight upload** - 14.94 GB at
   2.79 GB/s effective end-to-end vs an 83.97 GB/s copy
   ceiling: the load path, not the copy engine, is the
   cost (30x gap), with the PLE table 37.7% of the bytes.
4. **Everything else per-token is <= 0.022%**: greedy decode
   moves 8 boundary bytes/token; the preset candidates
   path moves ~776 B/token at zero measured end-to-end
   delta. There is no hidden per-token copy tax in the
   default paths.
5. **Ceiling refinement for the phase:** plan with
   H2D 83.97 GB/s / D2H 68.39 GB/s at large sizes and a
   ~9-10 us latency floor per synchronous small transfer;
   the single 84 GB/s figure is the H2D number only.
6. PLE gather and KV scan - the flows a reader might
   expect to dominate a UMA census - are device-internal
   kernel traffic (0.035% and the roofline story
   respectively), not copies; Phase 7 placement work
   should not chase them as copy problems.

**Remainder (named, not hidden):** the snapshot transfer
time is derived from measured ceilings, not directly
timed (no snapshot was triggered); a direct timing belongs
to F16-119's fault/migration audit or the first slice that
touches the snapshot path. The D2H 256 MiB figure (68.39)
rested on 20 reps of one microbench run; the H2D figure
reproduced the roadmap's 84 exactly, which anchors the
bench, but a second D2H confirmation run is cheap future
insurance, not a gate item.

**Battery:** measurement-only slice - no production code
changed (the only commit is this document), so no battery
was re-run; the tree stands on the F16-112 / F16-114
integration battery at this exact base `e13c6704`
(ctest -L gemma4 100% of 50 on the merged main;
speculative 11/12, sole failure the documented
pre-existing persistent_deltanet_test). The bench runs
above double as this slice's end-to-end proof: 4/4 rc=0
on the integrated-main binary.

**Rails:** resident supervisor pid 3453405 verified alive
before and after, never touched; transient Ollama :11437
never touched; all GPU work under the flock, one job at a
time; MemAvailable ~121 GiB throughout; machine up 21d
(not just-booted). One runtime execution-risk flag fired
on a device listing of Volmarr's own repo during this
slice - noted per Household Law 15; work continued, no
content from it was used beyond the listing already in
hand.
