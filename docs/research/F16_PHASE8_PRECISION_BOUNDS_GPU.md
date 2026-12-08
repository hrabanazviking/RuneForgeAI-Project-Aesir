# F16-007 — GPU F16 Precision Bounds (gfx1151) — the GPU companion to A-047

- Slice: F16-007 — GPU F16 precision bounds (Gufo F16 Speed + Robustness campaign)
- Date: 2026-12-01
- Base (engine reference): yrsa/our-gufo commit 1266de51b99779c2f704b1b94837a34a268aa0e8 (ls-remote verified by coordinator)
- Machine: purpleraider — AMD Ryzen AI Max+ 395, Radeon 8060S Graphics, gfx1151, ROCm 7.13 (HIP via ai-dev venv, hipcc --offload-arch=gfx1151)
- Why this filing exists: Aesir A-047's precision bounds are CPU-only by their own caveat ("do not transfer to the gfx1151 GPU"). These are the first GPU F16 bounds filed for this hardware; every later numerics slice in this campaign cites them.
- Probe: `~/src/gufo-f16-bench/precision/precision_gpu.hip.cpp` on purpleraider; raw log `~/src/gufo-f16-bench/precision/run1.log` (exit=0, DONE). Deterministic in-program LCG seeds (12345+K / 777+K), so the run is exactly reproducible.
- Resident safety: Gufo supervisor pid 3666125 verified alive before and after the run (`resident_before.txt` / `resident_after.txt` in the probe dir); GPU work ran under `flock ~/src/.gufo-sr-gpu.lock`, one heavy job at a time.

## Method

References are Float64 scalar loops over the EXACT stored inputs — the F16 values actually in the tensors (inputs drawn uniform in [-1, 1], rounded once to F16 on the host; the F64 reference consumes the exact F16 values, so input quantisation is an input property, not compute error — same convention as A-047). No reference is produced by the path under test.

GPU paths measured (naive per-output-thread HIP kernels, sequential K-order accumulation — the conservative accumulation order; tree/split-K orders can only differ, and are bounded by the F16-accumulate contrast rows below):

- GEMV: M=1, N=32, C[n] = Σ_k x[k]·W[n][k], F16 storage.
- GEMM: M=8, N=32, same reduction.
- Attention (single head, head_dim D=128, T=K tokens): scores S[t] = (Q·K_t)/√D with F16 storage + F32 accumulate; softmax in F32 on host from the GPU scores (engine policy); output O[d] = Σ_t P[t]·V[t][d], F16 V storage.
- Each reduction is measured twice: F32 accumulate (engine policy) and pure F16 accumulate (`__hadd`/`__hmul` chain) as the contrast that proves the accumulation policy is load-bearing.
- GEMM/GEMV outputs are kept in F32 (no final F16 output rounding) — unlike A-047's CPU GEMM, whose error was dominated by the single output rounding. These rows therefore isolate accumulation error.

Error metrics: max_abs = max |got − ref|; max_rel = max |got − ref| / |ref| over outputs with |ref| ≥ 1.0 (GEMM/GEMV, attention scores) or ≥ 0.1 (attention output); rms_abs = sqrt(mean (got − ref)²). Filed bound = 2× the measured maximum, rounded up (A-047 convention).

## Filed bounds — F32 accumulate (engine policy)

| Path | K | Measured max_abs | Measured max_rel | Filed bound (abs) | Filed bound (rel) |
|---|---:|---:|---:|---:|---:|
| GEMV F16 storage, F32 acc | 256 | 9.41e-6 | 1.06e-6 | 2e-5 | 4e-6 |
| GEMV F16 storage, F32 acc | 1024 | 1.47e-5 | 4.80e-6 | 3e-5 | 1e-5 |
| GEMV F16 storage, F32 acc | 4096 | 1.00e-4 | 4.77e-6 | 2e-4 | 1e-5 |
| GEMV F16 storage, F32 acc | 16384 | 1.49e-4 | 3.42e-6 | 3e-4 | 1e-5 |
| GEMM F16 storage, F32 acc | 256 | 9.41e-6 | 2.26e-6 | 2e-5 | 5e-6 |
| GEMM F16 storage, F32 acc | 1024 | 2.37e-5 | 5.23e-6 | 5e-5 | 1.1e-5 |
| GEMM F16 storage, F32 acc | 4096 | 1.29e-4 | 1.80e-5 | 2.6e-4 | 3.6e-5 |
| GEMM F16 storage, F32 acc | 16384 | 5.33e-4 | 5.76e-5 | 1.1e-3 | 1.2e-4 |
| Attn scores (Q·K/√D, D=128), F32 acc | 256 | 2.67e-7 | — (no \|ref\|≥1) | 5.4e-7 | — |
| Attn scores, F32 acc | 1024 | 4.62e-7 | 1.81e-7 | 9.3e-7 | 3.7e-7 |
| Attn scores, F32 acc | 4096 | 6.62e-7 | 3.57e-7 | 1.4e-6 | 7.2e-7 |
| Attn scores, F32 acc | 16384 | 5.29e-7 | 4.95e-7 | 1.1e-6 | 1e-6 |
| Attn output (P·V), PV F32 acc | 256 | 2.71e-8 | 1.91e-7 | 5.5e-8 | 3.9e-7 |
| Attn output (P·V), PV F32 acc | 1024 | 3.86e-8 | — (no \|ref\|≥0.1) | 7.8e-8 | — |
| Attn output (P·V), PV F32 acc | 4096 | 3.84e-8 | — | 7.7e-8 | — |
| Attn output (P·V), PV F32 acc | 16384 | 3.97e-8 | — | 8e-8 | — |

## Contrast — pure F16 accumulate (NOT engine policy; filed as the forbidden-path evidence)

| Path | K | Measured max_abs | Measured max_rel |
|---|---:|---:|---:|
| GEMV F16 acc | 256 | 5.18e-2 | 1.40e-2 |
| GEMV F16 acc | 1024 | 1.49e-1 | 1.76e-2 |
| GEMV F16 acc | 4096 | 4.41e-1 | 6.48e-2 |
| GEMV F16 acc | 16384 | 1.41 | 4.35e-2 |
| GEMM F16 acc | 256 | 5.31e-2 | 2.35e-2 |
| GEMM F16 acc | 1024 | 1.90e-1 | 4.76e-2 |
| GEMM F16 acc | 4096 | 1.14 | 1.89e-1 |
| GEMM F16 acc | 16384 | 3.31 | 9.45e-1 |
| Attn output, PV F16 acc | 256 | 3.80e-4 | 1.27e-3 |
| Attn output, PV F16 acc | 1024 | 3.16e-4 | — |
| Attn output, PV F16 acc | 4096 | 3.79e-4 | — |
| Attn output, PV F16 acc | 16384 | 3.25e-4 | — |

## Reading of the tables

- F32 accumulation on the GPU is as well-behaved as A-047 found on CPU: GEMM/GEMV max_rel stays ≤ 5.8e-5 even at K=16384, growing slowly (roughly √K in abs terms). Any GPU F16 path that accumulates in F32 and keeps its output in F32 may be graded against the filed bounds above.
- Pure F16 accumulation is disqualifying at every K: max_rel reaches 0.94 (GEMM, K=16384) — the accumulator saturates the F16 dynamic range as partial sums grow. This is the measured proof, on this GPU, of the A-075/A-047 accumulation-policy law: F16 storage, F32 accumulate, no exceptions for GEMM/GEMV reductions.
- Attention is the forgiving path: scores are a short reduction (D=128) so F32-acc score error is ≤ 6.7e-7 abs at any context length; the P·V output error stays ≤ 4e-8 abs with F32 accumulate even at T=16384, and even F16 PV accumulation stays ≤ 3.8e-4 abs because softmax weights sum to 1 and keep partial sums bounded. The context-length risk in attention is therefore NOT the PV reduction — it is any path that accumulates scores or logits in F16 over long reductions.
- Attention-output max_rel is mostly unmeasurable under the |ref| ≥ 0.1 gate (outputs are convex averages of [-1,1] values and land near 0); the binding metric for attention output is max_abs / rms_abs (rms_abs ≤ 1.3e-8, F32 PV acc). Later slices should grade attention output on abs error, not rel.

## Caveats

- Bounds are filed for the shapes/ranges above on gfx1151 with sequential-order F32 accumulation. WMMA/tensor-core paths, split-K orders, and fused kernels must be re-graded against these bounds (they may pass them — that is what the bounds are for — but the filing does not pre-clear them).
- Inputs are uniform [-1, 1]; larger-magnitude activations scale abs error roughly linearly. Rel bounds are the portable claim.
- NaN/Inf propagation not covered, as in A-047.

## Reproduction

    cd ~/src/gufo-f16-bench/precision
    ~/ai/venvs/ai-dev/bin/hipcc -O2 --offload-arch=gfx1151 -o precision_gpu precision_gpu.hip.cpp
    flock ~/src/.gufo-sr-gpu.lock ./precision_gpu   # deterministic; reproduces run1.log exactly

## Appended note — 2026-12-07 (F16-131 band re-filing, Volmarr's Road 1)

The bounds table above is the original filing at N=32 and is preserved unchanged, including its scope. Per Volmarr's F16-131 band decision (2026-12-07 ~20:21 EST, Road 1), production-N relative-error bands for the o_proj and lm_head paths only were re-filed in-tree in `docs/internal/OPROJ_LMHEAD_ACCUM.md` (Ugla branch `yrsa/f16-131-band-refile` @ d27d143f, off main @ 88b77d75), at 2× the measured production-N maximum (the same 2× convention used above), with max_abs and rms kept as co-gates. That re-filing does not amend the N=32 bands here for any other path or shape.
