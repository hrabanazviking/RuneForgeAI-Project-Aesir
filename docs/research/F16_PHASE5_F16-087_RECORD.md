# F16-087 RECORD — Tiled prefill for (32,8,128) at F16 weights

**Slice:** F16-087 (Phase 5). **Date:** 2026-12-04.
**Gate: PASS on fidelity + tiled admission; speed gate NOT met — gap named
below (the roadmap gate's own alternative outcome).**
**Branch:** `yrsa/f16-087-tiled-prefill-f16` @
**46abf53e4956e0ebe3c60a27fc70fdf36d6ece84** (ls-remote verified after
explicit-refspec push to `fork` = hrabanazviking/RuneForgeAI-Ugla;
fork main untouched at 4a36218b). **Base:** 76e7ac1b (F16-086 tip).
Worktree `~/src/gufo-f16-tiled87` on purpleraider; bench/evidence dir
`~/src/gufo-f16-bench/tiled87/` (before/ = base build, after2/ = final
build, f32/ = F32 comparison, prof*/ = profiling attempts).
Resident Gufo supervisor pid **3453405** alive and untouched before,
during, and after (verified each leg; final check elapsed 1-17:06:10).
MemAvailable ~120.85–120.90 GB throughout; all GPU runs under the
flock, one at a time.

## What the base actually did (measured, not assumed)

A pure-F16 qwen3 model could not run at all on the HIP executor:

1. **Load:** `Unsupported embedding tensor type for token_embd.weight:
   F16` — `SupportsTensorType` (src/models/qwen/weights.cpp) admitted
   no F16 for the embedding or projection roles. Base bench evidence:
   `before/f16_validate1024.log`, all F16 bench legs rc=1.
2. **Prefill GEMM:** `DescribeQwenGemmFormat(kF16)` granted only
   `cpu_direct`; `ResolveQwenGemmRoute` rejected F16 in HIP prefill
   mode and `gemm_weight` (prefill_chunk.cpp) aborts on rejection.
3. **Decode:** the fused QKV kernels (qkv.hip) and the fused SwiGLU
   GEMV (swiglu.hip) route any type that is not BF16/F32/Q8_0 into
   `QuantWarpBlockDot` — F16 weights would decode as garbage blocks
   (proven live: first after-build had sequential_top1=123 vs the
   batched leg's correct 271 before these two kernels were fixed).
4. The (128,4) tiled-attention instantiation itself (sr6q) is
   weight-type-agnostic and already admitted (32,8,128) — the slice's
   work was admitting F16 weights to every road that feeds it.

## What changed (11 files, +216/−15)

- `src/models/qwen/weights.cpp` — F16 admitted for embedding +
  projection roles (norm stays F32-only; the fixture's norms are F32).
- `src/families/qwen/hip_common/gemm_route.hpp` — F16 gains
  `hip_decode_direct` + `hip_prefill_direct`; new routes
  `kHipPrefillF16Fp32` ("f16_fp32") and `kHipF16Baseline256/512`;
  decode/MTP selection mirrors the F32 baseline split at K ≥ 16384.
- `src/families/qwen/kernels/hipblas_gemm.hip` +
  `ops/gemm.hpp` — `LaunchHipblasGEMMF16`: native F16 weights,
  hipBLAS GEMM with HIP_R_16F inputs, FP32 compute and FP32 output;
  the FP32 activation is rounded to F16 into the shared scratch via
  the existing `LaunchFloatToFp16`, mirroring the BF16 BLAS route's
  activation conversion. `prefill_chunk.cpp` dispatches it.
- `src/families/qwen/kernels/gemv.hip` — `FastGEMVBlockKernel` gains
  an exact `__half` branch (BF16 branch's vector order) behind the
  new baseline routes.
- `src/families/qwen/kernels/qkv.hip` — both fused QKV kernels gain
  exact `__half` branches; the warp-reduction condition in the
  warp-per-row kernel now includes F16.
- `src/families/qwen/kernels/swiglu.hip` — the block SwiGLU GEMV
  gains per-projection `__half` branches; the launcher no longer
  sends pairs touching F16 down the quant wave32 road.
- `src/families/qwen/kernels/embed.hip` +
  `prefill_embed.hip` — exact `__half` branches in all three
  embedding lookup kernels.
- `tests/models/qwen/gemm_route_test.cpp` — F16 capability + route
  assertions (prefill F16 BLAS route, decode/MTP baseline routes).

## Fixture

`~/src/gufo-f16-bench/tiled87/zen-4b.F16.gguf` — 8,051,285,696 B,
sha256 56a69740e56a128f574ae9c66c6ac00b886890474ec286a7dd3e38defa7d68e7,
made on-device with llama-quantize F16 from
`~/src/t3-fixtures/refs/zen.F32ref.gguf` (the house Zen source; the
IQ rungs derive from the same source). Header-verified with the
campaign census parser: qwen3, heads 32, kv_heads 8, head_dim 128,
36 layers, hidden 2560, ffn 9728; tensor histogram F16=253, F32=145.

## Gate evidence (final build, `after2/` on purpleraider)

- **validate-prefill 1024: top1_match = yes** — sequential_top1 =
  batched_top1 = 271, finite = yes, max_abs_diff = 0.04436231,
  cosine_similarity = 0.99999809 (`after2/f16_validate1024.log`).
  Tighter than the IQ1_S model's own validate on the same build
  (max_abs_diff 0.41164780, top1_match = yes,
  `after2/iq_validate1024.log`).
- **Tiled admission proven identical to the IQ path:** bench dispatch
  telemetry for F16 and IQ1_S at pp2048 is the same multiset —
  `prefill_tiled` ×108 at rows=2048, `prefill_baseline` ×108 (the
  sub-1024 legs), same decode graph kernels (`after2/f16_pp2048.log`
  vs `after2/iq_pp2048.log`).
- **Bench (gufo bench, r=2, d0):** F16 pp512 394.45 ± 1.48,
  pp1024 431.44 ± 1.58, pp2048 405.33 ± 0.33, **pp4096 380.00 ±
  0.18**, pp8192 341.54 ± 0.76 t/s; tg1 23.14 t/s. IQ1_S on the same
  build (`before/` + `after2/`): pp512 1268.41, pp2048 1731.40,
  pp4096 1364.22 t/s.
- **Battery:** 8/8 rc=0 before and after (gemm_route, attention
  policy, prefill/decode consistency, WMMA prefill ops, chunked
  boundary, attention regression, prefill quant GEMM ops, long
  context). 7 of 8 logs byte-identical before↔after2; the regression
  log differs only in `median_us_per_dispatch` /
  `marginal_slope_gb_s` timing lines (0 non-timing differing lines —
  the F16-086 noise class).

## The named gap (speed gate)

pp4096 F16 = 380.00 t/s is **27.9% of the IQ1_S path's 1364.22 t/s**,
far outside the 20% band. The gap is NOT the tiled road and NOT this
slice's route choice: dense-weight prefill GEMM rides rocBLAS on
gfx1151, whose dense GEMM kernels run at ~3.3 TFLOP/s effective here.
Cross-check on the same build: the pre-existing F32 hipBLAS road
scores pp2048 = 252.07 t/s (`f32/f32_pp2048.log`) — the new F16 road
(405.33) is the **fastest dense-weight road measured on this
machine, 1.6× the F32 road**. The IQ path's speed comes from its
quant-direct in-kernel GEMMs, a road dense weights cannot take
without a dense WMMA GEMM (the F16-088 WMMA GEMM recipe pass is the
named successor for this column, per PREFILL_SHAPES.md §4).

## Process notes

- Two defects were found and fixed inside this slice's own work, per
  the bug law: (1) the route capability sweep in gemm_route_test
  requires MTP acceptance to mirror `hip_decode_direct` — an initial
  MTP-only F16 carve-out broke that invariant and was removed (MTP
  shares the decode GEMV road); (2) the sequential-leg top1 failure
  traced to the qkv/swiglu quant fall-through described above.
- rocprofv3 produced no kernel-trace CSVs in this session's runs
  (prof/, prof2/ hold only bench logs); the kernel-attribution claim
  above rests on the bench dispatch telemetry + the F32 cross-check,
  both on disk.
- Not integrated to main (per instructions — this slice makes main
  5 banked slices behind; the keeper integrates next tick). F16-045
  untouched.
