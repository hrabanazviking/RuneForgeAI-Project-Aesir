# Aesir ⇄ Gufo — IQ2_S re-grade (T1 dense gate re-open criterion) — 2026-11-30

Forward-work campaign, Worker R. Gufo-side record: fork
`hrabanazviking/gufo-RuneForgeAI-Hacks-and-Experiments`, branch
`yrsa/iq2s-regrade` @ b3c279d1 (off `yrsa/our-gufo` @ f8d873f0):
QUALITY.md IQ2_S re-grade section + evidence JSONs in
`docs/internal/models/qwen3.8-27b/iq2s-regrade/`. Aesir's build
campaign is untouched (paused at 127/216); this is docs/research
banking only, per the two-way pattern.

## Why this run exists
The T1 dense-Qwen3 gate (2026-11-30, f8d873f0) graded genuine IQ2_S
(from the IQ2_M file; census law) at 90.2% in band (37/41, rank <=2 &
sub-logit gap, >=95% criterion) → NOT FAITHFUL, recorded as measured.
Court note at the time: the reference itself leaves its repetition
attractor at position 1, and the divergence concentrated exactly
there (pos 1/3/39/40). Named re-open criterion: "re-grade on a
longer, non-attractor reference fixture; if the in-band share
recovers >=95% with the same candidate build, the verdict revises."

## Fixture (iq2s-regrade-v1)
8 prompts across 5 kinds (natural prose; code x2; factual/technical
exposition; dialogue x2; instruction-following x2). References:
llama.cpp CPU greedy on RAW prompts (llama-completion, -ngl 0,
-no-cnv, temp 0, -n 80; oracle backend recorded per row). 16
candidates were generated and inspected (eye + word-4-gram
heuristic); 8 were rejected because their greedy references fall
into verbatim repetition loops (loop sentences recorded in the
fixture file) — a looping reference invalidates its prompt.
Census re-verified (gguf-py): IQ2_M file = IQ2_S x176 + IQ3_S x40 +
Q4_K x36 + Q5_K x1 + F32 x145 (398 tensors, sha256 d5ba2657…); the
file NAMED IQ2_S holds ZERO IQ2_S. Method note: `-no-cnv` added vs
the banked invocation because this llama.cpp build's
llama-completion otherwise enters conversation mode and echoes
short prompts into stdout (observed); it is the build's documented
raw mode. Candidate build: f8d873f0 C++ unchanged + a Python-only
harness extension (`t1_dense_gate.py regrade`) implementing the
banked teacher-forced method in code.

## Result — FAITHFUL (verdict revises)
602 scored positions, 587 in band = **97.5%**, median |gap| 0.0,
max |gap| 10.48. Per prompt: prose-lighthouse 80/80 (100.0%),
code-merge 74/80 (92.5%), code-stack 77/80 (96.2%), tech-bridges
40/42 (95.2%; scoring stops at pos 41, reference token outside the
candidate top-20 — the banked stop convention), dialogue-interview
78/80 (97.5%), dialogue-doctor 79/80 (98.8%), instruction-bicycle
80/80 (100.0%), instruction-tea 79/80 (98.8%). Divergences are
scattered single positions, not concentrated at an attractor exit.
The >=95% criterion is met with the same candidate build, so the
dense gate's IQ2_S verdict revises to FAITHFUL; the original 90.2%
measurement stands in the record as measured on its fixture.

## Lessons carried back to Aesir
- Fixture degeneracy is a verdict-class risk at sub-2.5-bit rungs:
greedy references from the rung itself loop readily (8 of 16
ordinary prompts here). Grade on references inspected for loops,
and record rejected candidates with their loop evidence.
- A single-sentence repeated-seed fixture concentrates scoring at
the attractor exit; a multi-kind fixture separates rung fidelity
from fixture pathology — the IQ2_S divergence did not reproduce
as a pattern on fair text.
- Comparator hygiene: llama-completion needs `-no-cnv` for raw
mode on this build; conversation mode silently echoes prompts on
short inputs (a comparator-artifact class entry).
