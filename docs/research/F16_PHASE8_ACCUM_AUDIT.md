# F16-129 — Accumulator Audit, Every Kernel (Phase 8 opener)

- Slice: F16-129 — Accumulator audit, every kernel (Gufo F16 Speed +
  Robustness campaign, Phase 8 — FP16 numerics & fidelity hardening)
- Date: 2026-12-07
- Base: Ugla main @ cf487c54d36ca48c65f393a95a739b6d59241dfc
  (ls-remote verified this tick; branch yrsa/f16-129-accum-audit)
- Machine: purpleraider (gfx1151, RDNA 3.5). Resident Gufo supervisor
  pid 3453405 verified alive before and after; never touched.
- Law for this phase: PRECISION_BOUNDS_GPU.md (F16-007) — GEMV filed
  <=1e-5 rel, GEMM filed 1.2e-4 @K=16384, attention output graded on
  abs <=8e-8; pure-F16 accumulation is disqualifying (GEMM max_rel
  0.94 @K=16384 measured). K9: FP32 accumulation wherever K is large.
- Method: source audit only. Every row cites file:line for its
  accumulator declaration or WMMA builtin. No code changes in this
  slice; no GPU runs were owed or made (doc-only slice, the
  F16-125/126 pattern) — no battery applies.
- Scope: every F16 GEMM/GEMV/attention accumulator in core
  (src/families/qwen, src/families/llama, shared headers + library
  GEMM wrappers) and in extensions/gemma4, plus the other ROCm model
  ports that share the tree (deepseek_v4_flash, qwen38_flash_next)
  because they carry their own GEMM stacks. o_proj and lm_head have
  no dedicated kernels in either tree: both route through the same
  generic GEMV/GEMM inventory below (o_proj additionally has the
  fused epilogue, row E7), so they inherit those rows' classes.

## Classification key

- **FP32-acc** — the K-reduction accumulates in float (scalar FMA
  chain, float4/v8f registers, or the f32-accumulate WMMA builtin
  `__builtin_amdgcn_wmma_f32_16x16x16_f16_w32`; i32 WMMA for W8A8 is
  integer-exact and combines into float — counted FP32-acc).
- **FP16-acc** — the K-reduction accumulates in __half/_Float16
  (incl. the f16-accumulate WMMA builtin). Any FP16-acc row with
  K > 256 is a named fix candidate (see Fix candidates).
- **Mixed** — FP32 accumulation whose result is rounded to FP16
  between stages (epilogue/staging), or an FP32 step whose
  cross-tile chain passes through FP16. Mixed is not FP16-acc: the
  K-reduction itself never accumulates in FP16.
- Order abbreviations: seq = ascending K, lane-strided with a
  shuffle/DPP tree finish; tile = ascending K-tiles (16 per WMMA
  step); online = online-softmax, ascending position order;
  splitK = partition-ascending partials + FP32 merge.

## A. Core — qwen family GEMM/GEMV (all FP32-acc)

| # | Kernel | Accumulator evidence (file:line) | Class | Order |
|---|--------|----------------------------------|-------|-------|
| A1 | Wave32GEMVKernel_1Row | float dot, src/families/qwen/kernels/gemv.hip:36 | FP32-acc | seq |
| A2 | FastGEMVBlockKernel | float dot, gemv.hip:81 | FP32-acc | seq |
| A3 | Quant GEMV family (QuantWarpBlockDot) | float sum0/sum1/dot0/dot1, gemv_quant.hip:64-122; returns float :28 | FP32-acc | seq |
| A4 | BatchedQuantGEMVKernel | float dot, prefill_quant_gemm.hip:901 | FP32-acc | seq |
| A5 | W8A8BlockedWmmaGEMMKernel | i32 WMMA builtin prefill_quant_gemm.hip:392; float acc prefill_quant_gemm.hip:452 | FP32-acc (i32-exact core) | tile |
| A6 | BatchedGEMMKernel | float dot, prefill_gemm.hip:34 | FP32-acc | seq |
| A7 | HalfPrefillGemmKernel | WMMA f32 builtin prefill_fp16.hip:21; v8f (=float x8, :18) acc prefill_fp16.hip:303 | FP32-acc | tile |
| A8 | DenseWmmaGemmKernel | WMMA f32 builtin prefill_dense_wmma.hip:20 | FP32-acc | tile |
| A9 | SmallBatch GEMM family (BatchedExactBf16GEMMFp32VecKernel, SmallBatchQ8_0ExactFp32VecGEMMKernel, SmallBatchKQuantExactFp32GEMMKernel; also the verify-batch GEMM, which reuses them) | float sums small_batch_gemm.hpp:110, :270, :503 | FP32-acc | seq |
| A10 | hipBLAS GEMM wrapper | HIPBLAS_COMPUTE_32F, hipblas_gemm.hip:32 | FP32-acc | library |
| A11 | hipBLASLt GEMM wrapper | HIPBLAS_COMPUTE_32F, hipblaslt_gemm.hip:107 | FP32-acc | library |
| A12 | FusedQKV projections (qkv.hip) | float dot qkv.hip:58, :193 | FP32-acc | seq |
| A13 | Fused SwiGLU GEMV family | float dot_gate/dot_up swiglu.hip:39-40, :213-214, :449-450 | FP32-acc | seq |
| A14 | DFlash draft dots + draft attention | float acc dflash_kernels.hip:258; float dot :335 | FP32-acc | seq/online |
| A15 | quant::Dot host dispatch (shared) | returns float, src/core/quant/ggml_gemm.hpp (Dot decl) | FP32-acc | seq |

## B. Core — qwen family attention (all FP32-acc)

| # | Kernel | Accumulator evidence (file:line) | Class | Order |
|---|--------|----------------------------------|-------|-------|
| B1 | AttentionKernel / AttentionHalfKernel | float dot attention_decode.hip:98 / :206; float local_sum :132 / :239 | FP32-acc | online |
| B2 | QwenDecodeOnlineAttentionKernel (hd 256, F32 KV) | float running_sum attention_decode.hip:321; float4 output_values :316 | FP32-acc | online |
| B3 | QwenDecodeOnlineAttentionHalfKernel (hd 256, F16 KV) | float running_sum attention_decode.hip:428; float4 output_values; score float :461 | FP32-acc | online |
| B4 | QwenDecodeSplitKAttentionPartialsKernel + ReduceKernel | float running_sum attention_decode.hip:560 / :747; SplitKAttentionHead float4 output + float running_sum, attention_decode_split_k.hpp:134 | FP32-acc | splitK |
| B5 | Graph-captured Ptr variants (Online / Half / Tiled128 / split) | float running_sum attention_decode_graph.hip:99, :199, :360, :529 | FP32-acc | online/splitK |
| B6 | Verify wave64 attention | float score via state.Partial, attention_decode_verify_wave64.hip:67, :160 | FP32-acc | online |
| B7 | BatchedAttentionKernel | float dot attention_batched.hip:127, :157; float local_sum :185 | FP32-acc | online |
| B8 | QwenTiledAttentionKernel | float running_sum[] attention_tile.hip:204 | FP32-acc | online |
| B9 | WMMA tiled attention (prefill) | WMMA f32 builtin attention_wmma.hip:103; v8f o_acc :237, v8f s_acc :338 | FP32-acc | tile/online |

## C. Core — llama family (all FP32-acc)

| # | Kernel | Accumulator evidence (file:line) | Class | Order |
|---|--------|----------------------------------|-------|-------|
| C1 | GemvQuantKernel | QuantWarpBlockDot<float>, llama_ops.hip:38-40 | FP32-acc | seq |
| C2 | GemvF32Kernel | float sum, llama_ops.hip:49 | FP32-acc | seq |
| C3 | DenseGemmKernel | float sum, llama_ops.hip:71 | FP32-acc | seq (16-K tiles) |
| C4 | AttentionKernel (decode) | float acc0/acc[], llama_ops.hip:323-324; float run_sum :340; float dot :346 | FP32-acc | online |
| C5 | PrefillAttentionKernel | float acc0 llama_ops.hip:527; float run_sum :529; float dot :535 | FP32-acc | online |
| C6 | PrefillGqaAttentionKernel | float acc[kGroup] llama_ops.hip:618; float run_sum :620; float dot :637 | FP32-acc | online |

## D. Extension — gemma4 GEMM/GEMV/MoE

| # | Kernel | Accumulator evidence (file:line) | Class | Order |
|---|--------|----------------------------------|-------|-------|
| D1 | HalfGemvKernel | float acc[kRows], extensions/gemma4/hip/gemv.hip.cpp:203; fmaf chain :231 | FP32-acc | seq |
| D2 | HalfGemvShortKKernel | float acc[kRows], gemv.hip.cpp:295; fmaf :306 | FP32-acc | seq |
| D3 | HalfGemvLdsKernel | float acc[kRows], gemv.hip.cpp:355; fmaf :397 | FP32-acc | seq |
| D4 | KQuantGemvKernel / KQuantGemvRowsKernel | float acc, gemv.hip.cpp:97 / :146 | FP32-acc | seq |
| D5 | Wmma GemvKernel + ReduceKernel | WMMA f32 builtin wmma_gemv.hip.cpp:408; float sum ReduceKernel :638 | FP32-acc | tile |
| D6 | FusedSwiGluKernel / FusedSwiGluLdsKernel | float acc/gate_acc/up_acc, swiglu_gemv.hip.cpp:43, :139-140 | FP32-acc | seq |
| D7 | DenseF16GEMMKernel (the generic F16 GEMM: prefill, o_proj, lm_head, PLE proj all route here) | WMMA f32 builtin half_gemm.hip.cpp:27; v8f acc :1059 | FP32-acc | tile |
| D8 | RoutedF16GEMMKernel (routed experts, wide batch) | v8f acc, half_gemm.hip.cpp:439 | FP32-acc | tile |
| D9 | ggml GemvKernel / FastGEMVBlockKernel | float dot, ggml/gemv.hip.cpp:40 / :85 | FP32-acc | seq |
| D10 | ggml quant GEMV family | float sumf/sum0/sum1, ggml/gemv_quant.hip.cpp:31, :67-68 | FP32-acc | seq |
| D11 | ggml W8A8 prefill GEMM | i32 WMMA builtin ggml/prefill_quant_gemm.hpp:127-130; float acc ggml/prefill_quant_gemm.hip.cpp:130 | FP32-acc (i32-exact core) | tile |
| D12 | ggml small-batch GEMM family | float sums/dots, ggml/small_batch_gemm.hpp:58, :202, :318 | FP32-acc | seq |
| D13 | Moe decode: RoutedGemvKernel + RouterKernel | float acc[kSlots] moe.hip.cpp:548; float dot (router) :90 | FP32-acc | seq |
| D14 | Moe prefill GEMM (two instantiations) | WMMA f32 builtin moe_prefill.hip.cpp:56; v8f acc :451, :1212 — but the finished FP32 accumulator is staged through __half LDS/out via SaturatedHalf, moe_prefill.hip.cpp:543, :571, :1306, :1334 | Mixed (FP32-acc; FP16 epilogue staging between the gate/up GEMM and the GeGLU/down stage) | tile |
| D15 | AttnOutputEpilogueKernel (fused o_proj) | float acc attn_epilogue.hip.cpp:33; fmaf chain :51 | FP32-acc | seq |

## E. Extension — gemma4 attention + PLE

| # | Kernel | Accumulator evidence (file:line) | Class | Order |
|---|--------|----------------------------------|-------|-------|
| E1 | AttentionKernel (WaveState decode/fallback) | WaveState{float m; float l; float acc[kPerLane]}, kernels.hip.cpp:592-598; float dot :738 | FP32-acc | online |
| E2 | RowSplitAttentionKernel (split-K decode) | float acc[R][P], kernels.hip.cpp:966; float dot :1291, :1532 | FP32-acc | splitK |
| E3 | AttentionMergeKernel | float acc, kernels.hip.cpp:1614; fmaf merge :1617 | FP32-acc | splitK merge |
| E4 | WMMA prefill attention | WMMA f32 builtin attention_wmma.hip.cpp:45; v8f o_acc :372, v8f s_acc :1218; float running_sum :381 | FP32-acc | tile/online |
| E5 | QkvPostKernel / FusedQkvKernel | float acc, qkv_post.hip.cpp:402; fmaf :420 | FP32-acc | seq |
| E6 | PLE projection (per_layer_model_proj) | device: UnquantizedF16Gemm -> DenseF16GEMMKernel (row D7), ple_proj.hip.cpp:109, :269; CPU reference: float acc, extensions/gemma4/ple_proj.hpp:75 | FP32-acc | tile / seq |
| E7 | PLE norm combine (PleNormCombineKernel + fused) | float sums / rms, ple_proj.hip.cpp:18, :198, :220 | FP32-acc | seq |
| E8 | PLE gather (ple_gather.hip.cpp) | integer indexing only, no float reduction | n/a (no accumulator) | — |
| E9 | PLE gate activation (PleGateActivateKernel, ple_inject.hip.cpp:16) | elementwise gelu/multiply, no reduction | n/a (no accumulator) | — |

## F. Other ROCm model ports in the tree (deepseek_v4_flash, qwen38_flash_next)

These ports carry a ggml-derived MMQ (quantized matmul) stack. Their
ordinary mma overloads are FP32-acc (f32 D tiles:
deepseek mma.hip.hpp:934, :941), but the half2-D overloads below are
the audit's only FP16-acc finds in the whole tree.

| # | Kernel | Accumulator evidence (file:line) | Class | Order |
|---|--------|----------------------------------|-------|-------|
| F1 | MMQ mma, tile<16,16,half2> D (RDNA3 branch) — deepseek_v4_flash | halfx16_t xD accumulated by __builtin_amdgcn_wmma_f16_16x16x16_f16_w32, src/models/deepseek_v4_flash/kernels/rocm/mmq/mma.hip.hpp:1088-1089; guard: AMD_WMMA_AVAILABLE && RDNA3 (:1083) — gfx1151 is RDNA 3.5, inside the RDNA3 family per mmq/common.hip.hpp:59, :68 | FP16-acc | tile |
| F2 | MMQ mma, tile<16,16,half2> D (RDNA3 branch) — qwen38_flash_next | same construction, src/models/qwen38_flash_next/kernels/rocm/mmq/mma.hpp:1068-1069; guard RDNA3 :1063 | FP16-acc | tile |
| F3 | MMQ mma, tile<16,8,half2> D (gfx12 branch) — both ports | halfx8_t acc_frag by __builtin_amdgcn_wmma_f16_16x16x16_f16_w32_gfx12, deepseek mma.hip.hpp:816; qwen38 mma.hpp:796; guard: RDNA4 only — NOT compiled for gfx1151 | FP16-acc (dormant on this machine) | tile |
| F4 | MMQ mma, half2 D under MFMA (CDNA branch) — both ports | acc converted half->float per step, MFMA f32, converted back to half2 (comment at deepseek mma.hip.hpp:820-838); CDNA only, not gfx1151 | Mixed | tile |

## Counts

- Core + extension rows classified: 52 — FP32-acc 51, Mixed 1,
  FP16-acc 0. Plus 2 n/a rows (E8/E9, no reduction exists).
- Other-port rows: 4 — FP32-acc overloads noted in the section
  header, FP16-acc 3 (F1, F2, F3), Mixed 1 (F4).
- Grand total classified: 56 rows — FP32-acc 51, Mixed 2,
  FP16-acc 3.
- Headline: in the campaign's own trees (core qwen/llama +
  gemma4 extension) FP32 accumulation holds everywhere — every
  GEMV, GEMM, WMMA, attention S·V, o_proj and lm_head path. The
  F16-007 law is intact there. All FP16 accumulation in the repo
  lives in the two ggml-MMQ model ports.

## Fix candidates — every FP16-acc with K > 256

MMQ GEMM K is the full projection row length (production hidden
sizes 1536-5120+), so all three FP16-acc rows exceed K > 256
whenever the overload is instantiated.

| Candidate | Source | Maps to |
|-----------|--------|---------|
| ACCUM-FIX-1 | F1 — deepseek_v4_flash MMQ half2 WMMA (mma.hip.hpp:1088-1089) | New Phase 8 successor slice (coordinator-assigned, before the F16-143 verdict): convert the RDNA3 half2-D overload to an f32-D WMMA overload or prove the overload is never instantiated and fence it. First step is the reachability probe in Gap G1. |
| ACCUM-FIX-2 | F2 — qwen38_flash_next MMQ half2 WMMA (mma.hpp:1068-1069) | Same successor slice as ACCUM-FIX-1 (identical construction, one fix pattern). |
| ACCUM-FIX-3 | F3 — gfx12/RDNA4 half2 WMMA (both ports) | Same successor slice, lower priority: dormant on gfx1151 (RDNA4 guard), live only if Ugla ever targets RDNA4. |
| — | F16-130 (attention S·V) | NO fix owed on current evidence: every S·V accumulation in core + extension is FP32-acc (rows B1-B9, E1-E4). F16-130's work becomes the roadmap's re-measurement leg (error at 32768/65536 vs the F16-007 band) only. |
| — | F16-131 (o_proj + lm_head) | NO fix owed on current evidence: o_proj = rows A2/A6/D7/D15, lm_head = rows A1/A2/D1-D5/D7, all FP32-acc. F16-131's work becomes per-kernel error filing vs the F64 reference at production shapes only. |
| — | D14 Mixed (MoE prefill FP16 epilogue staging) | NOT an FP16-acc candidate (the K-reduction is FP32). Named for F16-136 (format-swap census): the SaturatedHalf staging between GEMM stages is a format swap to grade there. |

## Gaps — named, never silently omitted

- G1 (reachability): F1/F2 are template overloads. This source
  audit proves the FP16-acc code compiles for RDNA3 targets; it
  does NOT prove a launched gfx1151 kernel instantiates the
  half2-D overload. The fix slice must open with a build/dispatch
  probe (instantiation trace or a targeted MMQ run) before any
  verdict stronger than "code present, FP16-acc, K unbounded".
- G2: minimax_h3 media kernels (attention.hip.hpp, dense.hip.hpp,
  dit/video/audio ops) — a diffusion/media model, not an F16 LLM
  GEMM/GEMV/attention path; NOT classified by this slice.
- G3: NPU paths (src/core/npu/bfp_gemm.hpp, q8_gemm.hpp) — not GPU
  F16 kernels; NOT classified.
- G4: CPU reference implementations beyond the PLE spot-check
  (row E6) — host float by convention, not exhaustively audited.
- G5: sampler/top-k reductions (qwen sample.hip, ext
  candidates.hip.cpp, logpartition.hip.cpp — the latter is double
  partial, :49) are not GEMM/GEMV/attention accumulators;
  F16-137 owns sampler numerics.
- G6: SSM/DeltaNet recurrence state (qwen ssm*.hip,
  deltanet_decode.hpp) is float-pointer state, spot-checked, not
  row-classified; it is a recurrence, not a K-reduction.

## Fidelity statement

Audit only; no code changed, no GPU run made, no battery owed.
Any correctness bug beyond classification: none found in core +
extension. The F1/F2 FP16-acc construction is recorded above as
named fix candidates per this slice's rule — not fixed here; the
fix slices are F16-130+ and the successor slice named above.
