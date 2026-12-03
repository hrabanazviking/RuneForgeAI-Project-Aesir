# F16-048 RECORD — Vectorized F16 weight streaming / short-K GEMV specialization

**Verdict: GATE PASS — BANKED** (finisher crew, 2026-12-02 ~11:30 EST;
the first crew stalled with the change uncommitted — keeper
re-dispatch 11:02 EST; this crew inspected, batteried, A/B'd and
banked it).

**Branch/commit:** `yrsa/f16-048-vectorized-streaming` @
`d6efc59b45a888a7ad95b81cd5a613e2cb195999` on fork
hrabanazviking/gemma4-gufo-extension (fetch + remote-diff first —
local base == fork F16-039 tip 487b3c98, zero diff; explicit
refspec push; ls-remote verified). One file, +69 lines:
`hip/gemv.hip.cpp`.

## The change (inspected from the diff before any run)

`HalfGemvShortKKernel<kRows>` + a dispatch branch in
`LaunchHalf`: when `k <= 256`, each wave takes a whole output row
(8 rows/block) instead of the generic kernel's one block per row.
At k ≤ 256 the generic kernel's units == 1, leaving 7 of 8 waves
idle — exactly the ple_proj (2560×256) pathology F16-047 mapped
at 19.1% of roofline. The general path is untouched (the branch
returns before it only for k ≤ 256). Fidelity: a lane owns the
same 8 values (one 128-bit uint4 load), contracts them in the
same order with the same fmaf chain, and reduces over the same
fixed xor tree; the generic kernel's slices 1..7 contribute exact
zeros at k ≤ 256, so dropping them keeps every row's arithmetic
bit-identical — accumulation order preserved, stronger than the
gate's A-111 alternative.

## Gate (roadmap): ≥10% GEMV kernel-time cut on the census shapes, interleaved A/B on the F16-010 rig discipline

Real E4B F16 rung (sha256 b1945ca2…, re-verified in ab_state.txt),
crossed-build conventions per F16-047. OLD = ext-integ binary
c839c400… (487b3c9, unmodified); NEW = gemv48 binary 4ec8108a…
(d6efc59). Warm-ups discarded; alternating runs under the flock;
evidence ~/src/gufo-f16-bench/gemv48/ on purpleraider
(ab_*.log, prof48_old_d0 / prof48_new_d0, agg48.txt).

**rocprofv3 (nix, kernel trace, decode segment, d0):**

| consumer | OLD avg | OLD GB/s | NEW avg | NEW GB/s |
|---|---|---|---|---|
| **ple_proj (2560×256)** | **28.64 µs** | **45.76 (18.9% roof)** | **9.47 µs** | **138.41 (57.1% roof)** |
| ffn_gate_up | 500.92 µs | 209.33 | 500.70 µs | 209.42 |
| ffn_down | 219.96 µs | 238.36 | 219.98 µs | 238.33 |
| lm_head | 6377.78 µs | 210.45 | 6373.56 µs | 210.59 |
| fused_qkv | 78.19 µs | 201.16 | 78.14 µs | 201.29 |
| attn_output | 53.33 µs | 229.41 | 53.87 µs | 227.10 |
| ple_inp_gate | 9.51 µs | 137.79 | 9.48 µs | 138.30 |
| ple_model_proj | 264.91 µs | 207.81 | 266.17 µs | 206.82 |
| **TOTAL HalfGemv** | — | **210.87 blended** | — | **214.75 blended** |

- **ple_proj kernel-time cut: 66.9%** (28.64 → 9.47 µs/dispatch,
  10,710 dispatches each side) — 6.7× the ≥10% gate. The kernel
  leaves the sub-50% class entirely: 45.8 → 138.4 GB/s, the same
  streaming class as ple_inp_gate (138 GB/s). Remaining gap to
  roofline is the shape's fixed 1.31 MB stream at 256-wide rows —
  latency floor, not idle waves (8 rows/block now).
- Same-session OLD profile reproduces F16-047's map (ple_proj
  28.64 µs / 45.8 GB/s here vs 28.30 µs / 46.3 GB/s filed) — the
  A/B baseline is the map's own numbers, re-measured.
- No other consumer moved beyond noise (worst: attn_output
  −1.0% GB/s, inside run spread; decode kernel total
  48.848 → 48.060 ms/token, −1.6%).

**End-to-end tg (plain bench, alternating, medians):**

| depth | OLD | NEW | Δ |
|---|---|---|---|
| d0 tg256 (×3 each) | 19.75 t/s | 20.07 t/s | **+1.6%** |
| d2048 tg256 (×2 each) | 19.28 t/s | 19.59 t/s | **+1.6%** |

Spreads ≤0.03 t/s within each set — the gain is ~50× the spread.
(The end-to-end gain is bounded by ple_proj's 2.46% decode share;
the gate is a kernel-time gate and it passes on the kernel.)

## Battery (failure set must not grow vs F16-039/041 baseline)

Builds in ~/src/gufo-f16-bench/gemv48/ (build-gpu landed by the
first crew 10:35 — exit 1 solely from the 2 documented
pre-existing core-side qwen test targets, all gemma4 targets
linked clean; build-cpu by this crew, configure+build exit 0):

- CPU `ctest -L gemma4` (build-cpu): **18/18** (gemma4.artifact
  skipped, no model env) — matches the F16-039 CPU battery.
- GPU `ctest -L gemma4` (build-gpu, under flock): **35/35**,
  exit 0.
- GPU model-backed `ctest -L gemma4` (E4B F16 rung): **34/35** —
  sole failure gemma4.artifact, the documented pre-existing
  failure; vision tests skipped as before. ple_proj,
  ple_proj_ops, target, continuation, ple_continuation,
  ple_rung_load, continuation_perturbed all Passed — the PLE
  path that exercises the new kernel end-to-end is green.

**Failure set: no growth.** Resident supervisor pid 3666125
verified alive before, during and after every GPU leg, never
touched; GPU flock free at close; MemAvailable ~115 GiB
throughout. F16-045 not approached.
