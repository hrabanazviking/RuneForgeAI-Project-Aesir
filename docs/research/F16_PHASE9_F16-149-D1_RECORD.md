# F16-149-D1 RECORD — Declared tensor-type validation — FIX BANKED, GATE PASS

**Run:** 2026-12-09 21:44–22:0x EST (finisher crew, keeper dispatch
21:42 EST). All verdicts verified from disk/device on purpleraider.
Defect record: F16-149_RECORD.md (gate FAIL, 2026-12-09 18:55 EST).

## The fix (reviewed harshly, accepted as written)

Worktree ~/src/gufo-f16-d1fix, base Ugla main 98097c7c. Commit
**66971df9** on branch `yrsa/f16-149-d1-type-validation`
(4 files, +338): extensions/gemma4/weights.cpp (+159),
extensions/gemma4/tests/type_validation_test.cpp (new),
extensions/gemma4/extension.cmake (+2), extension.json (+1).

`ValidateDeclaredTypes` runs at the top of both
`ModelWeights::Bind` and `DraftWeights::Bind`, before any tensor
binds, and rejects with a named error via two artifact-level
invariants:

1. **Layout check** — GGUF tensors are packed back to back, each
   offset aligned up from the previous tensor's declared extent.
   Any tensor whose declared type implies an extent inconsistent
   with the next tensor's offset (or with the data section's
   remaining bytes, for the last tensor) is rejected, naming the
   tensor, its declared type, and both byte counts.
2. **Rung check** — `general.file_type` fixes the embedding type
   per census rung (F16→F16, Q8_0→Q8_0, Q4_K_M/Q5_K_M/Q6_K→Q6_K,
   ALL_F32→F32). token_embd.weight, output.weight and
   per_layer_token_embd.weight must match it; this catches the
   same-size F16→BF16 redeclaration the layout cannot see. File
   types outside the census table are not second-guessed (the
   layout check still guards them).

The regression test (gemma4.type_validation) covers: legitimate
F16 and Q8_0 rungs bind; the D1 replica (F16 rung, token_embd
redeclared Q8_0) rejected naming tensor + declared type; F16→BF16
rejected naming expected vs actual; a non-embedding tensor
redeclared into another admitted format rejected by the layout
check; a complete Q8_0 tensor set filed as an F16 rung rejected.

## Build + battery (fixed binary sha256 e46e5a31…)

- Targeted build (`gufo` + `gemma4_tests`, nix develop): exit 0.
  (The fix crew's earlier full-tree build failure was an unrelated
  qwen_image_21 target HIP-platform error, pre-existing.)
- gemma4_type_validation_test run directly: **PASS**, exit 0.
- ctest -L gemma4, CPU subset (-LE 'gpu|slow|external-model'):
  **27/27 passed** (~/src/gufo-f16-bench/d1fix/ctest_cpu.log).
- gemma4.memory_regression: **PASSED 91.04 s**, exit 0, solo under
  the flock (ctest_memreg2.log). This closes the one failure in
  the fix crew's full -L gemma4 run (60/61, memory_regression
  timeout at 1500 s): the timeout was a nested-flock deadlock —
  run_memory_regression.sh takes the campaign flock itself, so
  wrapping ctest in an outer flock holder (or running it
  concurrently with F16-153's flock-held thermal load, as at
  20:05) stalls it; solo with the script holding its own flock
  it passes in 91 s. Not a code defect, not caused by this fix.
- Remaining -L gemma4 GPU/slow tests: passed or fixture-skipped
  in the crew's full run (17 skipped = external-model fixtures),
  unchanged by this load-validation-only change.

## Gate re-run — F16-149 injection suite vs the fixed build

Re-ran ~/src/gufo-f16-bench/inject149/run_inject149.sh (copy at
~/src/gufo-f16-bench/d1fix/rerun_inject149.sh, BIN pointed at the
fixed d1fix binary e46e5a31…; manifest:
~/src/gufo-f16-bench/d1fix/manifest149_rerun.log) under the GPU
flock, 2026-12-09 21:45:31–21:46:09 EST. Base artifact re-created
from the original model and re-verified sha256 b1945ca2… before
the run; the original model file re-verified unchanged after.
**All six cases rejected loudly at load, rc=1, zero tokens
served:**

- **trunc** — REJECTED: `Failed to open GGUF: Tensor extent or
  alignment is invalid: token_embd.weight`
- **type** — REJECTED (was SERVED before the fix):
  `Failed to create Gemma 4 model: tensor token_embd.weight has
  declared type Q8_0 implying 713031680 bytes, but the next
  tensor per_layer_token_embd.weight begins 1342177280 bytes
  after it in the file layout: the declared tensor type does not
  match the artifact's tensor layout (F16-149-D1)` — process
  exited rc=1 in ~2 s, probe never answered, zero tokens served.
- **ple** — REJECTED: `gemma4 per_layer_token_embd.weight is
  missing`
- **census** — REJECTED: `attention.sliding_window_pattern must
  describe every layer`
- **scalar_dim0** — REJECTED: `Invalid GGUF tensor shape or
  unsupported storage type: rope_freqs.weight`
- **scalar_nan** — REJECTED: `missing or invalid GGUF float
  gemma4.rope.freq_base`

## Banking

- Fetch + remote-diff against `fork` before commit: fork/main
  still 98097c7c, diff = exactly the four fix files.
- Pushed with explicit refspec
  `git push fork HEAD:refs/heads/yrsa/f16-149-d1-type-validation`.
- ls-remote verify: `refs/heads/yrsa/f16-149-d1-type-validation`
  = **66971df918e1462e8a166e310381e082cc8987cc** = local HEAD.
  fork/main unchanged at 98097c7c (integration into main is the
  keeper's main-integration duty, not this slice's).
- Resident supervisor pid 3453405 alive and untouched before,
  during and after; GPU flock free at close; MemAvailable
  ~115 GiB restored; transient Ollama untouched. The recreated
  base.gguf copy was removed after the run (case files were
  auto-deleted by the suite, as in the original run).

**Verdict: DEFECT F16-149-D1 FIXED and banked. F16-149's gate
now passes 6/6 — F16-149 banks as GATE PASS.**
