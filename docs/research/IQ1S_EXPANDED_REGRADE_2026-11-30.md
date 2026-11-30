# IQ1_S expanded-battery re-grade — Aesir-side record (2026-11-30)

Worker IQ1R, GUFO FORWARD-WORK CAMPAIGN. Executes the standing re-open
criterion on the IQ1_S coherence grade from the Gufo fork's T1 second
tranche (grade: route admitted; coherence NOT CLEAN on the 3-prompt x
48-token battery — P1 candidate in a tighter word-level loop than the
reference, unique 0.286 vs 0.421, one 3-gram x5). Criterion, verbatim:
re-grade on an expanded battery (>=8 prompts, 128 tokens); if the
candidate's repetition-class share matches the reference's own share,
the grade revises to COHERENCE-FAITHFUL.

Full evidence lives in the fork (hrabanazviking/gufo-RuneForgeAI-Hacks-
and-Experiments), branch `yrsa/iq1s-expanded-regrade` off the integrated
forward-work head 84d6f553: harness `tools/gufo/t1_iq1_regrade.py`
(tranche scorer verbatim), evidence
`docs/internal/models/qwen3.8-27b/iq1s-regrade/regrade-IQ1_S-expanded.json`,
and the QUALITY.md IQ1_S entry's re-grade section (appended; the
original entry untouched). This file is the Aesir-side copy of the
record (docs only).

## Setup

- Artifact: pinned Zen IQ1_S, ~/src/t3-fixtures/zen/zen-4b.i1-IQ1_S.gguf,
  sha256 ca06b6096738974d60eb2824727806c2cd86d60faf6be443044c6aebce3ba413
  (re-verified). Census re-verified this run (gguf_hist.py): 398 tensors
  — IQ1_S x176, IQ2_XXS x36, Q4_K x36, Q2_K x4, Q5_K x1, F32 x145.
- Battery: 10 prompts x 128 tokens. P1/P2/P3 verbatim from the tranche
  battery (factual / prose / structured-JSON); plus code, dialogue,
  instruction, list/enumeration, reasoning sketch, second factual,
  second prose — ordinary prompts of the original battery's character.
- Reference: llama.cpp CPU, llama-completion -no-cnv -ngl 0, greedy,
  seed 42, RAW prompts; oracle backend recorded per row in the JSON.
- Candidate: Gufo serve (HIP, dense Qwen3 path), side instance on spare
  port 18511, torn down, port verified clear; gufo-resident (LIVE, MTP)
  never touched. Candidate binary built fresh from the worktree at
  84d6f553 (the pre-existing gufo-integrate build tree predates the
  tranche merge and refuses this architecture: "No text provider found
  for model architecture").
- Measure: T3 exactly — pre-registered scorer failure order (garbage ->
  non-alpha -> echo -> too short -> repetition/low-diversity ->
  gibberish -> off-topic), candidate judged against the reference's OWN
  class on the same prompt; loop tightness quantified as unique ratio +
  top 3-gram count; teacher-forcing (candidate top-1 margin) evidence
  only; token-exactness not demanded (D-01).

## Per-prompt classes (reference vs candidate)

| Prompt | Kind | Reference | Candidate | Note |
|---|---|---|---|---|
| P1 | factual | REP (uniq .327, 3g x3) | REP (.253, x8) | same class at 128 tok; 48-tok mismatch was a horizon artifact |
| P2 | prose | REP | PASS | candidate cleaner |
| P3 | structured | NON_ALPHA | PASS | candidate cleaner (as original grade) |
| P4 | code | NON_ALPHA | NON_ALPHA | both collapse; reference tighter (.138, x44) |
| P5 | dialogue | REP | REP | reference tighter (x26 vs x8) |
| P6 | instruction | NON_ALPHA | REP | both degenerate loops, scorer-split on alpha ratio |
| P7 | list | NON_ALPHA | TOO_SHORT | candidate: " a fruit!" + EOS; reference loops dashes |
| P8 | reasoning | REP | NON_ALPHA | battery's tightest loop is the reference's (.033, x56) |
| P9 | factual | REP (.168, x12) | REP (.103, x25) | same class, candidate tighter |
| P10 | prose | PASS (.394, x4) | REP (.207, x35) | candidate departs from a passing reference — "to go to" loop |

Repetition-class share: candidate 5/10, reference 5/10 — the registered
share test is met exactly. At 128 tokens the reference itself passes on
only 1 of 10 prompts.

## Verdict

**NOT CLEAN stands**, on the expanded evidence, sharpened: the share
test alone would revise the grade, but T3's per-prompt law governs —
on P10 the candidate departs from a passing reference into the same
tighter-attractor loop that made the original grade not clean, and
within-class tightness is worse on P1 and P9. The departure is
localized: prose/factual continuation attractors at longer horizons.
The candidate matches or beats the reference's own class on 7 of 10
rows and exhibits no garbage or echo failure anywhere. Filed, as
before, as a trajectory-into-a-tighter-attractor divergence at
1.06 bpw, not an engine defect; route admission unchanged; the
standing NOT PROVEN BY CONSTRUCTION caveat (D-01) is unaffected. The
original 3-prompt grade stays in the fork record unrevised; this
re-grade is an addition under its own re-open criterion.
