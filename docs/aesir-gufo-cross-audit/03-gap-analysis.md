# GAP ANALYSIS — Aesir × Gufo Cross-Audit, Piece 03

**Method.** One row per capability. Every "ahead" verdict cites both sides'
evidence: the Aesir proof (Piece 01, at Aesir `origin/main` `3822d595` as
read in the canonical clone) and the Gufo presence/absence proof (Piece 02,
upstream v0.34.0 tree + dossiers, fork refs read 2026-11-29). Venue is
stated in every row — Aesir's evidence is CPU (VM EPYC / laptop Zen 2,
plus a Z13 A-series tail); Gufo's is gfx1151 GPU. A CPU proof and a GPU
absence can both be true; the verdict says which side holds the asset the
other could use.

| # | Capability | Verdict | Aesir evidence | Gufo evidence |
| --- | --- | --- | --- | --- |
| 1 | Low-bit IQ GPU execution (IQ1_S, IQ1_M, IQ2_XS, IQ2_S, IQ3_XXS) | **AESIR AHEAD** (designs + fidelity knowledge; no GPU code exists on either side to copy) | Full IQ surface implemented with decode-once width-16 SIMD GEMM, dequant bit-exact vs ggml CPU; IQ2_M PROVEN faithful on five families; S-030 SIMD decode shipped (01 §1.3, §2.2) | CPU dequant + grids complete for all IQ types, but Qwen route **rejects** all five types (`gemm_route.hpp`), Flash-Next binder rejects them, DeepSeek contract admits IQ2_XXS only; vendored MMQ vecdot code present but unexercised (02 §3.2–3.5) |
| 2 | IQ2_XXS GPU execution | **GUFO AHEAD** | IQ2_XXS implemented CPU-side, fixture-verified in the wave; IQ2-family fidelity proven via IQ2_M mixes (01 §1.3) | Dedicated production path: `ds4_rocm_iq2_gate.hip.hpp` DP4A gate kernel + own device tables, exercised by DeepSeek V4 Flash's pinned IQ2_XXS artifact (02 §3.4) |
| 3 | IQ4_NL / IQ4_XS / IQ3_S GPU execution | **GUFO AHEAD** | Implemented post-wave (S-084), PROVEN-IN-TESTS on CPU (01 §1.3) | Direct routes on the Qwen family GPU path (decode + prefill), exercised by the 27B UD-Q4_K_XL tensor mix (02 §3.2, §3.4) |
| 4 | K-quant GPU GEMM/GEMV (Q2_K–Q6_K) | **GUFO AHEAD** | CPU FAST paths for all kinds 10–14, deep fidelity record (01 §1.1) | Fused in-kernel Sub16 decode, wave64 WMMA prefill for Q4_K/Q5_K/Q6_K/Q8_0/IQ4_XS, production-proven on pinned artifacts (02 §4) |
| 5 | Per-rung quant fidelity knowledge (K + IQ ladders) | **AESIR AHEAD** | Nine families × declared 5–7-rung matrices × 4-leg battery, two machines, per-rung teacher-forcing rank/gap verdicts; degenerate-file findings (Coder-3B Q3_K_M degenerate on *both* engines; Q2_K shared garbage attractor) (01 §4.1) | Per-model QUALITY.md covers only its pinned artifacts (UD-Q4_K_XL / UD-Q8_K_XL class); no cross-rung ladder corpus exists (02 §5) |
| 6 | IQ1_S fidelity epistemics | **AESIR AHEAD** | S-029 / court D-01: token-exact parity NOT PROVEN BY CONSTRUCTION — ggml's own CPU and CUDA IQ1_S kernels disagree (ids 25 vs 4142 at sys3 step 1), confirmed on four families; coherence-grading successor designed as S-095 (01 §1.3, §7) | IQ1_S CPU dequant + GPU-packed grid exist; no IQ1_S artifact, no fidelity verdict of any kind (02 §3.5, §8.4) |
| 7 | Scalar-decode cost diagnosis (the ~90% pocket) | **AESIR AHEAD** (as transferable knowledge) | S-030: scalar 256-lane decode ≈90% of single-row IQ GEMM cost (2.02 vs 0.24 s/tok), cured 3.02×/2.70× measured; same pocket diagnosed a second time in `gemm_q8_0` (S-150/D-11) (01 §2.2, §7) | Qwen decode is already vectorized (Sub16, with its own width study: 32 lanes measured 13% slower than 16); the vendored MMQ IQ paths' decode-cost profile is unmeasured because unexercised — the diagnosis method, not the fix, is what transfers (02 §4, §8.4) |
| 8 | Grading methodology | **PARITY — different halves** | Court governance: raw-oracle rule, comparator-artifact verdict classes, no-unexplained-rows, backend discipline, contention rule (01 §3) | Richer per-comparison metrics: matched-token full distributions (KL, NLL, top-k), earliest-boundary bisection, golden provenance (02 §5). Each side holds a half the other lacks |
| 9 | LLM architecture breadth (proven know-how) | **AESIR AHEAD** (know-how) / **GUFO AHEAD** (shipped) | CPU-proven forwards: llama, qwen2, qwen3 (S-025 RoPE/BOS fixes), mistral3, gemma4 generic-CPU forward incl. shared-KV + array-metadata lessons (S-039) (01 §5.1) | Ships two Qwen text architectures + DeepSeek MoE in core; Gemma only as community extension; any unprobed architecture is a hard error (02 §2, §8.3) |
| 10 | Legacy quants on GPU (Q4_0/Q4_1/Q5_0/Q5_1) | **AESIR AHEAD** (tests only, low value) | Fused GEMMs bit-parity vs `gemm_f16`, S-083 packed dequant+GEMM+embedding — PROVEN-IN-TESTS, SCALAR route, formats LATENT in the census (01 §1.4) | Reader/CPU-dequant only; Qwen route rejects all four (02 §3.2) |
| 11 | Q2_K GPU execution | **GUFO AHEAD** (one model) | CPU FAST + fidelity verdicts incl. Gemma-4 Q2_K open anomaly D-04 (01 §1.1, §7) | Production Q2_K in DeepSeek's down-experts via MMQ; Qwen route rejects Q2_K (02 §3.4) |
| 12 | Prefill optimization | **GUFO AHEAD** (execution); one Aesir diagnostic transfers | CPU: S-041 batched prefill 2.64–3.70×, S-033 chunk-cap re-decode finding, S-044 empirical gates (01 §2.5) | Wave64 WMMA prefill + Q8_1 activation quantization in production (02 §4). Aesir's "each chunk re-decodes weights" diagnosis is a checkable hypothesis for any chunked path, not a Gufo defect claim |
| 13 | Continuation / prefix cache | **GUFO AHEAD, decisively** | Session snapshots + crash recovery (a different thing — persistence, not prefix reuse); host PagedKVCache PROVEN-IN-TESTS, not integrated (01 §5.3) | Checkpoint cache for hybrid recurrent state, published effect 101,545-token prompt 280.4 s → 2.4 s reused (02 §6) |
| 14 | Heterogeneous compute (NPU, ARM) | **GUFO AHEAD** | Hailo design docs; ARM/NEON kernels PROVEN-IN-TESTS (01 §5.4) | GPU+NPU shipped (EmbeddingGemma, ASR, TTS via IRON/XRT) (02 §2.1; dossiers) |
| 15 | Ternary TQ1_0/TQ2_0 | **AESIR AHEAD by default, dormant** | Loader + dequant + GEMM PROVEN-IN-TESTS, LATENT — no real model file run (01 §1.5) | TQ types absent from core's `GgmlType` enum entirely (02 §3.1) |
| 16 | Vision / mmproj | **GUFO AHEAD** | CPU vision-tower encoder oracle-gated stage-by-stage + one CUDA-session end-to-end proof (2026-10-28) (01 §5.1) | Shipped mmproj paths (Qwen 27B, Flash-Next); Gemma extension vision since 2026-09, house first-light on the heretic file banked tonight (02 §7) |
| 17 | Tuning-knob expectations (threads/caps) | **PARITY of conclusion** | Three honest no-gain sweeps (S-036/S-038/S-043) close the knob roads on CPU with evidence (01 §2.6) | Independent GPU width study reaches the matching conclusion (DRAM-bound; wider decode measured slower) (02 §4) |

## Unknowns — named, with the measurement that settles each

- **U1. Vendored MMQ IQ vecdot correctness.** The Flash-Next/DeepSeek MMQ
  copies carry IQ1/IQ2/IQ3 vecdot code that no binder admits and no
  QUALITY.md entry covers. *Measurement:* a test-only harness route that
  feeds pinned IQ2_XS/IQ3_XXS blocks through the vendored vecdot and
  compares against core `DequantizeRow` output — settles whether T1
  (roadmap) starts from trustworthy vendored code or from zero.
- **U2. Gufo CPU-route serving.** CPU dequant + dot helpers cover every
  type, but no per-model CPU quality/benchmark row exists. *Measurement:*
  one `cpu-test`-preset serve of a small pinned artifact, end to end.
  Settles whether "CPU fallback" is a real Gufo property or a reference
  implementation only. (Low audit value; listed for completeness.)
- **U3. Aesir Q8_0 at 7B after A-038.** The S-150 refutation (~25× walls)
  predates the A-038 width-16 SIMD GEMV route now in the source; no
  re-measurement closing it was located. *Measurement:* re-run the
  Coder-7B Q8_0 crown battery on current Aesir source. Settles whether
  Aesir's Q8_0 row is an asset or remains an open road. (Aesir-side;
  Aesir is paused — this measurement waits for an unpause or a specific
  order, and nothing in the roadmap depends on it.)
- **U4. Aesir remote-main ancestry — SETTLED during the audit.** Remote
  `main` (`bf17778e` per ls-remote) is absent from the canonical clone,
  but the coordinator measured the relation from the live remote (GitHub
  compare API): `bf17778e` is 89 commits ahead of and 0 behind the
  audited ref `3822d595`. The audited ref is an ancestor of the remote
  tip; the inventory's citations hold at the tip. (This study's Aesir
  banking branches from the remote tip; citations stay pinned to
  `3822d595`.)

## The one-sentence answer

Aesir cannot give Gufo code, but it can give Gufo three things Gufo
provably lacks: **a working design + fidelity record for the low-bit IQ
formats Gufo's GPU rejects, a per-rung quant-fidelity corpus, and a
divergence-governance discipline** — while Gufo is ahead, mostly
decisively, on GPU execution, caching, heterogeneous compute, and
breadth of shipped capability. Piece 04 turns that into an ordered road.
