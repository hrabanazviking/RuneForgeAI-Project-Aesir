# Numerics verdict — interim, Phase 8 (F16-143)

Filed 2026-12-08. Build base: Ugla main cf9077bfb20b03bc29919ce9d26829613fd0665e (the F16-138–142 integration). This is a synthesis document only: no engine code changed, no GPU run was made for this slice, and no number below is new. Every number is traced to its Phase 8 slice record in the campaign folder or, for the original bounds, to PRECISION_BOUNDS_GPU.md (F16-007). No filed bound is rounded away; where a record files a value to more digits, this document keeps those digits. Note (Household Law 15): a runtime execution-risk flag was raised on a device result this run on Volmarr's own repo; noted here per Law 15 and work continued.

Verdict in one line: FP32 accumulation holds everywhere in the campaign's own trees, the residual stream is FP32-carried and is not a live error source, softmax never exponentiates a raw logit, the host sampler is double end-to-end, and repeated runs are hash-exact — with the open items in §8 named plainly, above all the broken q8_0 KV single-token decode path (F16-139-D1), which keeps q8_0 KV opt-in and non-default.

## 1. The accumulator table — CLOSED (F16-129, F16-130, F16-132, F16-007)

### 1.1 Census (F16-129, docs/internal/ACCUM_AUDIT.md, 196 lines)

- Core (qwen + llama families, shared/library GEMM) + gemma4 extension: 52 rows classified — FP32-acc 51, Mixed 1, FP16-acc 0, plus 2 n/a rows (PLE gather = integer indexing; PLE gate activation = elementwise; no reduction exists in either).
- Other ROCm model ports in the tree (deepseek_v4_flash, qwen38_flash_next): 4 rows — FP16-acc 3, Mixed 1 (their ordinary f32-D mma overloads are FP32-acc, noted in the audit).
- Grand total: 56 classified rows — FP32-acc 51, Mixed 2, FP16-acc 3.
- Headline (F16-129): FP32 accumulation holds everywhere in the campaign's own trees — every GEMV, GEMM, WMMA (all WMMA in core+ext is the f32-accumulate builtin), attention S·V (online-softmax float state incl. split-K and graph variants), o_proj and lm_head (no dedicated kernels; they route through the audited generic GEMV/GEMM rows). The F16-007 filed bounds' accumulation law is intact there.

The three FP16-acc rows are all in the MMQ ports, and MMQ GEMM K = full projection row length (1536–5120+ in production), so every FP16-acc row exceeds the K>256 threshold when instantiated. They are named fix candidates, not closed items — see §8: ACCUM-FIX-1 (deepseek_v4_flash MMQ tile<16,16,half2> RDNA3 WMMA, mma.hip.hpp:1088-1089), ACCUM-FIX-2 (qwen38_flash_next MMQ, identical construction, mma.hpp:1068-1069), ACCUM-FIX-3 (gfx12/RDNA4 half2 WMMA in both ports; dormant on gfx1151).

### 1.2 The F16-007 filed bounds the table is graded against

PRECISION_BOUNDS_GPU.md (gfx1151, F32 accumulate, filed bound = 2x measured maximum, rounded up): GEMV rel bound 1e-5 at K=1024/4096/16384 (4e-6 at K=256), abs 3e-5 / 2e-4 / 3e-4 at K=1024/4096/16384; GEMM rel 1.1e-5 @1024, 3.6e-5 @4096, 1.2e-4 @16384; attention scores abs 1.1e-6 at K=16384 (D=128); attention output (P·V) abs 8e-8 at K=16384. Pure FP16 accumulate contrast in the same filing is disqualifying at every K (GEMM max_rel 0.945 at K=16384 in the contrast table; GEMV/GEMM measured max_rel 0.094–0.390 in F16-131's contrast at production shapes).

### 1.3 Attention S·V re-measurement (F16-130, SV_ACCUM.md)

No fix was owed and none was made: every S·V accumulation in core + extension is FP32-acc (F16-129 rows B1–B9, E1–E4). P·V output abs error vs the F16-007 filed band 8e-8, Float64 reference over the exact stored F16 inputs:

| T | D=64 | D=128 | D=256 | D=512 |
|---:|---:|---:|---:|---:|
| 32768 | 4.50525e-08 | 3.50860e-08 | 5.37402e-08 | 6.35044e-08 |
| 65536 | 1.89538e-08 | 3.20434e-08 | 3.97927e-08 | 4.26670e-08 |

All eight rows inside the band; error does not grow with T at any head_dim. Scores at D=128 inside their filed 1.1e-6 band at both depths (7.37e-07 @32768, 5.65e-07 @65536). Contrast (pure FP16 P·V accumulation): max_abs 2.65e-04…6.11e-04 — ~4 orders worse; the FP32 policy remains load-bearing at depth. Named observation, not a gate item: scores max_abs reaches 1.35104e-06 at D=512 / T=65536, above the 1.1e-6 scores bound F16-007 filed at D=128 only; no D=512 scores band exists to violate. A 2x-convention candidate band (2.8e-6) is filed in SV_ACCUM.md if a future slice wants one — see §8.

### 1.4 o_proj + lm_head (F16-131, OPROJ_LMHEAD_ACCUM.md)

No fix owed, none made; all routing kernels FP32-acc (o_proj rows A2/A6/D7/D15, lm_head rows A1/A2/D1–D5/D7). The original gate was FAIL — named finding F16-131-BAND-N-SCOPE: measured max_rel at production output counts exceeded the F16-007 rel bands filed at N=32 (e.g. o_proj GEMV hd256 max_rel 1.41222e-05 vs GEMV rel 1e-5; lm_head GEMV 2.89904e-05 vs 1e-5), while max_abs stayed inside every filed abs band at its own K and the N=32 control reproduced F16-007's rows to 3 sig figs. The bands were max-statistics filed at N=32; the accumulation itself was sound. Resolved by Volmarr's Road 1 decision (2026-12-07 ~20:21 EST): re-file rel bands at production N, at 2x the measured maximum, with max_abs and rms kept as co-gates. Re-filed rel bands (FP32-acc): o_proj GEMV hd256/llama (K=2048) 2.9e-05; o_proj GEMV hd512 (K=4096) 6.1e-05; o_proj GEMM hd256 (K=2048) 4.6e-05; o_proj GEMM hd512 (K=4096) 2.0e-04; lm_head GEMV+GEMM (K=2560) 5.8e-05. Corrected gate: PASS — F16-131 CLOSED by band re-scope, not by kernel change. The N=32 bands in PRECISION_BOUNDS_GPU.md are preserved unchanged for all other paths and shapes.

### 1.5 Norm variance (F16-132, NORM_VARIANCE.md)

Fix owed: NONE, none made. No norm in core + gemma4 extension computes variance / mean-of-squares in FP16: every variance accumulation is FP32 on device, FP64 in the CPU references. Binary16 appears only as storage — inputs are widened to float before squaring, normed outputs are rounded to binary16 only after the FP32 scale is applied. Adversarial-scale tests at x100 (pattern peaks ~300, squares ~9e4 > FP16 max 65,504) pass on both the extension and core norm paths; the audit table is closed (Tables A–E, with non-norms named as excluded).

## 2. The Gemma QK landmine — status (F16-133, QK_HARDENING.md)

Status: FILED, NOT REPRODUCED, no fix owed and none made. Every Gemma-shape QK accumulation and every softmax input in the extension is already FP32 end-to-end. There is no attention scale anywhere in the extension (reference.cpp:182 states `attention scale is 1`); QK-norm is the only control on score magnitude. Q is written to a float* buffer; K is rounded only into cache storage (__half / q8_0) and widened back to float before every dot. Decode, split-K and prefill WMMA roads are all FP32 accumulation + FP32 softmax input, with two FP16 stagings named and graded (not fixed): (1) Q operands rounded to _Float16 WMMA fragments (attention_wmma.hip.cpp:365); (2) softmax probabilities staged as __half in p_lds for the P·V WMMA (:302, :1263) — the F16-129 row-D14 Mixed class. Both were carried to the F16-136 census (§3.3).

Measurement (T=16384 keys, scale 1.0, Float64 reference): score ranges D=256 [-22.73, +21.36], D=512 [-34.20, +28.40]. Engine policy (FP32 acc): score max_abs 1.21477e-05 (D=256) / 2.89473e-05 (D=512), max_rel 4.32705e-06 / 8.18679e-06; probability max_abs 7.57779e-07 / 1.51899e-06. Contrasts: WMMA Q-fragment rounding score max_abs 4.33e-03 / 5.89e-03; pure FP16 accumulation 8.20e-02 / 2.03e-01; FP16-rounded scores fed to softmax prob max_abs 5.86e-04 / 1.75e-03, i.e. 770x / 1150x the shipped FP32-input path. No shipped path does either.

Gate probe (F16-011 probe, E4B F16 rung, 512 tokens): CLEAN — 246 words, garbage_ratio 0.0041, distinct_4gram_ratio 1.000, loop_coverage 0.0, late_repeat_ratio 0.0, lexical_ratio 1.000, whitespace_ratio 0.1839; generation body byte-identical to F16-027's archived output; A-111 FAITHFUL, rank 0 at every compared position. The reported ~50-token FP16 degeneration does not reproduce.

## 3. The error ladder (F16-135, F16-136, F16-140)

### 3.1 Residual-stream rung (F16-135, ERROR_LADDER.md)

The residual stream is FP32-carried on every audited path (qwen3 decode/prefill/CPU, gemma4 fused epilogue); F16 enters as weight storage only. Ladder geometry: 36 layers x hidden 2560, 2 residual adds/layer = 72 adds. Growth fits (log-log OLS, layers 2..36), trial-mean filed:

| Mode | Ratio | Exponent | R2 | rel @ L36 |
|---|---:|---:|---:|---:|
| F16STREAM | 0.3 | 0.4065 | 0.9995 | 1.358e-03 |
| F16STREAM | 1.0 | 0.4343 | 0.9982 | 1.275e-03 |
| F32STREAM (engine) | 0.3 | 1.0187 | 0.9445 | 8.73e-09 |
| F32STREAM (engine) | 1.0 | 0.9632 | 0.9395 | 8.14e-09 |

The power-law shape is CONFIRMED for an F16-carried stream, but the measured exponent 0.41–0.43 sits modestly ABOVE the cited ~L^0.35. Filed budget law: rel(L) ≈ 3.2e-04 · L^0.41 (ratio 0.3). Engine-actual error is 8.7e-09 relative at 36 layers — over five orders below the F16-stream curve; the residual addition is NOT a live error source in this engine. F16STREAM == F16ADD exactly at every layer (the F16 penalty is the stream storage rounding, paid once per add). One departing cell (F32STREAM @ ratio 1.0, layer 2, 2.29e-10 vs 5.35e-10 fitted, 0.43x) was investigated and filed as a fit artifact at the FP32 representability floor; no fix owed. Limitations are filed in the record: kernel-level ladder over exact stored inputs (no in-engine per-layer trace hook exists), fixture geometry substituted for weights, synthetic LCG branch vectors at two filed RMS ratios.

### 3.2 Oracle hygiene rung (F16-140, ORACLE_REGISTRY.md)

The A-110 registry was re-pinned as code (extensions/gemma4/oracle_registry.hpp) for every fixture used by this roadmap: 22 fixtures re-pinned with backend, build hash pinned to Ugla main a3bf17b354645699d91d5b5214f3ad2f7d82c707, all fixture SHA-256s re-computed on-device and agreeing byte-for-byte with FIXTURES.md where they overlap; 10 raw-prompt pins (SHA-256 of RAW bytes) plus the long_conversation.txt file hash. The deliberate template-wrapped drill was CAUGHT by the registry's checks (rendered_sha256 df0df8c8… != pinned raw d70479d1… for prose, verdict naming the template cause, A-110); negative controls (one-byte mutation, corrupted hash, unregistered fixture) were all rejected by name. Gate: PASS. The registry is now a standing battery citizen (gemma4.oracle_hygiene).

### 3.3 Format parity rung (F16-136, FORMAT_MAP.md)

Exact swaps: F16->F32 widening 63490/63490 patterns exact; BF16->F32 65282/65282 exact; gemma4 BF16->binary16 upload conversion 8450/8450 in-range patterns exact, 0 changed, overflow range guarded by load failure. Activation parity: FP32->F16 act-only rel 1.74-1.85e-04 vs FP32->BF16 1.30-1.53e-03 across K=256/512/2560/4096 — F16 7.4x finer; parity PASS. Named findings, NOT band-neutral and NOT removed, bounded: FORMAT-136-A — WMMA Q-frag + K/KV half staging prob maxabs up to 7.37e-04 (D512); FORMAT-136-B — p_lds prob staging maxabs 1.08e-04, out_rel 2.08e-04. SaturatedHalf MoE staging is band-neutral (dot rel 7.50e-06). Gate: PASS on parity, with findings A/B filed for a successor decision — see §8.

## 4. Determinism result (F16-138, DETERMINISM.md)

Result: HASH-EXACT on every leg — no divergence, nothing to localize, no kernel named, no fix owed, no documented-property exception. E4B F16 rung, F16-112 class set, 32 greedy tokens/run:

- eager x10/class: prose tokens c14fdab5…fbc7cf6, logits 74b431e9…b083ead; code tokens b846c5b8…f39f06, logits 3762d4b7…b27ff1; long tokens 437790d2…c50690, logits 7f193c7b…a46859c9; repeat tokens 7d0d8d26…40ac13d, logits eb480c0e…74b0c.
- graph path x3/class: 3/3 runs per class IDENTICAL_TO_EAGER (tokens + logits).
- seeded sampled leg (prose, T=0.8/top_p=0.95/seed 4242) x10: 10/10 IDENTICAL, tokens ad6b203e…f92d8b.

40 eager + 12 graph + 10 seeded-sampled runs, zero nondeterminism. This closes the F16-112 baseline gap at battery scale. The MTP-vs-AR near-tie family (F16-101-1) is cross-method, not run-to-run, and stays filed in F16-112 / gemma4.target. Determinism is a standing battery citizen (gemma4.determinism).

## 5. Softmax range proof — status (F16-134, SOFTMAX_RANGE.md)

Status: PROVED, table closed. Census: every softmax-named implementation in src/, include/, extensions/gemma4 — 66 files / 292 references. Every implementation's exp argument is (value − m) where m is a true row max, a running online max, or a contract-guaranteed max named as such (core SoftmaxWeights subtracts candidates.front() on the descending-sorted filter path; gemma4 HIP MoE router subtracts chosen[0]). Fallbacks were closed individually, including ApproxSoftmaxSum, which on any bound violation returns nullopt and the caller falls back to ExactSoftmaxSum (sampling.cpp:462-466). No site exponentiates a raw logit. Adversarial tests on the production host paths at logits ±30 and ±100 matched the double max-subtracted reference to rel 1e-12, with approx intervals finite and containing the exact sum. Gate: PASS. GPU attention kernels are covered by the source proof (exp argument ≤ 0 by construction in FP32).

## 6. Sampler and quantized-KV numerics (F16-137, F16-139)

### 6.1 Sampler (F16-137, SAMPLING_NUMERICS.md)

Core host sampler math is double end-to-end: temperature division, top-p cumulative sums, min-p threshold, and the draw walk all operate on widened double values. The only float path is LogitRow::ApproxSoftmaxSum — a bracket with exact-double fallback (F16-134 proved containment). Results: kept-set exact in all 9 (row x config) cases; max abs prob diff = 0 in every case; chi-square p min 0.083 (floor 1e-3), per case A8 0.136/0.262/0.777, B64tail 0.731/0.398/0.908, C32uni 0.083/0.406/0.642; pooled tail bin z=0.85 (band 4σ). Annex: F16-rounding the logits shifts probabilities by max rel 9.4e-4 (T=1.0) / 6.7e-4 (T=0.7) for p ≥1e-3 — an order under the 1% expectation. Gate: PASS. No engine source changed; the greedy path is untouched by construction.

### 6.2 Quantized-KV interaction (F16-139) — DIVERGES, defect filed

Grades filed; no band was loosened; no engine source changed by the slice. E4B F16 fixture, F16-112 classes:

- Generation: DIVERGES on ALL 4 classes, first_diff_token=1. Token 0 identical (818); from token 1 the q8_0 leg emits the same prompt-independent 5-token cycle on every class: 236772 236770 236749 238334 237731 …
- Teacher-forced DECODE leg (chunk=1): FAIL on all classes. mean_kl=NaN, top1=0/rows (0/54 prose, 0/56 code, 0/57 long, 0/120 repeat); max_kl 23.78 / 28.31 / 28.12 / 31.82. Rows 0–3 are entirely non-finite — 262144/262144 logits = -NaN at every column; row 4 onward finite but top-1 wrong on every row.
- Teacher-forced PREFILL leg (single chunk): PASS on all classes, inside the filed band — prose mean_kl=2.00404e-04 top1=53/54; code 1.18624e-03 top1=56/56; long 4.76179e-04 top1=57/57; repeat 2.02868e-04 top1=119/120.

Diagnosis (record): a real engine defect, NOT a test-harness bug — the harness is exonerated by its own prefill leg and by the independent generation leg. The single-token / chunk-1 path for q8_0 KV is broken post-Phases 3–5, while the prefill-width path is healthy; the record localizes it to the non-prefill attention read of the q8_0 cache in extensions/gemma4/hip/executor.cpp (~L1473) feeding the scalar attention kernel's q8 dequant lanes (DequantQ8Lane / DequantQ8PackedLane, kernels.hip.cpp ~L676–693). Open defect F16-139-D1 is named in §8. Until it is repaired, q8_0 KV remains opt-in and f16 KV remains the default.

## 7. Coherence link and the standing battery (F16-141, F16-142)

### 7.1 Long-horizon coherence (F16-141, COHERENCE_GRADING.md)

18/18 fixtures filed, no threshold loosened, greedy, raw F16-011 prompt, -n 2048 requested. CLEAN (8): the whole E4B ladder — F16 (242 w, d4 1.000), Q8_0 (314 w), Q4_K_M (197 w), Q5_K_M (403 w), Q6_K (218 w), all lexical 1.000, EOS before the cap — plus Zen IQ3_XXS, Zen IQ2_S and SmolLM2 IQ1_S (EOS-short CLEAN, with their filed caveats). DEGENERATED (7), each localized: Gemma 26B-A4B Q8_0 (headline, §8), Zen IQ1_S, Zen IQ2_XS (decay at word 228), Zen IQ2_M file (cycle from word 30), Zen F32 GPU (collapse from ~word 5), Ministral Q4_K_M (cycle from word 55), SmolLM2 IQ2_M (cycle from words [55, 84]). LOAD_FAIL (3), filed as their own class, NOT coherence verdicts: E4B ultra-uncensored Q8_0 (shared-KV config rejection), stories260K F16 and synth512 F32 (F16-003 findings, unchanged).

### 7.2 Standing numerics battery citizen (F16-142)

gemma4.numerics_battery is a permanent ctest citizen, not a one-off script. It checks, on production code: adversarial softmax (the F16-134 rows plus the F16-133 D=512 score-band edges, graded vs an FP64 max-subtracted reference at rel 1e-9); norm-scale (ProjectPerLayerInputs at K=2560 with x100 activations, inside the F16-007 filed GEMV bound max_rel 1e-5); determinism (x10 repeats bit-identical; seeded SamplerState x10 identical); band checks (layer-output-scale bit-exact at the census scalars, PleGeluTanh saturation/band at ±30/±100); and negative controls proving each checker bites. Direct run: PASS, exit 0. ctest -L gemma4: 57 tests — 53 passed, 2 skipped, 2 failed, both documented pre-existing on base and untouched (gemma4.artifact, gemma4.target); failure set UNCHANGED vs the F16-141 baseline. No tolerance was invented: every bound is a Phase 8 filed bound, cited in the test header.

## 8. OPEN ITEMS — everything Phase 8 leaves open

Nothing below is papered over; each item names its source record and what would close it.

1. **F16-139-D1 — q8_0 KV single-token decode repair (real engine defect).** The q8_0 KV decode/chunk-1 attention path produces all-NaN logits for the first 4 positions and wrong logits thereafter (§6.2). Acceptance, per F16-139: the slice's standing test green unmodified (generation byte-identical on all classes, decode mean KL < 1e-5, top-1 == rows). Until then q8_0 KV stays opt-in and non-default; f16 KV is the default.
2. **ACCUM-FIX-1 / ACCUM-FIX-2 / ACCUM-FIX-3 — FP16-acc MMQ rows in the other ROCm ports** (F16-129, §1.1). A successor slice (coordinator-assigned, before this verdict per the record's mapping — not yet banked at verdict time) must open with the G1 build/dispatch reachability probe: the source audit proves the FP16-acc code compiles for RDNA3; it does not prove a launched gfx1151 kernel instantiates the half2-D overload.
3. **FORMAT-136-A / FORMAT-136-B — WMMA half stagings** (F16-136, §3.3; first named in F16-133 §2). Bounded and graded, not band-neutral, not removed. A successor decision is owed on whether to keep, bound formally, or rework the WMMA prefill stagings. Removing them means abandoning the WMMA prefill road, and the F16-133 probe gave no correctness reason to take that.
4. **Gemma 26B-A4B Q8_0 word-1 collapse** (F16-141, §7.1). DEGENERATED from word 1 (loop 0.9995, period 1, d4 0.0005; the entire 2048-token output is the word "is" repeated). Whether it shares the F16-139-D1 q8_0-KV decode defect's root is NOT established — a named open question, not a claim.
5. **No D=512 attention-scores band filed** (F16-130, §1.3). Scores at D=512 / T=65536 measured 1.35104e-06 vs a bound filed only at D=128. The 2.8e-6 candidate band exists in SV_ACCUM.md; filing it is a future slice's decision.
6. **Accumulator audit gaps G2–G6** (F16-129): minimax_h3 media kernels not classified (G2); NPU paths not classified (G3); CPU reference implementations beyond the PLE spot-check not exhaustively audited (G4); SSM/DeltaNet recurrence state spot-checked, not row-classified (G6). (G5, sampler/top-k reductions, was closed by F16-137.) G1 is carried in item 2 above.
7. **Residual-ladder limitations** (F16-135, §3.1): no in-engine per-layer F16-vs-F64 trace hook exists, so the ladder is kernel-level over exact stored inputs; the deepest fixture's geometry was used, not its weights; branch vectors are synthetic. An in-engine trace would be new work, not a re-grade.
8. **LOAD_FAIL fixtures** (F16-141, §7.1): E4B ultra-uncensored Q8_0 shared-KV config rejection, stories260K F16 and synth512 F32 (F16-003 findings) remain load failures, filed as their own class; no Phase 8 slice repairs them.
9. **Pre-existing battery failures, unchanged by Phase 8:** gemma4.artifact and gemma4.target (the F16-101-1 MTP-vs-AR family) on the gemma4 label, and persistent_deltanet_test on the speculative label — all documented pre-existing on base in F16-138/139/140/141/142 and untouched by every Phase 8 slice. They are named here so the verdict's "green" claims are never read as covering them.
10. **F16-131 band scope:** the production-N re-filed bands cover o_proj and lm_head only (§1.4). All other paths and shapes remain graded against the original N=32 filing in PRECISION_BOUNDS_GPU.md, with its stated scope.

## Gate

Roadmap gate for F16-143: "banked; open items named." This document is the gate artifact: the accumulator table is closed (§1), the Gemma landmine's status is filed (§2), the error ladder is filed (§3), the determinism result is filed (§4), the softmax proof status is filed (§5), sampler and quantized-KV numerics are filed with F16-139-D1 stated plainly as an open item (§6, §8 item 1), and the coherence link and standing battery citizen are filed (§7). Fidelity: n/a (synthesis of filed records; no new measurement).
