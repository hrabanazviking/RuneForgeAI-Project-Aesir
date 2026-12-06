# DEPTH_CURVE.md — F16-104 depth discipline test (GATE ARTIFACT)

**Slice:** F16-104 (Phase 6). **Date:** 2026-12-05 ~18:20–18:35 EST.
**Machine:** purpleraider (homelink-775910, ROG Flow Z13, gfx1151).
**Verdict: the APU finding is REFUTED for Gufo's MTP implementation.
Position-2 acceptance does NOT collapse to 27–33% on any fixture
class — measured 70.0–88.9% (0-indexed position 2) and 62.0–87.2%
(1-indexed position 2 = index 1). Depth ≥2 pays on every class;
NO depth-cap change is warranted (§4).**

## 0. Fixture + method

- **Target:** resident-class 26B-A4B Q8_0,
  `/home/volmarr/models/gufo/gemma-4-26B-A4B-it-heretic.Q8_0.gguf`,
  sha256 `1f2e89b8…` (F16-002 pin, re-verified on disk this slice).
  **Drafter:** the resident's own MTP head,
  `/home/volmarr/models/gufo-speed/mtp-gemma-4-26B-A4B-it.gguf`,
  sha256 `6326fb9f…`. The F16-101/102/103 fixture pair.
- **Build:** Ugla `bb14336cd8be93880772734e532794dfc8f4459d`
  (F16-102 tip; F16-103 was measurement-only) in worktree
  `~/src/gufo-f16-depth104`, branch `yrsa/f16-104-depth-discipline`;
  binary sha256 `f02ff369…`, build_exit=0. **The production
  configuration is measured as shipped:** provider cap
  `max_draft_tokens=15` + calibrated policy, unchanged — no cap
  sweep, because the question is the per-position acceptance
  curve of the implementation itself, and the `--draft-trace`
  cycle trace (`row_acceptance`) separates positions exactly.
  No instrumentation was added; the existing telemetry sufficed.
- **Prompt classes:** the F16-008 set (set sha256 `54b3e11b…`),
  mapped as in F16-103: `prose` → **creative**, `code` → **code**,
  `long` → **factual**. Greedy, seed 42, prose/code 256 tokens,
  factual 128 max (EOS stop at 45), resident-exact serve config
  (`serve llm --cache-ram-bytes off`, KV f16 via
  `GUFO_KV_CACHE_TYPE=f16`, side port 18750 only). **One serve leg
  per class** (own `--draft-trace` file per leg — this is what
  separates the classes, where F16-101's single trace pooled
  them), two MTP runs + one AR run per class, one warm-up
  discarded per leg. The two MTP runs are **bit-identical in
  every particular**: same cycle counts, same per-position
  counts, same usage totals, same output shas — the curves below
  pool both runs and each run alone gives the same rates.
  Honest note: each trace also contains its leg's discarded
  warm-up cycles (same prompt, same class, greedy, 16 tokens);
  class attribution is unaffected.
- **Instrument semantics:** a cycle's `row_acceptance[i]` exists
  only when position *i* was proposed in that cycle; the rate at
  position *i* is accepted/proposed over cycles proposing *i*.
  This is the standard conditional per-position curve — exactly
  the quantity the APU finding makes a claim about (acceptance
  of the token drafted at that depth, given it was drafted).
- **Contention, stated honestly:** the resident serve (pid
  1289174, gufo-fixed-aa84aa2e) was actively serving throughout;
  all legs ran flock-serialized against it. Acceptance rates are
  contention-independent (greedy determinism, proven by the
  identical repeat runs); absolute t/s are resident-live class.
- **Evidence:** `~/src/gufo-f16-bench/depth104/` on purpleraider
  (`results.json`, `per_position.json`, `driver.log`, `build.log`,
  `logs/`, `raw/` incl. per-leg traces).

## 1. Per-position acceptance curve (pooled, 2 identical runs)

### Creative (prose) — 230 cycles

| Draft position | Proposed | Accepted | Rate |
|---|---|---|---|
| 0 | 228 | 142 | **62.3%** |
| 1 | 158 | 98 | **62.0%** |
| 2 | 68 | 50 | **73.5%** |
| 3 | 36 | 26 | **72.2%** |
| 4 | 12 | 12 | 100% (n=12) |
| 5–8 | 8/4/4/4 | 4/4/4/0 | small-n, printed not hidden |

### Code — 94 cycles

| Draft position | Proposed | Accepted | Rate |
|---|---|---|---|
| 0 | 94 | 88 | **93.6%** |
| 1 | 94 | 82 | **87.2%** |
| 2 | 90 | 80 | **88.9%** |
| 3 | 80 | 68 | **85.0%** |
| 4 | 72 | 66 | 91.7% |
| 5–8 | 62/60/48/42 | 56/52/40/32 | 90.3/86.7/83.3/76.2% |

### Factual (long) — 22 cycles (EOS-limited generation; small n, stated)

| Draft position | Proposed | Accepted | Rate |
|---|---|---|---|
| 0 | 22 | 22 | **100%** |
| 1 | 20 | 16 | **80.0%** |
| 2 | 20 | 14 | **70.0%** |
| 3 | 20 | 18 | **90.0%** |
| 4 | 16 | 12 | 75.0% |

## 2. The APU claim, tested

Claim (roadmap F16-104): *position-2 acceptance collapses when
the MTP head is fed its own output, 82% → 27–33%.*

Measured position 2 under **both** index readings, every class:

| Class | Index 1 ("position 2", 1-indexed) | Index 2 (0-indexed) | Claim's band |
|---|---|---|---|
| creative | 62.0% | 73.5% | 27–33% |
| code | 87.2% | 88.9% | 27–33% |
| factual | 80.0% | 70.0% | 27–33% |

No cell is within 29 points of the claimed band. The weakest
cell in the whole depth-4 curve is creative position 0/1 at
~62% — the *first* positions are the hardest on this
implementation, and acceptance **rises** with depth on creative
(62.3 → 62.0 → 73.5 → 72.2) and stays flat-high on code
(93.6 → 87.2 → 88.9 → 85.0). Factual dips mildly at index 2
(70.0%, n=20; even a conservative interval estimate sits far
above 33%) and recovers at index 3 (90.0%). This agrees with
F16-101's pooled curve (pos0 70.8 / pos1 72.3 / pos2 79.5 /
pos3 87.5) — now confirmed per class. **The collapse does not
exist in Gufo's MTP implementation on this fixture pair:
REFUTED.** (Scope, stated plainly: this refutes the finding for
this engine + this drafter; it says nothing about the APU
setup the finding originally came from.)

## 3. Does depth ≥2 pay?

Yes, on every class, by two independent instruments:

- **Curve arithmetic:** positions 2+3 return 0.70–0.89 expected
  accepted tokens per proposal (table §1) — each deep proposal
  is worth most of a token, not a third of one. Positions ≥2
  contribute (50+26)/230 = 0.33 accepted/cycle on creative —
  the class where the calibrated policy drafts deep *least*
  often (only 68 of 230 cycles even propose a position-2
  token: the policy already self-limits where depth is
  thinner) — and (80+68)/94 = 1.57 accepted/cycle on code.
- **Speed (this slice, resident-live):** MTP vs AR decode t/s —
  creative 55.4–55.8 vs 40.0, code 94.1 vs 41.0, factual
  91.8–93.1 vs 40.4. F16-103's cap sweep independently showed
  gains through N=4 (factual optimum) and monotonic gains on
  code; nothing in this curve contradicts it.

## 4. Depth-cap decision (gate clause)

**No cap change is warranted, and none is made.** The gate's
condition ("if depth ≥2 doesn't pay, set the cap from the
curve") does not trigger: depth ≥2 pays on all three classes,
position-2 acceptance is 70.0–88.9%, and the incumbent
configuration (cap 15 + calibrated policy) already truncates
drafting per-cycle where acceptance thins — the cap is a
ceiling the policy rarely approaches on creative and uses
profitably on code/factual. Setting a hard depth cap from this
curve would *remove* measured accepted tokens (notably code's
1.57/cycle from positions 2+3). This slice is
**measurement-only: zero code changes** — the worktree is clean
at the F16-102 base `bb14336`; there is no commit and nothing
to push.

## 5. Fidelity (byte-identity regardless of depth)

Output sha256 per leg (MTP runs r1/r2 identical to each other
at every row):

| Class | AR sha256 | MTP sha256 | Verdict |
|---|---|---|---|
| creative | `d7fe37920702…` | `d7fe37920702…` | **IDENTICAL** |
| factual | `b1edd48da11c…` | `b1edd48da11c…` | **IDENTICAL** |
| code | `3660cae20e40…` | `3390f0851778…` | **Differs — F16-101-1 only** |

The code row is the known pre-existing **F16-101-1** verify-path
divergence (named home F16-112): the MTP body `3390f085…` is
byte-identical to F16-101's and to F16-103's at every cap, the
AR body is unchanged, and no new divergence appears at any
depth. Carried as-is, per the slice brief.
