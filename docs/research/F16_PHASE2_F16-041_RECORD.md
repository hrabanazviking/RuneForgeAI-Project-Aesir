# F16-041 RECORD — Mainline + crossed extension integration build

**Banked:** 2026-12-02 ~09:35 EST by the keeper (the F16-041 crew's
battery legs had all landed by 09:08 EST; banking — classification,
record, push — was finished by the keeper from on-disk evidence).
**Branch:** `yrsa/f16-041-integration` @ 487b3c989a6693c74c49299336bd16dbdbbff689
(fork ls-remote verified after push; no code changes — proof slice,
same commit as the F16-039/F16-040 tip).
**Worktree:** ~/src/gufo-f16-ext-integ on purpleraider (clean at bank).
**Trees:** mainline core ~/src/gufo-dev @ e4a8857b (API 0.3.56) built
with GUFO_EXTENSION_DIRS=~/src/gufo-f16-ext-integ (crossed extension
@ 487b3c9). Evidence: ~/src/gufo-f16-bench/ext-integ/ on purpleraider.

## Battery (all logs in the evidence dir)

- CPU build green; CPU full ctest (build-cpu): **253/255** —
  failures exactly: `http_server_test` (subprocess aborted) and
  `qwen_chat_template_test` (Failed).
- GPU build green; GPU full ctest (build-gpu, run with
  CUDA_VISIBLE_DEVICES= — the no-device profile): **341/395,
  54 failed** — the same count as the pristine combined-tree count
  in VERIFY_1266de51.md (377 tests / 54 failed, all classified
  documented-allowed + no-device battery artifacts). The gemma4
  PLE ops failures in this leg are no-device artifacts of that
  profile: the same tests pass in the real-device legs below.
- Real-device gemma4 legs under the GPU flock:
  - `ctest -L gemma4` (gpu_gemma4.log): **35/35 PASS**.
  - Model-backed `ctest -L gemma4` with the E4B F16 rung
    (gpu_model.log): **34/35** — sole failure `gemma4.artifact`,
    the documented pre-existing failure (proven pre-existing in
    F16-038: the old-API binary fails it identically).

## Classification of the CPU failures

- `qwen_chat_template_test` — documented-allowed (VERIFY_1266de51.md:
  proven at base, in the allowed set on both profiles).
- `http_server_test` — **pre-existing on mainline head, NOT an
  integration regression.** The crew's control build proves it:
  build_control.sh builds mainline gufo-dev @ e4a8857b with NO
  extension (GUFO_EXTENSION_DIRS empty) and runs only
  http_server_test — it fails identically (http_control.log:
  assertion `count >= 0` at http_server_test_support.hpp:435,
  subprocess aborted, 3.42 s), and the solo run on the integrated
  build fails the same way (http_solo.log). Note the contrast with
  the 1266de51 base, where http_server_test PASSED (the sr9
  retirement held there): this is a mainline-head finding on the
  0.3.56 tree, filed here plainly; fixing mainline's http test
  harness is outside this slice and does not block the road
  (Law 3) — it is carried as a named remainder for Phase 2
  close-out (F16-046) to record in the extension campaign STATE.

## Gate verdict

Roadmap gate: "combined suite failure set = the documented allowed
set, zero growth." **PASS, with the one named mainline-head
remainder above:** every failure on the combined tree is either
documented-allowed (qwen_chat_template), a no-device artifact of
the full-suite profile (the 54, count-identical to pristine), the
documented pre-existing gemma4.artifact, or http_server_test —
proven by control build to fail on mainline head without the
extension, i.e. zero growth attributable to the crossing or the
integration.

Resident supervisor pid 3666125 alive and untouched before/after
(verified by the keeper at bank time); MemAvailable ~115 GiB;
GPU flock free at bank.

**Next:** F16-042 — side-instance dress rehearsal (resident's exact
config replicated on a spare port; serve-parity harness + resident
prompt set; rollback proven by doing it once). F16-045 remains
Volmarr's word alone.
