# F16-114 — Phase 6 close-out + Aesir banking — RECORD

**Slice:** F16-114 (Phase 6, F16-101…114 — the LAST slice of
Phase 6). **Machine:** purpleraider (homelink-775910, ROG Flow
Z13, gfx1151). **Date:** 2026-12-06 EST. **Work:** docs + git
only for the close-out leg — no code changed by this slice;
the main-integration leg's battery is recorded separately
below. Resident never touched.

**Verdict: PHASE 6 CLOSED.** Slices F16-101…113 are all banked
(13/13 before this close-out). The phase's consolidated code
line tip at close-out start is `yrsa/f16-112-spec-regression`
@ `e13c6704d6492b5d5c9c3ba5ef615532ef1f536f` (stacked
109→110→111→112 on integrated main `b3239bff`); F16-113 was
docs/measurement-only, no branch. The Aesir banking leg's
outcome is in the Aesir section at the end of this record
(appended on completion, F16-046/F16-066 pattern).

## Resident / F16-045 status (stated plainly)

The F16-045 redeploy / default-rung decision remains
**Volmarr's alone and is NOT crossed by this slice** — it is
stated here unchanged, exactly as the keeper carried it at
dispatch: Change A + F16-045-B/C are in force from his earlier
word; no new redeploy, no default-rung change, and no
preparation of either was made by this crew. Resident Gufo
supervisor pid **3453405** verified alive by this crew before
the work (etime 3-11:05, MemAvailable 121,238,836 kB, machine
up 21d 17h, GPU flock free) and verified again after; never
touched, signalled, or restarted. The transient Ollama on
:11437 (Skein test rig) was never touched.

## Slice-by-slice table, F16-101…113

| Slice | Subject | Branch / commit (or docs/measurement-only) |
|---|---|---|
| F16-101 | F16 speculation baseline (SPEC_BASELINE.md) | measurement-only, no commit (worktree clean at main 026964ac; branch never pushed) |
| F16-102 | MTP head precision assertion (packed head fails load loudly; silent Q8_0→Q4_K repack removed) | `yrsa/f16-102-mtp-precision` @ `bb14336cd8be93880772734e532794dfc8f4459d` |
| F16-103 | Draft-length tuning at F16 (DRAFT_LENGTH.md) | measurement-only, no commit (clean at bb14336; serve default unchanged, justified) |
| F16-104 | Depth discipline test (DEPTH_CURVE.md; position-2 collapse REFUTED) | measurement-only, no commit (clean at bb14336; branch local-only, never pushed) |
| F16-105 | MTP for PLE models — the E4B prize (engaged+measured on all 3 rungs; fidelity honest negative 7/9) | `yrsa/f16-105-mtp-ple` @ `5277631a` (SharedKvSource fix, +52/−5, 3 files) |
| F16-106 | Prompt-lookup at F16 (serve surface wired; repeat 2.45×, byte-identical 4/4) | `yrsa/f16-106-prompt-lookup` @ `ab262f3f81ad9f789606fd3499ea582f00e08583` |
| F16-107 | Combined drafting lookup+MTP (explicit/selectable; neutral vs MTP, dominant vs lookup/AR) | `yrsa/f16-107-combined-drafting` @ `9a81b19c2f9701092f18c9ee856c4c7aa265a98e` |
| F16-108 | Verify-step GEMV batching (LDS-staged FusedSwiGlu; +12.8–20.0% at identical acceptance) | `yrsa/f16-108-verify-batching` @ `8f59b8c869c37d745475c88dd0d900fbe3abb60b` |
| F16-109 | Speculative + graph capture (verify-step buckets; serve hit rate 0.0000 filed — ContinuationAdapter fences, named design gap) | `yrsa/f16-109-spec-graph` @ `0e9a829ec3abd79fce48738edd9f2efe887ec720` |
| F16-110 | Speculative state rollback audit (7 families × 7 state types; fault-injection gate green) | `yrsa/f16-110-rollback-audit` @ `1a3ac52005741843098c6b3614047f23796268c8` |
| F16-111 | Acceptance telemetry in serve (backend × sampling partitions; dashboard + live serve log) | `yrsa/f16-111-acceptance-telemetry` @ `d574cceba6dd5bb3b32102dcc9c7aae90cf955bf` |
| F16-112 | Speculative regression battery (new gemma4.spec_regression; gemma4.target verification-rows root cause proven + fixed) | `yrsa/f16-112-spec-regression` @ `e13c6704d6492b5d5c9c3ba5ef615532ef1f536f` |
| F16-113 | Interim speculation verdict (SPEC_DELTA.md) | docs-only, no commit, nothing pushed |
| F16-114 | This close-out + Aesir banking | docs only (this record); Aesir branch below |

Integration state at close-out start: F16-102…108 were already
integrated into Ugla main @ `b3239bff` (INTEGRATION_2026-12-05_
F16-102-108.md); F16-109…112 (4 code slices) sat past main on
the stacked phase tree — integrated by this slice's Leg 2,
recorded below.

## Phase verdict — acceptance economics at F16 (the vault material)

Every number below traces to its banked source record; nothing
is invented. The governing document is SPEC_DELTA.md (F16-113).

- **Speculation wins at the F16 rung on every class.** E4B F16
  MTP (F16-105): prose 11.68→34.67 tok/s (**2.97×**), code
  18.69→39.27 (**2.10×**), long 7.05→13.66 (**1.94×**);
  acceptance prose/code/long **73.39% / 76.35% / 75.22%**.
- **Prompt-lookup** (F16-106): repetition-heavy text
  21.385→52.429 tok/s (**2.45×**, 161/161 drafts accepted),
  **byte-identical on all 4 rows**; repetition-free rows
  +0.24…+1.87% — no regression.
- **Combined drafting** (F16-107): within ±0.6% of best single
  (MTP) on every class, strictly dominant over lookup-only and
  AR — accepted, not rejected; structural finding: lookup
  copies were already composed inside the MTP path, so there
  was no untapped stacking gain.
- **Batched verify** (F16-108): +12.8% prose / +16.0% code /
  +13.8% long / +19.5% repeat (MTP rows) at identical
  acceptance, outputs byte-identical before/after on all 8
  A/B rows.
- **Draft-length discipline** (F16-103): creative optimal N=2
  (plateau), code monotonic (incumbent cap 15 best), factual
  N=4 (incumbent tied) — the literature's N=3/N=4 default is
  NOT confirmed on this engine; serve default (cap 15 +
  calibrated policy) unchanged, best-or-tied on every class.
- **Depth discipline** (F16-104): the claimed 82%→27–33%
  position-2 collapse is REFUTED (weakest depth-4 cell 62.0%;
  creative acceptance rises with depth); no depth cap made.
- **Control fixture** (26B-A4B Q8_0, F16-101): MTP vs AR prose
  +38.8% / code +140.0% / long +145.7%; pooled acceptance
  463/590 = 78.5%, no deep-position collapse.

### F16-111 telemetry partitions (acceptance is now observable)

Live serve (E4B F16 + MTP Q8_0, 215 ACCEPTANCE lines over 4
classes): partitions hold exactly both ways — drafted 715 =
mtp 693 + lookup 22 = greedy 484 + sampled 231; accepted 304 =
mtp 304 + lookup 0 = greedy 196 + sampled 108. Rates: greedy
0.4050, sampled 0.4675, mtp 0.4387, lookup 0.0000 in serve's
combined drafting (visible now, not blended). In-process test
partitions asserted exact (mtp drafted 152 = greedy 82 +
sampled 70; accepted 53 = 20 + 33).

### F16-112 fidelity state (current, regression-locked)

- AR determinism IDENTICAL on all 4 classes (the F16-105 named
  evidence gap — AR-vs-AR determinism — is now closed).
- Lookup byte-identical to AR on all 4 (real engagement on
  repeat: 24 drafted / 24 accepted).
- Combined == MTP-only on all 4 (F16-107 finding locked).
- MTP byte-identical on prose/long/repeat; **DIVERGES on code
  at token 3** — the pre-existing F16-101-1 near-tie family,
  no new divergence class.
- F16-102 assertion folded into the battery: filed=Q8_0
  resident=Q8_0 PASS.

## The losing class — named with its numbers (gate clause)

**Q8_0 rung, long class (F16-105): AR 32.50 → MTP 10.07 tok/s
= 0.31× — speculation LOSES.** Acceptance 72.44% (163/225), so
the loss is not an acceptance collapse. The F16-105 anomaly
caveat is carried unsoftened: that leg was re-run and its AR
counterpart is anomalously fast against its sibling AR legs'
pattern; the ratio is recorded as measured, not explained
away. It is the only measured speculation loss in the Phase 6
evidence, and it is on the Q8_0 rung, not the F16 rung. The
Q4-era creative-loss precedent does NOT reproduce at F16
(prose is MTP's largest F16-rung gain, 2.97×). One further
noisy leg (Q4_K_M prose AR 6.87 tok/s, anomalously slow) is
excluded from ratios in both directions, per its source.

## Named remainders carried forward (none papered over)

1. **gemma4.target's true defect (F16-112):** the
   verification-rows leg's bitwise assertion was PROVEN false
   by construction (5,764,975/5,767,168 logits differ, max abs
   0.0172, mean KL 1.31852e-07, top-1 22/22 — batched verify
   rounds differently from single-row GEMV) and fixed to the
   test's own KL + top-1 discipline; the test then fails later
   at "greedy MTP differs from AR" on the primes prompt — the
   same code-class MTP near-tie divergence. gemma4.target
   stays in the failure set, failing on the true defect
   instead of the false assertion. The standing judgement call
   (F16-105/SPEC_DELTA §6): whether greedy near-tie divergence
   is an acceptable standing MTP grade or the verify path must
   be made bit-exact is a house decision above this phase.
2. **persistent_deltanet_test** — documented pre-existing
   failure, unchanged through every Phase 6 battery (sole
   speculative-set failure at F16-112: 11/12).
3. **Q8_0-long loss** (above) — re-measure that leg on a quiet
   window before trusting either row in any future Q8_0
   speculation work.
4. **loom kDelegated (F16-110):** rollback for the loom family
   lives inside a closed package embed, unverifiable from this
   tree; filed as a named gap, never counted covered.
5. **AuditLookupIndex not yet wired into the session path
   (F16-110):** the runtime audit check is proven by the
   fault-injection test but is not yet called from the live
   session path.
6. **F16-109 serve graph hit rate 0.0000:** the
   ContinuationAdapter holds executor fences for its whole
   serve lifetime, so every serve forward is graph-ineligible
   (221 counted loud fallbacks, 218 verify); the gate test
   proves capture/replay byte-identical in-process (hit rate
   19/41 = 0.4634). Lifting the fence block is a named design
   gap, not attempted in Phase 6; it applies to F16-054 decode
   graphs equally.
7. **F16-111 lookup partition 0.0000 in serve:** lookup
   engages inside serve's combined drafting but accepted 0 of
   22 drafted in the filed serve leg — now visible in
   telemetry; no fix attempted in Phase 6.
8. **gemma4.artifact** — documented driver-env artifact
   (chat-template sha; skips without the driver env), present
   in every Phase 6 battery, not a code failure.

## Reproducibility pins

- Ugla repo `hrabanazviking/RuneForgeAI-Ugla` (house remote
  `fork` on purpleraider; `origin` = upstream, never pushed).
  Integrated main at phase close-out start: `b3239bff`;
  phase-tree tip: `e13c6704` (F16-112). All branch pins in the
  table above were ls-remote verified at dispatch and by the
  banked records.
- Fixtures: E4B F16 `gemma4-e4b-heretic-housetuned.F16.gguf`
  sha256 `b1945ca2…` + MTP drafter `mtp-gemma-4-E4B-it.Q8_0.
  gguf` sha256 `b6a72311…` (F16-109/111/112 set); 26B-A4B Q8_0
  target sha256 `1f2e89b8…` + resident MTP drafter `6326fb9f…`
  (F16-101…104 pair); prompt set F16-008 sha `54b3e11b…`.
- Bench trees on purpleraider: `~/src/gufo-f16-bench/` —
  mtp102/, draft103/, depth104/, mtp105/, lookup106/,
  combined107/, verify108/, graph109/, rollback110/,
  telemetry111/, regression112/.
- Resident build in force: `aa84aa2e` (F16-045-B), supervisor
  pid 3453405. Aesir main pin: `bf17778e` (build PAUSED
  127/216), untouched by the banking leg below.
