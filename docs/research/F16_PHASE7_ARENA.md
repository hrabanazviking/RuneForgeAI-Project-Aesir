# ARENA.md - F16-120 activation & scratch arena sizing

**Slice:** F16-120 (Phase 7). **Date:** 2026-12-06.
**Machine:** purpleraider (homelink-775910, ROG Flow Z13, gfx1151,
128 GB unified LPDDR5X, up 22 days). **Tree:** Ugla, base main
`246827f2`, worktree `~/src/gufo-f16-arena120`, branch
`yrsa/f16-120-arena-sizing`. **Fidelity: sizing only - no inference
numerics touched.** Evidence: `~/src/gufo-f16-bench/arena120/`
(`logs/arena_test.log`, `samples.csv`, `plateau.json`,
`results.json`, bench/fidelity/ctest logs).

## The problem, as measured

The gemma4 executor's scratch is one device allocation carved at
construction by `Plan()` (hip/executor.cpp): every region is sized
at its widest shape (`rows = prefill_chunk 2048 + kSplitRows 16`,
`logit_rows`, `max_context`) and no region ever grows during a
forward - there is no realloc path in the executor. What was
missing before this slice: (1) no per-region accounting existed,
so the true peak per fixture/shape was a single opaque total;
(2) admission (F16-117) priced the exact total, leaving the
driver/runtime allocations that share the plateau (measured
~0.69 GB in F16-117, and 761,856 B of plateau jitter here) to the
generic 1 GiB GTT reserve alone; (3) the core `ScratchArena`
(src/core/hip/scratch_arena.hpp, the #952 demand-mapped pass
scratch) is a separate mechanism - it reserves address space and
backs resident/transient pages on demand, so it has no fixed
peak to size; it is audited here and explicitly out of scope for
the sizing rule below.

## What this slice implements

- `Executor::ScratchBreakdownOf(...)` -> `ScratchBreakdown`
  (core / logits / partials / wmma / q8 / x_half / moe / draft /
  ple / total), computed from the same `Plan()` the constructor
  carves, so the breakdown can never drift from the allocation.
  A unit test (`gemma4.arena_sizing`) asserts the sections sum
  exactly to `ScratchBytes` for every shape it checks.
- **Headroom rule (filed):** the arena allocation is
  `ArenaBytes(peak) = round_up(peak, 2 MiB) + max(2 MiB, peak/16)`.
  The constructor allocates `ArenaBytes(total)`; the guard tail
  is never carved or touched. `Model::ResidentBytes()` and the
  F16-117 exact admission recheck now price `ArenaBytesFor(...)`,
  so the priced figure is the allocated figure.
- Auxiliary fixed allocations (unchanged, audited):
  `candidate_scratch_` is sized once at construction from
  `kSplitRows` (CandidateWorkBytes + header + top-k workspace);
  logpartition buffers are `kSplitRows`-sized. Neither grows.

## Per-shape peaks (exact, from ScratchBreakdownOf)

Synthetic E4B-shaped config (42 layers, hidden 2560, ffn 10240,
PLE 256x42, vocab 262144, max_cols/max_half_cols 8192) and
26B-A4B-shaped config (30 layers, hidden 2816, 128 experts x8),
printed by `gemma4_arena_sizing_test` (`logs/arena_test.log`):

| shape | core | logits | partials | wmma | q8 | x_half | moe | ple | **peak total** | arena |
|---|---|---|---|---|---|---|---|---|---|---|
| E4B rows2064 logit64 ctx4096 | 452,313,856 | 67,764,224 | 3,566,592 | 3,702,784 | 21,135,360 | 33,816,576 | 0 | 276,873,216 | **859,172,864** | 913,530,624 |
| E4B rows2064 logit64 ctx8192 | 452,313,856 | 67,764,224 | 4,473,856 | 3,702,784 | 21,135,360 | 33,816,576 | 0 | 276,873,216 | **860,080,128** | 915,684,480 |
| E4B rows2064 logit64 ctx24576 | 452,313,856 | 67,764,224 | 12,895,232 | 3,702,784 | 21,135,360 | 33,816,576 | 0 | 276,873,216 | **868,501,504** | 924,599,424 |
| E4B decode rows16 logit16 ctx4096 | 3,506,944 | 16,941,056 | 2,368,512 | 3,702,784 | 0 | 0 | 0 | 2,146,304 | **28,665,856** | 31,457,280 |
| 26B rows2064 logit64 ctx4096 | 257,340,160 | 67,829,760 | 3,566,592 | 3,702,784 | 21,135,360 | 33,816,576 | 291,962,880 | 0 | **679,354,368** | 721,936,896 |

Findings: context growth is confined to `partials` (+9,328,640 B
from ctx4096 to ctx24576 on E4B; core/logits are context-free) -
the arena does NOT need context-proportional headroom beyond the
filed guard. The wide-shape-only regions (q8 + x_half =
54,951,936 B on E4B) are carved only when rows > kSplitRows;
a decode-only arena would peak at 28,665,856 B, 30x under the
production peak - the production arena is a prefill arena, and
sizing it from decode measurements would realloc under load,
exactly the failure this slice's gate guards against.

## Live cross-check (real E4B F16, production shape, ctx4096)

F16-117 measured the pre-slice exact resident at 15,786,304,512 B.
This slice's binary logs resident 15,840,631,040 B
(`logs/bench_e4b_f16_p2048n256.log`, GTT admission exact line).
The delta, 54,326,528 B, is exactly `ArenaBytes(S) - S` for
**S = 856,969,216 B** - the real config's exact scratch peak
(synthetic-config peak 859,172,864 B differs only through the
real max_cols/max_half_cols). The priced, allocated and measured
figures agree.

## Gate: no realloc events in a soak run's telemetry

Soak legs under the campaign GPU flock, resident supervisor
pid 3453405 live and untouched throughout, GTT used sampled
every 0.5 s (`samples.csv`, plateau analysis in `plateau.json`):

| leg | bench | GTT peak | hot-plateau span | verdict |
|---|---|---|---|---|
| E4B F16 p2048 n256 r3 | pp2048 2752.68, tg256 21.91 t/s | 16,929,468,416 | 761,856 B over 77 hot samples (3 levels) | no growth after load plateau |
| E4B Q8_0 p2048 n256 r2 | pp2048 2430.25, tg256 33.16 t/s | 9,748,361,216 | **0 B** | flat |
| 26B-A4B Q8_0 p512 n64 | pp512 2218.58, tg64 43.37 t/s | 29,117,255,680 | **0 B** | flat |

The F16 leg's 761,856 B plateau jitter is HIP-runtime/graph
allocation noise around a fixed plateau (the level never exceeds
the first hot sample's band and never trends up across 3 bench
repetitions); the arena allocation itself is a single hipMalloc
at construction. **No realloc events.** Fidelity: greedy prompt
generation (16 tokens, t=0) on the slice binary is byte-identical
to the F16-118 base binary's output text; the only log difference
is the Model Load timing line (`logs/fidelity_new.log` vs
`logs/fidelity_base.log`).

## Battery

`ctest -L gemma4` = 53 tests: **38 passed, 15 skipped
(model-env, same as prior slices), 0 failed** (`logs/ctest.log`),
including the new `gemma4.arena_sizing` unit test and the
F16-064 decode/prefill regression batteries (201 s / prefill leg)
running on the arena-sized allocation.

## Named remainders

- llama/qwen3 families size their forward scratch separately
  (e.g. QwenScratchArena in src/models/qwen) and are not priced
  by this rule; extending ScratchBreakdownOf-style accounting to
  them is future Phase 7/8 work, not this slice.
- The guard tail (peak/16) is deliberately uncarved address
  space inside the allocation; reclaiming it for a real region
  requires a new measurement, per the rule above.
