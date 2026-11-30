# IQ1_S coherence verdict — NOT CLEAN stands, leg CLOSED (2026-11-30)

Banked from the Gufo speed + robustness campaign, SR leg
(Aesir vault participation only; Aesir build remains PAUSED at
127/216). Full Gufo-side record: repo
hrabanazviking/gufo-RuneForgeAI-Hacks-and-Experiments, branch
`yrsa/sr7-verdict-battery` @ 61dcb64e,
docs/internal/models/qwen3.8-27b/SR-IQ1S-COHERENCE-VERDICT.md;
re-grade evidence on branch `yrsa/iq1s-expanded-regrade` @
f8ad7bc9 (QUALITY.md expanded-battery section +
iq1s-regrade/regrade-IQ1_S-expanded.json).

Scope: Qwen3.8 27B, rung IQ1_S, artifact Zen-4b.i1-IQ1_S.gguf
(pin: mradermacher/zen-4b-i1-GGUF @ f8075c89, 1,055,256,256 B,
sha256 ca06b609…). This document closes the IQ1_S coherence
re-grade leg by its own filed criteria. It adds to the record; it
does not revise or erase the original 3-prompt grade in QUALITY.md.

## The filed re-open criterion (verbatim)

From QUALITY.md, IQ1_S entry (filed with the original grade):

> Re-open criterion: re-grade on an expanded battery (≥8 prompts,
> 128 tokens) — if the candidate's repetition-class share matches
> the reference's own share across the battery, the grade revises
> to COHERENCE-FAITHFUL.

## Was the criterion exercised? Yes — verified from disk

The expanded re-grade ran as registered and is banked on branch
`yrsa/iq1s-expanded-regrade` @ f8ad7bc9 ("IQ1_S expanded-battery
re-grade (10x128, T3 measure): NOT CLEAN stands, sharpened"),
worktree `~/src/gufo-iq1-regrade`:

- Battery: **10 prompts × 128 tokens** — meets ≥8 prompts at
  128 tokens. P1/P2/P3 verbatim from the original battery, plus
  code, dialogue, instruction, list/enumeration, reasoning sketch,
  a second factual and a second prose prompt.
- Harness: `tools/gufo/t1_iq1_regrade.py` (the tranche scorer
  verbatim). Oracle per row: llama.cpp CPU (`llama-completion
  -no-cnv -ngl 0`, greedy, seed 42, raw prompts). Candidate: Gufo
  serve (HIP, dense Qwen3 path) built from integrated head
  84d6f553, side instance on spare port 18511, torn down after;
  resident untouched.
- Repetition-class share compared candidate vs reference, as the
  criterion requires — recorded in the machine-readable evidence
  `docs/internal/models/qwen3.8-27b/iq1s-regrade/regrade-IQ1_S-expanded.json`
  (`summary`): `reference_repetition_share: 0.5`,
  `candidate_repetition_share: 0.5` — **5/10 vs 5/10, the
  registered share test met exactly** — and narrated per-prompt in
  the "Expanded-battery re-grade" section added to QUALITY.md by
  the same commit.

## Verdict: NOT CLEAN stands; leg CLOSED

The share test alone would revise the grade, but T3's per-prompt
law governs the verdict (testing.md, sub-2-bit coherence grading:
behaviour class per prompt, no unexplained rows). On the expanded
evidence:

- **P10 prose** — the candidate departs from the battery's only
  passing reference (PASS, unique ratio 0.394, top 3-gram ×4) into
  the repetition class ("to go to" loop, unique 0.207, top 3-gram
  ×35): the same tighter-attractor departure that made the
  original grade not clean.
- Within-class tightness is also worse on P1 (candidate unique
  0.253 / 3-gram ×8 vs reference 0.327 / ×3) and P9 (0.103 / ×25
  vs 0.168 / ×12).
- The candidate matches or beats the reference's own class on
  7 of 10 rows and exhibits no garbage or echo failure anywhere.

The departure is localized and named: **prose/factual
continuation attractors at longer horizons** — a
trajectory-into-a-tighter-attractor divergence at 1.06 bpw, not
an engine defect. The route admission is unchanged. The grade
therefore remains **NOT CLEAN**, and this leg is **CLOSED** by
its own criteria: the criterion was executed as registered, the
evidence is banked, and the verdict is recorded as measured.

## What could re-open this leg

Only genuinely new evidence, for example:

- a changed IQ1_S decoder or kernel path (dequant, GEMV/GEMM, or
  attention) that plausibly moves the prose/factual attractor
  behaviour, re-graded on an expanded battery under the same T3
  measure; or
- a new pinned IQ1_S artifact for this model whose census and
  behaviour differ materially from the Zen artifact graded here.

A re-run of the same battery on the same code is not new evidence
and does not re-open the leg.
