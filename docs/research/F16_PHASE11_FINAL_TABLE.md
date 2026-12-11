# FINAL_TABLE.md — F16-174 final baseline table, F16 final tree

**Slice:** F16-174 (Phase 10). **Tree:** Ugla main @
`ac80679384066534e8f5b13881eddf94d0321031` (ls-remote verified by
the keeper this tick). **Machine:** purpleraider (ROG Flow Z13,
gfx1151, 128 GB unified). **Date:** 2026-12-11 EST.
**Template:** BASELINE_TABLE.md (F16-012) — this table is
cell-for-cell comparable with it, section by section.

Every cell is traceable to a run log (path + run id in the
footnotes). Cells measured by earlier Phase 10 slices under this
same protocol are carried in and cited to their records; cells
that cannot be measured are named rows stating why — there are
no empty or estimated cells.

**Protocol stack:** same as F16-012 — F16-004 depth-stated
protocol, fixtures + sha256 pins per FIXTURES.md, runs serialized
under `flock ~/src/.gufo-sr-gpu.lock`, resident Gufo supervisor
pid **3207193** verified alive before and after the F16-174
session (`~/src/gufo-f16-bench/final174/state.txt` on
purpleraider: resident_before/after both 3207193; SESSION_DONE;
driver.log ends `BASELINE_RUN_DONE all`).

**Binaries — read this before citing any number:** the session
`state.txt` pins the binary actually run:
`~/src/gufo-f16-integ173/build-gpu/gufo` @ main ac806793,
sha256 `e22112996d37161f20de825e072ca898fbf25d7e1ed1af2aea7405cc7825470e`.
The runner (`final174/run_final.py`, read from disk) sets
`P0 = VERIFY = ` that integ173 binary for **every** leg. The
`bin` labels inside `final174/results.json`
(`gufo-f16-p0@d575e02`, `gufo-f16-verify@1266de51`) are stale
template strings inherited from the F16-012 runner and do **not**
describe the binary that produced these numbers — the numbers
below are final-tree numbers, per run_final.py + state.txt.

## 1. Roofline (carried, F16-001 — not re-run by F16-174)

| Stream | GB/s | Source |
|---|---:|---|
| READ (pure read) | **242.2** | BASELINES.md; `~/src/gufo-f16-bench/raw/run_idle_{1,2,3}.txt` |
| WRITE | 221.9 | BASELINES.md |
| COPY (bytes moved) | 212.5 | BASELINES.md |
| TRIAD | 214.1 | BASELINES.md |
| hipMemcpy pinned H2D / D2H | 84.2 / 85.1 | BASELINES.md |

Campaign denominators unchanged: pure-read ceiling **242.2 GB/s**;
sustained mixed roofline **≈213 GB/s**. (No final174 roofline leg
exists in results.json — carried exactly as F16-012 carried it.)

## 2. Decode by depth — tg128, warm, raw synthetic token ids

Depths are the F16-004 protocol depths. Values are t/s (bench mean
for the qwen3 driver; median of 3 single invocations for the
llama driver). Source for all §2 cells unless carried:
`~/src/gufo-f16-bench/final174/results.json` + the per-run logs
under `~/src/gufo-f16-bench/final174/logs/`.

### 2a. Zen 4B family (qwen3 driver, `--depth-curve -r 3`; F32 `-r 1`)

| Fixture | d0 | d512 | d2048 | d8192 | d24576 | Source |
|---|---|---|---|---|---|---|
| Zen IQ1_S | 71.04 | 63.03 | 57.83 | 44.63 | 27.56 | F16-174 run `curve_zen_iq1_s`; log `final174/logs/curve_zen_iq1_s.log` |
| Zen IQ2_S (file) | 52.68 | 50.49 | 46.80 | 37.72 | 25.02 | F16-174 run `curve_zen_iq2_s`; log `final174/logs/curve_zen_iq2_s.log` |
| Zen IQ2_XS | 53.75 | 51.89 | 47.99 | 38.45 | 25.28 | F16-174 run `curve_zen_iq2_xs`; log `final174/logs/curve_zen_iq2_xs.log` |
| Zen IQ2_M (file) | 51.67 | 49.82 | 46.60 | 38.01 | 25.14 | F16-174 run `curve_zen_iq2_m`; log `final174/logs/curve_zen_iq2_m.log` |
| Zen IQ3_XXS (control) | 50.97 | 49.31 | 46.42 | 37.82 | 25.17 | F16-174 run `curve_zen_iq3_xxs`; log `final174/logs/curve_zen_iq3_xxs.log` |
| Zen F32 (oracle, -r 1) | 21.18 | 21.03 | 20.59 | 18.99 | 15.39 | F16-174 run `curve_zen_f32`; log `final174/logs/curve_zen_f32.log` |

K12 note (unchanged from F16-012): the file named IQ2_S contains
zero IQ2_S tensors (IQ2_XS ×176 + IQ3_S ×40) and the file named
IQ2_M contains zero IQ2_M tensors (IQ2_S ×176 + IQ3_S ×40) — rows
name files, not filename-claimed types. The final174 prefill logs
confirm the same labelling on this tree (the `pp_zen_iq2_s_*`
logs print model `Zen 4b IQ2_XS mixed`; the `pp_zen_iq2_m_*`
logs print `Zen 4b IQ2_S mixed`).

**Delta vs F16-012 §2a (the campaign's headline):** at d0 the
quant rungs are essentially flat (52–56 → 51–54 t/s; IQ1_S
69.23 → 71.04, +2.6%). The depth slope is transformed: at
d8192 the quant rungs go 9.7–10.0 → 37.7–44.6 t/s
(**≈3.8–4.5×**), and at d24576 they go 3.7 → 25.0–27.6 t/s
(**≈6.8–7.4×**). F32 at d24576 goes 3.34 → 15.39 t/s (4.6×).
Deep-depth decode is no longer quant-independent-flat on this
tree — the Phase 3/4 attention work is what the slope shows.

### 2b. Llama-family decode (final binary, tg128, median of 3)

Construction: bench prompt stream, `-p 512 -n 128 -d <depth>`,
warm per-process (load excluded from tg). SmolLM2 native ctx is
8192, so d8192/d24576 are not runnable configurations for it —
named here, not omitted: **SmolLM2 d8192 / d24576 — NOT RUNNABLE
(native ctx 8192; depth + tg128 would exceed the model context)**.
The final174 runner's depth list for both SmolLM2 rungs was
[0, 512, 2048] for exactly this reason (run_final.py, read from
disk).

| Fixture | d0 | d512 | d2048 | d8192 | d24576 | Source |
|---|---|---|---|---|---|---|
| SmolLM2 IQ2_M (primary) | 91.57 | 79.35 | 58.67 | NOT RUNNABLE (ctx, above) | NOT RUNNABLE (ctx, above) | F16-174 runs `dec_smol_iq2_m_d*`; logs `final174/logs/dec_smol_iq2_m_d*_r*.log` |
| SmolLM2 IQ1_S (variant) | 106.24 | 91.51 | 64.29 | NOT RUNNABLE (ctx, above) | NOT RUNNABLE (ctx, above) | F16-174 runs `dec_smol_iq1_s_d*`; logs `final174/logs/dec_smol_iq1_s_d*_r*.log` |
| Ministral-3-3B Q4_K_M | 54.17 | 49.60 | 39.47 | 22.43 | **10.50** | F16-174 runs `dec_ministral_q4km_d*`; logs `final174/logs/dec_ministral_q4km_d*_r*.log` |

**Ministral d24576 — TIMEOUT cell CLOSED:** where F16-012
recorded TIMEOUT (a single invocation exceeded the 900 s harness
cap inside depth pre-fill), the final tree completes all three
repetitions: tg128 runs [10.49, 10.50, 10.50], median **10.50
t/s**, each invocation wall ≈667 s (driver.log
`dec_ministral_q4km_d24576_r0..r2`, walls 667.0 / 668.3 /
666.0 s). The cell is now a measured number, not a limit.

**Delta vs F16-012 §2b:** SmolLM2 rows are within ±1% of
baseline at every comparable depth (91.21→91.57, 79.51→79.35,
59.22→58.67; 106.51→106.24, 91.49→91.51, 64.62→64.29) — no
regression, no gain claimed. Ministral is flat at d0–d8192
(54.03→54.17, 49.54→49.60, 39.51→39.47, 22.66→22.43) and gains
the d24576 cell outright (above).

## 3. Prefill by length — pp t/s, d0, warm (F16-174 runs)

Construction: bench prompt stream, `-n 1`. Qwen3-driver rows are
the bench mean of `-r 3` (F32: `-r 1`); llama-driver rows are the
median of 3 single invocations. Logs:
`~/src/gufo-f16-bench/final174/logs/pp_<fixture>_<len>*.log`.

**results.json caveat:** the Zen (qwen3-driver) prefill entries
in final174/results.json carry `pp_tps: null` — the runner's
regex did not match the final tree's `pp512 @ d0` table format.
The Zen cells below are therefore read **directly from the run
logs' bench tables** (the `pp<len> @ d0` row of each named log),
which is the same evidence F16-012's cells rest on. The llama
rows come from results.json medians as designed.

| Fixture | pp512 | pp2048 | pp4096 | pp8192 |
|---|---:|---:|---:|---:|
| Zen IQ1_S | 1271.20 | 1651.43 | 1348.21 | 963.29 |
| Zen IQ2_S (file) | 1292.14 | 1689.58 | 1387.18 | 980.69 |
| Zen IQ2_XS | 1253.58 | 1651.41 | 1352.89 | 971.50 |
| Zen IQ2_M (file) | 1289.59 | 1696.35 | 1378.40 | 982.46 |
| Zen IQ3_XXS (control) | 1265.70 | 1680.61 | 1376.56 | 970.79 |
| Zen F32 (oracle, -r 1) | 246.32 | 245.58 | 235.14 | 221.01 |
| SmolLM2 IQ2_M | 247.14 | 242.44 | 182.19 | 111.28 |
| SmolLM2 IQ1_S | 249.21 | 242.15 | 182.40 | 111.00 |
| Ministral-3-3B Q4_K_M | 126.80 | 123.18 | 110.80 | 84.38 |

**Delta vs F16-012 §3:** Zen prefill is flat within ±2% at
every cell (e.g. IQ1_S 1246.11→1271.20, 1663.74→1651.43,
1349.55→1348.21, 953.99→963.29) — the shape (peak at pp2048,
then decline) is unchanged. The llama-family rows improved
materially at long lengths: SmolLM2 IQ2_M pp8192 63.23→111.28
(**+76%**), pp4096 104.11→182.19 (+75%), pp2048 175.53→242.44
(+38%), pp512 221.19→247.14 (+12%); Ministral pp8192
50.89→84.38 (**+66%**), pp4096 83.07→110.80 (+33%), pp2048
107.97→123.18 (+14%), pp512 120.10→126.80 (+6%). The
llama-family rows still decline monotonically and remain
~6–9× slower than the qwen3 rows at pp8192.

## 4. Serve parity (carried, F16-165 — final174 ran no parity leg)

F16-012 carried F16-008 here; F16-174 carries F16-165, the
serve-vs-bench parity re-run on the integrated tree (Ugla main
@ a57dd3c0, the F16-008 harness unmodified, chat-templated,
greedy, seed 42, warm). Byte-identity: **18/18 rows identical**
across all runs. Full tables: F16-165_RECORD.md.

E4B F16 (the F16 tree's own fixture; LOAD-BLOCKED at baseline):

| Prompt | Depth | Gen | Bench tg | Serve tg | Delta | Bytes |
|---|---|---|---|---|---|---|
| prose | 61 | 256 | 21.55 | 21.43 | −0.56% | IDENTICAL |
| code | 49 | 256 | 21.50 | 21.44 | −0.28% | IDENTICAL |
| long | 3 473 | 128 | 21.26 | 21.32 | +0.28% | IDENTICAL |

Gemma-4-26B-A4B Q8_0 (the F16-008 control fixture):

| Prompt | Depth | Gen | Bench tg | Serve tg | Delta | Bytes |
|---|---|---|---|---|---|---|
| prose | 61 | 256 | 40.98 | 40.86 | −0.29% | IDENTICAL |
| code | 49 | 256 | 41.15 | 40.72 | −1.04% | IDENTICAL |
| long | 3 473 | 45 (EOS) | 39.46 | 39.56 | +0.25% | IDENTICAL |

Zen control fixture (prescribed re-run; F16-165_RECORD.md):

| Prompt | Depth | Gen | Bench tg | Serve tg | Delta | Bytes |
|---|---|---|---|---|---|---|
| prose | 62 | 256 | 52.63 | 52.30 | −0.63% | IDENTICAL |
| code | 49 | 256 | 50.05 | 51.06 | +2.02% | IDENTICAL |
| long | 3 531 | 128 | 43.23 | 44.74 | +3.49% | IDENTICAL |

Named remainder (from F16-165, carried honestly): the Zen
long row's first run measured +5.44% and was NAMED
(F16-165-R1, bench-side measurement variance; serve side
stable to 0.13%); the prescribed re-run above measured
+3.49% with zero named rows. The harmful direction (serve
materially slower) appears on no row of any fixture.
Delta vs F16-012 §4: the 26B control rows are within ~1.5 t/s
of the F16-008 values at matched depths (42.29→40.98 bench
prose) and remain byte-identical; the E4B F16 fixture has no
baseline parity row at all — it was load-blocked then (§6).

## 5. Memory (carried, F16-009 + FIXTURES weights; PLE weights new from final174 logs)

Weights = GGUF file bytes (FIXTURES.md pins). KV B/token is
exact header arithmetic with trace-evidenced dtype (F16-009
method). Model geometry did not change across the campaign, so
the F16-009 rows carry unchanged:

| Fixture | Weights | KV B/token | Weights+KV @ ctx 4096 | @ ctx 32768 |
|---|---:|---:|---:|---:|
| Zen 4B (all rungs, same geometry) | 0.98–1.56 GiB by rung | 147 456 (F16 KV) | IQ3_XXS: 2.12 GiB | IQ3_XXS: 6.06 GiB |
| SmolLM2 (both rungs) | 0.38 / 0.57 GiB | 393 216 (F32 KV — a finding in itself) | IQ2_M: 2.07 GiB | n/a (native ctx 8192) |
| Ministral-3-3B Q4_K_M | 2.00 GiB | NOT MEASURED — mistral3-driver KV dtype not trace-evidenced in F16-009; weights only, named here rather than estimated (unchanged from F16-012) | — | — |
| Zen F32 oracle | 14.99 GiB | NOT MEASURED in F16-009 (oracle, not a bench fixture); weights only (unchanged from F16-012) | — | — |
| PLE ladder (housetuned E4B) — NEW, loadable now | F16: 14,927,147,008 B · Q8_0: 7,956,901,888 B · Q4_K_M: 5,286,449,152 B | not re-derived by F16-174 — named row: weights are exact from the final174 PLE logs' GTT admission lines (`final174/logs/blocked_ple_*.log`); no KV B/token cell is invented | — | — |

Source: MEMORY_BASELINE.md (F16-009) for the carried rows.
Corroboration on the final tree: F16-173's battery leg of
gemma4.memory_regression showed every memory leg healthy
(used memory change −7.0692%, serve GTT growth +0.0517% —
F16-173_RECORD.md); its only FAIL line was the documented
stale-resident-pid artifact (Set E there), not a memory
number. The MemAvailable cross-check remains inapplicable on
this APU (HIP pool invisible to MemAvailable) — stated in
F16-009, not papered over.

## 6. Blocked fixtures — named rows, exact outcomes (F16-174 re-probes)

F16-012 §6 had five blocked rows. The final174 re-probes
(`final174/results.json` `blocked` section; logs
`final174/logs/blocked_*.log`; driver.log walls) close three
of them and reproduce two exactly:

| Fixture | F16-012 status | F16-174 outcome (exact) |
|---|---|---|
| stories260K F16 | LOAD FAIL | **Still LOAD FAIL** — rc=1, wall 0.1 s, `Error: unsupported model architecture for prompt` (log `final174/logs/blocked_stories260k_f16.log`) — reproduced verbatim |
| synth512 F32 | LOAD FAIL | **Still LOAD FAIL** — rc=1, wall 0.1 s, `llama: tokenizer refused this file: llama tokenizer: unsupported tokenizer.ggml.model 'llama' (gpt2 only)` (log `final174/logs/blocked_synth512_f32.log`) — reproduced verbatim |
| PLE ladder F16 (housetuned E4B) | LOAD-BLOCKED (PLE gate) | **UNBLOCKED — loads and generates**, rc=0, wall 4.4 s, model load 4.07171 s; output ` Paris.` (log `final174/logs/blocked_ple_f16.log`) |
| PLE ladder Q8_0 (housetuned E4B) | LOAD-BLOCKED (PLE gate) | **UNBLOCKED — loads and generates**, rc=0, wall 3.1 s, model load 2.89728 s; output ` Paris.` (log `final174/logs/blocked_ple_q8_0.log`) |
| PLE ladder Q4_K_M (housetuned E4B) | LOAD-BLOCKED (PLE gate) | **UNBLOCKED — loads and generates**, rc=0, wall 2.3 s, model load 1.98012 s; output ` Paris. The capital of Italy is Rome` (log `final174/logs/blocked_ple_q4_k_m.log`) |

The PLE gate whose removal was Phase 1's target (F16-017) is
gone on the final tree: all three rungs load through the
gemma4 extension path with GTT admission logged, and answer
the probe prompt. stories260K and synth512 remain blocked
with byte-identical errors to baseline — no regression, no
claim of a fix.

## 7. TTFT (carried, F16-170 + F16-166 — final174 ran no TTFT leg)

F16-012 had no TTFT section (the baseline table predates the
serve-TTFT protocol); this section is the final table's
counterpart, carried from the Phase 10 records exactly as
F16-012 carried its earlier-slice cells. E4B F16 fixture,
side serve instance, streamed, median of 3 (F16-170_RECORD.md;
in-tree `docs/internal/TTFT_DELTA.md`):

| Target tok | Admitted tok | Client TTFT median (ms) | Effective prefill (tok/s) |
|---:|---:|---:|---:|
| 512 | 516 | 211.83 | 2,447 |
| 1024 | 1,034 | 367.34 | 2,819 |
| 2048 | 2,056 | 765.15 | 2,691 |
| 4096 | 4,100 | 1,553.09 | 2,642 |
| 8192 | 8,202 | 3,233.82 | 2,538 |
| 16384 | 16,392 | 7,053.60 | 2,325 |
| 24576 | 24,582 | 11,448.94 | 2,148 |
| 32768 | 32,772 | 16,416.54 | 1,997 |

No length got slower vs the baseline implied TTFT
(−37.5% to −61.5% vs the Zen IQ3_XXS control at the four
matched lengths; F16-170_RECORD.md). Prefix-cache TTFT
(F16-166, E4B F16, exact repeat of a 2,476-token prompt):
**936.0 ms cold → 2.3 ms warm** (prefill 934.19 ms → 0 ms,
2,476/2,476 tokens restored from RAM, byte-identical
responses). Multi-tenant caveat (F16-171): under a
concurrent 32k-deep stream, short-stream TTFT inflates
**4.67×** at admission (3,537 → 16,515 ms median) while
per-token ITL inflation is 1.0005× — the serve serializes
sessions; filed in F16-171_RECORD.md, not hidden here.

## 8. Speculation (carried, SPEC_BASELINE.md / SPEC_DELTA.md — final174 ran no speculation leg)

F16-012 had no speculation section; the final table's
counterpart is carried from the campaign's filed speculation
records. Reference fixture: the resident-class Gemma-4-26B
MTP stack (SPEC_BASELINE.md, F16-101-era protocol):

| Row | Depth | Gen | AR decode t/s | MTP decode t/s | MTP Δ | Draft proposed/accepted | Accept rate |
|---|---|---|---|---|---|---|---|
| prose | 61 | 256 | 41.00 | 56.89 | +38.8% | 241 / 126 | 52.3% |
| code | 49 | 256 | 40.96 | 98.29 | +140.0% | 275 / 207 | 75.3% |
| long | 3,473 | 45 (EOS) | 39.87 | 97.96 | +145.7% | 58 / 38 | 65.5% |

Pooled acceptance by position (same record): 590 proposed /
463 accepted = **78.5%**, no acceptance collapse with
position. Phase 6 close (SPEC_DELTA.md): the same MTP rows
stand at phase end (prose +38.8%, code +140.0%, long
+145.7% class values carried in that delta); prompt-lookup
has **no tok/s or acceptance number to report** — named gap
in SPEC_BASELINE.md, carried here as a named gap, not
filled. Final-tree fidelity of speculation itself:
F16-169 — streamed == non-streamed byte-identically at all
3 depths × {spec off, MTP on}; F16-167 — continuation
byte-identical across {PLE, non-PLE} × {spec on, off}, with
the named remainder that the **PLE (E4B) drafter accepts 0
drafts** in its spec-on cells (cycles 0/14, 0/15, 0/15,
0/15 — the E4B drafter class filed there; the 26B drafter
accepts normally). Named, not smoothed over.

## 9. Greedy outputs archive — fidelity diff vs F16-012

Prompt `The capital of France is`, raw, greedy `-t 0`, seed
42, `-n 128` — one file per loadable fixture under
`~/src/gufo-f16-bench/final174/greedy/` on purpleraider,
sha256 per file in `final174/results.json` (`greedy`
section), independently re-hashed by this slice (match).

**Fidelity verdict: DIFFERING on all 9 fixtures by sha256 —
and the file-level diff F16-012's gate prescribes could not
be run, because the F16-012 archive directory no longer
exists on purpleraider.** Verified this tick:
`~/src/gufo-f16-bench/baseline/` returns "No such file or
directory" and the bench root listing contains no `baseline`
entry. The comparison below is therefore final174 sha256 vs
the sha256 **published in BASELINE_TABLE.md §7** — every
pair differs. That is the honest verdict: no fixture's
archived output is byte-identical to its F16-012 archive.
(The final174 greedy files contain the full merged
stdout+stderr of the prompt invocation — load lines and
dispatch JSON included — as written by run_final.py; the
visible generation text of each file was inspected by this
slice and is coherent per fixture, e.g. Ministral
`The capital of France is Paris. The capital of the United
States is Washington, D.C. …`. A token-level diff against
F16-012's archive awaits that archive's recovery — named
gap, not papered over.)

| Fixture | File (under `final174/greedy/`) | F16-174 sha256 | F16-012 sha256 (BASELINE_TABLE §7) | Diff |
|---|---|---|---|---|
| Zen IQ1_S | `zen_iq1_s.txt` | `213575b063d6004463dfbb0fdf9f8a971770ddbb70df6d047da2e47bfaa0894f` | `ec72afb048804e7cf444f548dc9ca457bc77636229efa92791ec6dd407f61070` | DIFFERING |
| Zen IQ2_S (file) | `zen_iq2_s.txt` | `de9a15525c461b27764c53241e5082b3805acf2dcf65796cd90b499eb78772fc` | `174e5b341cb937480f376c591903ca1f035bebdd00f819a6f74d0ce7af6be2b7` | DIFFERING |
| Zen IQ2_XS | `zen_iq2_xs.txt` | `76f25a4505101ffe5764a82aac0d0b38eed0c2d60c9b58985d0ea58e97f55654` | `7e850455d5d3a0bf10505889efda7f9bcff2ace1e693045eb591451f56cce10c` | DIFFERING |
| Zen IQ2_M (file) | `zen_iq2_m.txt` | `97a5f43e2bba1454d55f612096d1692b1da524a26472ff0f59976dfee14c3d72` | `4f8463272dff19a466623e9d8d40b3f741f12b21cec9590789012ff5cf844803` | DIFFERING |
| Zen IQ3_XXS | `zen_iq3_xxs.txt` | `237d2abee7892550807ca23a46474f16c9de09d83cb80670db5bbfd26a370932` | `27bef3a66e5249e9fcca27cfa4f7a0100ed4808b157a8b6cd1391b712d7f3467` | DIFFERING |
| Zen F32 | `zen_f32.txt` | `43ecc89bcd6e0235745261772028fe4ac8eedeacbd27c814a73789d571a6ec69` | `22a8e33f5212026f2ac4d3c56f15323658230b6012e8f7421eb6a496a7ebf36f` | DIFFERING |
| SmolLM2 IQ2_M | `smol_iq2_m.txt` | `0773870f27eba9a65fa532a2fbcd91aa52c42f9129ab12f19f76d86b4f631042` | `e02d3f814bd2a8cc67fa20113e3b43c3a90df168a40bf3581dc84d4cc407b6e3` | DIFFERING |
| SmolLM2 IQ1_S | `smol_iq1_s.txt` | `1fb0be1374b9fc609fca9180e9f21fa6a5a98aa675611cfa9d42e7fec7a44704` | `055733ac1c3d64dd159d5f0f28166ece878ff8a4c7673703c8f8a269829d1f6c` | DIFFERING |
| Ministral Q4_K_M | `ministral_q4km.txt` | `1eed9fe7257a42bbed2b1d06a6715a3de7f333259a05494b42ede8d6534234ff` | `b9e8f6ff406155c6ffeeafaa02f51ab76dfb566d7549e50a28b79e584d0c0347` | DIFFERING |

## 10. Contention control

Every F16-174 number above comes from the session serialized
under the house flock, one GPU job at a time, resident pid
3207193 verified before/after (session `state.txt`). Session
walls (driver.log): curves 00:09–00:20 EST, llama decode to
01:03, prefill to 01:29, greedy + blocked probes to 01:30,
`BASELINE_RUN_DONE all`. At this slice's close the flock was
free with no holder and MemAvailable was 120,599,484 kB
(keeper-verified). The F16-010 null rig (headline ratio
0.9957, band 0.99–1.03) remains the method's proof, carried
from F16-012 §8 unchanged.

## Gate verdict: F16-174 PASS — with two named gaps

Roadmap gate: "FINAL_TABLE.md beside BASELINE_TABLE.md,
cell-for-cell comparable. Fidelity: archived outputs diffed
vs F16-012's." The table stands beside BASELINE_TABLE.md in
this folder, section-for-section comparable (§§1–6, 9–10
mirror F16-012's §§1–8; §§7–8 here are the TTFT and
speculation counterparts F16-012 predated, carried from
Phase 10 records). Every cell is (a) measured in the
F16-174 session of 2026-12-11 (evidence
`~/src/gufo-f16-bench/final174/`: results.json, driver.log,
state.txt, logs/, greedy/), (b) carried from a named earlier
record under the same protocol with its citation in place,
or (c) a named row stating exactly why it cannot be
measured. No cell is empty and none is estimated.

Named gaps, stated plainly:
1. **Greedy fidelity (§9):** all 9 sha256s DIFFER from
   F16-012's published values, and the prescribed file-level
   diff could not be executed because the F16-012 baseline
   archive directory is absent from purpleraider's bench
   tree at this tick. The sha comparison is the diff that
   the surviving evidence supports.
2. **Prompt-lookup speculation (§8):** no tok/s or
   acceptance number exists in the campaign's records —
   carried as a named gap from SPEC_BASELINE.md.

Open item carried, not worked by this slice: **F16-172
remains GATE FAIL** (red vision case, `Red` vs baseline
`OK: Red`), awaiting the bisect per the main-agent ruling
of 2026-12-10 22:54 EST. It does not block this table.
Runner banking: the final174 runner scripts
(`run_final.py`, `run_all.sh`) exist only in
`~/src/gufo-f16-bench/final174/` on purpleraider — **not
banked on any branch** as of this record (unlike F16-012's
runner, which was banked on `yrsa/f16-012-baseline-table`).
Stated plainly per the brief; no branch is invented here.

---

**F16-178 audit note (2026-12-11, appended — the F16-174 text
above is unaltered):** the claim-by-claim audit stands in
CLAIM_AUDIT.md in this folder (banked in-repo as
`docs/internal/CLAIM_AUDIT.md`). Result: 206 numeric claims
audited — 166 traced to a surviving run log with exact
match, 40 traced to their named campaign record with a
log-absence note (the Phase 0 / Phase 6 era bench trees —
`baseline/`, `raw/`, `census-f16-009/`, `rig/`, `spec101/` —
no longer survive on purpleraider; the absence generalises
named gap 1 above and is carried to F16-179), **0 untraced,
0 struck, 0 re-measured**. One narrative correction the
audit files: §5's sentence that the MemAvailable cross-check
"remains inapplicable on this APU" is superseded by
MEMORY_BASELINE.md's own 2026-12-02 amendment (proven loads
do register in MemAvailable; the delta method does not
validate the weights+KV totals) — no §5 number changes.
