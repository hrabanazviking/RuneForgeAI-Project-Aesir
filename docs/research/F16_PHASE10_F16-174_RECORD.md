# F16-174 — Final baseline table — RECORD

**Worker:** F16-174 assembly crew (keeper-dispatched
2026-12-11 01:42 EST). **Date:** 2026-12-11 EST.
**Venue:** purpleraider (homelink-775910) — evidence read
only; **no GPU benches were re-run by this slice**.
**Tree:** Ugla main @ `ac80679384066534e8f5b13881eddf94d0321031`.
**Deliverable:** `FINAL_TABLE.md` in this folder, cell-for-cell
comparable with `BASELINE_TABLE.md` (F16-012).

## What was assembled

The F16-174 bench session itself completed 2026-12-11 01:30
EST (`~/src/gufo-f16-bench/final174/`: results.json,
driver.log ending `BASELINE_RUN_DONE all`, state.txt
SESSION_DONE, logs/, greedy/ ×9, run_final.py, run_all.sh).
This slice read that evidence in full from disk/device,
extracted the Zen prefill cells from the run logs (the
results.json Zen prefill entries carry `pp_tps: null` — the
runner's regex missed the final tree's `pp<len> @ d0` table
format; the log bench tables carry the values, cited per
cell), diffed the greedy archives (below), carried the
categories final174 did not run (serve parity → F16-165,
TTFT → F16-170 + F16-166, speculation → SPEC_BASELINE /
SPEC_DELTA / F16-167 / F16-169, memory + roofline →
F16-009 / F16-001), and wrote the table.

## Headline deltas vs F16-012

1. **Zen decode depth slope transformed:** d8192 quant rungs
   9.7–10.0 → 37.7–44.6 t/s (≈3.8–4.5×); d24576 3.7 →
   25.0–27.6 t/s (≈6.8–7.4×); F32 d24576 3.34 → 15.39 (4.6×).
   d0 essentially flat (IQ1_S 69.23 → 71.04).
2. **PLE gate gone:** all three housetuned E4B rungs
   (F16 / Q8_0 / Q4_K_M) load and generate on the final
   tree (rc=0; outputs ` Paris.` / ` Paris.` /
   ` Paris. The capital of Italy is Rome`) — LOAD-BLOCKED
   at baseline.
3. **Ministral d24576 TIMEOUT closed:** baseline cell was
   unreachable within 900 s; final tree completes 3/3 reps,
   median **10.50 t/s** (≈667 s wall each).
4. **Llama-family prefill up at length:** SmolLM2 IQ2_M
   pp8192 +76%, Ministral pp8192 +66%; Zen prefill flat
   (±2%); SmolLM2/Ministral decode flat at comparable depths.
5. **Still blocked, verbatim:** stories260K F16 and
   synth512 F32 reproduce their exact F16-012 load errors.

## Greedy fidelity diff — verdict

All 9 final174 greedy sha256s DIFFER from the sha256s
published in BASELINE_TABLE.md §7 (full pairs in
FINAL_TABLE.md §9; final174 values independently re-hashed
this tick and match results.json). The prescribed
file-level diff could **not** be executed:
`~/src/gufo-f16-bench/baseline/` does not exist on
purpleraider at this tick (ls verified; the bench root has
no `baseline` entry) — the F16-012 archive's recovery is a
named gap. The final174 greedy files hold the full merged
stdout+stderr of each prompt invocation (run_final.py
writes `p.stdout + [stderr] + p.stderr`); visible generation
text was inspected per fixture and is coherent.

## Caveats filed, not hidden

- results.json `bin` labels (`gufo-f16-p0@d575e02`,
  `gufo-f16-verify@1266de51`) are stale F16-012 template
  strings: run_final.py sets P0 = VERIFY =
  `~/src/gufo-f16-integ173/build-gpu/gufo` for every leg,
  and state.txt pins that binary's sha256
  `e22112996d37161f20de825e072ca898fbf25d7e1ed1af2aea7405cc7825470e`
  @ main ac806793. The numbers are final-tree numbers.
- Prompt-lookup speculation has no numbers anywhere in the
  campaign records — named gap (FINAL_TABLE.md §8).
- F16-172 remains GATE FAIL on the red vision case alone,
  awaiting the bisect per the 2026-12-10 22:54 EST ruling.
  Not worked by this slice; does not block the table.
- The final174 runner scripts (run_final.py, run_all.sh)
  are **not banked on any branch** — they exist only in
  `~/src/gufo-f16-bench/final174/` on purpleraider. No
  branch is invented in this record.

## Rails held

Resident supervisor pid **3207193** verified alive before
this assembly (keeper, 01:43 EST), in the session state.txt
(before/after both 3207193), and again at this record's
close (see banking entry in CAMPAIGN_STATE.md); never
touched. No GPU work was run by this slice, so the flock
was never taken; it was free at close, MemAvailable
~120,599,484 kB, machine up 26 d 5 h. Transient Ollama
:11437 untouched. No code changed; no git work done (the
table lives in the campaign folder, as F16-012's did); no
Docker; no services; no README changes; no pictures touched.

**F16-174 complete: FINAL_TABLE.md assembled from the
completed final174 bench evidence, gate PASS with the two
named gaps of FINAL_TABLE.md §9/§8 stated in place.**
