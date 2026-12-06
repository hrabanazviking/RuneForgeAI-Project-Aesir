# DRAFT_LENGTH.md — F16-103 draft-length tuning at F16 (GATE ARTIFACT)

**Slice:** F16-103 (Phase 6). **Date:** 2026-12-05 ~18:08–18:20 EST.
**Machine:** purpleraider (homelink-775910, ROG Flow Z13, gfx1151).
**Verdict: per-class optimal-N table FILED; the literature values
(N=3 general, N=4 at F16) are NOT confirmed on this engine — see §3.
The serve default (cap 15, calibrated policy) already matches or
beats every swept cap; no default change is made, deviation from a
literal per-class cap justified in §4.**

## 0. Fixture + method (what "N" means on this engine)

- **Target:** resident-class 26B-A4B Q8_0,
  `/home/volmarr/models/gufo/gemma-4-26B-A4B-it-heretic.Q8_0.gguf`,
  sha256 `1f2e89b8…` (the F16-002/F16-101 pin, re-verified on disk
  this slice). **Drafter:** the resident's own MTP head,
  `/home/volmarr/models/gufo-speed/mtp-gemma-4-26B-A4B-it.gguf`,
  sha256 `6326fb9f…`. This is the F16-101/F16-102 fixture pair; the
  E4B F16 rung's speculation belongs to F16-105 by the roadmap, so
  the F16-context sweep runs on the MTP-capable fixture, exactly as
  F16-101's baseline did.
- **Prompt classes:** the campaign's established F16-008 set
  (set sha256 `54b3e11b…`), mapped to the roadmap's class names:
  `code` → **code**; `long` (passage ×30 + questions answerable
  only from the passage) → **factual**; `prose` (open-ended
  lighthouse-keeper exposition) → **creative**. Greedy, seed 42,
  prose/code 256 tokens, factual 128 max (EOS stop), one warm-up
  discarded per leg, resident-exact serve config (`serve llm
  --cache-ram-bytes off`, KV f16 via `GUFO_KV_CACHE_TYPE=f16`,
  side port 18749 only). Every leg run **twice** in fresh serves;
  the table reports the mean (run-to-run spread ≤0.7% on every
  cell; draft/accepted counts and output shas identical across
  the two runs of every leg).
- **How N is set:** on this engine draft length is model-owned —
  every CLI `--draft-tokens` surface is deprecated-and-ignored
  (verified in `src/cli/prompt/prompt.cpp`, `serve.cpp`); the cap
  comes from the gemma4 provider's `speculative_defaults`
  (`extensions/gemma4/provider.cpp`: mtp `max_draft_tokens=15`,
  policy `calibrated`). The sweep therefore varied exactly that
  one line per N (incremental rebuild per cap; binary sha256 per
  cap in F16-103_RECORD.md), holding the production **calibrated**
  policy constant — N is a *cap*: a cycle drafts at most N, the
  calibrated policy may stop earlier. This measures the actual
  serve-default question, not a synthetic fixed-length mode the
  serve path cannot select.
- **Instruments:** server-reported `timings.predicted_per_second`
  (decode t/s) and usage-block `draft_tokens` /
  `draft_tokens_accepted` (the F16-102 telemetry path), plus the
  per-leg `--draft-trace` files. Evidence:
  `~/src/gufo-f16-bench/draft103/` on purpleraider (`results.json`,
  `driver.log`, `build.log`, `logs/`, `raw/<leg>/` + traces).
- **Contention, stated honestly:** the resident serve (pid
  1289174, gufo-fixed-aa84aa2e) was actively loaded throughout;
  all sweep legs ran flock-serialized against it, so absolute
  t/s are resident-live class (compare F16-101: prose MTP 56.89 /
  code 98.29 / long 97.96 at cap 15 in a quieter window vs 55.82 /
  99.86 / 90.88 here). The *ordering across N within this sweep*
  is the controlled comparison: same window, same contention,
  legs interleaved in cap order 15,1,2,3,4,5.

## 1. Per-class optimal-N table (decode t/s, mean of 2 runs)

| Class | AR (off) | N=1 | N=2 | N=3 | N=4 | N=5 | N=15 (incumbent) | **Optimal in {1..5}** |
|---|---|---|---|---|---|---|---|---|
| creative (prose) | 41.20 | 52.28 | **56.03** | 56.00 | 55.29 | 55.55 | 55.82 | **N=2** (plateau N≥2, spread ≤1.3%) |
| code | 40.66 | 63.44 | 76.17 | 86.55 | 91.33 | **96.93** | **99.86** | **N=5**, still rising — incumbent 15 better |
| factual (long) | 39.79 | 62.42 | 75.82 | 83.37 | **89.13** | 85.84 | 90.88 | **N=4**, incumbent 15 statistically tied (+2.0%) |

## 2. Acceptance per class (proposed / accepted, identical both runs)

| Class | N=1 | N=2 | N=3 | N=4 | N=5 | N=15 |
|---|---|---|---|---|---|---|
| creative | 158/96 (60.8%) | 232/126 (54.3%) | 244/130 (53.3%) | 236/127 (53.8%) | 246/130 (52.8%) | 245/130 (53.1%) |
| code | 130/123 (94.6%) | 184/161 (87.5%) | 209/182 (87.1%) | 229/192 (83.8%) | 228/202 (88.6%) | 275/211 (76.7%) |
| factual | 22/22 (100%) | 30/29 (96.7%) | 38/32 (84.2%) | 43/34 (79.1%) | 47/35 (74.5%) | 65/38 (58.5%) |

Reading: per-token acceptance falls as the cap grows (deeper
drafts are harder), but *accepted tokens per request* — the thing
that buys speed — keeps rising through the sweep on code and
factual. Creative saturates at ~130 accepted by N=2 because its
acceptance ceiling is reached early; extra cap is simply unused
by the calibrated policy there.

## 3. The literature claim, tested

"Literature says N=3 general, N=4 at F16" — **not imported, and
not confirmed here.** On this engine/fixture: creative's optimum
is N=2 (N=3 is on the same plateau, −0.05%); code has no optimum
inside {1..5} at all — it gains monotonically (+53% from N=1 to
N=5, and the incumbent cap 15 gains a further +3.0%); factual's
in-sweep optimum is N=4, matching the literature's F16 number,
but cap 15 ties it. A single imported N=3 or N=4 default would
have cost code 13.3% / 8.5% and factual 8.3% / 1.9% against the
incumbent for a ≤0.4% creative gain. Per-class optima on this
engine are a property of acceptance shape, not of the F16 rung
alone.

## 4. Serve-default decision (gate clause)

The serve default is the provider's single cap (15) + calibrated
policy; it cannot vary per class. Against the table: cap 15 is
the best measured setting for code, tied-best for factual, and
within 0.4% (noise class) of the best for creative. **The default
therefore already follows the table in aggregate, and no code or
config change is made.** The deviation from the literal per-class
optima (2 / 5+ / 4) is justified: any single cap in {2..5} loses
far more on code+factual than it gains on creative, because the
calibrated policy already self-limits on the class (creative)
where deep drafting does not pay — the cap is a ceiling, not a
quota. This slice is **measurement-only: zero code changes**
(the per-N provider edits were sweep instruments, each reverted;
the branch tree is clean at the F16-102 base — see the record).

## 5. Fidelity (byte-identity at every N)

Output sha256 per leg (both runs identical at every N):

| Class | AR sha256 | MTP sha256 at N=1,2,3,4,5,15 | Verdict |
|---|---|---|---|
| creative | `d7fe37920702…` | `d7fe37920702…` at every N | **IDENTICAL at every N** |
| factual | `b1edd48da11c…` | `b1edd48da11c…` at every N | **IDENTICAL at every N** |
| code | `3660cae20e40…` | `3390f0851778…` at every N | **Differs from AR at every N — F16-101-1, NOT length-caused** |

Code detail, stated plainly: the MTP output is byte-identical
*across all N* (one sha from N=1 to N=15) and byte-identical to
F16-101's MTP code body; it differs from AR at **every** N
including N=1. Draft length is therefore exonerated as the cause:
the divergence lives in the MTP verify path itself, independent
of how many tokens are drafted. This is the already-filed
**FINDING F16-101-1** (first divergence char 531, comment-
placement token flip), reproduced here at six caps; its named
home remains **F16-112** (byte-identity battery). It is filed,
not papered over: the slice gate's fidelity clause passes for
creative and factual and carries the named, pre-existing code
defect — no new divergence was introduced at any N.
