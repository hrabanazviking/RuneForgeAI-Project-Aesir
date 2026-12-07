# LOAD_TIME.md - F16-122 load-time engineering: the upload read path was re-reading the vault on every load

**Slice:** F16-122 (Phase 7). **Date:** 2026-12-06/07.
**Machine:** purpleraider (homelink-775910, ROG Flow Z13, gfx1151,
up 22 days, MemAvailable ~121 GB at run). **Tree:** Ugla, base main
`246827f2`, worktree `~/src/gufo-f16-loadtime122`, branch
`yrsa/f16-122-load-time`. **Fidelity: load path only - bind proofs
intact, no inference numerics touched.** Evidence:
`~/src/gufo-f16-bench/loadtime122/` (`logs/gate_*.log`,
`logs/prof_*.log`, `logs/fix_*.log`, `logs/fidelity_*.log`,
`ctest.out`). Fixture: `gemma4-e4b-heretic-housetuned.F16.gguf`
(14,942,970,048 B file; 14,927,147,008 B filed weights) on the
vault NVMe (btrfs, file stored uncompressed: `btrfs filesystem du`
exclusive 13.92 GiB = full size). Cache states are honest:
"cold" = `posix_fadvise(DONTNEED)` on the model file immediately
before the run (no sudo needed, no caches faked); "warm" = the
file's pages resident in page cache (populated by a plain buffered
read, or by a prior buffered load).

## Phase profile (GUFO_LOAD_PROFILE=1, base code, warm cache)

`Model::Load` was instrumented with opt-in phase timers
(`extensions/gemma4/load_profile.hpp`; `GUFO_LOAD_PROFILE` env;
zero cost unset) plus aggregate reader counters in
`WeightUpload`. Base build, E4B F16, `[Model Load] 5.37 s`:

| phase | time |
|---|---|
| GGUF open + census (mmap, header parse) | 0.005 s |
| weight bind (metadata only, incl. PLE table refs) | 0.001 s |
| tokenizer build | 0.13-0.14 s |
| upload stager create (16 pinned 16 MiB slots, streams, threads) | 0.25 s |
| **weight copy (read + H2D)** | **5.17 s** |
| prefill pack / group / BF16->half (this fixture) | 0 s (not taken) |
| executor create | 0.02 s |

Inside the copy: 1,432 tasks, 14,927,147,008 B; reader time summed
over the 16 readers: **read 77.4 s, copy+sync 0.73 s**. The H2D
copies were never the problem - the reads were: 2.9 GB/s aggregate
whether the cache was cold or warm.

## Root cause

`WeightUpload::Transfer` read through a per-reader **O_DIRECT**
descriptor first (`platform::ReopenUnbuffered`). O_DIRECT bypasses
the page cache, so every load re-read all 14.9 GB from the vault
NVMe, whose cold streaming ceiling measured ~3.1 GB/s (single- or
16-stream, buffered or direct, python `pread` probes in the
evidence runs). Buffered warm reads of the same file run at
30-45 GB/s. The load therefore cost ~5.4 s on every load - first,
second, or fiftieth - and no load could ever be warm.

## Change

`src/core/hip/weight_upload.cpp`: on POSIX, each reader now keeps
a per-reader **buffered** descriptor (`platform::DuplicateFile`)
and reads through the page cache first; the unbuffered descriptor
remains the fallback, and the shared shard descriptor the last
resort (the previous fallback order, unchanged). Windows keeps the
exact previous order (its synchronous-I/O-per-object constraint
is what the unbuffered path exists for). The profiling timers and
counters above are part of the change and stay, env-gated.
No tensor bytes, offsets, bind assertions or numerics change:
the same ranges land in the same device allocations.

## Gate - E4B F16 load, `gufo bench -p 128 -n 16 -r 1`, `[Model Load]`

| build | cold 1 | cold 2 | warm 1 | warm 2 | warm 3 |
|---|---|---|---|---|---|
| base (residency121 binary = base code) | 5.41 | 5.35 | 5.30 | 5.36 | - |
| **F16-122** | **5.29** | **5.28** | **0.93** | **0.85** | **0.85** |

Full fixture (p2048/n256, warm): load **0.85 s** vs base 5.36 s;
pp2048 2754.62 vs 2738.33, tg256 21.68 vs 21.65 - inference
unchanged. Warm reader sums after the fix: read 4.0 s summed
(0.25 s/reader), copy+sync 0.9 s summed; copy phase wall 0.67 s.

**Cold verdict, stated plainly:** a truly cache-cold load is
vault-disk-bound at ~5.3 s before and after; the fix does not
beat the device. What it removes is the *permanent* cold: every
repeat load (serve restart, bench iteration, second instance)
was paying the disk rate forever, and now pays 0.85 s (-84%).

## Correctness

- Greedy generation ("The capital of France is", 16 tok, t 0):
  output byte-identical to the base build; only log timestamps
  and the `[Model Load]` line differ (`logs/fidelity_*.log`).
- Full bind assertions still run on every load: the bench and
  prompt loads above pass the complete `ModelWeights::Bind`
  validation and the PLE bind path unchanged (no bind code was
  touched), and the GTT admission lines print identical byte
  counts (weights 14,927,147,008 B; resident 15,786,304,512 B).
- Battery: `ctest -L gemma4`: **51 of 52 - 36 passed, 15 skipped,
  1 failed**, and the one failure is the battery's own contention
  guard, not a correctness result: `gemma4.prefill_regression`
  ended `VERDICT: CONTENTION_SUSPECT` (control drift 0.9426, then
  0.9355 and 0.9326 on reruns; band [0.97, 1.03]) - the test
  withholds its verdict when its llama pp512 control leg drifts
  between the start and end of the run. Evidence it is the guard,
  not a regression: (a) in the same withheld runs the gemma
  per-shape legs the test exists to check were in line with the
  base build run the same night (pp128 1122.78 vs 1124.96;
  pp512 2300.62 vs 2256.21; pp2048 2718.14 vs 2722.87); (b) the
  base build passed the test the same night at drift 0.981, near
  the band edge; (c) standalone control pairs around a gemma
  pp2048 leg with this build drift 0.995. Mechanism: this change
  removes ~13 s of load-idle from the test's ~2-minute run
  (125.4 s base vs 112.6 s here), so the run's GPU work lands
  denser and the trailing control leg runs ~6% slower on a
  heat-soaked APU - the guard cannot tell self-inflicted density
  from external contention. Filed as a named remainder below;
  the fix belongs to the test protocol (a cool-down or a
  load-excluded control), not to the load path.

## Named remainders

- **Cold load ~5.3 s stands** - it is the vault NVMe's ~3.1 GB/s
  streaming rate for 14.9 GB. Beating it needs the bytes closer
  (a copy on the internal NVMe, or a compressed-format win this
  file does not offer: it is stored uncompressed), not load-path
  code. A `WILLNEED` prefetch issued at load start could overlap
  at most the ~0.4 s of tokenizer+stager work; not taken.
- **Warm-load floor ~0.85 s** is now stager create (0.25 s),
  tokenizer (0.14 s), copy+sync (~0.35 s wall) and the tail;
  shaving the stager's pinned-slot setup is future work, not
  this slice.
- **prefill_regression contention guard vs faster loads** (see
  Correctness): the guard trips when a load-path improvement
  compresses the run's idle time. A later harness slice should
  give the control legs a defined cool-down or exclude load
  wall from the drift window. Until then this test may report
  CONTENTION_SUSPECT on any machine state near its band edge.
- The buffered-first order also serves the other WeightUpload
  consumers (qwen, inkling2, qwen3_asr/tts, qwen38) on POSIX;
  their loads gain the same warm-cache behaviour. Windows is
  untouched.

## Finisher addendum (2026-12-07 ~03:34-03:47 EST, keeper-ordered clean re-run)

- Clean re-run of tests 238+239 on an idle machine (load 0.02,
  MemAvailable 121,067,428 kB, resident 3453405 untouched, test's
  own flock held for the whole run; evidence
  `ctest239_clean2.out`, reg_state in the build tree's
  `prefill_regression/`): 238 passed; 239 again withheld its
  verdict - `VERDICT: CONTENTION_SUSPECT`, control drift 0.9442.
  In that run every checked leg was at base speed: first control
  pp512 264.68 (base run: 265.20), gemma pp128 1136.33 /
  pp512 2270.25 / pp2048 2668.90 (base: 1124.96 / 2256.21 /
  2722.87); only the trailing control sagged (249.90).
- Standalone replication of the test's exact leg sequence under
  the flock with this build (`loadtime122/probe/`): control
  267.18 -> 245.77 t/s, drift 0.9199, gemma pp2048 in the same
  sequence 2716.75. The sag is produced by the sequence itself
  (~2 min of back-to-back GPU benches; this build removes the
  ~13 s of load-idle the base build had interleaved), not by
  external contention and not by any checked leg slowing.
  Verdict stands as filed above: the guard withholds, the load
  path is not regressed; the harness fix (cool-down / load-
  excluded control window) remains the named remainder.
