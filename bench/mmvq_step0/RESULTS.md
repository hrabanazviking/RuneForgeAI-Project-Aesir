# MMVQ STEP 0 — RESULTS (Aesir Speed Commission, slice M-0, 2026-12-05)

Base: main @ d1d41509, branch yrsa/mmvq-step0, purplelongship (RTX 2060, sm_75).
Raw evidence: ~/aesir-speed-benchmark/results/mmvq-step0/ on purplelongship.
Model: llmfan46 gemma-4-E2B heretic, blob sha256 b458a896..., /tmp/f2/store.

## 1. Standalone matvec benchmark (real tensors, same activation, FP32 reference)

Aesir: block_matvec_kernel[12] (Q4_K) as the integrated build runs it
(aesir_engine/tests/bench_mmvq_step0.mojo; K launches over K fresh buffer
sets, one sync — this MAX stack faults on repeated launches against one
buffer set, recorded as named row M0-HARNESS-1).
llama.cpp: ggml public-API mul_mat on the CUDA backend of the house build
(/usr/local/lib/ollama libggml, b12973 line) — this dispatches to MMVQ for
1-column quantized matmul; repeated graph computes use ggml's CUDA-graph
replay, its production decode mode (bench/mmvq_step0/mmvq_bench.c).
Activation: identical LCG sequence in both benches. Reference: FP32 dot over
gguf-py-dequantized weights, computed independently (compare.py).

| shape (tensor) | cols x rows | bytes | Aesir us | Aesir GB/s | MMVQ us | MMVQ GB/s | ratio |
|---|---|---|---|---|---|---|---|
| attn_q blk.0 | 1536x2048 | 1,769,472 | 31.81 | 55.6 | 25.35 | 69.8 | 1.26x |
| attn_k blk.0 | 1536x256 | 221,184 | 5.94 | 37.2 | 14.65 | 15.1 | 0.41x * |
| attn_output blk.6 | 2048x1536 | 1,769,472 | 33.24 | 53.2 | 21.05 | 84.1 | 1.58x |
| ffn_gate blk.0 | 1536x6144 | 5,308,416 | 61.43 | 86.4 | 40.51 | 131.1 | 1.52x |
| ffn_down blk.4 (Q4_K) | 6144x1536 | 5,308,416 | 87.97 | 60.3 | 47.57 | 111.6 | 1.85x |
| ffn_down blk.16 (Q4_K) | 12288x1536 | 10,616,832 | 182.26 | 58.3 | 74.31 | 142.9 | 2.45x |

* attn_k MMVQ figure is the 1-op CUDA-graph replay floor (~14 us), not
kernel time; it depresses MMVQ's blended rate. Byte-weighted over the six
shapes: Aesir 402.7 us / 26.0 MB = 64.5 GB/s blended; MMVQ 223.4 us =
116.3 GB/s blended (123.4 GB/s excluding the replay-bound attn_k).
Standalone ratio on identical shapes/bytes: ~1.8x in MMVQ's favour.

Errors vs FP32 reference (max / mean abs): Aesir 4.1e-07..2.5e-06 /
8.7e-08..4.3e-07 (its FP32-accumulated dequant path, near-exact). MMVQ
0.0108..0.0249 / 0.0023..0.0047 — the Q8_1 activation-quantization class,
exactly the fidelity trade the port accepts (llama.cpp's production
numerics; the DP4A gate bars apply).

Per-token byte census (from the GGUF, excl. PLE lookup tensor): Q4_K
910,835,712 B + Q6_K 545,771,520 B = 1,456,607,232 B of matvec weight
traffic per decode token.

## 2. Per-token timeline (1,000-token class, integrated build @ d1d41509)

Chat CLI, CP2/CP3 method (512 vs 1024 walls, same prompt, temp 0):
128 tok wall 12.81 s, 1024 tok wall 37.03 s -> marginal 27.03 ms/token
(37.0 tok/s), matching Checkpoint 3's 36.15 tok/s within noise.
Method limits: nsys is broken on this laptop (recorded fact); no in-engine
per-kernel timer exists, so the decomposition is by difference against
instrument 1: matvec weight traffic at Aesir's measured standalone rates
accounts for roughly 16-20 ms of the 27.0 ms (the crude full-sum at
per-class rates gives 26.2 ms, an over-count because small-tensor and
lm_head rates are worse standalone than in-engine; S7's in-engine
accounting gave ~53 GB/s effective, consistent with matvec dominating).
The remaining ~7-11 ms/token is attention scores/softmax, norms,
elementwise, PLE, sampling and launch/host work. GPU util sampled at 1 s
during a 1024-token run: 26 of 38 samples at 100% (mean 74% including
load/prefill phases) — the token is kernel-work-bound, not idle-bound.

## 3. Kernel launches per token — re-census

Runtime interception attempted: an LD_PRELOAD shim over
cuLaunchKernel/cuLaunchKernelEx/cuGraphLaunch counted 0 — MAX resolves
CUDA driver entry points via dlsym, bypassing PLT interposition (method
limitation, recorded; shim source in this folder). Code-counted re-census
(the S6 method) on the current tree (gemma4_cuda.mojo forward() + helper
launch sites): ~25-27 launches per layer x 35 layers + ~10 token-level
(embed x2, PLE proj/norm/element, final norm, lm_head, softcap, sampler,
span copy) = ~905 launches/token, unchanged class from S6's 905.
Named row M0-CENSUS-1: a runtime launch count needs a MAX-level counter
or CUPTI; neither is available on this stack/laptop today.

## 4. Q8_1 byte-level proof — SETTLED: 36 bytes, Aesir main is WRONG

ggml canonical (house tree, koboldcpp-study ggml + house libggml-base):
- ggml-common.h: #define QK8_1 32; block_q8_1 { ggml_half d; ggml_half s;
  int8_t qs[32]; }; static_assert(sizeof == 2*sizeof(ggml_half)+QK8_1).
- Compiled proof (gcc, GGML_COMMON_DECL_C): sizeof(block_q8_1)=36,
  offsetof(d)=0, offsetof(s)=2, offsetof(qs)=4.
- gguf-py GGML_QUANT_SIZES[Q8_1] = (32, 36).
- REAL byte stream: quantize_row_q8_1_ref exported (T) from the house
  /usr/local/lib/ollama/libggml-base.so was called on a known 64-float
  input (q81_stream.c): 72 bytes out = 36 B/block; block 0: d(f16 @0)=
  0.007504 (= amax/127), s(f16 @2) = -4.105469 ~= d*sum(qs) (f16 rounding),
  qs (@4..35) == round(x/d) exactly, both blocks (q81_verify.py).
Layout: [0:2] f16 d, [2:4] f16 s = d*sum(qs), [4:36] 32 x int8.
Aesir main's compute.mojo dequantize_q8_1 assumes 40-byte blocks, an F32
scale at offset 0 and payload at offset +8 — wrong on size, scale type
and payload offset. yrsa/q8-1-fix (36 B) is PROVEN correct; main's
40-byte reading must be corrected before the MMVQ port relies on Q8_1
(named prerequisite in UNIFICATION_PLAN_MODELS_QUANTS.md — now closed).

## 5. VERDICT

The MMVQ premise is SUPPORTED, with a corrected expectation. On identical
real shapes and bytes, Aesir's current matvec costs ~1.8x llama.cpp's
MMVQ per useful output (up to 2.45x on the wide ffn_down shape), and
matvecs dominate the 27.0 ms token. The gap is kernel-bound, not
launch/host-bound (905 launches/token but GPU saturated; S6's <=1 ms
gap accounting stands). Porting the MMVQ shape at full parity on the
matvec share alone recomputes to ~27.0 -> ~17-19 ms/token (~53-59 tok/s),
NOT the transfer note's ~11 ms: the remaining ~8-10 ms/token is
attention/norm/elementwise/launch work the matvec port does not touch
(llama.cpp's 10.80 ms total shows that remainder is compressible by the
queued flash-decoding + graph work, in that order). The port remains
the headline slice; its expected value is a ~1.5x decode gain by itself,
with the seat decided by the follow-on slices. No serving-path code was
changed in this slice.
