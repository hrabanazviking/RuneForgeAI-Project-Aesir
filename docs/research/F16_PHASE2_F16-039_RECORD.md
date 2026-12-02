# F16-039 RECORD — Semantic API deltas (S1–S15)

**Banked by the keeper, 2026-12-02 ~08:10 EST** (the dispatched
crew's commits + battery were complete on disk; push + record were
finished by the keeper, campaign precedent F16-008 close-out).
Branch `yrsa/f16-039-semantic-deltas` @ **487b3c98**
(keeper ls-remote verified; fork = hrabanazviking/gemma4-gufo-extension).
Base: F16-038 @ 08692b98 (fork remote re-checked unmoved before
push; HEAD descends from it; explicit refspec push). Worktree
~/src/gufo-f16-ext-sem39 on purpleraider; evidence
~/src/gufo-f16-bench/ext-sem39/.

## Commits (7, one delta per commit per the roadmap)

- 032c164 S1+S2 — declare the required TextSchedulingProfile
  (the one BREAKING delta: 0.3.56 rejects a profile-less runner
  at load). New CPU test gemma4.scheduling_profile pins the values.
- 670e45c S13 — JSON number spelling preserved in tool calls and
  history (cherry-pick of upstream 737b34b, clean; carries its
  upstream tests).
- 6f83277 S2 — layered prefill: each prefill step ends at the
  engine chunk (cherry-pick of upstream f0a194f, clean).
- cad345d S11 — cache transfer leases sized from the serving
  slots (cherry-pick of upstream ac84232, clean).
- 303ccd0 NEW+S14 — F16-038's NEW item decided: API 0.3.56 removed
  TextSpeculativeBackend::kLookup; no extension-side code can
  carry lookup on the serve path (core serve driver maps only
  off/dflash2/dspark/mtp) — restoring it is a core change, outside
  this repo; the runner rejection now says so truthfully. S14:
  deprecated draft options not declared by the house extension;
  no change required.
- b96f973 S10+S9 — resource claim declares the restructured
  fields (nested expert_cache, demand_mapped_state_bytes =
  nullopt — the S9 declaration check); admission behaviour
  unchanged.
- 487b3c9 S6+S7 — serving declarations made explicit: S6 widening
  accepted as desired (options are provider-scoped to gemma4);
  S7 extension.json now declares hip: true explicitly;
  hardware_queues left undeclared (modality default).

## Deltas with no commit — stated plainly

- S3 (cache cost estimates drive waits) and S12 (disk cache
  contract): core-side behaviour under unchanged call shapes per
  API_DIFF.md; no house extension code names them.
- S4: no house impact found (API_DIFF.md, verified by grep there).
- S15 (build/registration plumbing): the configure side landed
  in F16-038 (green configure + build against the new plumbing).
- **S5 (component cache = the only continuation contract): no
  dedicated commit.** The session-count hook landed under S11
  and the continuation battery passes on the crossed build
  (gemma4.continuation, ple_continuation, continuation_perturbed
  all Passed in the model-backed run), but no explicit S5
  decision record was written by the crew. OWED: F16-040's
  parity work must state the S5 position explicitly in PARITY.md.
- **S8 (model sources): no commit and no recorded decision.**
  The house extension declares no model sources today; whether
  to adopt or formally ignore the category is OWED to F16-040.

## Battery (keeper-verified from the on-disk logs)

- CPU ctest: 18/18 (gemma4.artifact skipped in the CPU profile).
- GPU ctest: 35/35, exit 0 (model-backed tests skipped in this
  profile, as designed).
- GPU model-backed re-run: 34/35 — target, continuation,
  ple_continuation, ple_rung_load, continuation_perturbed all
  Passed; vision_encoder/vision_session Skipped (as in prior
  slices); sole failure gemma4.artifact — the documented
  pre-existing failure (31B dimensions; the old-API binary fails
  identically, per the F16-038 record). Failure set: no growth.

## Fidelity remainder (named, not papered over)

The roadmap gate also asks for byte-identical greedy output vs
the 0.2.14 build on the control fixture. No dedicated old-vs-new
byte-compare artifact for this slice is on disk; the formal
side-by-side proof is F16-040 (feature-parity proof, PARITY.md)
and is owed there.

Resident supervisor pid 3666125 alive, untouched, verified
before/after by the keeper.
