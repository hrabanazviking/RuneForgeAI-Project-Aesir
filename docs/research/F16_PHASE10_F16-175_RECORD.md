# F16-175 RECORD — Serving guidance document

**Slice:** F16-175 (Phase 10). **Roadmap text:** "Purpose: turn
the campaign's knowledge into operator guidance: which rung for
which job, context budgets, speculation settings per class,
throttle notes, memory budgets. Work: write
SERVING_GUIDANCE_F16.md from the filed evidence only. Gate:
every recommendation cites its slice's numbers; no folklore.
Fidelity: n/a."
**Date:** 2026-12-11 EST. **Venue:** campaign folder only —
**docs-only slice: no code changes, no GPU work, no git
branches or pushes, no new measurements** (the F16-174 pattern
for docs-only slices: banked as campaign-folder files).
**Deliverable:** `SERVING_GUIDANCE_F16.md` in this folder.

## What was written

`SERVING_GUIDANCE_F16.md` — operator guidance in eight
sections (§1 rung choice, §2 context budgets, §3 speculation
settings per class, §4 throttle / multi-tenant notes,
§5 memory budgets, §6 known open item — the vision door,
§7 gaps with no filed evidence, §8 quick-reference card).
Every recommendation carries its source record and that
record's actual numbers, read from disk this slice; no number
was invented, estimated, or carried from memory.

## Source map — section by section

| Guidance section | Source record(s) read from disk | Headline numbers carried |
|---|---|---|
| §1.1 E4B ladder (F16 / Q8_0 / Q4_K_M) | ITEM11_ANSWER.md (F16-028 table + F16-029 addendum); F16-029_RECORD.md; FINAL_TABLE.md §6 | F16 tg128 20.11 ± 0.02 @ d0 → 18.24 ± 0.02 @ d24576, ≈15.94 GiB, FAITHFUL; Q8_0 32.25 ± 0.07 → 27.82 ± 0.02, ≈9.44 GiB; Q4_K_M 44.00 ± 0.37 → 35.26 ± 0.11, ≈7.66 GiB; PLE loads rc=0, load 4.07171 / 2.89728 / 1.98012 s |
| §1.1 default-rung ruling | F16-042_RECORD.md ("DEFAULT RUNG = F16 remains Volmarr's decided word"); F16-044_RECORD.md ("the decided-default E4B F16 rung"); ITEM11_ANSWER.md addendum (revised speed recommendation changes no default) | Default = E4B F16, Volmarr's word 2026-12-02 |
| §1.2 Resident 26B-A4B Q8_0 | F16-165_RECORD.md (via FINAL_TABLE.md §4); F16-042_RECORD.md Leg 1; F16-045R_RECORD.md §6 T4 + speed annex | Parity: bench 40.98 / 41.15 / 39.46 vs serve 40.86 / 40.72 / 39.56 t/s, 18/18 byte-identical; MTP rehearsal 57.04 / 98.21 / 99.38, post-flip rerun 56.25 / 99.12 / 93.54 t/s; prefill 2,778.9 t/s @ 3,473 (MTP) and 1,909.8 / 2,361.3 / 2,491.8 spec-off annex rows |
| §1.3 Resident build note | F16-045R_RECORD.md (close-out) | Resident on Ugla main ac806793 (`gufo-main-ac806793`, sha256 0eefc889…), supervisor pid 3207193, rollback window open until 2026-12-13 22:03 EST; Change B not executed (D4) |
| §2.1 KV per token | MEMORY_BASELINE.md (F16-009); FINAL_TABLE.md §5 | Zen 147,456 B/token, 2.12 GiB @ 4096 / 6.06 GiB @ 32768 weights+KV; SmolLM2 393,216 B/token (F32 KV), 2.07 GiB @ 4096; Ministral KV NOT MEASURED (named) |
| §2.2 TTFT by length | F16-170_RECORD.md; FINAL_TABLE.md §7 | 211.83 ms @ 516 tok → 16,416.54 ms @ 32,772 tok; effective prefill 2,819 → 1,997 tok/s; −37.5%…−61.5% vs baseline control |
| §2.3 Prefix cache | F16-166_RECORD.md; FINAL_TABLE.md §7; F16-045R_RECORD.md §3 (resident cache bytes) | TTFT 936.0 → 2.3 ms, prefill 934.19 → 0 ms, 2,476/2,476 tokens restored; shared-prefix row 205.67 ms; resident GUFO_CACHE_RAM_BYTES=8589934592 |
| §2.4 Depth curve | FINAL_TABLE.md §2 | Zen quant d8192 ≈3.8–4.5× and d24576 ≈6.8–7.4× vs F16-012; Ministral d24576 TIMEOUT → 10.50 t/s; SmolLM2 within ±1% |
| §3.1 MTP, 26B class | SPEC_BASELINE.md §§1–2, §6; DEPTH_CURVE.md (F16-104) §§1–4; SPEC_DELTA.md §3 | AR → MTP 41.00 → 56.89 (+38.8%), 40.96 → 98.29 (+140.0%), 39.87 → 97.96 (+145.7%); pooled acceptance 590/463 = 78.5%; position-2 70.0–88.9%, collapse REFUTED, no cap change; F16-101-1 code-row divergence named |
| §3.2 MTP, E4B F16 rung | SPEC_DELTA.md §§2, 5, 6 (sources F16-105/106/107/108) | MTP 2.97× / 2.10× / 1.94×, acceptance 73.39% / 76.35% / 75.22%; batched verify +12.8…+20.0%; MTP not byte-identical on 7/9 pairs; lookup byte-identical 4/4 |
| §3.3 PLE-drafter 0-acceptance | F16-167_RECORD.md; FINAL_TABLE.md §8 | E4B drafter cycles 0/14, 0/15, 0/15, 0/15 vs 26B drafter 3/14, 2/15, 0/15, 5/15; configuration difference vs F16-105 stated, not reconciled beyond the records |
| §3.4 Losing class | SPEC_DELTA.md §4 (F16-105 sweep) | Q8_0 long: AR 32.50 → MTP 10.07 t/s = 0.31×, acceptance 72.44% (163/225), source caveat carried unsoftened |
| §3.5 Prompt-lookup gap | SPEC_BASELINE.md §4; F16-040_RECORD.md (GAP-F16-040-1); SPEC_DELTA.md §2 (F16-106 bench-class rows) | No serve number exists — exact refusal errors quoted; lookup 2.45× on repetition-heavy text (52.429 vs 21.385 t/s, 161/161) on the F16-106 surfaces only |
| §3.6 Graph decode | F16-054_RECORD.md; F16-167_RECORD.md (composition gates) | Byte-identical; −5.2% @ d0, −6.3% @ d2048 autoregressive; opt-in GUFO_GRAPH_DECODE=1, default off; never engages on continuation sessions (two design gates) |
| §3.7 Speculation fidelity, final tree | FINAL_TABLE.md §8 (F16-169, F16-167) | Streamed == non-streamed byte-identical, 3 depths × {off, MTP} |
| §4 Throttle / fairness | F16-171_RECORD.md | ITL inflation 1.0005× (46.373 → 46.394 ms); TTFT/admission inflation 4.67× (3,537 → 16,515 ms); serial arrival-order serving; correctness 24/24 shorts + 3/3 long; scheduling-slice recommendation filed in FAIRNESS_F16.md, no slice number assigned, nothing implemented |
| §5.1 MemAvailable amendment | F16-009_AMENDMENT_RECORD.md; MEMORY_BASELINE.md amendment | Original conclusion REVERSED (original run never loaded a model); Zen Δ ≈10.92 GiB (re-run) / ≈10.79 GiB (closure) @ 4096, ≈13.67 GiB median @ 32000; arithmetic-vs-measured discrepancy named unattributed; FINAL_TABLE §5's superseded sentence flagged in the guidance |
| §5.2 Soak flatness | F16-044_RECORD.md | RSS 1,630,420 → 1,633,452 KB then FLAT ±0 KB; MemAvailable band ±~30 MB; verdict STABLE; E4B RSS +100 KB over six legs |
| §5.3 Pre-flight floor | F16-043_RECORD.md; REDEPLOY_RUNBOOK.md §3 (via the record); F16-045R_RECORD.md §3/T8 | Floor ≥ 60,000,000 kB MemAvailable; F16-045R pre-check 119,397,296 kB PASS; post-flip 80,762,960–82,866,248 kB |
| §5.4 GTT admission | F16-127_RECORD.md (carrying F16-117 / F16-125) | GUFO_GTT_BUDGET_BYTES=1000000000 refused with named `GTT budget exceeded` error; E4B F16 GTT delta 16,781,815,808 B; idle GTT byte-identical; serve GTT growth +0.0536% |
| §6 Vision open item | F16-172_RECORD.md (+ its 2026-12-10 22:54 addendum) | GATE FAIL, not banked: red case `Red` vs baseline `OK: Red` (sha ba19e9c3… vs 5285cbaa…), photo case PASS (4fef0914…); awaiting bisect per the main-agent ruling 2026-12-10 22:54 EST |

## Gaps named in the guidance (§7 of the guidance)

Per the slice brief, topics with no filed evidence carry no
guidance — the guidance names seven: (1) prompt-lookup serve
numbers (GAP-F16-040-1 — no numbers exist); (2) Ministral KV
B/token (NOT MEASURED, F16-009); (3) E4B ladder KV B/token
(not re-derived by F16-174); (4) graph-decode replay-only tg
at scale (proven correct, never measured, F16-054);
(5) Q8_0-long quiet-window re-measurement (owed per
SPEC_DELTA §6); (6) multi-tenant shapes beyond F16-171's
single measured shape; (7) Zen F32 KV (NOT MEASURED, oracle
fixture).

## Judgement calls made while writing (stated, not hidden)

- **§3.2 vs §3.3 tension, left standing:** F16-105 (via
  SPEC_DELTA) measures E4B MTP acceptance at 73–76% with
  1.94×–2.97× gains; F16-167 measures the E4B drafter at 0
  acceptance in its continuation-matrix cells. The guidance
  states both with their differing configurations
  (serve-path sweep vs fixed-length adapter-harness chains)
  and reconciles no further, because no filed record does.
  The operator-facing consequence is written as guidance:
  verify drafted/accepted counters before trusting E4B
  speculation in a new serving shape.
- **FINAL_TABLE §5 vs the F16-009 amendment:** the final
  table carries the superseded "MemAvailable cross-check
  inapplicable" sentence from the original F16-009 text.
  The guidance follows the amendment (the later, corrected
  record) and flags the contradiction in place (§5.1) rather
  than silently picking one.
- **Resident speed figures** are quoted with their
  configurations attached (MTP rehearsal vs spec-off annex
  vs post-flip rerun), never as deltas across configurations
  — the F16-045R annex itself declines a like-for-like delta
  for its prefill rows, and the guidance keeps that
  discipline.

## Slices NOT worked by this slice

- **F16-172** — gate-failed, carried open awaiting a bisect
  per the main-agent ruling 2026-12-10 22:54 EST. Mentioned
  in the guidance (§6) only as the known open item on the
  vision door, citing F16-172_RECORD.md. Not worked, not
  re-measured, not re-baselined here.
- No other slice was touched. CAMPAIGN_STATE.md is not
  updated by this worker — the keeper records the banking
  from this report, per the house pattern (cf. F16-173).

## Rails held

- Docs-only: no code changed anywhere, no GPU work run, no
  device work needed or done, no git branches, commits, or
  pushes — both deliverables are campaign-folder files, the
  F16-174 banking pattern for docs-only slices.
- Resident Gufo on purpleraider (supervisor pid 3207193,
  per F16-045R_RECORD.md) never touched — no device access
  was required by this slice at all.
- No new measurements: every number in the guidance was read
  from a filed record listed in the source map above and
  spot-checked against that record after writing (see the
  verification note in the banking report).
- No Docker, no permanent services, no hardcoded IPs, no
  README changes, no pictures or data/charts files touched.
  Household Law 15 noted: no execution-risk flag arose in
  this slice's (local, read-only) work.

**F16-175 complete: SERVING_GUIDANCE_F16.md written from the
filed evidence only — every recommendation cited to its
slice's numbers, every gap named in place. Gate: PASS.**
Next per roadmap: F16-176 (Phase 10 close-out + Aesir
banking). F16-172 remains gate-failed and open, as above.
F16-139-D1 stands as before.
