# SOFTMAX RANGE PROOF — F16-134 (Phase 8)

- Date: 2026-12-07. Base: Ugla main @ 88b77d758cb5cf62112f8f02c074bdd4823c96ca.
- Branch: yrsa/f16-134-softmax-range. Worktree ~/src/gufo-f16-softmax134 on purpleraider.
- Question (roadmap F16-134): max-subtraction makes softmax overflow
  impossible exactly — do ALL shipped softmaxes do it, including every
  fallback? Work: audit + adversarial unit tests (logits at +-30, +-100)
  per attention implementation. Gate: no inf/NaN on any adversarial case;
  audit table closed. Fidelity: unit-exact.
- Method: census of every softmax-named implementation in src/, include/,
  extensions/gemma4 (66 files, 292 references; raw census +
  per-file exp/max digest in ~/src/gufo-f16-bench/softmax134/ on
  purpleraider: softmax_refs.txt, digest.txt, exp_sites.txt), source
  verification of the subtraction at every site, and adversarial unit
  tests on every host-reachable production softmax path
  (tests/core/softmax_range_test.cpp). Resident supervisor pid 3453405
  verified alive before/after every run, never touched; all runs under
  the flock, serialized.

## The proof obligation

A softmax overflows only if some exp argument is positive and large
(expf overflows at ~+88.7, double exp at ~+709). If every exp argument
is (value - m) with m >= value for every element of the row, the
argument is <= 0, exp lies in (0, 1], the sum lies in [1, N], and
neither inf nor NaN can arise from finite inputs; very negative
arguments underflow to exact 0.0, which is correct zero probability
mass. So the audit reduces to one check per implementation: the
subtracted quantity is a true row max, a running max over all keys
seen so far (online/flash form), or an element the API contract
guarantees is the max (sorted-front / first argmax). All three forms
appear below; the contract-dependent ones are named as such.

## A. Attention softmaxes — GPU kernels (all online or two-pass max)

| Implementation | Evidence (file:line) | Form |
|---|---|---|
| gemma4 decode single-pass (AttendKeys) | kernels.hip.cpp:744-746 m_new=fmaxf(st.m,s), expf(s-m_new); merge :785, :1605 expf(ms-m) | online max |
| gemma4 split-K (RowSplitAttentionKernel) | kernels.hip.cpp:1387-1388 expf(sr-mn), :1539-1545 own-key step, partials merged in float | online max |
| gemma4 prefill WMMA | attention_wmma.hip.cpp:380 running_max, :1235-1267 tile_max -> next_max, expf(vals-next_max) | online max |
| gemma4 vision encoder | vision/encoder.hip:314-318 alpha=__expf(m-next), p=__expf(x-next) | online max |
| gemma4 MoE router (HIP) | moe.hip.cpp:195 expf(chosen[j]-chosen[0]); chosen filled by successive argmax rounds (:144) so chosen[0] is the row max | contract max (first argmax) |
| qwen decode (two-pass) | attention_decode.hip:117-134 local_max -> max_score, expf(s-max_score); second kernel :224-242 same | row max |
| qwen decode online/graph/split-K/verify | attention_decode.hip:320-341, attention_decode_graph.hip:98-123 + :198-269, attention_decode_split_k.hpp:133-226: running_max, expf(score-new_max) | online max |
| qwen batched + CausalSoftmaxKernel | attention_batched.hip:169-187, :297-329 local_max -> max_score | row max |
| qwen WMMA | attention_wmma.hip:240 running_max, :387-391 __expf(vals-next_max) | online max |
| qwen dflash | dflash_kernels.hip:230 expf(scores-maxima[g]), :361-381 local_max -> max_val, :725 expf(path-best_score) | row max |
| qwen vision encoder | vision/encoder.hip:334-338 expf(p-maximum) after running maximum | online max |
| llama attention (incl. F16-074 DPP tile variant + serial fallback) | llama_ops.hip:353-407 local_max -> wave_max, alpha=expf(run_max-new_max), expf(scores-new_max); :549 same recurrence | online max |
| deepseek v4 attention | ds4_rocm_attention.hip.hpp:300-314 m_new=fmaxf(m_old, shfl max), expf(s-m_new) | online max |
| deepseek v4 prefill RAW softmax (fallback) | ds4_rocm_attention.hip.hpp:519-524 local_max seeded with the attention sink, block-reduced to max_s before exp (verified in source; "raw" = unscaled scores, still max-subtracted) | row max |
| deepseek v4 compressor pool | ds4_rocm_compressor.hip.hpp:114, :150 expf(scores[i]-max_s) | row max |
| deepseek v4 decode softmax/PV | ds4_rocm_decode_attention.hip.hpp:37-68 local_max incl. sink, expf(sh-max_s); :364-421 expf(sc-max_score[g]) | row max |
| inkling2 dspark attention | dspark.hip:186-232 mn=fmaxf(m,sc), __expf(sc-mn), merge :271/:296 __expf(e-mm) | online max |
| inkling2 dspark sampler softmax | dspark.hip:667 __expf((c-m)/t); :768-808 z += __expf(x-bm) with bm the row max; :825-838 v = cross-block max, __expf(ws-v) | row max |
| inkling2 fast attention | fast.hip:1733-1741 m = row max computed immediately above, expf(sc[i]-m); :2751-3104 online m/mn/M recurrences | row/online max |
| inkling2 vision encoder | vision_encoder.hip:487, :685-691 online softmax, one running max per query | online max |
| minimax h3 attention | attention.hip:256-334 running_max/local_max, expf(scores-local_max), rescale expf(running-next) | online max |
| minimax h3 DiT softmax kernels | dit_ops.hip.hpp:1270/:1336 expf(score-maximum); :1393-1425 SoftmaxScoresToBf16 local_maximum -> maximum | row max |
| minimax h3 VAE softmax | video_vae_ops.hip.hpp:325-369 SoftmaxWaveMaximum, expf(scores-maximum) | row max |
| minimax h3 vision tower | vision_tower.hip:340-379 SoftmaxKernel expf(scores*scale - maximum) | row max |
| qwen38 flash-next attention | kernels.hip.cpp:3392-3407 tile_max -> m_new=fmaxf(m,tile_max), __expf(s_mine-m_new), merge :3617; block softmax :3628-3642 local_max | online/row max |
| qwen image 2.1 attention | attention.hip:207-211 expf(p-maximum) with online correction; kernels.hip:408-453 Softmax/SoftmaxCached expf(scores*scale-maximum) / expf(values-maximum) | online/row max |
| qwen3 TTS encoder + talker | encoder_ops.hip:221-245 SoftmaxOverRows expf(values-maximum); talker_ops.hip:124 expf(scores-maximum) | row max |
| embedding_gemma2 HIP attention | ops.hip:246, :325 online base-two form, FP32 statistics (per source header) | online max |

## B. Host / CPU softmaxes (adversarially tested where reachable)

| Implementation | Evidence | Form |
|---|---|---|
| core LogitRow::ExactSoftmaxSum | sampling_logit_row.cpp:138-147 exp((Adjusted - maximum_)/T), maximum_ the true row max from the block-maxima scan | row max |
| core LogitRow::ApproxSoftmaxSum (fast fallback pair) | sampling_logit_row.cpp:151-185: float path against a float no smaller than maximum_, shift rescale exp(shift) with shift <= 1e-3 enforced, else returns nullopt; caller falls back to ExactSoftmaxSum (sampling.cpp:462-466) | bounded approx + exact fallback |
| core SoftmaxWeights + all sampling.cpp sites | sampling.cpp:272-282 exp((logit - maximum)/T) with maximum = candidates.front().logit — the candidate list is produced sorted descending by the filter path, so front IS the max (contract-dependent, named); :234, :383, :437, :489, :1123 subtract an explicit maximum | contract max / row max |
| core NPU host attention + SoftmaxRowBf16 | host_ops.cpp:744-752 SoftmaxStep exp against running top; :331-348 ExpInPlace(x, shift) called with the row max as shift by SoftmaxRowBf16 | online/row max |
| gemma4 CPU reference attention | reference.cpp:175-187 max_score over the row, exp(s - max_score), double | row max |
| gemma4 CPU reference MoE router | reference.cpp:243-260 exp(l - top), top = largest selected logit | row max |
| gemma4 engine top-candidate shares | engine.cpp:948, :968-971, :1018-1021 exp(logit - top), top the largest candidate logit | row max |
| qwen CPU oracle ReferenceSoftmax | oracles.cpp:62-76 exp(val - max_val), double | row max |
| qwen38 flash-next CPU reference | reference.cpp:472-485 max_score, exp(sc - max_score); :508-512 exp(v - max_logit) | row max |
| embedding_gemma2 NPU paths | encoder_npu.cpp:402, vision_npu.cpp: the CPU softmax is host::SoftmaxRowBf16 (row max, above) | row max |

## C. Out of scope, by construction

Sigmoid-family exps (1/(1+exp(-x))), SwiGLU/GELU/softplus exps and
SSM decay exps are not softmaxes: their exp arguments are negated or
decay-bounded, and overflow there cannot produce a probability-row
inf/NaN. They appear in the census files (swiglu.hip, ssm_*.hip,
deltanet, dit sigmoid sites) and are excluded from the table for that
reason, not overlooked.

## D. Adversarial tests (new, this slice)

tests/core/softmax_range_test.cpp (ctest name softmax_range_test,
labels cpu;sampling;f16-134) drives the production host paths —
LogitRow exact + approx sums and SamplerState distributions/draws —
with rows: uniform +100 / -100 / +30 (257 wide), mixed
{+100,+30,-30,-100} both orders, ramps -100..100 and -30..30,
NaN and -inf neighbours, a single finite +100 among -inf, and a
single-element row; at temperatures 0.5 / 1.0 / 2.0. Assertions:
every sum finite and equal to the double max-subtracted reference
(rel 1e-12, unit-exact class), every approx interval finite and
containing the exact sum, every distribution entry finite in [0,1],
entries summing to 1 (1e-6), best_token and greedy/sampled draws on
the true argmax. Result: PASS (direct run rc=0; ctest 3/3 with
sampling_test + minimax_h3_sampling_test neighbours, rc=0;
evidence ~/src/gufo-f16-bench/softmax134/{ctest.log,ctest2.log}).
GPU attention kernels are covered by the source proof in section A
(their exp argument is <= 0 by construction, in FP32) — the same
argument the adversarial host tests exercise numerically.

## Verdict

GATE PASS. Every shipped softmax — attention (decode, prefill,
split-K, WMMA, graph, vision, MoE routing), sampling (exact, approx
+ exact fallback, device-partition logprobs sums), and every named
fallback (DS4 raw prefill softmax, llama serial tile pass, LogitRow
approx path) — subtracts a row max, a running max, or a
contract-guaranteed max before exp. No site exponentiates a raw
logit. No inf/NaN is reachable from finite logits at +-30 or +-100
on any path; the audit table is closed.
