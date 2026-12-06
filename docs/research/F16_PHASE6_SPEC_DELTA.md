# SPEC_DELTA — Interim speculation verdict (F16-113)

**Date:** 2026-12-06 (EST). **Slice:** F16-113, Phase 6.
**Method:** assembly only — every number below is re-read from the
banked Phase 6 slice records in this folder (F16-101…F16-112);
no new GPU runs were made in this slice. Each row names its
source record. Fidelity grade is stated beside every speed row:
speed without its fidelity grade is not a verdict.

## 1. The verdict in one paragraph

Speculation **wins at the F16 rung on every class measured**:
on the E4B F16 rung, MTP beats AR on prose (2.97×), code (2.10×)
and long (1.94×) with 73–76% draft acceptance (F16-105);
prompt-lookup beats AR on repetition-heavy text (2.45×, 100%
acceptance) and is neutral-positive (+0.2…+1.9%, i.e. no loss)
on repetition-free text (F16-106); combined drafting is
neutral vs MTP-only (within ±0.6% noise on every class) and
dominant vs lookup-only and vs AR everywhere (F16-107);
batched verify adds a further +12.8…+20.0% at identical
acceptance (F16-108). **One losing class exists in the Phase 6
evidence and is named in §4: Q8_0-rung long, where the measured
MTP leg was slower than AR (0.31×).** No F16-rung class lost
on speed. The standing cost of MTP is fidelity, not speed:
MTP is not byte-identical to AR on 7 of 9 rung/class pairs
(F16-105), while prompt-lookup is byte-identical on 4 of 4
(F16-106).

## 2. Best-speculative vs AR — the F16 rung (E4B, F16-105/106/107)

MTP (source: F16-105_RECORD.md, completion tok/s, AR → MTP;
acceptance from the same record's acceptance table):

| Class | AR | MTP | Ratio | Acceptance |
|---|---|---|---|---|
| prose | 11.68 | 34.67 | **2.97×** | 73.39% (320/436) |
| code | 18.69 | 39.27 | **2.10×** | 76.35% (310/406) |
| long | 7.05 | 13.66 | **1.94×** | 75.22% (173/230) |

Prompt-lookup (source: F16-106_RECORD.md, AR → lookup):

| Class | AR | Lookup | Ratio | Drafts proposed / accepted |
|---|---|---|---|---|
| repeat | 21.385 | 52.429 | **2.45×** | 161 / 161 (100%) |
| prose | 21.495 | 21.570 | +0.35% | 3 / 0 |
| code | 21.556 | 21.607 | +0.24% | 0 / 0 |
| long | 21.331 | 21.729 | +1.87% | 3 / 1 |

Combined (source: F16-107_RECORD.md): combined ≥ best single
method per class within single-run noise (all deltas inside
±0.6%); combined strictly dominates lookup-only on every class
(1.74×–1.93× on prose/code/long; 86.2 vs 52.5 tok/s on repeat)
and AR everywhere (1.74×–4.02×). Combined does **not** beat
MTP-only beyond noise on any class — the record's structural
finding is that lookup copies were already composed inside
the MTP path, so there was no untapped stacking gain.

Verify batching (source: F16-108_RECORD.md, completion tok/s
at identical acceptance, before → after): MTP prose
37.456→42.241 (+12.8%), code 41.588→48.232 (+16.0%), long
38.039→43.281 (+13.8%), repeat 86.603→103.513 (+19.5%);
combined rows within 0.5 points of the MTP rows.

**Best-speculative choice per class at F16:** MTP (or combined,
which is MTP-equivalent) for prose, code and long;
prompt-lookup alone already captures the repeat-class gain
(2.45×) with perfect fidelity, and combined/MTP capture it
too (F16-107 repeat 86.2 tok/s class row).

## 3. Control fixture — 26B-A4B Q8_0 serve (F16-101/103/104)

MTP vs AR (source: F16-101_RECORD.md): prose 41.00 → 56.89
(+38.8%, acceptance 126/241 = 52.3%); code 40.96 → 98.29
(+140.0%, 207/275 = 75.3%); long 39.87 → 97.96 (+145.7%,
38/58 = 65.5%). Pooled acceptance by position: 590 proposed /
463 accepted = 78.5%; position 0 = 70.8%, position 1 = 72.3%,
positions 2–8 = 79–95% — no deep-position collapse
(F16-101), independently confirmed per class to depth 4 by
F16-104 (weakest depth-4 cell 62.0%; the claimed 82%→27–33%
position-2 collapse is REFUTED on this engine).
Draft-length discipline (F16-103): creative optimal N=2
(56.03, plateau N≥2), code monotonic (incumbent cap 15 best,
99.86), factual optimal N=4 (89.13, incumbent 15 tied 90.88);
serve default (cap 15 + calibrated policy) unchanged —
best-or-tied on every class.

## 4. THE LOSING CLASS — named with its numbers (gate clause)

**Q8_0 rung, long class (F16-105 sweep): AR 32.50 → MTP
10.07 tok/s = 0.31× — speculation LOSES.** Acceptance on
that leg was 72.44% (163/225), so the loss is not an
acceptance collapse. The F16-105 record's own caveat stands
and is carried here unsoftened: that leg was re-run at 18:42
and its AR counterpart is anomalously fast against its
sibling AR legs' pattern; the ratio is recorded as measured,
not explained away. It remains the only measured
speculation loss in the Phase 6 evidence, and it is on the
Q8_0 rung, not the F16 rung.

Two further noisy legs in the same sweep are **not** counted
as verdicts, per the source record: Q4_K_M prose (AR leg
6.87 tok/s anomalously slow vs its sibling AR legs ≈44;
the 84.96 MTP row's ratio is "not meaningful" — F16-105)
and, by the same rule, no ratio is claimed from it in
either direction.

No other class in F16-101/105/106/107/108 lost: at the F16
rung every MTP and combined row beat AR, and every lookup
row was at or above AR. The Q4-era precedent (creative −9%)
does **not** reproduce at F16 on this engine: the creative/
prose class is MTP's largest F16-rung gain (2.97×).

## 5. Fidelity — the price, stated beside the speed

- **MTP / combined:** NOT byte-identical on 7 of 9
  rung/class pairs (F16-105); identical only on f16 prose
  and q4_k_m prose. Divergences share a long verbatim prefix
  and first differ at a wording choice — the near-tie argmax
  flip signature between AR decode and the batched MTP
  verify path. F16-112's regression battery narrows the
  current state: MTP vs AR IDENTICAL on prose, long and
  repeat; DIVERGES on code (first diff token 3). Combined
  output is byte-identical to MTP-only on all 4 classes
  (F16-107) — combined adds no divergence of its own.
- **Prompt-lookup:** byte-identical on all 4 classes
  (F16-106) — the only method that meets the roadmap's
  byte-identical bar on every row.
- **Telemetry (F16-111):** acceptance is now observable per
  backend × sampling class in serve (e.g. serve partitions
  drafted 693 mtp + 22 lookup = 484 greedy + 231 sampled;
  accepted 304 + 0 = 196 + 108) — a future losing class will
  be visible in the serve log, not only in a sweep.
- **Rollback (F16-110):** audit gate PASS — speculative
  state rollback is proven per family; no verdict row above
  rests on un-audited state handling.

## 6. Interim verdict for the road

1. Ship posture at F16: **MTP/combined ON for speed**
  (1.94×–2.97× at the F16 rung, plus +13–20% from batched
  verify), **prompt-lookup ON** (free on repetition-free
  text, 2.45× on repetitive text, byte-exact).
2. The open judgement call carried since F16-105 stands
  exactly as filed: greedy near-tie divergence vs the
  byte-identical bar for MTP is a house decision above this
  phase; Phase 6 does not silently accept or fix it.
3. The Q8_0-long loss (§4) is a named remainder for any
  future Q8_0 speculation work: re-measure that leg on a
  quiet window before trusting either its AR or MTP row.
4. Phase 6 closes at F16-114 (close-out + Aesir banking of
  this acceptance economics evidence).
