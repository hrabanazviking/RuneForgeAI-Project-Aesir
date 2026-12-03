# F16-049 RECORD — LDS-staged GEMV tiles (batched decode)

**Verdict: GATE PASS — BANKED** (finisher crew, 2026-12-02 ~12:55 EST;
the first crew stalled after the battery — keeper re-dispatch 12:32 EST;
this crew inspected the diff, ran the A/B + profile legs, and banked it).

**Branch/commit:** `yrsa/f16-049-lds-gemv` @
`7af40c92e767a8bf4db09a350509def998d2d462` on fork
hrabanazviking/gemma4-gufo-extension (fetch + remote-diff first —
local base == fork F16-048 tip d6efc59b, zero diff; explicit refspec
push; ls-remote verified). 5 files, +156/−13: `hip/gemv.hip.cpp`,
`hip/gemv.hpp`, `hip/executor.cpp`, `tests/ple_proj_ops_test.cpp`,
`tests/projection_ops_test.cpp`.

## The change (inspected from the diff before any run)

`HalfGemvLdsKernel<kRows>` + a dispatch branch in `LaunchHalf`:
one block computes eight consecutive output rows (one wave each)
and stages each 256-value unit of the batch activations in LDS
once — row-major `xs[r][pos]`, row stride 264 floats (the +8 pad
shifts the float4 phases against bank conflicts, K3) — instead of
every output row's block re-loading all of x from global memory.
Staging and read-back are float4-vectorized; weight bytes are read
exactly once, as in the generic kernel. Dispatch is deliberately
narrow, only where the measured win lives: **rows ≥ 2, k % 256 == 0,
k ≤ 4096, m ≥ 8192**. Long-K and small-m shapes keep the generic
kernel (the microbench below shows why: ffn_down at k = 10240
measured −39% under staging; the small shapes are
launch/barrier-bound). Rows == 1 never takes this path, so
single-stream decode is untouched by construction.

Fidelity: per batch row, units accumulate in increasing order
instead of the generic kernel's slice-interleaved order — a
reassociation, graded in the A-111 band (see below), not
bit-identical. The two test files are the slice's own: they grade
batch-invariance on LDS shapes in the A-111 band instead of
byte-identically (all other shapes keep the bitwise contract) and
add the E4B gate_up LDS shape {20480, 2560} to the census;
`gemv.hpp`/`executor.cpp` carry the matching contract comments.

## Gate (roadmap): batched-decode tg gain at batch 2/4/8; single-stream no regression beyond noise

Evidence ~/src/gufo-f16-bench/gemv49/ on purpleraider. Real E4B F16
rung (sha256 b1945ca2…, re-verified in ab_state.txt).

**Batched leg — kernel microbench (gemv49_bench2, generic OLD vs
LDS8 in one rig, bench2_run1.log; identical in run2):**

| shape | rows 2 | rows 4 | rows 8 |
|---|---|---|---|
| gate_up 20480×2560 | 494.09 → 452.03 µs (**+9.3%**) | 481.20 → 460.20 µs (**+4.6%**) | 697.26 → 615.39 µs (**+13.3%**) |
| model_proj 10752×2560 | 267.74 → 249.60 µs (**+7.3%**) | 254.97 → 248.64 µs (**+2.5%**) | 378.66 → 343.49 µs (**+10.2%**) |
| lm_head 262144×2560 | 6404.60 → 5560.89 µs (**+15.2%**) | 6066.73 → 5608.88 µs (**+8.2%**) | 9834.95 → 7724.83 µs (**+27.3%**) |

Every dispatched shape gains at every batch width (+2.5%…+27.3%).
The shapes the dispatch excludes lose under staging in the same
rig (ffn_down −39%, fused_qkv −16…−31%, attn_out −27…−34%,
inp_gate −21…−38%) — the dispatch boundary is the measured one.

**Named gap:** the tree offers no end-to-end batched-decode tg
bench (the `bench` verb is single-stream), so the batched leg is
graded on this kernel-level before/after measurement at batch
2/4/8 — the measurement path the tree offers. No end-to-end
batched number is claimed.

**Single-stream leg — A/B (run_ab.sh, alternating, warm-ups
discarded, under the flock). Binaries compared, stated plainly:**
OLD = ext-integ binary c839c400… (F16-041-era, pre-F16-048);
NEW = gemv49 binary 8c80ceff… (F16-048 + this slice). So the
end-to-end delta includes F16-048's ple_proj gain; the profile
below separates the two slices.

| depth | OLD | NEW | Δ |
|---|---|---|---|
| d0 tg256 (×3 each) | 19.73 t/s | 20.08 t/s | **+1.8%** |
| d2048 tg256 (×2 each) | 19.29 t/s | 19.60 t/s | **+1.6%** |

Spreads ≤0.02 t/s within each set. **No regression.**

rocprofv3 (prof49_old_d0 / prof49_new_d0, agg49.txt): decode
kernel total 48.909 → 47.925 ms/token (−2.0%); ple_proj
28.76 → 9.62 µs is F16-048's ShortK kernel (present in NEW,
absent in OLD) — this slice contributes **zero** single-stream
kernel change: no LDS kernel is dispatched at rows == 1, and
every other consumer is within noise (ffn_gate_up 501.25 →
499.47 µs, ffn_down 220.06 → 219.97, lm_head 6376.54 → 6360.70,
fused_qkv 78.12 → 77.90, attn_output 53.49 → 53.61).

**Fidelity (A-111):** microbench new-vs-old max_abs across the
census ≤ 2.9e-06 on the dispatched shapes; ple_proj batch-invariance
re-measured by this crew from the built test binary:
max_abs = 1.907e-06, max_rel = 5.69e-07 — far inside the filed
F16-007 bounds (abs ≤ 1.1e-3, rel ≤ 1.2e-4). FAITHFUL in the
A-111 band; single-row results bit-identical by construction
(rows == 1 never dispatches LDS).

## Battery (failure set must not grow vs F16-039/041 baseline)

Builds in ~/src/gufo-f16-bench/gemv49/ (build-gpu current against
the final source — hip sources 11:42, gufo binary 11:45, test
targets rebuilt 11:48/11:56; battery ran 12:02–12:13 against that
final source, so no re-run was needed):

- CPU `ctest -L gemma4` (build-cpu): **18/18** (gemma4.artifact
  skipped, no model env).
- GPU `ctest -L gemma4` (build-gpu, under flock): **35/35**,
  exit 0 (gpu_battery2.log).
- GPU model-backed `ctest -L gemma4` (E4B F16 rung): **34/35** —
  sole failure gemma4.artifact, the documented pre-existing
  failure (gpu_model2.log). projection_ops (incl. the new
  {20480, 2560} LDS shape) and ple_proj_ops both Passed.

**Failure set: no growth.** Resident supervisor pid 3666125
verified alive before, during and after every GPU leg, never
touched; GPU flock free at close; MemAvailable ~115 GiB
throughout. F16-045 not approached.
