# F16-064 — Decode regression battery — RECORD

**Slice:** F16-064 (Phase 3 close-out battery): lock Phase 3's decode
gains as battery citizens — a depth-curve tg check + F16-063 roofline
check on the pinned E4B F16 fixture, wired into ctest as
`gemma4.decode_regression` (+ host-only `gemma4.decode_regression_logic`).

**Verdict: BANKED GREEN — the red gate was a harness/machine-state
artefact, NOT an engine regression.** Evidence below. The battery's
own baseline was honest; its contention guard was not strong enough
for this shared APU, and that guard is fixed in this slice.

**Banked:** branch `yrsa/f16-064-decode-regression-battery` @
**6ab361f3** on the fork (hrabanazviking/gemma4-gufo-extension;
fetch + remote-diff first — new branch, base = pushed F16-063 head
107eeb9; explicit refspec push; ls-remote verified
6ab361f33e776b6890d68db64bf0dbe8221144d5). Worktree
~/src/gufo-f16-battery64 clean at banking.

## The red gate (2026-12-03, finisher + keeper)

- Battery re-run after the flock-deadlock fix completed
  (`gpu_battery.done` 08:20), but standalone proof3 (08:45) returned
  VERDICT FAIL rc=1: tg d512 8.73 (0.4059×), d2048 8.29 (0.3849×),
  d8192 16.14 (0.7617×) vs baseline ~21.5, while d0 (1.0051×) and
  d24576 (1.0025×) passed and every roofline check passed
  (blended 219.27 GB/s).
- The earlier full ctest run (gpu_battery.log, ~07:50–08:20) failed
  the same test differently: ALL legs uniformly ~0.76× (tg 16.41 /
  16.26 / 16.27 / 16.26 / 15.74, roofline blended 0.83×) with a
  d0-control drift of only 0.91% — the drift guard did not fire.

## Investigation (investigator crew, 2026-12-03 08:55–09:20 EST)

Evidence on purpleraider under `~/src/gufo-f16-bench/battery64/`
(`measure/`, `standalone_proof{,2,3}/`, `inv064/`).

1. **The baseline was measured in a resident-quiet window.**
   `measure/` (06:33, MEASURE=1): tg flat 21.54 / 21.51 / 21.54 /
   21.19 / 20.31 across d0…d24576, d0 control pair drift 0.14%,
   MemAvailable 120,222,404 kB — the resident's 26B child had not
   loaded yet. For this fixture the true unloaded depth curve IS
   essentially flat (E4B F16, sliding-window majority), so a flat
   baseline is correct, not a measurement error.
2. **The "failures" are not depth-shaped across runs.** d512 read
   21.51 (measure), 16.52 (proof1), 13.60 (proof2), 8.73 (proof3);
   d8192 read 21.19, 16.35, 21.23, 16.14; d0 itself read 21.54,
   16.35, 8.55, 21.65 across the same four runs. No depth ordering
   survives run-to-run comparison.
3. **Interleaved-d0 ABBA (investigator, 08:59–09:04, under flock,**
   `inv064/abba.log`): one run, depths 0/512/0/2048/0/8192/0/24576/0.
   The d0 legs — the control, same depth every time — read
   **21.68, 20.30, 10.37, 9.26, 21.61 t/s**. d0 collapsing to
   0.43× mid-run and recovering kills any depth or engine-tree
   explanation by construction.
4. **The swings track the resident's activity in lockstep.** The
   resident serve child (pid 361981, started 08:25, fixed build
   aa84aa2e) was actively generating during the morning runs. Per
   ABBA leg interval, resident CPU-time deltas were ~0–4 s while
   bench legs read 19.5–21.7 t/s, and +35 s / +58 s / +36 s during
   exactly the legs that read 10.37 / 8.36 / 9.26 t/s; when the
   resident went quiet (+1 s), d24576 read 20.36 and the final d0
   read 21.61. On this APU the resident and the bench share one
   GPU + one power budget (PPT at the 70 W cap, edge 72 °C during
   activity). This is the F16-001 caveat made real: resident-idle
   contention was ~0; resident-ACTIVE contention is up to −57%.
5. **F16-063's named remainder is the same phenomenon.** Its plain
   fixture read d0 16.03 vs the F16-047 era's 19.75: 16.0–16.5 t/s
   is the characteristic resident-present/partly-busy rate (proof1
   and the gpu_battery run both sit uniformly at ~16.3), not a
   per-kernel regression — in quiet windows the same f860b8c1-era
   numeric path (binary sha256 324b1e2d…, unchanged all morning)
   reads 21.5–21.7 at every depth, roofline blended ~219 GB/s.

## Harness fix (in this slice's commit)

`tools/decode_regression.py`: the contention guard is now also
ABSOLUTE. The original guard compared only the start/end d0
controls against each other (drift) — a uniformly contended run
passes drift while convicting the engine. Now, if the mean d0
control is itself below 0.97× the baseline d0, the verdict is
withheld as CONTENTION_SUSPECT (exit 2), exactly the F16-010 rig's
"withhold, don't convict" rule applied to the absolute level.
Self-test gained the `uniform-slow-withholds` case (7/7 pass).
`tools/run_decode_regression.sh`: reg_state.txt now also snapshots
the top-CPU processes at run start, so the next contention event
carries its culprit in the evidence file. The baseline JSON is
UNCHANGED — it was re-derived from nothing and tuned to nothing;
the clean re-run below meets it as locked.

## Clean re-run (resident-quiet window, same binary/tree)

Watcher waited for a resident-quiet window (CPU delta 0 s / 45 s,
09:11 EST) and ran the standalone battery (`inv064/clean_run/`):

- contention control d0: 21.67 vs 21.64 t/s, drift 0.14%
- tg d0 21.67 (1.0060×), d512 21.59 (1.0037×), d2048 21.57
  (1.0014×), d8192 21.56 (1.0175×), d24576 20.35 (1.0020×) — all ok
- roofline d0 blended 218.96 GB/s (1.0035×), d2048 blended 219.16
  (1.0026×); all per-kernel floors 1.0007–1.0063× — all ok
- **VERDICT PASS (0 failing checks), rc=0**

ctest legs (build-gpu / build-cpu, battery64):

- `gemma4.decode_regression_logic` — Passed (CPU ctest full label
  run: 19/19 passed, 0 failed; gemma4.artifact skipped as usual).
- `gemma4.decode_regression` via ctest with the model env —
  **Passed, 218.26 s, ctest exit 0** (`inv064/ctest_leg.log`).
- Full GPU suites re-run this tick (`inv064/ctest_nomodel.log`,
  `inv064/ctest_model.log`): **no-model 38/38 passed, exit 0**
  (decode_regression Passed 208.91 s); **model-backed 37/38,
  decode_regression Passed 218.67 s** — the sole failure is
  `gemma4.artifact`, byte-identical pre-existing ("FAIL: 31B
  dimensions", 0.07 s, present in the pre-fix run too; a
  chat-template/tokenization test unrelated to this slice).
  Note for the contention file: the resident serve child exited
  on its own during the model suite (supervisor stayed up,
  untouched), and MemAvailable returned to ~121 GiB — the same
  quiet state the baseline was measured in.

## Rails observed

Resident supervisor pid 3453405 (fixed build aa84aa2e) verified
alive before and after every run; never touched. All heavy GPU
work under `~/src/.gufo-sr-gpu.lock`, one job at a time;
MemAvailable ~76–80 GiB throughout the investigator runs (120 GiB
in the 06:33 baseline window). No Docker, no services, no
hardcoded IPs, README untouched. No execution-risk flag was
raised during this investigator run.
