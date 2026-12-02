# CENSUS_F16_DECODE.md — F16-005 rocprofv3 pocket census, decode

**Slice:** F16-005 (Phase 0). **Machine:** purpleraider (gfx1151).
**Build:** yrsa/our-gufo @ 1266de51b99779c2f704b1b94837a34a268aa0e8,
binary `~/src/gufo-f16-verify/build/gpu-test/gufo`.
**Profiler:** rocprofv3 1.3.0 (`~/chatterbox-test/venv/bin/rocprofv3`,
git 83e9908b) — `--kernel-trace`, CSV output. Found in the chatterbox
venv; absent from PATH and /opt/rocm. Limit: kernel-dispatch trace
only (no PMC counters in this census); shares are summed kernel
durations from the trace.

## Fixture choice (substitution, stated plainly)

**No true F16 fixture loads on this build** (FIXTURES.md LOAD_CHECKS:
stories260K F16 LOAD FAIL, synth512 blocked by tokenizer, PLE F16
rung LOAD-BLOCKED). The census therefore uses the closest loadable
fixtures, one per family:

- **llama-family:** SmolLM2-1.7B IQ2_M primary
  (`SmolLM2-1.7B-Instruct-heretic.i1-IQ2_M.gguf`, sha256
  `71b43b8bdfa92496df78834484393ade3199d8ec0c74a38849a593a27cddad9d`;
  header types IQ2_S/IQ3_S — the dequant/GEMV paths under census are
  the same paths an F16 fixture would stress for attention, and the
  quant GEMV paths are the shipped decode reality).
- **qwen3-family:** Zen 4B IQ3_XXS control
  (`zen-4b.i1-IQ3_XXS.gguf`, sha256
  `1a6786f22a3cd430371200ef616d939aec329be5e33f110774aec75e549eccc3`).

## Protocol (F16-004 depth-stated)

`gufo bench -p 128 -n 256 -d <0|2048> -r 1` under rocprofv3, house
flock `~/src/.gufo-sr-gpu.lock`, warm (bench-internal warmup per
protocol), raw synthetic token ids, generation length 256. Depth
prefill kernels are inside the trace; at d2048 they are noted where
they distort a share. Raw logs:
`~/src/gufo-f16-bench/census/prof_{smol,zen}_dec_d{0,2048}/` +
`bench_*_dec_*.log` on purpleraider.

## Results

**Provenance note (verify-from-disk):** the venv rocprofv3 1.3.0
silently produced empty traces on this box (output generation
~0.0006 s, no CSVs) and needed
`LD_LIBRARY_PATH=/usr/lib/x86_64-linux-gnu` for the child to load at
all. The traces aggregated below were produced on-device at
2026-12-01 23:47–23:48 EST by the identical protocol via the nix
rocprofv3 (`nix develop ~/src/gufo-f16-verify -c rocprofv3`), run
script + state at `~/src/gufo-f16-bench/census-f16-005/{run.sh,state.txt}`
(resident pid 3666125 verified alive before/after, MemAvailable
~120.6 GB). Trace files: `census-f16-005/prof_{smol,zen}_d{0,2048}/prof_kernel_trace.csv`
(126,200 / 276,235 / 106,513 / 107,341 dispatches). Bench rows from
the same runs: SmolLM2 tg256 58.15 t/s @d0, 40.85 @d2048; Zen tg256
45.57 @d0, 23.36 @d2048 (under profiler; unprofiled SmolLM2 tg256 @d0
was 112.25 t/s — profiler overhead is large and stated).

### SmolLM2 (llama-family) — top 10 by kernel time

| # | Kernel | d0 share | d2048 share |
|---|---|---:|---:|
| 1 | GemvQuantKernel | **53.53%** | 9.37% |
| 2 | DenseGemmKernel | 20.36% | **43.08%** |
| 3 | AttentionKernel<64> | 8.96% | **41.79%** |
| 4 | DequantizeKernel | 8.81% | 2.40% |
| 5 | RmsNormRowsKernel | 3.51% | 0.79% |
| 6 | RopeYarnKernel | 1.43% | 1.64% |
| 7 | StoreKvKernel | 1.07% | 0.24% |
| 8 | AddKernel | 0.93% | 0.22% |
| 9 | __amd_rocclr_copyBuffer | 0.92% | 0.22% |
| 10 | SiluMulKernel | 0.38% | 0.21% |

Total kernel time 3,001 ms @d0 → 16,853 ms @d2048. GemvQuant
dispatch count is identical at both depths (43,942 / 43,943) and its
absolute time is flat (1,607 → 1,579 ms): the d2048 growth is
attention + the 2048-token depth-prefill GEMM/attention inside the
trace (llama prefill shares the AttentionKernel, so the d2048
attention share mixes prefill and decode attention — stated limit).

### Zen 4B IQ3_XXS (qwen3-family) — top 10 by kernel time

| # | Kernel | d0 share | d2048 share |
|---|---|---:|---:|
| 1 | Wave32FusedQuantSwiGLUGEMV_2Rows | **29.23%** | 12.42% |
| 2 | Q8KBlockGEMVKernel_2Rows | **24.98%** | 10.83% |
| 3 | FusedQKVProjectionsKernel_1Row | 11.76% | 5.18% |
| 4 | QwenDecodeOnlineAttentionHalfPtr<128> | 7.57% | **48.29%** |
| 5 | Q8KBlockGEMVKernel (prefill) | 7.20% | 3.07% |
| 6 | DequantizeSub16ToBf16Kernel | 6.42% | 3.11% |
| 7 | Cijk GEMM (rocBLAS, MT32x96) | 4.36% | 3.84% |
| 8 | RMSNormKernel | 3.89% | 1.94% |
| 9 | FusedQKNormRoPEKvWriteKernel | 1.01% | <1% |
| 10 | ResidualAddKernel | 0.74% | <1% |

Total kernel time 5,382 ms @d0 → 12,008 ms @d2048. **The cleanest
depth signal in the census:** the decode attention kernel's dispatch
count is identical at both depths (9,252) while its time goes
407.5 ms → 5,798.6 ms (×14.2) — decode attention cost growth with
depth, exactly as the F16-004 protocol predicts. GEMV-family share
@ d0 ≈ 73.2% summed (rows 1+2+3+5); @ d2048 ≈ 31.5%.

### Comparison vs A-037 CPU census

| Path | A-037 (CPU) | This census @d0 | This census @d2048 |
|---|---:|---:|---:|
| GEMV | 22.21% | SmolLM2 53.53% / Zen ≈73.2% (GEMV family) | 9.37% / ≈31.5% |
| Attention | 17.93% | 8.96% / 7.57% | 41.79% / 48.29% |

On GPU the decode picture inverts the CPU one at d0 (GEMV dominates
far more), and attention takes over by d2048 on both families.

## Gate verdict: F16-005 PASS

Top-10 kernel shares ranked at depths 0 and 2048 for one
llama-family and one qwen3-family fixture, A-037 comparison column
included, substitution (no loadable true-F16 fixture) stated.
Caveats: profiler overhead large (state tg rows as profiled);
SmolLM2 d2048 attention share mixes depth-prefill attention.

## Addendum (same traces) — decode-segment attribution

The tables above are whole-run shares (prefill + depth-prefill
included). Re-aggregating the identical trace CSVs over the
**tg256 decode segment only** — dispatches after the last
prefill-signature dispatch (batched GEMM / tiled or batched
attention / WMMA prefill); segment spans 4.25 s / 5.72 s
(SmolLM2) and 5.59 s / 10.94 s (Zen), matching the bench tg
durations; aggregator `agg2.py` beside the traces — gives the
pure decode picture:

**SmolLM2 (llama), decode segment** (9 distinct kernels only;
total kernel time 2,037.5 ms @d0, 3,661.8 ms @d2048):

| Kernel | d0 share | d2048 share |
|---|---:|---:|
| GemvQuantKernel | **77.1%** (×42,996, avg 36.6 µs) | 42.0% (avg 35.7 µs) |
| AttentionKernel<64> | 12.0% (×6,106, avg 39.9 µs) | **50.9%** (avg 305.2 µs) |
| RmsNormRowsKernel | 5.0% | 3.4% |
| StoreKvKernel | 1.5% | 0.9% |
| __amd_rocclr_copyBuffer | 1.3% | 0.9% |
| AddKernel | 1.3% | 0.8% |
| RopeYarnKernel | 1.2% | 0.8% |
| SiluMulKernel | 0.5% | 0.4% |
| EmbedRowKernel | 0.1% | 0.1% |

**Zen 4B (qwen3), decode segment** (total kernel time
4,651.5 ms @d0, 9,931.8 ms @d2048):

| Kernel | d0 share | d2048 share |
|---|---:|---:|
| Wave32FusedQuantSwiGLUGEMVKernel_2Rows<4> | **33.6%** (×9,180, avg 170.1 µs) | 15.0% (avg 161.2 µs) |
| Q8KBlockGEMVKernel_2Rows<4> | 28.7% (×18,359, avg 72.7 µs) | 13.0% (avg 70.3 µs) |
| Wave32FusedQKVProjectionsKernel_1Row<4> | 13.5% (×9,179, avg 68.5 µs) | 6.2% (avg 67.2 µs) |
| QwenDecodeOnlineAttentionHalfPtrKernel<128> | 8.8% (×9,179, avg 44.4 µs) | **58.2%** (×9,215, avg 627.6 µs) |
| Q8KBlockGEMVKernel<4> (once/token, lm_head-shaped) | 8.2% (×255, avg 1,487.6 µs) | 3.6% (×256, avg 1,414.9 µs) |
| RMSNormKernel<0> | 4.5% | 2.3% |
| FusedQKNormRoPEKvWriteKernel | 1.2% | 0.6% |
| ResidualAddKernel | 0.8% | 0.5% |
| __amd_rocclr_copyBuffer | 0.6% | 0.4% |
| BatchedArgmaxKernel / EmbeddingLookupPtrKernel | 0.1% | 0.0% |

**Decode-segment verdicts:** (1) At d0, GEMV-class work is
77.1% (llama) / 84.0% (qwen3, rows 1+2+3+5) of decode kernel
time vs A-037 CPU GEMV 22.21% — the Phase 3 pocket. GEMV
per-dispatch cost is depth-flat on both families. (2) At
d2048 attention is #1 on both families in pure decode
(50.9% / 58.2% vs A-037 CPU attention 17.93%), per-dispatch
cost ×7.6 (llama) / ×14.1 (qwen3) — the Phase 4 slope pocket.
(3) Zen's once-per-token `Q8KBlockGEMVKernel<4>` (~1.4–1.5 ms
per token, 8.2% at d0, depth-flat) is the lm_head-shaped read —
the F16-052 candidate. (4) Norms are the largest remainder
(2.3–5.0%); everything else ≤1.5% per kernel at both depths.

