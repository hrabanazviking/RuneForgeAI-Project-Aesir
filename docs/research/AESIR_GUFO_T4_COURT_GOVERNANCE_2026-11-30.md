# Aesir → Gufo T4 — Divergence-Court Governance Adoption (2026-11-30)

**What this records:** Aesir's divergence-court pattern (S-048 court,
entries D-01–D-16, and the Part II retrospective lessons) is now
written house law in the Gufo fork — transfer roadmap item T4 of the
Aesir × Gufo cross-audit, executed under the forward-work campaign
commissioned by Volmarr 2026-11-30. Aesir's build campaign is
untouched (paused at 127/216, main 31ab9363); this is a docs/research
record only, banked both ways per the campaign's two-way rule.

## Where the governance text lives (Gufo fork)

Fork `hrabanazviking/gufo-RuneForgeAI-Hacks-and-Experiments`, branch
`yrsa/t4-court-governance` @ 0c13ca15, off `yrsa/our-gufo` @ 5438fa98
(the integrated forward-work head):

- `docs/internal/divergence-court.md` (new, 118 lines) — the full
  governance text. Placement follows the repo's docs law (one topic
  per page) and the T3 precedent: a compact summary section +
  pointer sits in `docs/internal/testing.md` beside T3's coherence
  section, and the full text lives on its own page because the court
  spans QUALITY.md / EXPERIMENTS.md / BENCHMARKS.md practice, not
  only test procedure.
- `docs/internal/testing.md` — appended "Divergence court" section
  (classes + standing rules in brief, link to the full text).
- `docs/internal/models/qwen3.8-27b/QUALITY.md` — the worked example
  (below), appended as a court note; pure insertions throughout
  (166 insertions, 0 deletions; repo docs check passed: 264 files,
  912 links, zero broken).

## The adopted substance (Aesir-facing summary)

- **Verdict classes:** near-tie (rank ≤2, sub-logit gap = faithful
  band) · comparator artifact (template rendering / BOS rendering /
  backend mismatch / prompt-boundary step-0) · file degeneracy
  (reference itself degenerate: repetition attractor,
  filename-vs-census lies) · site contention (walls/numbers under
  contention are not baselines) · engine defect (fixed in-sweep, bug
  law) · carried-open (with named re-open criteria). Plus the
  closing verdict **not proven by construction** (D-01: ggml's own
  CPU/CUDA IQ1_S kernels disagree).
- **Standing rules:** the raw-oracle rule (never grade against a
  template-rendered comparator; oracle backend recorded per row) ·
  no unexplained rows (every divergence gets a class or a named
  re-open criterion) · census before grading (filenames lie) ·
  silent-no-op audit (shape-specialized kernels checked for
  telemetry-only fallbacks — from the fork's own dense-Qwen3
  head_dim-128 attention no-op, this campaign's D-13-shaped find) ·
  verdicts recorded as measured (a revision supersedes by addition,
  never by erasure).
- **The fork's living examples, cited in the governance text as its
  own case law:** the IQ2_S verdict pair (NOT FAITHFUL 90.2%, 37/41,
  on the dense gate's fixture → FAITHFUL 97.5%, 587/602, on the
  re-grade fixture the first verdict's re-open criterion named; both
  entries stand) · two comparator-artifact catches (llama-cli
  conversation-mode template wrapping, in T2b and again in the T1
  dense gate harness) · the IQ1_S coherence grade NOT CLEAN as
  measured (P1 loop tighter than the reference's own, filed with an
  expanded-battery re-open criterion) · D-03 carried open in the
  fork (the comparator-stability re-check cannot execute there — no
  llama-arch forward runner — carried, not hidden) · the
  filename-lies census cases (the file named IQ2_S holds zero IQ2_S
  tensors).

## Worked example — outcome

The roadmap's proof gate: classify the 27B QUALITY.md standing
inconclusive entry or carry it with named re-open criteria. The
entry: a coding maximum-token-pause comparison of 138.43 → 155.87 ms
"despite unchanged total decode time", with the outlier's cause
recorded as "not established".

**Verdict: SITE CONTENTION (measurement artifact), classified with
evidence, plus a named re-open criterion.** Evidence, all from the
QUALITY.md record itself as measured (the retained raw reports under
`/tmp/gufo-qwen27b-dflash2-20261021` are no longer on the test host —
checked 2026-11-30 — so no load record survives to name a contender;
that limit is stated in the filed note):

1. Total decode time was unchanged — a real decode-path regression
   moves the total, not only the single maximum pause.
2. The spike did not reproduce: a later retained-candidate run
   measured 137.69 ms (below the 138.43 ms baseline), and the focused
   identical-history replay measured candidate 137.72 ms vs
   previous-branch 137.93 ms with every request/phase check passing.
3. The pause-class noise appears on both sides of the same record:
   admission pauses ~189–206 ms on main and candidate alike, and
   unchanged main itself reaching a 219.75 ms width-one token gap —
   the lone 155.87 ms maximum follows the measurement occasion, not
   the code. An earlier two-kernel candidate's 157.92 ms is the same
   pattern, not corroboration.

Re-open criterion (filed on the entry): a maximum-token-pause
regression >10% vs the matched previous-branch control reproducing
in ≥2 of 3 back-to-back identical-history replays on an otherwise
idle host, with total decode time also elevated, re-opens the row as
an engine defect. The original entry text is untouched — the
classification is appended as a court note dated 2026-11-30, per the
verdicts-as-measured rule.

## Status

T4 is complete: governance adopted in the fork, proof gate
discharged on a real row, adoption recorded here in the court's home
repo. Aesir's build roadmap stays paused at 127/216; no Aesir code
was run or changed.
