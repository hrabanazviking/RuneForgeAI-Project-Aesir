# GTT_BUDGET.md - F16-117 weight residency & the GTT budget

**Slice:** F16-117 (Phase 7). **Date:** 2026-12-06.
**Machine:** purpleraider (homelink-775910, ROG Flow Z13, gfx1151,
128 GB unified LPDDR5X). **Tree:** Ugla, base F16-116 tip
`0bf9eb65`, worktree `~/src/gufo-f16-gtt117`, branch
`yrsa/f16-117-gtt-budget`. **Fixture:** E4B F16 rung,
`gemma4-e4b-heretic-housetuned.F16.gguf` (14,942,970,048 B file).
**Fidelity: admission only - no inference numerics touched.**
Evidence: `~/src/gufo-f16-bench/gtt117/` (measure/gate/ctest logs).

## The budget is a hard number on this APU

Device allocations on gfx1151 live in GTT (driver-carved system
RAM), and the driver publishes the budget directly:

| Quantity | Bytes | Source |
|---|---|---|
| GTT total (the budget) | **107,374,182,400** (100.00 GiB) | `/sys/class/drm/card1/device/mem_info_gtt_total`; identical to the amdgpu `gttsize` module parameter read at tick start |
| GTT used, idle (resident supervisor up, no model) | 91,029,504 | same node, `mem_info_gtt_used`, 2026-12-06 19:17 EST |
| VRAM carveout total | 4,294,967,296 (4 GiB) | `mem_info_vram_total` - separate from GTT; the bench load did not move VRAM used (3,013,857,280 B before and during) |
| MemTotal / MemAvailable at measurement | 127,396,532 kB / 121,099,948 kB | `/proc/meminfo` |

So the effective budget is NOT RAM and NOT MemAvailable: GTT caps
device residency at exactly 100 GiB while ~118 GiB of RAM exists.
Unified memory does not make this soft - the cliff is the driver's
GTT ceiling, and it is knowable in advance, which is what this
slice wires into admission.

## Measured residency of the ladder load (resident live)

Sampler (0.5 s) over `mem_info_gtt_used` + MemAvailable during
`gufo bench -m <E4B F16> -p 128 -n 32 -r 1` on the pre-slice
integrated-main binary, resident supervisor pid 3453405 alive
throughout (its own footprint is host-only; GTT baseline above
includes it), GPU flock held, MemAvailable ~121 GiB:

| Quantity | Bytes |
|---|---|
| GTT used, peak during load+bench | 16,872,845,312 |
| GTT used, delta vs idle baseline | **16,781,815,808** (15.63 GiB) |
| MemAvailable drop over the same window | 16,783,772 kB (min 104,316,176 kB) - agrees with the GTT delta: HIP allocations register in MemAvailable (F16-009 amendment, re-confirmed) |

## Admission accounting (implemented, engine.cpp Model::Load)

Two checks, both against the budget from `gtt_budget.hpp`
(env `GUFO_GTT_BUDGET_BYTES` override, else the largest DRM
`mem_info_gtt_total`; admission skipped only when neither exists
- never guessed):

1. **Pre-upload** (before any device allocation): filed weights =
   sum of bound GGUF tensor bytes (target + drafter) +
   conservative KV upper bound at the requested context
   (`Executor::CacheBytes` with full-KvDim key widths) + already-
   used GTT + 1 GiB reserve. E4B at bench context 4096, measured
   from the slice binary's own log: weights **14,927,147,008 B**
   (F16-115's filed tensor sum is 14,927,148,200 B; the 1,192 B
   difference is tensors the engine does not bind, e.g. the rope
   factor table it keeps as a host copy) + KV<= **320,514,048 B**.
2. **Exact post-upload recheck**: `Model::ResidentBytes()`
   (resident weights + executor scratch) + `Model::SessionBytes`
   (one session cache at the load context), same budget + reserve.
   E4B @4096: resident **15,786,304,512 B** + session
   **301,639,680 B** = 16,087,944,192 B accounted.

Accounted (16.09 GB) vs measured GTT delta (16.78 GB): the
~0.69 GB excess is HIP-runtime/graph allocations outside the
executor's own accounting; the 1 GiB reserve absorbs it, which
is what the reserve is for. An over-budget load fails with a
named, sized error naming the model, the weights/KV/scratch
terms, GTT already in use, the reserve, and the budget (with
its source when the env override supplied it).

## Gate evidence

- Over-budget: `GUFO_GTT_BUDGET_BYTES=1000000000 gufo bench`
  fails in 0.16 s (pre-allocation) with the named sized error
  (`gate_overbudget_bench.log`), exit 1.
- In-budget: bench @4096 loads and runs (pp128 1130.03,
  tg32 22.37 t/s; `gate_inbudget_bench.log`); a 200 GB override
  also admits (`gate_override_ok_bench.log`).
- Fidelity: greedy prompt generation (16 tokens, t=0) on the
  slice binary is byte-identical to the base binary's output
  text; the only log differences are the two admission INFO
  lines (`gate_prompt_new.log` vs `gate_prompt_base.log`).
- Battery: `ctest -L gemma4` = 52 tests: **37 passed, 15
  skipped (model-env, same as prior slices), 0 failed**,
  including the new `gemma4.gtt_budget` unit test and the
  F16-064 decode/prefill regression batteries (which bench at
  depths to 24576 under the new admission). First battery run
  deadlocked at test 237 because the keeper wrapper held the
  campaign flock without exporting the script's documented
  `GUFO_GPU_FLOCK_HELD=1` nested-flock guard; re-run with the
  guard passed all remaining tests - a harness fault, not a
  code defect, and no failure seen is attributable to this slice.

## Named remainders

- Admission prices ONE session at the load context (the load-
  time contract). Additional concurrent sessions are priced by
  `CreateCache`'s own device-free check at creation; a multi-
  session GTT ledger is future Phase 7 work, not this slice.
- The 1,192 B of unbound filed tensors and the ~0.69 GB of
  runtime allocations outside executor accounting are covered
  by the reserve, not itemized.
