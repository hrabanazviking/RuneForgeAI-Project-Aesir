# F16-144 — Phase 8 close-out + Aesir banking — RECORD

**Slice:** F16-144 (Phase 8, F16-129…144 — the LAST slice of
Phase 8). **Machine:** purpleraider (homelink-775910, ROG Flow
Z13, gfx1151). **Date:** 2026-12-08 EST. **Work:** main
integration (F16-143) + phase record + Aesir banking;
resident never touched.

**Verdict: PHASE 8 COMPLETE (pending the integration /
Aesir sections appended below).** Slices F16-129…143 are all
banked (15/15 before this close-out) and, with this slice's
integration, ALL of Phase 8 is in Ugla main.

## Resident status (stated plainly)

Resident Gufo supervisor pid **3453405** verified alive by
this crew before, during, and after this slice via device
`system.run`, never touched, signalled, or restarted
(etime 5-09:04 at pre-check). MemAvailable ~115 GiB
(121,175,092 kB at pre-check; machine up 23d 15h). GPU flock
free at pre-check. The transient Ollama on :11437 (Yrsa's
Skein rig) was never touched. F16-045 gate unchanged — no
resident redeploy in this slice.

## Slice-by-slice table, F16-129…144

| Slice | Subject | Branch / commit |
|---|---|---|
| F16-129 | Accumulator audit, every kernel (ACCUM_AUDIT.md) | `yrsa/f16-129-accum-audit` @ `46ae123e7159aeebc0fdb463e18cdaa7aa7f4c31` |
| F16-130 | Attention S·V accumulation (SV_ACCUM.md) | `yrsa/f16-130-sv-accum` @ `222a2254617c8277c85e88e92c0c09602a026576` |
| F16-131 | o_proj + lm_head accumulation (OPROJ_LMHEAD_ACCUM.md) | `yrsa/f16-131-oproj-lmhead` @ `9f1bb87c894b1e21e4dd5807c9e42008d6e8e90d` (+ band refile `yrsa/f16-131-band-refile` @ `d27d143f687d16ec391138a6353022f6de2cbac7`) |
| F16-132 | Norm variance in FP32 (NORM_VARIANCE.md) | `yrsa/f16-132-norm-variance` @ `f0b4056f247f9944fb55bb34c42cac0fb2f628a2` |
| F16-133 | Gemma QK product hardening (QK_HARDENING.md) | `yrsa/f16-133-qk-hardening` @ `e4d175a0432b9f2e6a172fd54783682bbbefe668` |
| F16-134 | Softmax range proof (SOFTMAX_RANGE.md) | `yrsa/f16-134-softmax-range` @ `80a8886b989094856245e03106a0d0a3a1083a4e` |
| F16-135 | Residual-stream error tracking (ERROR_LADDER.md) | `yrsa/f16-135-residual-error` @ `b3183b6e0328876e5819ed08ede9fa5d540323c8` |
| F16-136 | BF16 vs FP16 path parity (FORMAT_MAP.md) | `yrsa/f16-136-format-parity` @ `eea92daf3d92fd35719146543acac31fda024ff9` (ls-remote verified this slice; record carried no full hash) |
| F16-137 | Sampling numerics (SAMPLING_NUMERICS.md) | `yrsa/f16-137-sampling-numerics` @ `23e8e885f04cb3b6f92626359b977054f18d98d8` |
| F16-138 | Determinism check (DETERMINISM.md) | `yrsa/f16-138-determinism` @ `5e33569923af0f3d5a10dedaa11c6a7e7973f4f6` |
| F16-139 | Quantized-KV interaction re-check — FILED DIVERGES / defect F16-139-D1 | `yrsa/f16-139-quantized-kv` @ `3101483210d9eb9d052785e2bd1887bd924ae6a6` (ls-remote verified this slice) |
| F16-140 | Oracle hygiene renewal (ORACLE_REGISTRY.md) | `yrsa/f16-140-oracle-hygiene` @ `ef758b3fb51c552731b341aa87a4675dbfeede4b` |
| F16-141 | Long-horizon coherence grading (COHERENCE_GRADING.md) | `yrsa/f16-141-coherence` @ `e8560093accad7dc69abfc90190a424092b51805` |
| F16-142 | Numerics regression battery (gemma4.numerics_battery citizen) | `yrsa/f16-142-numerics-battery` @ `dfe20d08b52369d6a49705ad0814a7921a72a008` |
| F16-143 | Interim numerics verdict (NUMERICS.md) | `yrsa/f16-143-numerics-verdict` @ `a898d7a190db4e69647a3d325c0c854c1fd07362` |
| F16-144 | This close-out + Aesir banking | Ugla main integration below + Aesir branch below |

Integration history within the phase: 129–133 integrated
into main @ `88b77d75` (INTEGRATION_2026-12-07_F16-129-133.md);
134–137 integrated to main @ `a3bf17b3`; 138–142 integrated
into main @ `cf9077bf` (integ138-142 battery on device);
143 integrated by THIS slice (below).

## Vault-grade numbers (the phase's headlines, with sources)

### Accumulator audit (F16-129, ACCUM_AUDIT.md; F16-007 bounds)

- Census 56 rows: **FP32-acc 51, Mixed 2, FP16-acc 3**;
  core+gemma4 extension alone: 52 rows, FP32-acc 51 / Mixed 1 /
  FP16-acc 0. The F16-007 filed bounds stand: GEMV max_rel
  ≤4.8e-6 (filed 1e-5); GEMM ≤5.8e-5 @K=16384 (filed 1.2e-4);
  pure-FP16 accumulation disqualifying (GEMM max_rel 0.94
  @K=16384). The 3 FP16-acc rows are all MMQ rows in the
  deepseek/qwen38 ports (ACCUM-FIX-1/2/3, open item 2).

### Precision bounds re-measured (F16-130/131)

- S·V (F16-130, SV_ACCUM.md): all 8 rows (T∈{32768,65536} ×
  D∈{64,128,256,512}) inside the 8e-8 filed band; primary
  D=128: 3.50860e-08 @32768, 3.20434e-08 @65536. Pure-FP16
  contrast 2.65e-04…6.11e-04 (~4 orders worse).
- o_proj/lm_head (F16-131): initial FAIL at production N
  re-filed under Volmarr's Road 1 with production-N bands
  2.9e-05 / 6.1e-05 / 4.6e-05 / 2.0e-04 / 5.8e-05 — FAIL→PASS
  history preserved in NUMERICS.md §1.

### The Gemma QK landmine (F16-133, QK_HARDENING.md) — FILED, NOT REPRODUCED

- FP32 end-to-end; **no attention scale exists anywhere in
  the extension** (reference.cpp:182, "attention scale is 1").
  Score ranges D=256 [-22.73, +21.36] / D=512 [-34.20, +28.40];
  engine score max_abs 1.21477e-05 / 2.89473e-05. F16-011
  frozen probe re-run CLEAN (246 words, garbage_ratio 0.0041,
  A-111 FAITHFUL). Two FP16 stagings named, not fixed:
  WMMA Q-fragment rounding + p_lds __half probability staging
  (join FORMAT-136-A/B, open item 3).

### Error ladder, softmax, determinism (F16-134/135/138)

- Softmax range PROVED (F16-134): 66 files / 292 references,
  no raw-logit exponentiation anywhere; adversarial ±30/±100
  graded to rel 1e-12.
- Error ladder (F16-135, ERROR_LADDER.md): residual stream is
  FP32-carried on every audited path; F16STREAM fits exponent
  0.4065/0.4343, budget law rel(L) ≈ 3.2e-04 · L^0.41,
  engine-actual 8.73e-09 @ L36.
- Determinism HASH-EXACT (F16-138): 40 eager + 12 graph +
  10 seeded-sampled runs, per-class token/logit hashes filed.

### The rest of the phase in one line each

- **F16-132:** norm variance FP32-on-device / FP64-CPU
  everywhere; adversarial ×100 test passes (no FP16
  sum-of-squares exists in core+extension).
- **F16-136:** format parity — exact swaps 63490/63490,
  65282/65282, 8450/8450; F16 7.4× finer than BF16;
  FORMAT-136-A/B named (successor decision owed).
- **F16-137:** sampler double end-to-end; max abs prob diff
  0; chi-square min p 0.083 (annex 9.4e-4 / 6.7e-4).
- **F16-139:** quantized-KV DIVERGES — see remainder 1.
  Prefill PASS (mean_kl 2.00404e-04–1.18624e-03); decode
  broken (below).
- **F16-140:** oracle hygiene — 22 fixtures re-pinned,
  build a3bf17b3, template drill CAUGHT by the registry.
- **F16-141:** coherence 18/18 filed: 8 CLEAN, 7 DEGENERATED,
  3 LOAD_FAIL.
- **F16-142:** gemma4.numerics_battery is a standing battery
  citizen; gemma4 label 57 tests, failure set unchanged.
- **F16-143:** NUMERICS.md — the interim verdict, in-tree
  (129 lines / 21,465 B, sha256 6e4592d2…), integrated below.

## Named remainders carried forward (F16-143 §8, all 10)

1. **F16-139-D1 — q8_0 KV single-token decode defect (REAL
   ENGINE DEFECT, the phase's headline remainder):**
   generation diverges in all 4 classes at token 1; decode
   mean_kl=NaN, top1 0/rows, max_kl 23.78–31.82. q8_0 KV
   stays opt-in; f16 KV remains the default. Repair is a
   named follow-up slice, NOT done in Phase 8.
2. ACCUM-FIX-1/2/3 — FP16-acc MMQ rows in deepseek/qwen38
   ports; successor slice + G1 reachability probe owed.
3. FORMAT-136-A/B — WMMA half stagings; successor decision owed.
4. Gemma 26B-A4B Q8_0 word-1 collapse (F16-141) — whether it
   shares the F16-139-D1 root is an open question, NOT established.
5. No D=512 attention-scores band filed (candidate 2.8e-6
   in SV_ACCUM.md).
6. Accumulator audit gaps G2/G3/G4/G6 (media kernels, NPU,
   CPU refs, SSM/DeltaNet) — G5 closed by F16-137, G1 in item 2.
7. Residual-ladder limitations (no in-engine per-layer trace hook).
8. LOAD_FAIL fixtures (E4B ultra Q8_0, stories260K, synth512).
9. Pre-existing battery failures unchanged (gemma4.artifact,
   gemma4.target / F16-101-1, persistent_deltanet_test).
10. F16-131 band scope (production-N bands cover o_proj /
    lm_head only; all else remains on the N=32 filing).

## Phase verdict

Phase 8 turned FP16 numerics from filed bounds into a
closed, audited system: every accumulator in the campaign's
own trees is FP32 (the only FP16-acc rows live in named
ports, with named fixes owed), the Gemma QK landmine is
filed with measurements and did not reproduce, softmax is
proved range-safe, the residual error ladder is a budget
law, determinism is hash-exact, and the whole verdict
stands in NUMERICS.md and in the standing numerics battery
— with one real defect found and filed honestly instead of
papered over: F16-139-D1, the q8_0 KV decode path, which
keeps q8_0 KV opt-in until its repair slice. Phase 9
(F16-145…164, Robustness) is next in roadmap order.

## Integration (this slice) — COMPLETED 2026-12-08

Merge in ~/src/gufo-f16-integrate-main (branch
yrsa/integrate-main-2026-12-05): fetch + remote-diff first
(main unmoved @ cf9077bf; F16-143 diff = 1 file, NUMERICS.md
+129, doc-only). Merge of yrsa/f16-143-numerics-verdict
(a898d7a1) clean (ort) → **98097c7c605b0b6148cfdf7fded519ed42e6f689**;
NUMERICS.md on merged tree sha256 6e4592d2… matches the
F16-143 record exactly. Battery (evidence
~/src/gufo-f16-bench/integ144/ on purpleraider): first run
via the gpu-test preset found no gemma4 tests (that preset
carries none — driver error, corrected); the standard
build-gpu road (integ138-142 pattern) then ran: configure
rc=0, build rc=0, ctest -L gemma4 56 passed / 4 failed of
60. Classification vs the integ138-142 run on the pre-143
main cf9077bf (identical failure set artifact/target/
kv_q8_recheck, 3 failed of 60 there):
- gemma4.artifact — documented pre-existing.
- gemma4.target — documented pre-existing (F16-101-1).
- gemma4.kv_q8_recheck — the F16-139-D1 defect citizen,
  failing identically BEFORE F16-143; not new.
- gemma4.logprobs_device — full-suite flake: **Passed solo**
  on the merged tree (12.40 s, logprobs_solo.log).
The gpu-test preset build also showed exactly the two
documented pre-existing unbuildable targets
(qwen_image_21 weights_test, qwen27b serving_test).
**Verdict: PASS — no new failure attributable to F16-143
(doc-only).** Push: fetch first (main still cf9077bf),
explicit refspec HEAD:refs/heads/main, ls-remote verified —
**Ugla main is now 98097c7c605b0b6148cfdf7fded519ed42e6f689.**
Resident pid 3453405 alive before/during/after, never
touched; MemAvailable ~115 GiB; flock free at the end.
