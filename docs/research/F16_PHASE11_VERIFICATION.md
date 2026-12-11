# VERIFICATION.md — F16-177 independent verification of the F16 final table

**Slice:** F16-177 — Independent verification crew (Phase 11 opener).
Roadmap gate: "VERIFICATION.md — every headline number reproduced
within its tolerance or the discrepancy is the headline. Fidelity:
independent re-grade."
**Date:** 2026-12-11 EST. **Machine:** purpleraider
(homelink-775910, ROG Flow Z13, gfx1151).
**Tree verified:** Ugla main @
`d63d162267194843de603a67a4672ad7f43fc75c` — that is the F16-174
final tree `ac806793` plus exactly one step-0 merge (the F16-176
Phase 10 close-out STATE.md doc, `0c3f4c04`); no engine code differs
from the tree FINAL_TABLE.md was measured on.
**Independence:** fresh worktree `~/src/gufo-f16-verify177`
(branch `yrsa/f16-177-verify`), fresh build, fresh bench session
(`~/src/gufo-f16-bench/verify177/` on purpleraider: `results.json`,
`bench_driver.log`, `bench_state.txt`, `state.txt`, `logs/`).
The crew that built the campaign's claims did not run this session.

## Verdict: GATE PASS — every headline cell reproduced

All **41 headline decode cells** of FINAL_TABLE.md §2 re-measured
and reproduced within the campaign's ±3% contention band
(F16-010 rig discipline; the serve-parity gate's ±5% is looser
still). Worst cell: Zen IQ1_S d8192, −2.13%. The categorical
headline — the PLE gate is gone — reproduced exactly: all three
housetuned E4B rungs load and generate, rc=0, with output heads
byte-identical to FINAL_TABLE.md §6. The Ministral d24576 TIMEOUT
closure reproduced exactly: **10.50 t/s** (see the rep-count note
in §4). The step-0 fidelity battery (`ctest -L gemma4`, 65 tests)
failed on exactly the documented allowed three. **No discrepancy
is the headline this slice; the caveats that do exist are filed
in §4, in the open.**

## 1. Method and pins

- **Build (fresh, in the verify worktree):** configure_exit=0,
  build_exit=1 — classified in §3. Bench binary:
  `~/src/gufo-f16-verify177/build-gpu/gufo`, sha256
  `b8db25f8af6af3909c9c557b7fcf697200467e8527aea14e4eabeb5cb746f762`
  (`verify177/state.txt`, second block). The bench runner
  (`run_bench.py`, read from disk) points every leg at this binary
  and re-issues the final174 invocations: Zen depth curves via
  `--depth-curve` (tg128, reps 3; F32 reps 1), llama decode via
  `-p 512 -n 128 -d <depth>` median-of-3, PLE probes via
  `prompt -p "The capital of France is" --raw -t 0 -n 8`.
- **Bench session:** under the GPU flock, 2026-12-11
  04:38:42–05:12:54 EST; `bench_driver.log` ends
  `VERIFY177_RUN_DONE all`, every leg rc=0; `bench_state.txt`:
  bench_exit=0, BENCH_DONE, resident_before_ok / resident_after_ok.
- **Resident:** supervisor pid **3207193** verified alive before
  and after every leg (bench_state.txt, battery0_state.txt, and
  again at this record's close, etime 09:11:08, systemd
  gufo-resident.service MainPID 3207193); never touched.
  MemAvailable ~120,369,812 kB at close; machine up 26 d 11 h;
  flock free at close. Transient Ollama :11437 untouched.
- **Tolerance:** ±3% — the F16-010 contention-rig control-drift
  band the campaign's own verdicts use. A cell outside ±3% would
  have been filed as the headline discrepancy.

## 2. Headline-cell comparison — FINAL_TABLE.md §2 vs verify177

Values are tg128 t/s. FINAL = FINAL_TABLE.md (F16-174 session,
binary e2211299… @ ac806793); VERIFY = verify177 `results.json`
(fresh binary b8db25f8… @ d63d1622, doc-only delta).

### 2a. Zen 4B family — depth curve (FINAL_TABLE §2a)

| Fixture | Depth | FINAL | VERIFY | Δ |
|---|---|---:|---:|---:|
| Zen IQ1_S | d0 | 71.04 | 70.62 | −0.59% |
| Zen IQ1_S | d512 | 63.03 | 62.72 | −0.49% |
| Zen IQ1_S | d2048 | 57.83 | 57.46 | −0.64% |
| Zen IQ1_S | d8192 | 44.63 | 43.68 | −2.13% |
| Zen IQ1_S | d24576 | 27.56 | 27.44 | −0.44% |
| Zen IQ2_S (file) | d0 | 52.68 | 52.00 | −1.29% |
| Zen IQ2_S (file) | d512 | 50.49 | 50.21 | −0.55% |
| Zen IQ2_S (file) | d2048 | 46.80 | 46.54 | −0.56% |
| Zen IQ2_S (file) | d8192 | 37.72 | 37.57 | −0.40% |
| Zen IQ2_S (file) | d24576 | 25.02 | 24.95 | −0.28% |
| Zen IQ2_XS | d0 | 53.75 | 53.56 | −0.35% |
| Zen IQ2_XS | d512 | 51.89 | 51.85 | −0.08% |
| Zen IQ2_XS | d2048 | 47.99 | 47.88 | −0.23% |
| Zen IQ2_XS | d8192 | 38.45 | 38.51 | +0.16% |
| Zen IQ2_XS | d24576 | 25.28 | 25.24 | −0.16% |
| Zen IQ2_M (file) | d0 | 51.67 | 51.84 | +0.33% |
| Zen IQ2_M (file) | d512 | 49.82 | 50.00 | +0.36% |
| Zen IQ2_M (file) | d2048 | 46.60 | 46.89 | +0.62% |
| Zen IQ2_M (file) | d8192 | 38.01 | 38.06 | +0.13% |
| Zen IQ2_M (file) | d24576 | 25.14 | 25.18 | +0.16% |
| Zen IQ3_XXS (control) | d0 | 50.97 | 51.19 | +0.43% |
| Zen IQ3_XXS (control) | d512 | 49.31 | 49.74 | +0.87% |
| Zen IQ3_XXS (control) | d2048 | 46.42 | 46.77 | +0.75% |
| Zen IQ3_XXS (control) | d8192 | 37.82 | 37.91 | +0.24% |
| Zen IQ3_XXS (control) | d24576 | 25.17 | 25.17 | +0.00% |
| Zen F32 (oracle) | d0 | 21.18 | 21.28 | +0.47% |
| Zen F32 (oracle) | d512 | 21.03 | 21.07 | +0.19% |
| Zen F32 (oracle) | d2048 | 20.59 | 20.62 | +0.15% |
| Zen F32 (oracle) | d8192 | 18.99 | 19.01 | +0.11% |
| Zen F32 (oracle) | d24576 | 15.39 | 15.42 | +0.19% |

**30/30 cells within ±3%.** The campaign's headline claim — the
transformed depth slope (d8192 ≈3.8–4.5× and d24576 ≈6.8–7.4×
over the F16-012 baseline) — stands on the reproduced numbers:
the verify d8192/d24576 cells sit within 2.2% of the final
table's, so the slope ratios move by less than the band.

### 2b. Llama-family decode (FINAL_TABLE §2b, median of 3)

| Fixture | Depth | FINAL | VERIFY | Δ |
|---|---|---:|---:|---:|
| SmolLM2 IQ2_M | d0 | 91.57 | 91.54 | −0.03% |
| SmolLM2 IQ2_M | d512 | 79.35 | 79.86 | +0.64% |
| SmolLM2 IQ2_M | d2048 | 58.67 | 58.67 | +0.00% |
| SmolLM2 IQ1_S | d0 | 106.24 | 106.95 | +0.67% |
| SmolLM2 IQ1_S | d512 | 91.51 | 90.17 | −1.46% |
| SmolLM2 IQ1_S | d2048 | 64.29 | 64.22 | −0.11% |
| Ministral-3-3B Q4_K_M | d0 | 54.17 | 53.95 | −0.41% |
| Ministral-3-3B Q4_K_M | d512 | 49.60 | 49.37 | −0.46% |
| Ministral-3-3B Q4_K_M | d2048 | 39.47 | 39.51 | +0.10% |
| Ministral-3-3B Q4_K_M | d8192 | 22.43 | 22.38 | −0.22% |
| Ministral-3-3B Q4_K_M | d24576 | 10.50 | 10.50 | +0.00% |

**11/11 cells within ±3%** (SmolLM2 d8192/d24576 remain
NOT RUNNABLE — native ctx 8192 — exactly as FINAL_TABLE §2b
names them; the verify runner's plan carries the same depths
list). Ministral d24576: the verify value is a single
repetition by runner design (`run_bench.py` plan nrep=1;
final174 ran 3 reps [10.49, 10.50, 10.50]) — the median value
and the wall class reproduce exactly (verify wall 666.7 s vs
final174 ≈667 s per rep), and the cell's claim — the baseline
TIMEOUT is closed — is fully re-proven by that one completed
rep. Filed here so the rep-count difference is on record, not
discovered later.

## 3. Fidelity re-grade + battery classification

**PLE legs (FINAL_TABLE §6) — reproduced exactly.** All three
housetuned E4B rungs load through the gemma4 extension path and
generate, rc=0 (`verify177/logs/blocked_ple_*.log`):

| Rung | FINAL output | VERIFY output_head | Weights (GTT admission line) |
|---|---|---|---|
| F16 | ` Paris.` | ` Paris.` | 14,927,147,008 B — matches FINAL_TABLE §5 |
| Q8_0 | ` Paris.` | ` Paris.` | (log-cited in results.json) |
| Q4_K_M | ` Paris. The capital of Italy is Rome` | ` Paris. The capital of Italy is Rome` | 5,286,449,152 B — matches FINAL_TABLE §5 |

Output heads are byte-identical strings to the final table's
on all three rungs. The baseline state (all three LOAD-BLOCKED)
is categorical history; the final claim is categorical and it
reproduces categorically.

**Step-0 battery (fidelity battery of this slice):**
`ctest -L gemma4` on the step-0 merged main @ d63d1622
(integrate-main build, binary sha256 af149af4…;
`verify177/ctest_gemma4_step0.log` + `battery0_state.txt`,
ctest_exit=8, resident before/after ok): **62/65 passed,
2 skipped (gemma4.vision_encoder, gemma4.vision_session),
3 failed — exactly the F16-159 documented allowed three:**
gemma4.artifact, gemma4.target, gemma4.kv_q8_recheck
(the last is the standing F16-139-D1 acceptance witness).
`gemma4.memory_regression` PASSED outright (88.47 s) in this
run: the battery script exports `RESIDENT_PID=3207193`, so the
F16-173 Set E stale-pid artifact does not fire — consistent
with its filed root cause (the test tooling's stale default
pid 3453405 at memory_churn.py:24), and the test was not
modified by this slice. Failure set: **zero growth, zero new
failures** vs F16-173's classification of the same tree family.

**Build classification:** the fresh verify177 build's
build_exit=1 is exactly the documented two-unbuildable-targets
pattern, verified from `verify177/build.log`: the only FAILED
targets are `qwen_image_21_weight_upload_test` and
`inference_backend_gpu_test`, both failing on the HIP
platform-define class (`Must define exactly one of
__HIP_PLATFORM_AMD__ or __HIP_PLATFORM_NVIDIA__`) — the
VERIFY_1266de51 Set B / F16-173 Set B pre-existing class. The
`gufo` binary itself built and ran every leg (sha256
b8db25f8… above). Not a defect; not new.

## 4. Caveats and scope — filed plainly, none papered over

1. **PLE model-load times differ; they are not headline cells.**
   Verify load times (F16 0.99 s, Q8_0 2.77 s, Q4_K_M 0.64 s)
   are lower than final174's (4.07 / 2.90 / 1.98 s). FINAL_TABLE
   §6's cells are the rc, the output, and the load outcome —
   all reproduced; load time appears there as narrative, and
   this verification does not grade it. The difference is
   recorded here so it is not discovered later as a silent
   mismatch; no cause is asserted.
2. **No greedy archive was produced by verify177**, so the
   F16-012 file-level greedy diff remains unexecutable — the
   same named gap as FINAL_TABLE §9 / F16-176 remainder R4(a)
   (the F16-012 archive directory is absent on purpleraider).
   This slice's fidelity evidence is instead: the PLE output
   heads byte-identical (§3), the step-0 battery's byte-level
   citizens (continuation, determinism-class and robustness
   regressions all Passed inside the 62), and the reproduced
   decode medians. The gap is carried, not closed by assertion.
3. **Scope of the re-run:** FINAL_TABLE §§2+6 (the measured
   headline cells) + the gemma4 battery. The carried sections —
   §1 roofline, §4 serve parity (F16-165), §5 memory (F16-009),
   §7 TTFT (F16-170/166), §8 speculation (SPEC_BASELINE/DELTA) —
   were not re-measured by this slice; they stand on their own
   records, and auditing them cell-by-cell against logs is
   F16-178's chartered work, not this slice's.
4. **Ministral d24576 rep count** (1 vs 3) — see §2b. The value
   and the TIMEOUT-closure claim reproduce; the median rests on
   one rep in this session by the runner's filed plan.

## 5. Rails held

Independent re-measurement only: no engine code changed by
this slice; the only repo change is this gate document banked
on `yrsa/f16-177-verify` (see F16-177_RECORD.md). Resident
supervisor pid 3207193 liveness-checked only, never touched;
transient Ollama :11437 untouched; one GPU job at a time under
the flock; no Docker; no services; no README changes; no
pictures or data files touched. F16-172 remains gate-failed
and carried open (F16-176 R1) — not worked by this slice.

**F16-177: GATE PASS — VERIFICATION.md stands: 41/41 headline
decode cells reproduced within ±3% (worst −2.13%), the PLE
categorical headline reproduced byte-identically on all three
rungs, the Ministral d24576 closure reproduced at 10.50 t/s,
and the step-0 battery's failure set is exactly the documented
allowed three. Caveats §4 stand as filed.**
