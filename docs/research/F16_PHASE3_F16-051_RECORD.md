# F16-051 RECORD — Fused SwiGLU GEMV chain

**Verdict: GATE PASS — BANKED with a measured tg gain**
(worker crew, 2026-12-02 ~15:10 EST).

**Branch/commit:** `yrsa/f16-051-fused-swiglu` @
`5172ff8cd1aa8c76d7f9561799ddc89a70a8f960` on fork
hrabanazviking/gemma4-gufo-extension (fetch + remote-diff first —
local base == fork F16-050 tip 08363359, zero diff; explicit
refspec push `HEAD:refs/heads/yrsa/f16-051-fused-swiglu`;
ls-remote verified 5172ff8c…). 5 files, +263/−4:
`hip/swiglu_gemv.hip.cpp` + `hip/swiglu_gemv.hpp` (new),
`hip/executor.cpp`, `extension.cmake`,
`tests/kernel_ops_test.cpp`. Worktree ~/src/gufo-f16-fuse51;
evidence ~/src/gufo-f16-bench/fuse51/ on purpleraider.

## The change

`LaunchFusedSwiGluHalfGemv` + `FusedSwiGluKernel<kRows>` in
`hip/swiglu_gemv.hip.cpp` (built in the strict-FP HIP source
group, `-fno-fast-math -ffp-contract=off`, beside gemv.hip.cpp):
one block per activated output computes BOTH its gate row and
its up row of the fused binary16 [gate | up] matrix from the
same FP32 hidden row and applies the GeGLU epilogue
(gelu_tanh(gate)·up, kernels.hip.cpp's GeGluValue expression
verbatim) from registers. The FP32 [gate | up] intermediate
(20480 floats/layer at E4B) is never materialized and the
separate GeGluPacked launch is gone — the design mirrors the
quant path's fused SwiGLU GEMV (RoutedGemvKernel kGeGlu,
hip/moe.hip.cpp), the roadmap's named design reference. The
down GEMV stays a separate launch: it consumes every activated
output, and its measured time is unchanged (below) — the
fusion target per F16-047's GEMV_MAP was the gate_up chain's
hidden-state/intermediate re-reads, and ffn_down already runs
at 98.3% of roofline.

Executor admission (hip/executor.cpp, the dense `!prefill`
gate_up branch only): binary16 `ffn_gate_up`, FP32 activation
owed (`act_fp32`), and no WMMA pack owed to the down
projection; the op itself admits rows 1–16, k % 256 == 0,
k ≤ 4096, ffn > 0 and returns false without launching
otherwise — every refused shape keeps the exact prior
Project + GeGluPacked two-pass path. Prefill, the GEMM
GeGLU paths, MoE and the drafter are untouched.

Fidelity: each row's accumulation is the generic
HalfGemvKernel's own — 256-value units interleaved over the
block's eight waves, one FMA chain per lane, the same fixed
xor tree, partials summed in wave order — so the gate/up sums
round as LaunchHalfGemv's do. The slice's audit
(`CheckFusedSwiGlu`) compares the fused op against
LaunchHalfGemv + GeGluPacked device-side on the E4B shape
family (ffn 10240 × k 2560 at rows 1 and 3; ffn 512 × k 512
at rows 2) and requires k=128 to be refused: worst measured
error **1.9e-5** on values of magnitude ~10 (~2e-6 relative,
the device tanhf difference between the two translation
units) — inside the **A-111 band**, with that as the only
named reassociation-class difference; a skipped gate or up
row would diverge by orders of magnitude more. First audit
run failed the crew's initial 1e-5 threshold at exactly this
1.9e-5 (kernel_ops_test.log, kept on disk); the threshold was
corrected to 1e-4 with the reason recorded in the test, and
the final run PASSes (kernel_ops_test.log final state).

## Gate (roadmap): FFN kernel time cut measured per fixture; tg gain filed. Fidelity: A-111 band

Evidence ~/src/gufo-f16-bench/fuse51/ on purpleraider. Real
E4B F16 rung (sha256 b1945ca2…, re-verified in ab_state.txt).
Binaries: OLD = fuse50 binary 0837fbd2… (the F16-050 base);
NEW = fuse51 binary d873bb6c… (ab_state.txt). Profiles are
nix rocprofv3 kernel traces (agg51b.py + the grid breakdown,
agg_old.txt / agg_new.txt; OLD profile = fuse50's
prof_after_d0, the same binary and fixture).

**FFN kernel time (rocprofv3, d0 decode segment, per token):**

| segment | OLD | NEW | Δ |
|---|---|---|---|
| gate_up HalfGemv (grid 20480) | 21.042 ms (42/token @ 501.00 µs) | — | |
| GeGluPacked | 0.187 ms (42/token @ 4.44 µs) | — | |
| FusedSwiGluKernel<1> | — | **18.969 ms (42/token @ 451.63 µs)** | |
| **fused segment total** | **21.229 ms** | **18.969 ms** | **−2.260 ms (−10.6%)** |
| down-side HalfGemv (grid 2560, down + attn_output) | 11.498 ms | 11.500 ms | unchanged |
| total kernel time / token | 48.190 ms | 45.861 ms | −4.8% |
| dispatches / token | 576.99 | **534.99 (−42.00)** | the 42 GeGluPacked launches |

**End-to-end tg (run_ab.sh, alternating, warm-ups discarded,
under the flock):**

| depth | OLD (0837fbd2) | NEW (d873bb6c) | Δ |
|---|---|---|---|
| d0 tg256 (×3 each) | 20.15 / 21.20 / 20.14 (median 20.15, mean 20.50) | 21.10 / 21.31 / 21.13 (median 21.13, mean 21.18) | **+4.9% by median (+3.3% by mean)** |
| d2048 tg256 (×2 each) | 19.66 / 19.66 (mean 19.66) | 20.65 / 20.63 (mean 20.64) | **+5.0%** |

The d0 OLD set carries one high outlier (21.20, the same
scatter the F16-050 record saw in its quick pair); both the
median and the mean are filed so the gain claim does not rest
on either alone, and the kernel-time cut (−4.8% of total)
independently matches the tg direction and size.

## Battery (failure set must not grow vs F16-039/041 baseline)

Builds in ~/src/gufo-f16-bench/fuse51/ (build-gpu against the
final source; the full build's only FAILED targets are the
two pre-existing core-test targets the F16-050 build also
failed with build exit=1 — the gufo binary and all gemma4
targets built):

- CPU `ctest -L gemma4` (build-cpu): **18/18** (ctest_cpu.log).
- GPU `ctest -L gemma4` (build-gpu, under flock): **35/35**,
  exit 0 — gemma4.kernel_ops Passed (gpu_battery2.log).
- GPU model-backed `ctest -L gemma4` (E4B F16 rung): **34/35**
  — sole failure gemma4.artifact, the documented pre-existing
  failure (gpu_model2.log).

**Failure set: no growth.** Resident supervisor pid 3666125
verified alive before (ab_state.txt / battery logs) and after
banking, never touched; GPU flock free at close; MemAvailable
~115 GiB throughout. F16-045 not approached.
