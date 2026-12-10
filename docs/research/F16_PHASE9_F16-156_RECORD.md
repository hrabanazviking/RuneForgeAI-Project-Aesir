# F16-156 RECORD — Error-message quality pass

**Verdict: GATE PASS — BANKED** (finisher crew, 2026-12-10 ~01:55 EST;
the prior crew was interrupted by a cron execution timeout before
banking, its uncommitted work reviewed from disk, accepted, completed,
and banked by this finisher — no sound work discarded).

**Banked:** branch `yrsa/f16-156-error-surface` @
**b3cd61a409816f80017cb362f57c89c9edd9d007** on RuneForgeAI-Ugla
(house remote `fork` in ~/src/gufo-dev family; ls-remote verified;
base 66971df9 = F16-149-D1; Ugla main untouched @ 98097c7c).
Commit: 5 files, +457/−57. Fetch + remote-diff before push (remote
main unmoved, no f16-156 branch existed); explicit refspec push;
never the archived gemma4-gufo-extension repo; no force-push.

## What changed

- `extensions/gemma4/config.cpp` — every admission refusal now names
  cause + size: architecture (actual value), zero dimensions (all
  five values), per-layer array length/entry (index + value), FFN /
  expert per-layer width disagreement (layer + both widths),
  sliding-window-pattern length, key/value head-dim mismatch (all
  four dims), head-dim multiple-of-64 (the dim), RoPE span and bases,
  sliding window, GQA ratio (layer + both head counts; also fixes a
  latent div-by-zero: a 0 KV-head entry is now refused by the sized
  message instead of reaching `% 0`), shared-KV overflow, expert
  routing counts, negative softcap, sliding/global mix, PLE width
  overflow (both factors + product), and all draft-vs-target
  mismatches (both sides sized).
- `extensions/gemma4/weights.cpp` — binding refusals sized: missing
  tensor now carries its expected shape [cols, rows, experts];
  unsupported format lists the admitted formats + block + column
  count; placement overrun names end byte + section size; truncation
  names needed bytes + file offset; non-finite scalar names NaN vs
  infinite; rope_freqs names entry index/count/value; token_embd
  vocab bound names the read value; sliding-layer attn_v names the
  required width; draft vocab mismatch names both vocabularies.
- `extensions/gemma4/engine.cpp` — load/session refusals sized:
  model options (both values), requested context vs native length,
  min-draft-tokens (both values, both draft paths), prompt vs
  session context, Evaluate/EvaluateAll/spec-cycle/batch context-full
  (counts on both sides), batch token/session counts, batch width vs
  kSplitRows, image placement (offset, rows, prompt size, row limit).
- `extensions/gemma4/tests/config_test.cpp` — new `CheckErrorSurface()`
  (wired into main): 21 triggers asserted against the sized fragment
  of the emitted message — 18 config triggers + 3 binding triggers
  (missing tensor with expected shape, shape mismatch both sides,
  unsupported format with admitted list).
- `docs/internal/ERROR_SURFACE.md` (new, sha256 b42e171c…) — the
  gate document: trigger → message pairs for the whole F16 surface
  (admission, PLE, shape/binding, GTT budget, session/context), each
  row's coverage named (config test / gtt test / probe156 /
  enumerated), plus an explicit out-of-scope section (snapshot
  state-file refusals carry cause but no size — left for a later
  slice, stated plainly, not silently widened).

## Evidence (purpleraider, ~/src/gufo-f16-bench/err156/)

- Build: `build_finish.log` — build_exit=0 (targets gufo,
  gemma4_tests, gemma4_config_test, gemma4_gtt_budget_test).
- Battery: `ctest_finish.log` — ctest -L gemma4, 61 tests:
  **54 Passed, 3 Failed, 4 Skipped**. Failures are exactly the
  documented pre-existing set from the F16-144 record:
  gemma4.artifact, gemma4.target, gemma4.kv_q8_recheck (the
  F16-139-D1 q8_0 KV defect citizen — with the model env set it ran
  and failed on its known defect instead of skipping). **No new
  failure attributable to F16-156.** gemma4.config (carrying
  CheckErrorSurface) Passed 1.43 s; gemma4.gtt_budget Passed.
- Neighbours: `ctest_finish2.log` — decode/prefill/memory regression
  + logic legs + continuation_perturbed: **7/7 Passed** (405.94 s;
  continuation_perturbed Passed outright this run, improving on the
  prior crew's by-design skip).
- Live probe: `probe156.log` (probe_exit=0) — the rewritten load
  refusal fired verbatim on the real E4B F16 rung: *"requested
  context 999999999 exceeds the model's native context length
  131072"*; the over-context prompt (3,001 tokens vs 1,024 context)
  was refused at the serve surface with the host's sized admission
  message. Both refusals name cause and size.
- All runs under the GPU flock (finish.log: FLOCK_HELD
  2026-12-10T01:26:02-05:00); no CONTENTION_SUSPECT withholding —
  no verdict was withheld this slice.

## Discipline

- Resident Gufo supervisor pid **3453405 alive before and after**
  (etime 6d23h26m → 6d23h53m), never touched.
- GPU flock free at close; MemAvailable ~115 GiB at start
  (120,971,292 kB), ~115 GiB restored at close (121,321,120 kB
  final check). Machine up 25 days — no just-booted concern.
- Phase 9: 145–156 banked. Next: F16-157. Main-integration: only
  f16-149-d1 + f16-156 code slices past integrated main 98097c7c —
  below the 5-slice threshold, no integration due. F16-045 gate
  unchanged (Volmarr's alone).
