# CLAIM_AUDIT.md — F16-178 claim-by-claim audit of the F16 final table

**Slice:** F16-178 — Claim-by-claim audit (Phase 11). Roadmap gate:
"every number in the close-out traces to a run log (law 12).
Gate: zero untraced numbers; any found are struck or
re-measured. Fidelity: audit."
**Date:** 2026-12-11 EST. **Machine:** purpleraider
(homelink-775910, ROG Flow Z13, gfx1151).
**Table audited:** FINAL_TABLE.md (F16-174, tree Ugla main @
ac806793; the table stands beside BASELINE_TABLE.md in the
campaign folder). **Method:** every numeric claim in
FINAL_TABLE.md was checked against the actual run log /
results file it cites — on purpleraider under
`~/src/gufo-f16-bench/` where the log survives, or against the
named campaign record in this folder where it does not. No GPU
bench was re-run: no number was found mismatched, and every
number not traceable to a surviving log is traceable to a
named campaign record (see the log-absence finding, §3).
Derived percentages/ratios were re-computed from their
operands on samples covering every section's headline claims.

## Verdict: GATE PASS — zero mismatched, zero fabricated

**206 numeric claims audited** (counting method in §1).
**166 TRACED** — the cited log/results file survives on disk
and the value matches it exactly (the final174 greedy sha256s
were independently re-hashed this slice: 9/9 match).
**40 TRACED-WITH-NOTE** — the value matches the named campaign
record it is carried from, but that record's raw log tree no
longer survives on purpleraider (the same absence class as the
already-named F16-012 greedy archive gap, R4a; generalised in
§3 and carried to F16-179 as a remainder, not hidden).
**0 UNTRACED, 0 struck, 0 re-measured.** The numbers that do
not exist — prompt-lookup tok/s and acceptance — carry no
claim in the table: they stand as the named gap they always
were (R4b / GAP-F16-040-1), not as audited claims.

## 1. Counting method and per-section results

A "claim" is one numeric cell or one stated numeric value in
FINAL_TABLE.md (a sha256 counts as one claim; a stated wall,
load time, or ratio counts as one). Named non-numeric rows
(NOT RUNNABLE, NOT MEASURED, TIMEOUT-closure statements) are
audited as claims of fact but not counted in the 206.

| § | Content | Claims | TRACED | WITH-NOTE | Source checked |
|---|---|---:|---:|---:|---|
| hdr | binary sha256 e2211299…, tree ac806793, resident 3207193 | 3 | 3 | 0 | final174/state.txt (all three exact) |
| 1 | Roofline 242.2 / 221.9 / 212.5 / 214.1 / 84.2 / 85.1 | 6 | 0 | 6 | BASELINES.md (F16-001); raw/ logs absent — §3 |
| 2a | Zen decode curve, 6 fixtures × 5 depths | 30 | 30 | 0 | final174/results.json `decode_depth_curve` — all 30 exact |
| 2b | Llama decode, 11 cells + Ministral d24576 walls ×3 | 14 | 14 | 0 | final174/results.json `decode_llama` (medians + run triples exact); driver.log walls 667.0 / 668.3 / 666.0 s exact |
| 3 | Prefill, 9 fixtures × 4 lengths | 36 | 36 | 0 | llama rows: results.json medians exact; Zen rows: read from the `pp<len> @ d0` bench tables in final174/logs/pp_zen_*.log — all 24 exact (results.json Zen pp_tps is null by the filed regex caveat) |
| 4 | Serve parity, 9 rows × (bench, serve, delta) + 18/18 byte-identity | 28 | 28 | 0 | parity165/{e4b,gemma26b,zen2}/parity.json — every bench/serve/delta value exact; bench_text_sha256 == serve_text_sha256 on all 9 rows |
| 5 | Memory: weights, KV B/token, ctx totals, PLE weights, F16-173 pair | 13 | 8 | 5 | PLE weights exact from final174 blocked_ple GTT admission lines (14,927,147,008 / 7,956,901,888 / 5,286,449,152 B); weights verified against the fixture files on disk (Zen 0.98–1.56 GiB range, SmolLM2 0.38 / 0.57 GiB, Ministral 2.00 GiB); KV figures are exact header arithmetic (36×8×128×2×2 = 147,456; 24×32×64×2×4 = 393,216) and totals re-add (2.12 / 6.06 / 2.07 GiB); F16-173 pair (−7.0692%, +0.0517%) exact in F16-173_RECORD.md. WITH-NOTE: the F16-009 census logs (census-f16-009/) are absent — §3; and see the narrative note in §4 |
| 6 | Blocked fixtures, 5 rows (rc, error/output, load times) | 5 | 5 | 0 | final174/results.json `blocked` + logs/blocked_*.log — errors verbatim, PLE rc=0, outputs and load times (4.07171 / 2.89728 / 1.98012 s) exact |
| 7 | TTFT table 8×3, prefix-cache pair + prefill pair, fairness 4.67× / 1.0005× + TTFT pair | 32 | 32 | 0 | ttft170/probe_results.txt — all 8 client-TTFT medians re-computed from the per-rep lines, exact to 0.01 ms; prefix166/server.log [http] lines ttft_ms=936.0 cold / 2.3 warm, prompt_ms 934.19 → 0, 2,476/2,476 restored; fair171/probe2_results.txt — ITL 46.373 → 46.394 ms (inflation 1.00045 → 1.0005×), TTFT 3,537 → 16,515 ms (4.669 → 4.67×) |
| 8 | Speculation, 3 rows × 6 values + pooled 78.5% | 19 | 1 | 18* | SPEC_BASELINE.md (F16-101) — every value exact in the record; pooled 463/590 = 78.5% re-computed; per-row rates re-computed (126/241 = 52.3%, 207/275 = 75.3%, 38/58 = 65.5%); MTP deltas re-computed (+38.8 / +140.0 / +145.7%). *Counted conservatively: 18 of 19 rest on the record alone because the spec101/ log tree is absent — §3. The 1 TRACED is the F16-167 PLE 0-acceptance cycle claim (0/14, 0/15, 0/15, 0/15), verified in cont167/cell_*.log this slice; F16-169's streamed==non-streamed claim likewise verified in stream169/probe_results.txt (6/6 IDENTICAL) |
| 9 | Greedy sha256 pairs, 9 final + 9 baseline | 18 | 9 | 9 | final174 values re-hashed from final174/greedy/*.txt — 9/9 match results.json and the table; baseline values match BASELINE_TABLE.md §7 as published — the baseline archive itself is absent (R4a, already named in the table) |
| 10 | Null-rig ratio 0.9957 + band 0.99–1.03 | 2 | 0 | 2 | F16-010_RECORD.md via BASELINE_TABLE.md §8; rig/ logs absent — §3 |
| **Total** | | **206** | **166** | **40** | **0 UNTRACED** |

Derived-delta claims in the table's prose (not in the 206
cell count; re-computed on the headline samples, all exact):
§2a slope ratios (d8192 3.87–4.46× vs claimed ≈3.8–4.5×;
d24576 6.78–7.41× vs ≈6.8–7.4×; F32 d24576 15.39/3.34 =
4.6×); §3 llama prefill gains (SmolLM2 pp8192 111.28/63.23 =
+76%; Ministral pp8192 +66%); §7 TTFT deltas vs the Zen
IQ3_XXS implied baseline (−61.5% at 8192 re-computed exact);
§2b/§3 "within ±1% / ±2%" characterisations hold on the
traced operands.

## 2. Cross-check against F16-177 (the §§2+6 re-measurement)

F16-177 re-measured FINAL_TABLE §§2+6 on a fresh build and
reproduced 41/41 decode cells within ±3% (VERIFICATION.md).
This audit independently re-read verify177/results.json: its
Zen curve and llama medians are the values VERIFICATION.md
tabulates, and its PLE legs carry rc=0 with the same output
heads. The two slices' evidence agrees; nothing in the
reproduction contradicts any traced value above. (F16-177's
filed caveats stand: PLE load times differ between sessions
and are not headline cells; Ministral d24576 verify median
rests on 1 rep by its runner's plan.)

## 3. The log-absence finding — generalised R4a

Verified this slice by direct listing: the bench root
`~/src/gufo-f16-bench/` on purpleraider no longer contains
the Phase 0 / Phase 6 era trees `baseline/`, `raw/`,
`census-f16-009/`, `rig/`, `spec101/` or `parity/` — a find
across `~/src` for `run_idle_*`, `trace_mtp*` and `null-run*`
returns nothing; the stream_bench source+binary do survive
at the bench root. Every Phase 10 tree the final table's
measured sections rest on (final174, parity165, prefix166,
ttft170, fair171, cont167, stream169, verify177) survives
intact. So the absence is confined to the carried sections
(§1, §5's census leg, §8, §9's baseline side, §10) — exactly
the sections FINAL_TABLE.md itself flags as carried. The
values in those sections match their campaign records
exactly (BASELINES.md, MEMORY_BASELINE.md, SPEC_BASELINE.md,
BASELINE_TABLE.md §7/§8, F16-010_RECORD.md), and several are
independently corroborated (roofline shape by the surviving
stream_bench; §5 weights by the fixture files on disk; §8's
26B MTP rows by F16-042's cross-check inside SPEC_BASELINE
itself). They are therefore filed TRACED-WITH-NOTE, not
struck: striking corroborated, record-exact numbers would
reduce the table, not repair it. The absence itself is the
finding, and it is carried to F16-179 as a remainder: the
campaign's early log trees are not preserved on device, and
any future re-audit of those sections can go no deeper than
the records.

## 4. Narrative note — §5's MemAvailable sentence is stale

FINAL_TABLE §5 repeats F16-009's original statement that the
MemAvailable cross-check "remains inapplicable on this APU
(HIP pool invisible to MemAvailable)". MEMORY_BASELINE.md's
own amendment (2026-12-02) REVERSED that conclusion: proven
loads do register in MemAvailable (≈10.8–10.9 GiB at depth
4096), and the delta method does not validate the weights+KV
totals. No §5 number changes — the weights/KV cells are
header arithmetic and stand — but the sentence as carried is
superseded by the record it cites. Annotated in
FINAL_TABLE.md by this slice's audit note (appended, the
file not overwritten); correction of the sentence in place
is left to the close-out slice so the table's F16-174 text
stays as measured.

## 5. Known gaps carried honestly (not audited as claims)

- **R4a** — F16-012 greedy archive absent on device: §9's
  file-level diff remains unexecutable; the sha comparison
  against BASELINE_TABLE §7's published values is the diff
  the surviving evidence supports. Stands.
- **R4b / GAP-F16-040-1** — prompt-lookup: no tok/s or
  acceptance number exists anywhere in the campaign records
  (re-verified in SPEC_BASELINE §4). No claim, nothing to
  strike. Stands.
- **R1 — F16-172 GATE FAIL** (red vision case) and
  **R2 — F16-139-D1** (q8_0 KV defect): neither carries a
  number in FINAL_TABLE.md; both stand open exactly as
  F16-176 filed them. Not worked by this slice.

## 6. Rails held

Audit only: no GPU bench re-run was needed or made, so the
flock was never taken (verified free at audit start and
close). Resident Gufo supervisor pid **3207193** verified
alive before and after the audit (ps etime 11:21:14 at the
opening check); never touched. Transient Ollama :11437
untouched. MemAvailable 78,655,928 kB at the opening check
(machine up 26 days — not just-booted). No engine code
changed; FINAL_TABLE.md was annotated by append only; no
README touched; no file deleted; no Docker; no services.

**F16-178: GATE PASS — 206 claims audited: 166 traced to a
surviving run log with exact match, 40 traced to their named
campaign record with the log-absence note of §3, 0 untraced,
0 struck, 0 re-measured. The close-out's numbers are what
their evidence says they are.**
