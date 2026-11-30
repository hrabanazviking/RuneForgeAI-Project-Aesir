# Aesir → Gufo Transplants — Dense Qwen3 Gate Findings (banked back into Aesir)

**Date:** 2026-11-30. **Campaign:** Aesir × Gufo Transplants, dense-Qwen3
slice (commissioned by Volmarr after the probe-widening slice exposed
the weight-binding wall). **Gufo-side heads:** fork `yrsa/our-gufo`
integrated head f8d873f0 (dense path c387eb9f + gate f8d873f0;
ls-remote verified). **Pattern:** the two-way flow the Jarl ordered
2026-11-30 ~06:04 EST — Aesir know-how feeds Gufo work; Gufo findings
bank back here. Aesir's build campaign stays paused at 127/216; this
is docs banking only.

## What was built (Gufo fork, Qwen provider)

A dense Qwen3 layer path. Dense mode is derived from GGUF facts only
(arch `qwen3` + no `full_attention_interval` key + no `ssm.*` keys →
represented as `full_attention_interval == 1`, so layer-pattern checks,
KV plane indexing, and continuation layout stay exact with no special
cases). Hybrid qwen35/qwen38 validation is byte-for-byte the original
code path. Dense forward uses plain-width (non-gated) attn_q, Q staged
flat, no attention gate. IQ2_XS/IQ2_S/IQ3_XXS/Q2_K admitted to
decode-direct GEMV and to prefill via a BF16-dequant fallback (incl. a
new bit-exact Q2_K sub16 decoder).

## Bug found + fixed (the session's most transferable lesson)

Generation loaded and ran but produced degenerate repeats. Root cause,
proven by per-layer bisection: the graph-decode online-attention kernel
(`attention_decode_graph.hip`, `LaunchAttention`) implemented online
attention **only for head_dim 256 and silently no-oped for any other
head_dim** (telemetry-only "none / unsupported_shape"), leaving the
attention output buffer stale on every decode step. Dense Qwen3 has
head_dim 128; the hybrid models (256) never hit it, and prefill uses
separate 128-safe batched kernels — so prefill argmax was always
correct and only decode was garbage. Fix: both online-attention kernels
templatized on HeadDim, dispatched for 128 and 256.
**Lesson for any engine (Aesir included): a kernel that silently no-ops
on an unlisted shape is worse than one that refuses — it converts a
missing feature into corrupt output. Admission checklists for new model
types must audit shape-specialized kernels for silent fallbacks, not
just for load-time refusals.** Per-layer bisect method: prefill vs
decode hidden-state cosine 1.00 at all 36 layers post-fix.

## Serving-grade gate verdicts (pinned Zen-4B i1 artifacts, qwen3 2560/36)

Grading: teacher-forced over HTTP (POST /v1/completions, temp 0,
logprobs 20) vs llama.cpp CPU raw-prompt reference (llama-completion,
-ngl 0; oracle backend recorded per row). Aesir classes: rank ≤2 +
sub-logit gap at ≥95% of scored positions = FAITHFUL. Reference PPL
(llama.cpp CPU, harness-pinned fixture): IQ2_XS 1.0032, IQ2_S 1.0027,
IQ3_XXS 1.0155.

- **IQ2_XS — FAITHFUL.** 65 scored, 98.5% in band, median |gap| 0.0.
  Greedy trajectories agree on all 64 tokens; sole out-of-band row is
  past-generation trailing whitespace.
- **IQ2_S — NOT FAITHFUL (as measured; not rounded up).** Genuine IQ2_S
  tensors graded from the file named IQ2_M (census law: the file named
  IQ2_S holds zero IQ2_S). 41 scored, 90.2% in band, median |gap| 0.0.
  Out-of-band at pos 1 (" Roman", rank 2, gap 4.13), pos 3, pos 39,
  pos 40 (reference token outside candidate top-20, scoring stops).
  The reference itself leaves its repetition attractor at position 1 —
  recorded as measured; the rung stands below the ≥95% criterion.
- **IQ3_XXS — FAITHFUL.** 66 scored, 97.0% in band, median |gap| 0.0,
  greedy agreement 64/64.

## Benchmarks (Gufo GPU, gfx1151; in-process `gufo bench`)

pp2048 / tg128 per rung: IQ2_XS 523.98 / 52.77 · IQ2_S 520.02 / 50.52 ·
IQ3_XXS 508.58 / 49.89 tok/s. Reference column (llama.cpp CPU,
~3300-token depth): pp 403.8, tg128 27.2 — conditions differ (CPU vs
GPU, depth) and are stated as such in the fork's BENCHMARKS.md.
HTTP side-instance: pp ≈ 609–651 tok/s (TTFT-derived), streamed tg
≈ 12.0–12.3 tok/s — a large streamed-HTTP vs in-process tg gap,
recorded plainly; a named target for the Gufo speed campaign.

## Speculative == AR

NOT CHECKED behaviourally on these artifacts — no MTP weights exist in
them for a speculative surface to engage. Verbatim surface behaviour
(all rungs, rc=1): `Error creating GPU MTP model: Unsupported Qwen MTP
tensor type for token_embd.weight: Q5_K`. Route-table evidence stands:
MTP verification rides the same kHipQuantDirect resolver admitted for
IQ2_XS/IQ2_S/IQ3_XXS.

## Methodology notes (court discipline)

- A comparator artifact was caught in this gate too: the harness's
  first reference used `llama-cli`, whose conversation mode wraps the
  prompt in the GGUF chat template — grading every rung as diverged at
  position ~0. Fixed to `llama-completion` (raw prompt). The raw-oracle
  rule survives another campaign: never grade against a
  template-rendered comparator.
- Census law reconfirmed: mradermacher i1 filenames lie (the "IQ2_S"
  file holds zero IQ2_S in both SmolLM2 and Zen sets; genuine IQ2_S
  lives in the IQ2_M files). Grade tensors, not filenames — settled by
  two agreeing parsers.
- Serving paths exercised by the gate: single-sequence HTTP generation
  (streamed + non-streamed) + in-process bench. Batched/concurrent HTTP
  generation was NOT exercised; executor-level batched proof is the
  only batched evidence. Stated, not hidden.

## Where the full record lives

Gufo fork: `docs/internal/models/qwen3.8-27b/` — QUALITY.md (per-rung
entries), BENCHMARKS.md, T1_DENSE_GATE_RUNBOOK.md, t1-dense-gate/
(evidence JSONs). Campaign state + sized expansion plan:
`~/workspace/your_files/aesir-gufo-transplants/CAMPAIGN_STATE.md`
(dense-slice close-out, 2026-11-30).
