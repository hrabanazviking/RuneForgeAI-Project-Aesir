# CENSUS_F16_PREFILL.md — F16-006 prefill twin census

**Slice:** F16-006 (Phase 0). Same machine, build, profiler and
fixture pair as CENSUS_F16_DECODE.md (no true F16 fixture loads;
substitution stated there). **Protocol:** `gufo bench -p
<512|2048|4096|8192> -n 1 -d 0 -r 1` per length, one rocprofv3
`--kernel-trace` run per length per fixture, house flock, warm.
Raw logs: `~/src/gufo-f16-bench/census/prof_{smol,zen}_pp*/`.

## Results

Traces: `~/src/gufo-f16-bench/census-f16-006/prof_{smol,zen}_pp{512,2048,4096,8192}/prof_kernel_trace.csv`
(nix rocprofv3, same road as F16-005; resident pid 3666125 verified
alive in `state.txt`). Profiled pp rates: SmolLM2 175.87 / 168.12 /
104.37 / 62.81 t/s; Zen 1242.85 / 1676.84 / 1359.96 / 975.43 t/s
(pp512…pp8192).

### SmolLM2 (llama-family) — category shares by prompt length

| pp | GEMM (DenseGemm) | Attention | Dequantize | Other top |
|---|---:|---:|---:|---|
| 512 | **74.88%** | 9.51% | 11.53% | RopeYarn 2.14% |
| 2048 | **58.07%** | 36.87% | 2.22% | RopeYarn 2.09% |
| 4096 | 35.21% | **62.36%** | 0.70% | RopeYarn 1.30% |
| 8192 | 21.32% | **77.37%** | 0.30% | RopeYarn 0.78% |

Total kernel time 2,517 ms (pp512) → 128,413 ms (pp8192). The llama
prefill path is a **dequant-fallback**: weights are dequantized
(DequantizeKernel) and multiplied by a dense F32 GEMM — at pp512 the
dequant tax is 11.53% on top of the GEMM. Attention takes over
quadratically and owns pp8192.

### Zen 4B (qwen3-family) — category shares by prompt length

| pp | GEMM (rocBLAS Cijk + WMMA) | Attention | Dequantize-to-BF16 | Other top |
|---|---:|---:|---:|---|
| 512 | ≈36.3% | 23.64% (Batched) | **27.74%** | QuantizeAct 2.07% |
| 2048 | ≈52.5% | 16.28% (Tiled) | 12.80% | QKNormRoPE 3.77% |
| 4096 | ≈47.6% | 31.35% (Tiled) | 5.82% | QuantizeAct 2.98% |
| 8192 | ≈36.2% | **51.64%** (Tiled) | 1.99% | QuantizeAct 2.30% |

Total kernel time 1,338 ms (pp512) → 17,296 ms (pp8192). Zen prefill
is a true quantized-GEMM path (rocBLAS Cijk + WKQuantA8 WMMA), but
at short prompts the **dequantize-to-BF16 fallback is the single
largest kernel (27.74% @ pp512)**; its share collapses as length
grows and tiled attention takes over.

### Where prefill time lives — answer

Short prompts: GEMM + dequant (llama: GEMM/dequant-fallback; Zen:
dequant-to-BF16 + GEMM). Long prompts: attention, quadratically —
77.37% (SmolLM2) and 51.64% (Zen) at pp8192. The crossover sits
between pp2048 and pp4096 on both families.

## Gate verdict: F16-006 PASS

Per-length kernel shares filed for pp512/2048/4096/8192 on both
fixtures; GEMM vs attention vs dequant-fallback attribution stated
per length.

