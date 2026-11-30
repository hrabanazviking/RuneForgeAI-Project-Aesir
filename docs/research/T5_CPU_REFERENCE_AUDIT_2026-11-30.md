# T5 — Gufo CPU reference-path scalar-pocket audit (Aesir side summary)

**Date:** 2026-11-30 · **Campaign:** Aesir⇄Gufo forward-work, slice T5
(transfer roadmap P3) · **Gufo record (full):** fork repo
`hrabanazviking/gufo-RuneForgeAI-Hacks-and-Experiments`, branch
`yrsa/t5-cpu-reference-audit` @ `7927ebe7` (fix `c2087dc5` + dead-helper cleanup `7927ebe7`), file
`docs/internal/cpu-reference-audit.md` (classifications with file:line,
harness, all timings, hashes). This note banks the summary back into
Aesir, per the two-way flow ruling.

## Question

Does Gufo's CPU dequant/dot reference — the grading oracle for every
Gufo campaign — carry Aesir's S-150 pocket shape (scalar per-lane decode
feeding a full-width f32 scratch; S-030's rule: scalar decode ≈90% of
single-row GEMM cost)?

## Answer

**Yes for six types, no for the rest — and the named suspect is innocent.**

- **Pocket proven + fixed:** Q3_K, Q4_K, Q5_K, Q6_K, IQ3_S, IQ4_XS.
  Their `Dequantize*`/`DotProduct*` bodies called per-element helpers
  (`Q4Value` etc.) that recomputed div/mod group math, sub-block
  scale/min unpack, and `Fp16ToFloat(d)` (twice for Q4_K/Q5_K) **for
  every element**. Measured on pinned real fixture rows (Z13, -O2,
  contention-disciplined min-of-medians): decode was **84–90%** of the
  dequantize+dot grading path — Aesir's ~90% signature reproduced
  almost exactly. Fix = S-030/S-042 shape: sub-block-structured decode
  hoisting each sub-block's `(d*scale)`/`(dmin*minimum)` out of the lane
  loop, per-element float expressions and dot accumulation order
  unchanged. Result: dequant **3.1–6.6×**, fused dot **3.5–7.7×**
  faster, outputs **bit-identical** (per-type FNV hash over all pinned
  rows identical across 9 before/after runs; Gufo's quant parity +
  fixture gates green).
- **Clean bill:** Q8_0 — the type S-150 was named for in Aesir — is a
  tight hoisted loop in Gufo (0.28 ns/elem, ~41% of its composed path).
  Also clean: Q8_K, Q2_K, legacy Q4_0/Q4_1/Q5_0/Q5_1, IQ2_XXS/XS/S,
  IQ3_XXS (all ggml-order straight-line loops, scales hoisted per
  group). IQ4_NL dequant was already AVX-512-vectorized in Gufo
  (0.04 ns/elem — the control showing what the pocket costs).
- **Moderate, not fixed:** IQ1_S/IQ1_M (0.65/0.88 ns/elem; scales
  already hoisted per group; remaining cost is grid-nibble extraction,
  not redundant scale work — not an S-150 pocket).
- **Harness shape confirmed:** Gufo's Qwen3.8 CPU reference
  (`cpu_ops.cpp` DotRow/MatVec) dequantizes row-by-row into a full f32
  scratch exactly as S-150 describes, and the IQ types have no fused
  CPU dot dispatch at all, so they always grade through that scratch
  path — which is why the pocket taxed every IQ/K grading run.
- **Census note:** no Q3_K/Q8_K tensor and no legacy-quant file exists
  in Gufo's on-disk fixture corpus (those rows were timed on labelled
  synthetic blocks; classification from code).

## Transfer back to Aesir

The S-150 lesson generalizes one step further than the wave record had
it: the pocket is not only "scalar decode" but **scalar decode with
per-element scale recomputation** — Gufo's Q8_0 shows a plain scalar
loop with hoisted scales is *not* a pocket (0.28 ns/elem), while the
K-quant helpers' per-element `Fp16ToFloat` + scale unpack cost
2.2–3.6 ns/elem. When auditing any future engine's reference path,
profile for redundant per-lane scale work first; that, not scalar-ness
alone, is the ~90% signature.
