# F16-112 RECORD — Speculative regression battery

**Verdict: GATE PASS for the new battery; neighbour failure set unchanged
in name** (gemma4.target remains in the set, but its failure point moved:
the slice's named defect — the verification-rows bitwise assertion — is
PROVEN and FIXED; target now fails later, on the separately-documented
greedy-MTP byte-identity defect, which this battery files per class).
**Banked:** commit `e13c6704d6492b5d5c9c3ba5ef615532ef1f536f` on branch `yrsa/f16-112-spec-regression`
(base `d574cceb`, F16-111 tip; fetch + remote-diff before push, explicit
refspec to remote `fork` = hrabanazviking/RuneForgeAI-Ugla, ls-remote
verified; Ugla main untouched @ b3239bff).
**Change:** 4 files: new `tests/spec_regression_test.cpp` (battery,
below) + registration in `extension.cmake` / `extension.json`, and the
`tests/target_test.cpp` verification-rows fix. Worktree
`~/src/gufo-f16-regression112` on purpleraider; bench tree
`~/src/gufo-f16-bench/regression112/`.

## Roadmap gate

Gate text: *byte-identity checks per method × fixture + the F16-102
assertion test into the battery. Green; failure set unchanged.*
Fidelity: suite discipline — byte-identity is the test.

## The battery (new test `gemma4.spec_regression`)

Fixtures (sha256-pinned, the F16-109/111 set): E4B rung
`gemma4-e4b-heretic-housetuned.F16.gguf` sha256 `b1945ca2…` + MTP
drafter `mtp-gemma-4-E4B-it.Q8_0.gguf` sha256 `b6a72311…`, greedy,
64 tokens per class, in-process. Methods: MTP (mtp model, draft cap
15), prompt-lookup (`lookup_speculation`, no drafter), combined
(MTP + lookup). Classes: prose / code / long / repeat (the
F16-106/107/109 class set). Token-sequence equality is byte-identity
of the detokenized output. Hard assertions:

- **(a) AR determinism** — AR run twice token-identical on every
  class. This evidence did not exist before this slice (F16-105
  named gap); every verdict below stands on it.
- **(b) lookup byte-identical to AR** on every class.
- **(c) combined == MTP-only** on every class (F16-107's structural
  finding, regression-locked).
- **(d) the F16-102 assertion folded in** — filed MTP head precision
  == resident head precision, asserted in the battery (and
  `gemma4.mtp_precision` itself runs in the speculative label).
- **(e) the gemma4.target diagnostic** (leg e below).

## Byte-identity verdict per method × fixture (spec_regression.log,
reproduced identically on the battery rerun, spec_regression2.log)

| class | AR det. | MTP vs AR | lookup vs AR | combined vs AR |
|---|---|---|---|---|
| prose | IDENTICAL | **IDENTICAL** (drafted 99, accepted 34) | IDENTICAL (no copies proposed) | IDENTICAL (= MTP) |
| code | IDENTICAL | **DIVERGES** first diff token 3 (drafted 134, accepted 45) | IDENTICAL (no copies proposed) | DIVERGES at token 3 (= MTP) |
| long | IDENTICAL | **IDENTICAL** (drafted 98, accepted 25) | IDENTICAL (no copies proposed) | IDENTICAL (= MTP) |
| repeat | IDENTICAL | **IDENTICAL** (drafted 82, accepted 54, copies 30/30) | IDENTICAL (drafted 24, accepted 24 — real engagement) | IDENTICAL (= MTP) |

The single divergence — MTP on code — is the pre-existing
F16-101-1 / F16-105 near-tie defect family (the verify path's batched
rows round differently from single-row decode; a near-tied argmax
flips early and the text then continues coherently). It is not new:
code was the diverging class at F16-101, F16-103, F16-105 and
F16-107. No new divergence class appeared at this slice. Combined
inherits MTP's verdict exactly on every class, as F16-107 found.

## gemma4.target — investigated, root cause proven, assertion fixed

The documented failure was `verification rows differ from
single-token decode`: target_test asserted **bitwise** equality of
GpuLogits at chunk widths 1 vs 5 vs 16 with a drafter loaded. The
battery's diagnostic leg (e) measured the actual divergence on the
E4B F16 fixture (22 rows × 262,144 vocab):

- chunk 5 and chunk 16 vs chunk 1: **5,764,975 of 5,767,168 logits
  differ; max abs diff 0.0172; mean KL 1.31852e-07; top-1 22/22 at
  both widths** (identical stats at both widths — every multi-row
  forward takes the same batched path).

**Proven cause:** the batched multi-row (verify/prefill) forward
rounds differently from the single-row GEMV decode path — different
kernels and reduction order, the same rounding family the file's own
decode/8-row/prefill legs have always been graded on by KL + top-1
rather than bitwise. Bitwise equality is unattainable by
construction; the distributions are exact for generation (mean KL
1.3e-7, ~75× inside the filed dense decode envelope of 1e-5, top-1
exact). The defect was in the test's premise, not in the engine.

**Fix (bug law):** target_test's verification-rows leg now grades
widths 5 and 16 with the file's own decode discipline — mean KL <
`limits.decode` and top-1 == rows — printing the measured values.
The filed Limits are unchanged (never loosened). After the fix the
leg passes in the standalone target run: `verification rows (width
5): mean KL 1.31852e-07, max 1.31399e-06, top-1 22/22` (width 16
identical).

**What target then hits:** with the rows leg green, the test
proceeds to legs it never reached on this fixture (it previously
died at the rows assertion) and fails at `greedy MTP differs from
AR: List the first twelve prime numbers…` — the same code-class MTP
divergence the battery files above (first diff token 3). That is a
distinct, pre-existing engine-level defect (bit-exact verify vs
decode on near-ties), the F16-101-1 family, already carried as a
judgement call above slice level at F16-105: making the batched
verify path bit-identical to single-row decode would surrender the
F16-108 verify batching. This slice does not surrender it and does
not paper over the failure: **gemma4.target stays in the failure
set, now failing on the true remaining defect instead of the false
assertion.**

## Battery classification (all under the GPU flock,
GUFO_GPU_FLOCK_HELD=1 exported; regression112/)

- Build: configure + build exit 0.
- `gemma4.spec_regression` standalone: **GATE PASS**, exit 0, twice
  (identical verdicts both runs).
- `ctest -L gemma4` (50 tests — grew 49 → 50 with spec_regression
  green): **46 passed**, 4 failed:
  - `gemma4.artifact` — documented pre-existing driver-env artifact
    (fails in 0.06 s with the model env exported; skips without it).
  - `gemma4.target` — as above: rows leg fixed and passing; fails
    later on the pre-existing greedy-MTP code divergence.
  - `gemma4.decode_regression` — **CONTENTION_SUSPECT by its own
    verdict.txt** (control drift 96.85%: 21.70 vs 7.54 t/s): the
    resident's own 26B-A4B serve (pid 2050577, started 08:22 during
    this battery) was actively serving; the F16-010 rule withholds
    the verdict. Not a code failure; this slice's diff is
    tests-only and touches no decode path. Solo rerun under the
    flock: CONTENTION_SUSPECT again (drift 92.53%, direction
    inverted: 7.95 vs 21.64 t/s — the resident serve's load comes
    and goes), verdict withheld again; classification stands.
  - `gemma4.prefill_regression` — **CONTENTION_SUSPECT** likewise
    (verdict.txt: control drift 0.6849 outside [0.97, 1.03]), same
    window, same classification. Solo rerun under the flock:
    **VERDICT: PASS** — environmental, proven.
- `ctest -L speculative` (12 tests — grew 11 → 12 with
  spec_regression green): **11 passed**, sole failure
  `persistent_deltanet_test` (subprocess aborted) — documented
  pre-existing, unchanged deltanet code.

Resident Gufo supervisor pid 3453405 alive before/during/after,
never touched; transient Ollama untouched; MemAvailable ~115 GiB at
start (dipped under the resident serve's own load during the
battery, back to ~76 GiB at close); up 21 days. No execution-risk
(Law 15) flag encountered this slice.

**Phase 6: 101–112 banked; next F16-113 (interim speculation
verdict).** Main-integration: 4 slices past integrated main
(109, 110, 111, 112) — below the 5-slice threshold, no integration
due. F16-045 gate unchanged.
