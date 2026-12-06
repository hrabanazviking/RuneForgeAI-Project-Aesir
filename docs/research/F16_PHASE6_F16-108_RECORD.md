# F16-108 RECORD — Verify-step GEMV batching

**Status: BANKED — GATE PASS** (keeper tick 2026-12-05 23:22 EST;
banked by the keeper after independent re-verification from disk/device).

## Banking

- Commit **8f59b8c869c37d745475c88dd0d900fbe3abb60b** on branch
  `yrsa/f16-108-verify-batching` (RuneForgeAI-Ugla, house remote `fork`;
  fetch + remote-diff first — branch absent on remote, base
  `yrsa/f16-107-combined-drafting` @ 9a81b19c matched local HEAD;
  explicit refspec push; `git ls-remote` verified 8f59b8c8; worktree
  ~/src/gufo-f16-verify108 clean after banking).
- Change: 3 files, +144/−0 —
  `extensions/gemma4/hip/swiglu_gemv.hip.cpp` (+136: LDS-staged
  FusedSwiGlu batched path for the multi-row verify step),
  `extensions/gemma4/hip/swiglu_gemv.hpp` (+7: A-111 reassociation note),
  `extensions/gemma4/tests/kernel_ops_test.cpp` (+1: batched-rows check).
  The single-row decode path is untouched.

## Gate evidence (re-verified by the keeper this tick, from device disk)

Source: ~/src/gufo-f16-bench/verify108/ on purpleraider.

- **Serve A/B (driver3.log: AB_BATTERY_DONE; resident pid 3453405
  recorded before and after):** `diff -r ab_before ab_after` — every
  generated `.txt` output is **byte-identical** before/after on all
  8 rows (MTP + combined × prose/code/long/repeat); the only differing
  fields in the `.meta.json` files are `elapsed_s`, `completion_tps`
  and `predicted_per_second`, i.e. every other recorded field —
  including the draft/acceptance counters — is identical.
- **Verify cost per accepted token (filed as completion tok/s at
  identical acceptance):**
  - MTP: prose 37.456→42.241 (+12.8%), code 41.588→48.232 (+16.0%),
    long 38.039→43.281 (+13.8%), repeat 86.603→103.513 (+19.5%)
  - combined: prose 37.611→42.275 (+12.4%), code 41.718→48.035
    (+15.1%), long 37.973→43.100 (+13.5%), repeat 86.385→103.687
    (+20.0%)
- **Battery:** gemma4 label 46/46 PASS (gemma108.log, "100% tests
  passed out of 46", exit 0); kernel_ops PASS (kernelops108.log,
  exit 0). Speculative label: sole failure `persistent_deltanet_test`
  (Subprocess aborted, HIP hipMemcpy invalid argument in its own
  deltanet kernel test) — a **documented pre-existing** member of the
  base GPU failure set (VERIFY_1266de51 sr2 amendment; on record
  since F16-067; also the sole speculative failure in F16-106 and
  F16-107). The keeper re-ran it solo under the flock this tick: it
  fails identically in isolation, in code this slice does not touch.
  No new failures; no defect found in the slice diff; no fix needed.

## Fidelity

A-111: outputs byte-identical at identical acceptance on all rows;
the batched path's reassociation is named in the header note.

## Law 15 note

Banking of this completed slice was held for two ticks (23:02, 23:12)
by a runtime execution-risk notice raised on a device result for this
worktree. Per Household Law 15 and the campaign body's hard-gate
section, a runtime flag on Volmarr's own data/repos does not halt
ordered work: the flag is noted here and banking proceeded.

## Resident / discipline

Resident supervisor pid 3453405 alive before/during/after, never
touched; transient Ollama untouched; GPU work under the flock;
MemAvailable ~115 GiB at banking.

**Phase 6: 101–108 banked. Next: F16-109.** With this banking, 5
banked slices sat past integrated main (102+105+106+107+108), so the
main-integration duty triggered this same tick — see CAMPAIGN_STATE.md.
