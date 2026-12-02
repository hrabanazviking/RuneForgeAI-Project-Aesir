# ITEM 11 — ANSWERED (F16-028)

**Volmarr's question (owed since 2026-12-01):** does F16 run faster,
slower, or equal on Gufo — and which rung deserves to be default?

**Date:** 2026-12-02. **Machine:** purpleraider (ROG Flow Z13, gfx1151, 128 GB unified).
**Build:** core `~/src/gufo-speed-core` + extension worktree `~/src/gufo-f16-ext-item11`,
branch `yrsa/f16-028-item11` @ bd6a8245b2a45572bbe15e2d9687d584faf38120 (the F16-027 tree;
ls-remote verified on `fork`). Binary sha256 `7ddd120ddc4568a9f…`.
**Resident:** supervisor pid 3666125 verified alive before, between, and after every run;
never touched. All runs side-instance / bench, under `flock ~/src/.gufo-sr-gpu.lock`.
**Evidence (device):** `~/src/gufo-f16-bench/item11/` (`logs/`, `raw/`).

## The answer in one paragraph

On Gufo today the ladder has exactly one rung that runs: **F16**. It loads,
serves coherently, grades **FAITHFUL** against the llama.cpp CPU oracle, and
decodes at **20.11 tok/s at depth 0, still 18.24 tok/s at depth 24576** — a
nearly flat depth curve. The Q8_0 and Q4_K_M rungs **cannot run yet**: both are
refused loudly at load by the device PLE path, which requires the per-layer
table in F16 (the quantized-PLE extension is F16-029, next in roadmap order).
So no honest F16-vs-quant speed ratio exists yet — anyone quoting one would be
inventing it. The F16 numbers below are complete; the quant rows state their
exact blocking point instead of a fabricated number.

## Method

- **Bench (Phase 0 protocol, F16-004):** `gufo bench -p 512,2048 -n 128
  -d 0,512,2048,8192,24576 -r 3`, warm, raw synthetic construction, greedy.
  Every tg cell carries its depth.
- **Serve (F16-002 item-11 harness, prompts byte-identical):** side instance,
  port 18728, ctx 16384, `--speculative off`, greedy, seed 42; decode/TTFT/
  prefill from the server's own `timings` / `usage.gufo.ttft_ms`; footprint
  from the MemAvailable min-delta sampler + server VmHWM (F16-002 method).
- **Grading (A-111, F16-027 method):** raw probe prompt, greedy, seed 42,
  512 tokens, Gufo vs llama.cpp CPU oracle (`-ngl 0`, `-no-cnv`) on the
  same file; FAITHFUL iff rank-0 agreement (or rank ≤ 2 with gap < 1.0).
- Rung sha256 re-verified this session = F16-015 census pins:
  F16 `b1945ca2bf4b1855…`, Q8_0 `dad677cd492c0888…`, Q4_K_M `1851c85562830b…`.

## Table 1 — F16 rung (COMPLETE)

### Decode + prefill by depth (bench, tg128 / pp, t/s, mean ± spread, `-r 3`)

| Test | d0 | d512 | d2048 | d8192 | d24576 |
|---|---|---|---|---|---|
| tg128 | **20.11 ± 0.02** | 19.48 ± 0.01 | 19.44 ± 0.03 | 19.65 ± 0.33 | **18.24 ± 0.02** |
| pp512 | 2274.07 ± 7.95 | 2208.77 ± 6.19 | 2169.06 ± 18.21 | 1927.33 ± 8.53 | 1436.50 ± 10.37 |
| pp2048 | 2814.60 ± 6.85 | 2680.45 ± 4.87 | 2617.08 ± 3.32 | 2314.05 ± 10.35 | 1736.33 ± 2.27 |

### Serve harness (F16-002 prompt set)

| Prompt | Prompt tok | Decode tok/s | Prefill tok/s | TTFT ms |
|---|---|---|---|---|
| prose | 61 | 19.65 | 687.70 | 88.85 |
| code | 49 | 19.62 | 560.13 | 87.89 |
| long | 6,323 | 19.30 | 2542.14 | 2498.95 |

### Footprint + fidelity

| Cell | Value |
|---|---|
| Weights (file) | 14,942,970,048 B (13.92 GiB) |
| Peak footprint (serve, MemAvailable delta) | **≈15.94 GiB** (119,745,424 → 103,029,372 kB) |
| Server-reported GPU use | `gpu_device_used_mib=16773` |
| Server VmHWM | 546,416 kB |
| Long-generation probe (512 tok) | **CLEAN** (246 words, garbage 0.0041, loop 0.0 — identical metrics to F16-027) |
| A-111 vs CPU oracle | **FAITHFUL** — Gufo's entire 242-word greedy continuation is an exact prefix of the oracle's; first divergence is Gufo's own EOS; 4-gram overlap 1.0000; rank-0 at every compared position |

**Roofline note:** 20.11 tok/s × the full 14.93 GB file would be ~300 GB/s —
above the measured roofline (213 GB/s mixed, F16-001) — because the 5.64 GB
PLE table is *gathered* (one 21,504 B slice per token), not streamed
(F16-023). Effective streamed bytes ≈ 9.3 GB/token → ≈187 GB/s ≈ **88% of
the mixed roofline** at depth 0, sustained within ~9% out to depth 24576.

## Table 2 — Q8_0 rung (LOAD-BLOCKED — exact status, no fabricated cells)

| Cell | Status |
|---|---|
| Weights (file) | 7,972,724,928 B (7.43 GiB) |
| Bench / serve / probe | **NOT RUNNABLE on Gufo today** — all fail at model creation |
| Exact error | `gemma4 PLE device path needs the F16 per-layer table and projection resident (F16-023)` |
| Blocking point | `hip/executor.cpp` (throw at line ~301 in the slice worktree): the device PLE path requires `per_layer_token_embd` + `per_layer_model_proj` bound as F16; this rung's `per_layer_token_embd` is Q8_0 (F16-015 census §3). The source comment states the intent: a quantized PLE tensor "would be silently misread, so refuse it by name (the quantized rungs' device PLE rides with F16-029)" |
| Decode / TTFT / prefill / footprint | NOT MEASURED — cannot load; no number exists |
| A-111 grade | NOT GRADABLE on Gufo (no Gufo output exists to grade) |
| File validity (oracle side) | llama.cpp CPU oracle runs this file cleanly (exit 0, coherent 512-token continuation whose opening matches the F16 oracle's) — the block is Gufo's device PLE path, not the file |

## Table 3 — Q4_K_M rung (LOAD-BLOCKED — exact status, no fabricated cells)

| Cell | Status |
|---|---|
| Weights (file) | 5,302,272,192 B (4.94 GiB) |
| Bench / serve / probe | **NOT RUNNABLE on Gufo today** — all fail at model creation |
| Exact error | `gemma4 PLE device path needs the F16 per-layer table and projection resident (F16-023)` (identical to Q8_0) |
| Blocking point | Same gate: this rung's `per_layer_token_embd` is **Q6_K**, its `inp_gate`/`proj` are Q4_K (census §3) — none is F16 |
| Decode / TTFT / prefill / footprint | NOT MEASURED — cannot load; no number exists |
| A-111 grade | NOT GRADABLE on Gufo (no Gufo output exists to grade) |
| File validity (oracle side) | llama.cpp CPU oracle runs this file cleanly (exit 0, coherent continuation; wording diverges from F16's as expected under quantization) |

## Context row (NOT a rung comparison)

The F16-002 control — Gemma 4 26B-A4B Q8_0, a different, PLE-free model on
the pre-PLE item-11 stack — decoded at 41.95 tok/s (prose). It is recorded
here only so nobody mistakes it for a ladder number: different model,
different stack. The ladder's own quant rungs have no Gufo speed until
F16-029 lands.

## RECOMMENDATION (the decision is Volmarr's — no default was changed)

**Recommend the F16 rung as the default.** It is the only rung that loads,
serves, and grades FAITHFUL today; its decode curve is nearly flat to
depth 24576 (20.11 → 18.24 tok/s); and its ≈15.94 GiB peak footprint is
comfortable in the Z13's 128 GB. The quant rungs' candidacy re-opens the
day F16-029 (quantized PLE) lands — this same harness re-runs unchanged
and the table completes. Nothing in the resident, its drop-ins, or any
default was touched by this slice.

## Battery

- GPU `ctest -L gemma4` on this slice's build: **100% passed, 0 failed
  out of 32** (`logs/gpu_ctest_plain.log` on device).
- Slice type: **measurement-only — no code delta.** Branch
  `yrsa/f16-028-item11` @ bd6a8245 pushed to `fork` with explicit
  refspec and ls-remote verified; the bank is this answer + F16-028_RECORD.md.

## Addendum — 2026-12-02, after F16-029 (quantized PLE landed)

F16-029 extended the device PLE gather to Q8_0 and Q6_K tables and widened
the executor admission gate; the F16 path is behaviourally unchanged
(F16 tg128 20.14 on the F16-029 build, probe body byte-identical to the
F16-028 run). The harness above re-ran unchanged. The table completes:

| Rung | tg128 d0 | d512 | d2048 | d8192 | d24576 | Peak footprint | Probe | A-111 grade |
|---|---|---|---|---|---|---|---|---|
| F16 | 20.11 ± 0.02 | 19.48 | 19.44 | 19.65 | 18.24 ± 0.02 | ≈15.94 GiB | CLEAN | FAITHFUL |
| Q8_0 | **32.25 ± 0.07** | 30.69 | 30.47 | 30.09 | **27.82 ± 0.02** | ≈9.44 GiB | CLEAN | FAITHFUL |
| Q4_K_M | **44.00 ± 0.37** | 40.90 | 40.63 | 39.93 | **35.26 ± 0.11** | ≈7.66 GiB | CLEAN | FAITHFUL |

Serve rows (F16-029 record): Q8_0 decode 31.39/31.13/30.36 tok/s
(prose/code/long), long prefill 2216.86 tok/s; Q4_K_M decode
42.69/41.89/39.89, long prefill 2615.60 tok/s. Full evidence:
F16-029_RECORD.md; device evidence ~/src/gufo-f16-bench/quantple/.

**Revised recommendation (supersedes the F16-028 interim one, which was
explicitly conditional on this re-run):** with all three rungs serving and
grading FAITHFUL, the speed ordering is Q4_K_M > Q8_0 > F16 at every depth,
and the footprints order the same way. On these numbers **Q4_K_M is the
speed candidate for default** (44.00 tok/s @ d0, 35.26 @ d24576, ≈7.66 GiB),
with Q8_0 the middle course. The decision remains Volmarr's alone — this
addendum changes no default and touches nothing in the resident.
