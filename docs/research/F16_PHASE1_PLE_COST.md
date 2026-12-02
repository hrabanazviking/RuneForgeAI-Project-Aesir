# PLE_COST.md — F16-033 PLE performance first read (E4B F16)

**Slice:** F16-033 (Phase 1). **Date:** 2026-12-02. **Machine:** purpleraider (gfx1151).
**Build:** extension `yrsa/f16-029-quant-ple` @ 84ddb8b6 (binary sha256 `06eb246e91e6df83…`, the F16-029 build of that exact commit).
**Branch:** `yrsa/f16-033-ple-cost` @ 84ddb8b6 — zero code changes (measurement slice); this doc is the bank.
**Model:** E4B F16 rung, sha256 prefix `b1945ca2bf4b1855…` (re-verified before and after).
**Resident:** supervisor pid 3666125 alive before/after, never touched. All runs = `gufo bench` side driver under flock `~/src/.gufo-sr-gpu.lock`.
**Profiler:** nix rocprofv3 `--kernel-trace` (the venv rocprofv3's empty-trace trap avoided per F16-005); traces proven non-empty (decode trace 45,995,338 B, 155,864 dispatches).
**Evidence (device):** `~/src/gufo-f16-bench/ple-cost/` — `prof_dec_d0/`, `prof_pp512/`, `prof_pp2048/`, `agg*.py`, bench logs, `state.txt`.
**Rates:** unprofiled tg256 @ d0 **19.31 t/s**, pp128 1228 t/s; profiled tg256 19.71, pp512 2156, pp2048 2735 t/s.

## DECODE (tg256 @ d0; pure decode segment = 152,234 dispatches after the last prefill-signature dispatch, impurity-checked: zero prefill GEMM/WMMA dispatches inside; total decode kernel time 11,988.5 ms ≈ 47.3 ms/token)

Context: `HalfGemvKernel<1>` (all F16 GEMVs) = **90.06%** of decode kernel time — the Phase 3 pocket; PLE rides inside it in part.

| PLE item | Kernel / shape | Share of decode kernel time | Per-token |
|---|---|---:|---:|
| **PLE projection (ple_proj)** | HalfGemvKernel<1>, N=2560 × K=256 (sequence-attributed: first 2560-row GEMV after each PleGateActivate) | **3.53%** (x10,070, avg 42.06 µs; ceiling 3.74% if all 10,657 gate sites are charged at the same avg) | 42.06 µs × 42 layers |
| Per-layer gate projection (inp_gate) | HalfGemvKernel<1>, N=256 × K=2560 | 0.84% (x10,630, avg 9.45 µs) | 9.45 µs × 42 |
| Model projection (per_layer_model_proj) | HalfGemvKernel<1>, N=10752 × K=2560 | 0.54% (x242, avg 266.31 µs) | once/token |
| Gate-activate | PleGateActivateKernel | 0.31% (x10,657, avg 3.43 µs) | 3.43 µs × 42 |
| Gather | PleGatherF16Kernel | 0.035% (x238, avg 17.38 µs) | once/token |
| Norm + combine | PleNormCombineKernel | 0.009% (x248, avg 4.45 µs) | once/token |
| **Named PLE total (excl. fused finish)** | | **5.26%** | |
| Injection add + post-norm (fused) | inside PostFeedForwardNormKernel<1024> (total 1.77%, x21,291 = 2 calls/layer/token) | ≈0.88% (PLE increment ≈ one of the two fused calls; not separable in-trace) | |
| **PLE total incl. fused-finish increment (est.)** | | **≈6.1%** | |

Shape note (a real finding): the two per-layer PLE GEMVs read the same 1.31 MB weight each, but ple_proj (N=2560, K=256) takes 42.06 µs ≈ **31 GB/s** while inp_gate (N=256, K=2560) takes 9.45 µs ≈ **139 GB/s**, and the once-per-token model_proj (55.0 MB) runs at ≈**207 GB/s**. The short-K ple_proj shape is latency/occupancy-bound — it is where PLE's decode cost actually lives.

## PREFILL (whole-trace shares; each run = prefill + 1 decode token)

| PLE item | pp512 (592.2 ms kernel) | pp2048 (1615.1 ms kernel) |
|---|---:|---:|
| Gather (PleGatherF16Kernel) | 0.055% | 0.069% |
| Norm + combine (PleNormCombineKernel) | 0.104% | 0.167% |
| Gate-activate (PleGateActivateKernel) | 0.232% | 0.222% |
| **Named PLE kernels subtotal** | **0.39%** | **0.46%** |
| PLE GEMMs (model_proj + inp_gate + ple_proj) — ride the shared DenseF16GEMM pool (70.2% / 79.6% of kernel time), not name-attributable in-trace | est. ≈1.3% | est. ≈1.4% |
| Injection add + post-norm (fused PostFeedForwardNorm total 2.01% / 3.65%; PLE increment ≈ half) | est. ≈1.0% | est. ≈1.8% |
| **PLE total (named + estimates)** | **≈2.7%** | **≈3.7%** |

GEMM estimate method (labeled, upper-bound style): PLE weight stream per token = inp_gate + ple_proj 110.10 MB (F16-023 §1) + model_proj 55.03 MB = 165.1 MB of the ≈9.24 GB per-token weight stream = 1.79%, applied to the GEMM pool's share. `NarrowKernel` (1.48% @ pp512) is shared with the generic binary16 prefill path (executor.cpp:548, 809) and is NOT charged to PLE.

## Gather achieved bandwidth (vs pure-READ roofline 242.2 GB/s, F16-001)

Gather traffic = 21,504 B/token of table read (F16-023 §1); ple_raw write adds 43,008 B/token FP32.

| Case | Avg time | Read-only BW | % of 242.2 | Read+write BW |
|---|---:|---:|---:|---:|
| Decode (1 row) | 17.38 µs | **1.24 GB/s** | 0.51% | 3.71 GB/s (1.53%) |
| Prefill chunk, 16 rows | ~50 µs | 6.8 GB/s | 2.8% | — |
| Prefill chunk, 512 rows | 138.1 µs | **79.7 GB/s** | 32.9% | — |
| Prefill chunk, 2048 rows | 532.6 µs | **82.7 GB/s** | 34.1% | — |

Verdict: the gather is **latency-bound, never bandwidth-bound**. At decode it moves 21.5 KB in 17.4 µs with a single 256-thread workgroup — its cost is launch/latency, and at 0.035% of decode it is not a pocket. Batched at prefill it reaches ~80 GB/s (⅓ of roofline) — respectable for a dequantizing gather, still not a pocket at ≤0.07% share.

## GATE verdict — PASS, with the >5% naming

- **No single PLE kernel exceeds 5% of decode time.** The largest single PLE item is the **ple_proj GEMV shape at 3.53%** of decode kernel time.
- Named Phase 3/5 candidate (borderline, named explicitly per the gate's intent): **the ple_proj projection GEMV (HalfGemvKernel<1> at N=2560 × K=256)** — 3.53% of decode at only ~31 GB/s achieved on its weight stream, vs ~207 GB/s for the model_proj GEMV in the same run. A short-K GEMV specialization (or fusing ple_proj with the gate-activate + fused finish) is the one PLE-shaped target the speed phases should price. Everything else PLE is ≤0.84% per item in decode and ≤0.23% per named kernel in prefill.
- Total PLE cost: **≈6.1% of decode** (5.26% named + ≈0.88% fused-finish increment), **≈2.7% of prefill @ pp512**, **≈3.7% @ pp2048** (named kernels only 0.39% / 0.46%; the rest is the labeled GEMM-stream estimate + fused-finish increment).
