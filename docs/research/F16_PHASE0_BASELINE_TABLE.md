# BASELINE_TABLE.md — F16-012 baseline table, F16 as-is

**Slice:** F16-012 (Phase 0 close). **Tree:** `yrsa/our-gufo` @
`1266de51b99779c2f704b1b94837a34a268aa0e8` (untouched; ls-remote
verified by coordinator). **Machine:** purpleraider (ROG Flow Z13,
gfx1151, 128 GB unified). **Date:** 2026-12-02 EST.

This is the number the whole roadmap is judged against. Every cell
is traceable to a run log (path + run id in the footnotes). Cells
measured by earlier slices under this same protocol are carried in
and cited to their records; cells that cannot be measured are named
rows stating why — there are no empty or estimated cells.

**Protocol stack:** F16-004 depth-stated protocol (every tg cell
carries depth / construction / generation length / warm state),
fixtures + sha256 pins per FIXTURES.md, runs serialized under
`flock ~/src/.gufo-sr-gpu.lock`, resident Gufo supervisor pid
3666125 verified alive before and after the F16-012 session
(`~/src/gufo-f16-bench/baseline/state.txt` on purpleraider).

**Binaries:** decode depth curves (qwen3 driver) use the F16-004
bench binary `~/src/gufo-f16-p0/build/gpu-test/gufo` @ `d575e026`
(1266de51 + bench-reporting plumbing only — the mode that states
depth in every row); all other F16-012 runs use the untouched-tree
binary `~/src/gufo-f16-verify/build/gpu-test/gufo` @ `1266de51`.
Binary sha256s are recorded in the session `state.txt`.

## 1. Roofline (carried, F16-001)

| Stream | GB/s | Source |
|---|---:|---|
| READ (pure read) | **242.2** | BASELINES.md; `~/src/gufo-f16-bench/raw/run_idle_{1,2,3}.txt` |
| WRITE | 221.9 | BASELINES.md |
| COPY (bytes moved) | 212.5 | BASELINES.md |
| TRIAD | 214.1 | BASELINES.md |
| hipMemcpy pinned H2D / D2H | 84.2 / 85.1 | BASELINES.md |

Campaign denominators: pure-read ceiling **242.2 GB/s** (94.6% of
256 GB/s theory); sustained mixed roofline **≈213 GB/s**.

## 2. Decode by depth — tg128, warm, raw synthetic token ids

Depths are the F16-004 protocol depths. Values are t/s (bench mean
± spread for the qwen3 driver; median of 3 single invocations for
the llama driver, which ignores `-r` — F16-010 finding §3).

### 2a. Zen 4B family (qwen3 driver, `--depth-curve -r 3`)

| Fixture | d0 | d512 | d2048 | d8192 | d24576 | Source |
|---|---|---|---|---|---|---|
| Zen IQ1_S | 69.23 ± 0.12 | 48.51 ± 0.11 | 27.24 ± 0.11 | 10.01 ± 0.06 | 3.72 ± 0.01 | carried: F16-004_RECORD.md wave-2; log `/tmp/f16_depthcurve.log` (purpleraider) |
| Zen IQ2_S (file) | 52.12 | 40.72 | 25.31 | 9.74 | 3.69 | F16-012 run `curve_zen_iq2_s`; log `~/src/gufo-f16-bench/baseline/logs/curve_zen_iq2_s.log` |
| Zen IQ2_XS | 55.61 | 42.28 | 25.84 | 9.79 | 3.69 | F16-012 run `curve_zen_iq2_xs`; log `~/src/gufo-f16-bench/baseline/logs/curve_zen_iq2_xs.log` |
| Zen IQ2_M (file) | 52.91 | 40.49 | 25.30 | 9.73 | 3.69 | F16-012 run `curve_zen_iq2_m`; log `~/src/gufo-f16-bench/baseline/logs/curve_zen_iq2_m.log` |
| Zen IQ3_XXS (control) | 52.40 | 40.16 | 25.44 | 9.71 | 3.68 | F16-012 run `curve_zen_iq3_xxs`; log `~/src/gufo-f16-bench/baseline/logs/curve_zen_iq3_xxs.log` |
| Zen F32 (oracle, -r 1) | 21.46 | 19.12 | 14.63 | 7.61 | 3.34 | F16-012 run `curve_zen_f32`; log `~/src/gufo-f16-bench/baseline/logs/curve_zen_f32.log` |

K12 note (from FIXTURES.md header censuses): the file named
IQ2_S contains zero IQ2_S tensors (IQ2_XS ×176 + IQ3_S ×40) and
the file named IQ2_M contains zero IQ2_M tensors (IQ2_S ×176 +
IQ3_S ×40) — rows name files, not filename-claimed types.

**Reading of §2a:** at d0 the quant rungs cluster at 52–56 t/s
with IQ1_S the outlier at 69.23; by d24576 every rung — F32
included — converges to 3.3–3.7 t/s: deep-depth decode is
attention-bound and quant-independent on this tree.

### 2b. Llama-family decode (verify binary, tg128, median of 3)

Construction: bench prompt stream, `-p 512 -n 128 -d <depth>`,
warm per-process (load excluded from tg). SmolLM2 native ctx is
8192, so d8192/d24576 are not runnable configurations for it —
named here, not omitted: **SmolLM2 d8192 / d24576 — NOT RUNNABLE
(native ctx 8192; depth + tg128 would exceed the model context)**.

| Fixture | d0 | d512 | d2048 | d8192 | d24576 | Source |
|---|---|---|---|---|---|---|
| SmolLM2 IQ2_M (primary) | 91.21 | 79.51 | 59.22 | NOT RUNNABLE (ctx, above) | NOT RUNNABLE (ctx, above) | F16-012 runs `dec_smol_iq2_m_d*`; logs `~/src/gufo-f16-bench/baseline/logs/dec_smol_iq2_m_d*_r*.log` |
| SmolLM2 IQ1_S (variant) | 106.51 | 91.49 | 64.62 | NOT RUNNABLE (ctx, above) | NOT RUNNABLE (ctx, above) | F16-012 runs `dec_smol_iq1_s_d*`; logs `~/src/gufo-f16-bench/baseline/logs/dec_smol_iq1_s_d*_r*.log` |
| Ministral-3-3B Q4_K_M | 54.03 | 49.54 | 39.51 | 22.66 | TIMEOUT (below) | F16-012 runs `dec_ministral_q4km_d*`; logs `~/src/gufo-f16-bench/baseline/logs/dec_ministral_q4km_d*_r*.log` |

**Ministral d24576 — TIMEOUT, named:** a single bench invocation
exceeded the 900 s harness cap inside depth pre-fill
(run `dec_ministral_q4km_d24576_r0`, rc −99, wall 900.2 s, log
`~/src/gufo-f16-bench/baseline/logs/dec_ministral_q4km_d24576_r0.log`);
the remaining repetitions were not burned. The llama driver's
prefill attention cost at 24 576 tokens is the cause on its face
(d8192 pre-fill already dominates its 186 s invocation wall). The
cell is a measured limit of the as-is tree, not a gap: tg128 at
d24576 on Ministral is **not reachable within 900 s end-to-end**
on this build.

**Cross-checks (carried):** SmolLM2 IQ1_S tg128 @ d0 also measured
by the F16-010 null gate at **107.11 t/s median** (rig
`null-run2`, A-group median; `~/src/gufo-f16-bench/rig/null-run2/`)
vs 106.51 here — agreement within 0.6%. SmolLM2 IQ2_M tg256 @ d0
58.15 t/s **under rocprofv3** in F16-005 (profiler overhead stated
there; not comparable to the unprofiled rows above).

**Finding — llama bench mislabels its model column:** every
llama-driver bench table on this tree prints the model column as
`llama (SmolLM2)` regardless of the model actually loaded
(verified in the Ministral logs above: correct `-m` path, load
0.061 s, Ministral-scale numbers, wrong label). Values in §2b are
keyed by the invocation's `-m` path and log filename, never by
the printed label. Recorded here per house law 5; the engine fix
belongs to the llama-driver line, not this slice (same stance as
F16-010 §3).

## 3. Prefill by length — pp t/s, d0, warm (F16-012 runs)

Construction: bench prompt stream, `-n 1`. Qwen3-driver rows are
the bench mean of `-r 3` (F32: `-r 1`); llama-driver rows are the
median of 3 single invocations. Logs:
`~/src/gufo-f16-bench/baseline/logs/pp_<fixture>_<len>*.log`.

| Fixture | pp512 | pp2048 | pp4096 | pp8192 |
|---|---:|---:|---:|---:|
| Zen IQ1_S | 1246.11 | 1663.74 | 1349.55 | 953.99 |
| Zen IQ2_S (file) | 1297.62 | 1709.37 | 1383.64 | 984.70 |
| Zen IQ2_XS | 1232.36 | 1660.97 | 1354.12 | 971.11 |
| Zen IQ2_M (file) | 1264.97 | 1677.81 | 1366.73 | 983.85 |
| Zen IQ3_XXS (control) | 1262.46 | 1672.88 | 1358.79 | 974.74 |
| Zen F32 (oracle, -r 1) | 246.25 | 246.20 | 236.25 | 220.63 |
| SmolLM2 IQ2_M | 221.19 | 175.53 | 104.11 | 63.23 |
| SmolLM2 IQ1_S | 227.11 | 176.16 | 104.17 | 63.17 |
| Ministral-3-3B Q4_K_M | 120.10 | 107.97 | 83.07 | 50.89 |

**Cross-check vs F16-006 (rocprofv3-profiled):** Zen IQ3_XXS
profiled 1242.85 / 1676.84 / 1359.96 / 975.43 vs the unprofiled
row above — within 1.6% at pp512 and < 0.3% at the other lengths.
SmolLM2 IQ2_M profiled 175.87 / 168.12 / 104.37 / 62.81 vs
221.19 / 175.53 / 104.11 / 63.23 unprofiled — pp512 reads +26%
unprofiled (profiler overhead lands hardest on the shortest
length); the other lengths agree within ~4%. Both censuses agree
on the shape: Zen prefill peaks at pp2048 then declines; the
llama-family rows decline monotonically and are ~6–15× slower
than the qwen3 rows at long lengths (the dequant-fallback path of
CENSUS_F16_PREFILL.md).

## 4. Serve parity (carried, F16-008)

Control fixture: the resident's own Gemma-4-26B-A4B Q8_0 on the
F16-002-proven item11 stack (the pinned mainline cannot drive
that extension build — F16-008 finding 1). Chat-templated,
greedy, seed 42, warm. All rows < 1% and byte-identical:

| Prompt | Depth | Gen | Bench tg | Serve tg | Delta | Bytes |
|---|---|---|---|---|---|---|
| prose | 61 | 256 | 42.29 | 42.05 | −0.57% | IDENTICAL |
| code | 49 | 256 | 42.14 | 41.73 | −0.97% | IDENTICAL |
| long | 3 473 | 51 (EOS) | 40.61 | 40.93 | +0.79% | IDENTICAL |

Source: F16-008_RECORD.md gate run; logs
`~/src/gufo-f16-bench/parity/gate-run2/` on purpleraider.
Named rows: none. A Zen-fixture parity re-run on the verify
binary was in flight by the F16-008 crew in parallel with this
slice; its result belongs to that record.

## 5. Memory (carried, F16-009 + FIXTURES weights)

Weights = GGUF file bytes (FIXTURES.md pins). KV B/token is exact
header arithmetic with trace-evidenced dtype (F16-009 method).

| Fixture | Weights | KV B/token | Weights+KV @ ctx 4096 | @ ctx 32768 |
|---|---:|---:|---:|---:|
| Zen 4B (all rungs, same geometry) | 0.98–1.56 GiB by rung | 147 456 (F16 KV) | IQ3_XXS: 2.12 GiB | IQ3_XXS: 6.06 GiB |
| SmolLM2 (both rungs) | 0.38 / 0.57 GiB | 393 216 (F32 KV — a finding in itself) | IQ2_M: 2.07 GiB | n/a (native ctx 8192) |
| Ministral-3-3B Q4_K_M | 2.00 GiB | NOT MEASURED — mistral3-driver KV dtype not trace-evidenced in F16-009; weights only, named here rather than estimated | — | — |
| Zen F32 oracle | 14.99 GiB | NOT MEASURED in F16-009 (oracle, not a bench fixture); weights only | — | — |

Source: MEMORY_BASELINE.md (F16-009), logs
`~/src/gufo-f16-bench/census-f16-009/`; the MemAvailable
cross-check is inapplicable on this APU (HIP pool invisible to
MemAvailable) — stated there, not papered over.

## 6. Blocked fixtures — named rows, exact errors

No true F16 fixture loads on the untouched tree. These rows are
part of the baseline: later phases are judged on unblocking them
without regressing §§2–3.

| Fixture | Status | Exact error / gate |
|---|---|---|
| stories260K F16 | LOAD FAIL | `Error: unsupported model architecture for prompt` (bench door: `unsupported model architecture for benchmark`) — FIXTURES.md LOAD_CHECKS; F16-012 re-probe log `~/src/gufo-f16-bench/baseline/logs/blocked_stories260k_f16.log` |
| synth512 F32 | LOAD FAIL | `llama: tokenizer refused this file: llama tokenizer: unsupported tokenizer.ggml.model 'llama' (gpt2 only)` — FIXTURES.md LOAD_CHECKS; F16-012 re-probe log `~/src/gufo-f16-bench/baseline/logs/blocked_synth512_f32.log` |
| PLE ladder F16 / Q8_0 / Q4_K_M (housetuned E4B) | LOAD-BLOCKED (PLE gate) | Extension-side: `gemma4 per-layer embeddings are not supported` (config.cpp:200-201); mainline prompt door: `Error: unsupported model architecture for prompt` — FIXTURES.md §3 + LOAD_CHECKS; F16-012 re-probe logs `~/src/gufo-f16-bench/baseline/logs/blocked_ple_*.log`. Removal target: Phase 1 / F16-017 |

## 7. Greedy outputs archive (for later-phase diffing)

Prompt `The capital of France is`, raw, greedy `-t 0`, seed 42,
`-n 128`, verify binary @ 1266de51 — one file per loadable
fixture under `~/src/gufo-f16-bench/baseline/greedy/` on
purpleraider, sha256 per file in
`~/src/gufo-f16-bench/baseline/results.json` (`greedy` section).
The 512-token long-generation archive of the same tree lives in
F16-011's `~/src/gufo-f16-bench/longgen/raw/`.

| Fixture | File (under `~/src/gufo-f16-bench/baseline/greedy/`) | sha256 |
|---|---|---|
| Zen IQ1_S | `zen_iq1_s.txt` | `ec72afb048804e7cf444f548dc9ca457bc77636229efa92791ec6dd407f61070` |
| Zen IQ2_S (file) | `zen_iq2_s.txt` | `174e5b341cb937480f376c591903ca1f035bebdd00f819a6f74d0ce7af6be2b7` |
| Zen IQ2_XS | `zen_iq2_xs.txt` | `7e850455d5d3a0bf10505889efda7f9bcff2ace1e693045eb591451f56cce10c` |
| Zen IQ2_M (file) | `zen_iq2_m.txt` | `4f8463272dff19a466623e9d8d40b3f741f12b21cec9590789012ff5cf844803` |
| Zen IQ3_XXS | `zen_iq3_xxs.txt` | `27bef3a66e5249e9fcca27cfa4f7a0100ed4808b157a8b6cd1391b712d7f3467` |
| Zen F32 | `zen_f32.txt` | `22a8e33f5212026f2ac4d3c56f15323658230b6012e8f7421eb6a496a7ebf36f` |
| SmolLM2 IQ2_M | `smol_iq2_m.txt` | `e02d3f814bd2a8cc67fa20113e3b43c3a90df168a40bf3581dc84d4cc407b6e3` |
| SmolLM2 IQ1_S | `smol_iq1_s.txt` | `055733ac1c3d64dd159d5f0f28166ece878ff8a4c7673703c8f8a269829d1f6c` |
| Ministral Q4_K_M | `ministral_q4km.txt` | `b9e8f6ff406155c6ffeeafaa02f51ab76dfb566d7549e50a28b79e584d0c0347` |

## 8. Contention control

Every F16-012 number above comes from sessions serialized under
the house flock, one GPU job at a time, resident pid 3666125
verified before/after (session `state.txt`). The rig that proves
the method reproduces a null result is F16-010's: binary-vs-itself
on SmolLM2 IQ1_S, headline ratio **0.9957** (null band 0.99–1.03),
min-of-medians 0.9966, control drift 1.0045 — verdict OK
(F16-010_RECORD.md §5; logs `~/src/gufo-f16-bench/rig/null-run2/`).

## Gate verdict: F16-012 PASS

Every cell above is either (a) measured in the F16-012 sessions
of 2026-12-02 (logs under `~/src/gufo-f16-bench/baseline/logs/`,
index `~/src/gufo-f16-bench/baseline/results.json`, session state
`~/src/gufo-f16-bench/baseline/state.txt`), or (b) carried from a
named earlier record under the same protocol with its log path
cited in place, or (c) a named row stating exactly why it cannot
be measured (ctx limit, 900 s timeout, load error, unmeasured KV
dtype). No cell is empty and none is estimated. Greedy outputs
for all 9 loadable fixtures are archived with sha256 (§7) for
later-phase diffing. Runner banked on branch
`yrsa/f16-012-baseline-table` (see F16-012_RECORD.md).
