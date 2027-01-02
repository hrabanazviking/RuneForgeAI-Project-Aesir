# Aesir ⇄ Gufo — T1 second tranche (IQ1_S / IQ1_M admission), 2026-11-30

Two-way banking copy of the Gufo fork's T1 second-tranche gate
record (fork branch `yrsa/t1-iq1-admission` @ 002f27b0, off the
T3 head adbd57dd; full record in the fork at
`docs/internal/models/qwen3.8-27b/QUALITY.md` +
`BASELINE-IQ1.md`, evidence JSONs in `t1-iq1-gate/`). Aesir's
build stays paused at 127/216; this is docs/research banking
only, no Aesir code touched.

## What was admitted

Qwen route, dense Qwen3 path: IQ1_S (50 B/256) and IQ1_M
(56 B/256) `DecodeQuantSub16` decoders mirroring the CPU
`DequantizeIQ1_S` / `DequantizeIQ1_M` oracles, plus a companion
IQ2_XXS (66 B) decoder. Route shape (first-tranche honesty
pattern): decode + MTP direct (`hip_decode_direct`); prefill via
the BF16-dequant fallback, NOT the WMMA GEMM; CPU direct not
admitted (no `quant::Dot` dispatch).

## Values gate — bit-exact

Element parity vs `DequantizeRow`: max abs err 0, zero differing
elements — IQ1_S: 640 real blocks/8 tensors from the pinned Zen
IQ1_S artifact + 640 SmolLM2 + 260 synth512 + 256 PRNG; IQ1_M:
640 real Zen blocks + 260 synth512 + 256 PRNG; IQ2_XXS: 640 real
Zen blocks + 256 PRNG. Decode GEMV worst rel err ≤ 1.1e-8.

Technique worth carrying back (Aesir-side note): IQ1_M's delta
sign varies per group of eight while the Sub16 form carries one
offset per 16 elements. The decoder folds the delta into the
integer channel — value = (dl/8)·(8·grid ± 1) — which is the
same exact product the CPU forms (delta = ±0.125 is a power of
two), so parity is bit-exact, not approximate. IQ1_S (one delta
per 32) uses the offset channel directly.

## Companion admission — the mix is the artifact (census law, again)

The Zen IQ1 files are not pure: census IQ1_S×176 + IQ2_XXS×36 +
Q4_K×36 + Q2_K×4 + Q5_K×1 + F32×145 (398). The IQ2_XXS tensors
are the attn_output projections; the first serving attempt
refused live with `Unsupported projection tensor type for
blk.0.attn_output.weight: IQ2_XXS`. Lesson in the standing
checklist's terms: an admission gate is only as complete as the
grading artifact's full census — grade the mix, not the headline
type.

## Serving verdicts under T3's coherence measure

Battery: fixed raw prompts (factual / prose / structured),
greedy, reference = llama-completion -no-cnv -ngl 0 (CPU) on the
same file; candidate = Gufo serve (HIP) side instance.

- **IQ1_M — COHERENCE-FAITHFUL.** All three rows in the
  reference's own behaviour class (P1 both repetition-collapsed;
  P2 both PASS, sharing the exact opening trajectory; P3 both
  repetition class, neither produces JSON). Artifact: genuine
  IQ1_M qwen3 file exists in the pinned zen-4b-i1 repo —
  `zen-4b.i1-IQ1_M.gguf`, 1,127,018,176 B, sha256
  97c4cb249ac619b36c107cd7d5b4bcf794f14ceb355fd696c6c847e0a514022b
  @ f8075c89, recorded before fetch, verified after.
- **IQ1_S — route admitted; coherence grade NOT CLEAN as
  measured.** P2/P3 match the reference's classes; P1's
  candidate falls into a tighter word-level repetition loop
  than the reference's own (looser, semantic) looping — unique
  ratio 0.286 vs 0.421. Recorded as measured, not rounded up
  (the IQ2_S precedent). Court reading: no garbage/non-alpha/
  echo failure anywhere; the forward path is the one graded
  FAITHFUL at IQ2_XS/IQ3_XXS, so the gap is filed as a
  trajectory-into-a-tighter-attractor divergence at 1.06 bpw.
  Re-open criterion: expanded battery (≥8 prompts, 128 tokens);
  grade revises if the candidate's repetition-class share
  matches the reference's own share across it.
- Both rungs carry the standing NOT PROVEN BY CONSTRUCTION
  caveat (D-01). Speculative == AR not behaviourally checkable
  (no MTP tensors; verbatim Q5_K MTP refusal on both).

## Speed baseline (dense Qwen3 IQ1, gfx1151)

Clean-window in-process `gufo bench -p 2048 -n 128`, d0, f16 KV:
IQ1_S pp2048 523.10 ± 10.43 / tg128 54.24 ± 0.14; IQ1_M pp2048
518.89 / tg128 50.37. Beside the banked llama.cpp CPU column
(pp 403.8 / tg128 27.2 @ ~3300 depth). Contended repeats filed
as variance (resident in bursty production use during the gate).
Finding for the speed campaign: the d8192 spot did not complete
— the BF16-dequant prefill fallback re-dequantizes the full
weight set per prefill chunk, and at 8192 depth + 2048 prompt a
single repetition exceeded 10 GPU-minutes. Named fix direction:
cache the BF16 expansion across chunks of one prefill.
Scalar pockets (unchanged from the dense handoff, plus one):
QuantWarpSub16Dot is the decode hot path — the IQ1 cases add
per-element nibble unpack from the 2048-entry IQ1 grid inside
its inner loop; dense decode attention remains the serial
single-warp scan at head_dim 128; streamed-HTTP tg (~11, worst
pass 4.11) vs in-process ~50 remains a serving-stack gap.

## Regression cover

cpu-test battery on the tranche tree: 226/232 — the six
failures reproduce identically at base f8d873f0 in this
environment (the two known base failures
qwen_chat_template_test + http_server_test, plus four
CLI/server subprocess tests), proven by re-running the same
selection on the integrated base tree. All campaign tests pass
(qwen_iq_lowbit_quant_ops_test 24 parity/GEMV rows OK,
qwen_gemm_route_test, qwen_probe_test, iq_fixture_gate_test,
qwen_dense_weights_test, hybrid neighbours).
