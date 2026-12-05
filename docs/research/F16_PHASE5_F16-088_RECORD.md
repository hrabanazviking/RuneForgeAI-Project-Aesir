# F16-088 RECORD — WMMA prefill GEMM: the AMD recipe pass (Phase 5)

**Date:** 2026-12-04 (~21:33–22:05 EST). **Worker:** keeper-dispatched slice worker.
**Base:** Ugla main `b05c2d2d703a66ecbacf79861098d61da181f99e`.
**Branch:** `yrsa/f16-088-wmma-recipe` @ **ed5db0ab51ad4bfd58d2b143a374c5f37ba5e509** (ls-remote verified; fork main untouched at b05c2d2d).
**Worktree:** `~/src/gufo-f16-wmma88` (purpleraider). **Bench/evidence:** `~/src/gufo-f16-bench/wmma88/` (wmma_bench.hip/.csv sweeps, build logs, after/ battery, after_e2e/ e2e).
**Machine:** purpleraider, gfx1151, up 20 days, MemAvailable ~115 GiB (120,901,692 kB at start). GPU flock `~/src/.gufo-sr-gpu.lock` held for every GPU run. Resident Gufo supervisor pid **3453405** verified alive before and after, untouched. Ollama :11437 untouched.

## What was built

F16-087's named gap: dense-weight prefill GEMM rode rocBLAS at ~3.3 TFLOP/s effective. F16-088 adds a **dense F16 WMMA GEMM** (`src/families/qwen/kernels/prefill_dense_wmma.hip` + `ops/prefill_dense_wmma.hpp`): Y[batch][m] = X·Wᵀ, FP16 operands, **FP32 accumulation in K16 order**, fragment orientation mirrored from the quant WMMA GEMM so the oracle comparison is like-for-like. Dispatch follows the F16-086 pattern: structural predicate `UseDenseWmmaGemm(batch, m, k)` in `gemm_route.hpp` (k%16==0, batch/m/k ≥ 256); `prefill_chunk.cpp`'s F16 route converts activations via `LaunchFloatToFp16` into the shared scratch and takes the WMMA GEMM when admitted, the F16-087 hipBLAS route otherwise (loud fallback, unchanged). The K3 recipe steps are bench-selectable kernel variants 0–10; production runs the adopted variant (see below).

Commits (each step its own commit, each measured):
- `798ac6bf` step 0: kernel + variants + dispatch + predicate + route-test checks.
- `bdfe22c3` adoption: production variant 7 (256 tile + L2 group order 5).
- `ed5db0ab` fix: gemm_route_test using-declaration (build fix, no behaviour change).

## Fidelity (A-111 vs the scalar oracle)

- Standalone bench vs a CPU FP32 scalar oracle (K-order accumulation over the same F16 values): max rel err **2.8e-6 … 4.9e-6** for every valid variant, including the edge-masked shape (300, 400, 528) that exercises non-tile-multiple M/N/K. At bench shapes, variants also match the hipBLASLt reference at ≤3.5e-6.
- End-to-end: `gufo bench -m zen-4b.F16.gguf --validate-prefill 1024` → **top1_match=yes** (sequential_top1 = batched_top1 = 271, finite=yes), identical verdict to F16-087's.
- Battery (build-gpu targets, flock): **8/8 rc=0** — qwen_gemm_route_test (incl. the new predicate checks), qwen_attention_policy_test, qwen_attention_prefill_decode_consistency_test, qwen_attention_wmma_prefill_ops_test, qwen_attention_chunked_prefill_boundary_test, qwen_attention_regression_test, qwen_prefill_quant_gemm_ops_test, qwen_attention_long_context_ops_test. IQ1_S path unchanged (pp512/2048/4096 within ±0.5% of F16-087's after2).

## Per-shape TFLOPS table (median of 9, hipEvent; sweep2.csv / sweep1.csv in bench dir)

Shapes are (tokens N, M, K): the five Zen 4B projections at pp2048, one small-batch shape, and the 8192³ yardstick shape.

| Shape (N,M,K) | rocBLAS (F16-087 road) | hipBLASLt best-of-8 heuristic | WMMA v7 (production) | WMMA best variant |
|---|---|---|---|---|
| 2048, 4096, 2560 (q) | 3.96 | 23.24 | **29.87** | v8 30.31 |
| 2048, 1024, 2560 (kv) | 4.21 | 29.55 | **29.95** | v10 31.75 (128-tile stack) |
| 2048, 2560, 4096 (o) | 3.67 | 21.60 | **29.58** | v7 29.58 |
| 2048, 9728, 2560 (gate/up) | 3.73 | 22.84 | **29.33** | v2 30.10 |
| 2048, 2560, 9728 (down) | 2.36 | 17.03 | **30.29** | v7 30.29 |
| 512, 2560, 2560 | 4.18 | 28.51 | **36.89** | v7 36.89 |
| 8192, 8192, 8192 (yardstick) | 3.39 | 16.52 | **21.94** | v1 25.58 (128 tile) |

**Yardstick note (honest):** the recorded K3 yardstick is hipBLASLt **39.07 TFLOPS @8192³**. In this environment (ROCm 10.1, gfx1151) hipBLASLt with heuristic selection — first-result or best-of-8 — measures only **5.5 / 16.5 TFLOPS** at the cube; the vendor `hipblaslt-bench` binary is broken here (liblapack `cherk_64_` symbol error), so an exhaustive-search reproduction of 39.07 could not be run this tick. Against the recorded yardstick, production v7 reaches **56%** at the cube (best variant v1: 65%); against every live-measured road the WMMA GEMM wins every census shape (vs rocBLAS 6–12×; vs live LT-best 1.0–1.8×). The 39.07 figure is carried as *not reproduced under heuristic selection on this build* — a named remainder for a future exhaustive-Tensile yardstick check, not silently dropped.

## Recipe step deltas (one step per measurement; losers reverted, on record)

Baseline v0 = dense port at 128×128 tile, scalar-width copies, swizzled LDS, group order 3, single buffer. Deltas vs the previous step's config, census-shape aggregate (summed ms over the five 2048-batch projections) + 8192³:

| Step | Delta | Verdict |
|---|---|---|
| 128-bit copies (v0→v1) | aggregate 11.50→11.77 ms (−2%); cube 25.57→25.58 | **Neutral** — the compiler already vectorized the scalar loads. uint4 form kept (identical perf, matches the quant kernel's idiom). |
| Tile growth 128→256 (v1→v2) | aggregate 11.77→10.46 ms (**+11%**); per-shape +3…+16%; cube 25.58→22.68 (**−11%**) | **Adopted for prefill** (the served shapes win); the cube regression is filed — the cube is not a served prefill shape, and even there v2 is 6.7× rocBLAS. |
| Double buffering @128 (v1→v3) | aggregate +29% ms (loses 15–30% per shape) | **REVERTED** — LDS stage contention/occupancy costs more than the overlap gains on gfx1151. (At the 256 tile DB does not fit at all: 128 KB > 64 KB LDS limit — link error on record in build_bench.log.) |
| LDS pad vs permute @128 (v1→v4) | aggregate +22% ms (loses 10–25% per shape) | **REVERTED** — the swizzle/permute scheme wins; pad also costs 1.5× LDS (pad at 256 = 98 KB, over the limit). |
| Buffer descriptors (v5) | **Invalid**: raw buffer loads return zeros | **REVERTED with evidence** — isolated `rsrc_test.hip` in the bench dir: `__builtin_amdgcn_raw_buffer_load_b128` via `__builtin_amdgcn_make_buffer_rsrc` returns all-zero for flags 0x11000000 and 0 on gfx1151/ROCm 10.1 while plain loads of the same memory are correct. (v5's apparent 41–45 TFLOPS is the zero-load artefact — not a result.) |
| K-deepening BK4→BK8 @128 (v1→v6) | aggregate +16% ms (loses 8–24% per shape) | **REVERTED** — deeper LDS staging starves occupancy at these tiles. |
| L2 block order, group 3→5 @256 (v2→v7) | aggregate 10.46→10.09 ms (**+3.5%**); o-proj +20%, down +4.5%, q +1%, kv −1.4%, gate/up −2.5%, cube −3.2% | **Adopted** — best aggregate census time in both sweeps. |
| Prefetch interleave iglp_opt (v7→v8) | aggregate 10.09→10.22 ms (−1.2%, within noise) | **Not adopted** — no measurable gain on the dense road (unlike the IQ4 quant road). |
| Double-buffering RE-TEST on the final stack @128 (v9 DB vs v10 no-DB) | DB loses or ties on 6 of 7 shapes (cube 12.33 vs 13.76) | **REVERTED, confirmed twice** — the recipe's re-test agrees with the first test: no DB on this GPU. |

**Production config = variant 7**: 256×256 tile (WM 8×WN 4, 1024 threads), BK=4, swizzled LDS, uint4 copies, group order 5, single buffer, no iglp.

## End-to-end effect (Zen 4B F16 fixture, sha256 56a69740…; after_e2e/ vs tiled87/after2)

| Prompt | F16-087 (rocBLAS GEMM) | F16-088 (WMMA GEMM) | Δ |
|---|---|---|---|
| pp512 | 394.45 t/s | 1228.96 t/s | 3.1× |
| pp1024 | 431.44 | 1919.14 | 4.4× |
| pp2048 | 405.33 | 1897.72 | **4.7×** |
| pp4096 | 380.00 | 1571.76 | 4.1× |
| pp8192 | 341.54 | 1073.36 | 3.1× |

F16-087's named gap (pp4096 at 27.9% of the IQ path's 1364 t/s) is closed and passed: pp4096 is now 1571.76 t/s, **115% of the IQ1_S reference**.

## Gate verdict

**PASS with two named remainders.** Every recipe step was applied, measured per-shape, and kept or reverted on the record (including the double-buffering re-test). Fidelity: FP32-accumulate WMMA only; A-111 vs the scalar oracle ≤4.9e-6 and validate-prefill top1_match=yes. Battery 8/8 rc=0. Remainders: (1) the 39.07 hipBLASLt yardstick is not reproducible under heuristic selection on this ROCm build (live LT-best 16.52 @8192³; vendor bench binary broken) — production reaches 56% of the recorded figure at the cube, 65% for the best variant; (2) at 8192³ the 128 tile beats the adopted 256 tile (25.58 vs 21.94) — a shape-keyed tile switch is possible future work, deliberately not added: no served prefill shape is a cube.
