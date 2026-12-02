# F16-038 — Mechanical API port: house extension → Gufo API 0.3.56

**Slice:** F16-038 (Phase 2, mechanical half of the crossing, per
CROSSING_DECISION.md). **Date:** 2026-12-02.
**Branch:** `yrsa/f16-038-mechanical-port` @ **08692b98**
(fork ls-remote verified: 08692b98485460af03d96c02aa45945808896226).
**Worktree:** `~/src/gufo-f16-ext-port38` on purpleraider.
**Base:** consolidated Phase 1 line `yrsa/f16-031-ple-battery` @
e8e6696a, with the tests-only F16-032 branch @ 5952cc5d folded in
first (clean merge 893ed94, +137 lines, tests only — entry condition
met). **Target core:** `~/src/gufo-dev` @ e4a8857b, API 0.3.56.
Evidence on purpleraider: `~/src/gufo-f16-bench/ext-port38/`
(configure/build/ctest logs). Resident Gufo supervisor pid 3666125
verified alive before and after, never touched; transient Ollama
:11437 untouched.

## Gate verdict: PASS

- Configure against mainline 0.3.56: **green, CPU and HIP** — the
  previous configure-time refusal is reproduced first, then gone:
  before the port, configure died with `extension metadata:
  incompatible API version/revision >= 0.2.14; runtime 0.3.56`
  (GufoExtension.cmake:149); after, `configure exit=0` both presets.
- Build: **green, CPU and HIP** (`build exit=0`, targets
  gemma4_tests + gufo).
- Extension battery, unchanged (no behavioural change):
  - CPU `ctest -L gemma4`: **17/17 passed** (1 skipped —
    gemma4.artifact, model env unset).
  - GPU `ctest -L gemma4` (under the flock, MemAvailable
    120,662,144 kB at start): **34/34, 100% passed**, ctest exit 0
    (skips are the model-backed tests, same pattern as prior
    slices' batteries).
  - GPU model-backed re-run with
    GUFO_GEMMA4_MODEL=<E4B F16 rung>: **33/34 passed** — including
    gemma4.target, continuation, ple_continuation, ple_rung_load,
    kv13_machinery — 2 vision skips (vision model env unset), and
    **1 failure: gemma4.artifact, "FAIL: 31B dimensions"**.
    Proven pre-existing, not a port regression: the old-API
    (0.2.14) build's artifact test binary
    (gufo-f16-bench/ext-place/build-gpu) fails identically with the
    same model and exit 1 — the test expects a 31B artifact.

## Work list executed (the 47 mechanical items of F16-035)

Most of the 47 are additive core-side items (new headers, defaulted
virtuals, new optional fields) that the house extension absorbs by
construction — the full CPU+HIP build against 0.3.56 is the proof.
The items that required house-side changes, all taken from the
upstream port commits 088b5eb / ea358d0 applied to house code:

1. `extension.json`: `api_version` `>= 0.2.14` → `>= 0.3.20`
   (the configure-time refusal itself).
2. `provider.cpp`: removed `draft_policies` from both speculative
   defaults entries (mtp + lookup) — the field no longer exists in
   `TextSpeculativeDefaults` at 0.3.56.
3. `runner.cpp`: the restructured `TextRunnerResourceClaim`
   (S10's shape) — the new prompt-admission fields
   (`prompt_state_bytes_per_token`,
   `prompt_admission_budget_bytes`,
   `prompt_admission_available_bytes`) are now named explicitly as
   unset, matching house behaviour (sessions allocate their whole
   context up front). No admission behaviour decided here.
4. `extension.cmake`: link `ICU::uc` for the chat template
   (upstream ea358d0).
5. `tests/functional/host-harness.patch`: replaced with the
   0.3-era regenerated patch (upstream 088b5eb), so the functional
   harness patch matches the mainline harness it applies to.

Fold-in: merge 893ed94 (F16-032 @ 5952cc5d, tests only).

Not applied, with reason: the port commits' `flake.lock` repin and
README/docs edits. The campaign's build road is the in-tree core
(`~/src/gufo-dev` @ e4a8857b, a fork revision with no upstream
flake.lock entry), and README.md is never overwritten (Household
Law 10). The flake pin still names the 0.2.14-era core — flagged
for whoever next builds the extension standalone via its flake.

U2 resolved: the three small deletion-bearing core headers
(managed_alloc, host_allocations, qwen chat_template) surfaced **no
break** — full CPU+HIP build green.

## Deferred to F16-039 (semantic, NOT implemented here)

- All 15 deltas S1–S15 remain F16-039's work, per the decision.
  In particular **S1 (required TextSchedulingProfile) is not
  implemented**: no scheduling profile was added. The battery's
  Session-level loads pass, but a host load-time rejection of a
  profile-less runner under 0.3.56 remains possible until F16-039
  sets the profile (the port's values at runner.cpp are its
  reference).
- **NEW semantic item found by this slice's build** (not in
  S1–S15): API 0.3.56 removed `TextSpeculativeBackend::kLookup`
  (enum is now kDisabled/kDFlash/kDSpark/kMtp), so the serve-side
  runner can no longer receive lookup speculation through
  `TextRunnerOptions.speculative`. Smallest mechanical means
  applied: `runner.cpp` treats serve-side lookup as unselectable
  (`lookup = false`, commented in code). Bench/prompt drivers take
  the backend as a string and are **unaffected** — lookup
  speculation still works there, and the provider still declares
  the lookup speculative default. Whether/how lookup returns to
  the serve path is a semantic decision for F16-039.
- Cherry-picks named in the decision (prefill-chunk-end fix,
  tool-call number-spelling preservation, cache-lease sizing)
  were **not** taken in this slice: they are behavioural changes,
  and this slice's fidelity rule is no behavioural change. They
  belong with the semantic half / their own slices.

## Banking

Commit 08692b9 on top of merge 893ed94; fetch + remote-diff before
push (remote branch absent — new); explicit-refspec push to the
fork; ls-remote verified 08692b98485460af03d96c02aa45945808896226.
CAMPAIGN_STATE.md not edited by this crew (per brief).
