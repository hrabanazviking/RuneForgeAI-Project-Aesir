# F16-028_RECORD.md — ITEM 11 ANSWERED

**Slice:** F16-028 (Phase 1). **Date:** 2026-12-02. **Machine:** purpleraider (homelink-775910).
**Base:** `yrsa/f16-027-first-light` @ bd6a8245b2a45572bbe15e2d9687d584faf38120.
**Branch:** `yrsa/f16-028-item11`. **Worktree (device):** `~/src/gufo-f16-ext-item11`.
**Evidence dir (device):** `~/src/gufo-f16-bench/item11/`.
**Resident:** supervisor pid 3666125 — verified alive at start (05:12 EST, MemAvailable 120,752,176 kB); never touched. Side instance only, port 18728.

## Method (as ordered)

- Harness: the F16-002 item-11 harness (`~/src/gufo-item11-work/run_rung.sh` + `bench.py`,
  prompt set byte-identical: prose/code/long PARA×55, greedy, seed 42, ctx 16384) — re-pointed
  at this slice's build (core `~/src/gufo-speed-core` + GUFO_EXTENSION_DIRS=new worktree,
  the F16-027 build road), because the F16-002 binary predates PLE and cannot load any rung.
- Depth protocol (F16-004): decode tg128 by depth via `gufo bench -d 0,512,2048,8192,24576 -r 3`
  (raw synthetic construction, warm), plus prefill rows from the same bench run.
- TTFT/prefill/footprint: from the serve harness (server `timings`/`usage.gufo.ttft_ms`,
  MemAvailable min-delta sampler + VmHWM, as F16-002).
- Grading: A-111 vs llama.cpp CPU oracle per rung (F16-027 method: same raw probe prompt,
  greedy, seed 42, 512 tokens; word-prefix + 4-gram agreement).
- Rungs (sha256 per F16-015 census): F16 `b1945ca2…`, Q8_0 `dad677cd…`, Q4_K_M `1851c855…`
  (its `per_layer_token_embd` is Q6_K — F16-029 owns quant-PLE grading extension; this slice
  files each quant rung's exact run status honestly).

## Status: COMPLETE — GATE PASSED (ITEM11_ANSWER.md banked).

## Setup + build

- Worktree `~/src/gufo-f16-ext-item11` created from bd6a8245 on branch `yrsa/f16-028-item11`;
  GPU build (core `~/src/gufo-speed-core`, GUFO_EXTENSION_DIRS=worktree) configure+build exit 0;
  binary sha256 `7ddd120ddc4568a9f…`. Rung sha256s re-verified = census pins (all three).

## F16 rung — COMPLETE (device logs `logs/F16.*`, raw `raw/F16.*`)

- Bench (tg128, warm, raw, `-r 3`): d0 **20.11 ± 0.02**, d512 19.48, d2048 19.44,
  d8192 19.65, d24576 **18.24 ± 0.02** t/s — nearly flat across depth.
  Prefill: pp512 @ d0 2274.07, pp2048 @ d0 2814.60 t/s (pp at depth in ITEM11_ANSWER.md).
- Serve harness (F16-002 prompts): prose decode 19.65 t/s, TTFT 88.8 ms; code 19.62, TTFT 87.9 ms;
  long (6,323 tok) decode 19.30, prefill 2542.14 t/s, TTFT 2498.9 ms.
- Footprint (serve phase): MemAvailable 119,745,424 → min 103,029,372 kB = **≈15.94 GiB** peak;
  server `gpu_device_used_mib=16773`; VmHWM 546,416 kB.
- Probe (512 greedy): **CLEAN** — 246 words, garbage_ratio 0.0041, distinct_4gram 1.000,
  loop_coverage 0.0 — byte-metrics identical to F16-027's run (deterministic reproduction).
- A-111 oracle grade: pending oracle run (queued after GPU rungs, CPU-only).

## Q8_0 rung — LOAD-BLOCKED (named, exact)

- Bench smoke, bench, serve, probe all fail at model creation with the same error:
  `gemma4 PLE device path needs the F16 per-layer table and projection resident (F16-023)`.
- Blocking point: `hip/executor.cpp` in the worktree (throw at line ~301): the device PLE
  path requires `per_layer_token_embd` and `per_layer_model_proj` bound as **F16**; the
  Q8_0 rung's `per_layer_token_embd` is Q8_0 (census §3). The source comment states the
  design intent verbatim: a quantized PLE tensor "would be silently misread, so refuse it
  by name (the quantized rungs' device PLE rides with F16-029)". Loud refusal, by design —
  this is F16-029's work, next in roadmap order. No number fabricated; rung not dropped.

## Q4_K_M rung — LOAD-BLOCKED (named, exact)

- Identical failure at the identical point: bench/serve/probe all exit 1 with the same
  F16-023 error. Its `per_layer_token_embd` is Q6_K and its `inp_gate`/`proj` are Q4_K
  (census §3) — none is F16, so the same gate refuses it. Same F16-029 remainder.

## Oracles + grading

- llama.cpp CPU oracle ran cleanly on **all three files** (exit 0 each) — the quant
  files are valid models; the block is Gufo's device PLE path only.
- **F16 grade: FAITHFUL (A-111).** Gufo's entire 242-word greedy continuation is an
  exact prefix of the oracle's (first divergence = Gufo's own EOS), 4-gram overlap
  1.0000, rank-0 at every compared position.
- Q8_0 / Q4_K_M grades: NOT GRADABLE on Gufo — no Gufo output exists (load-blocked
  above). Their grading rides with F16-029.

## Battery + banking + resident

- GPU `ctest -L gemma4` (plain, this slice's build): **100% passed, 0 failed out of 32**.
- Measurement-only slice — **no code delta**. Branch `yrsa/f16-028-item11` @ bd6a8245
  pushed to `fork` with explicit refspec; `git ls-remote` verified at that commit.
  The bank is ITEM11_ANSWER.md + this record.
- Resident pid 3666125 alive with unchanged cmdline at slice end; side port 18728
  free; no stray serve processes; all rung files untouched (sha256 verified at start).
- Headline for the coordinator: F16 tg128 d0 **20.11**, d24576 **18.24** t/s; quant
  rungs load-blocked at the F16-023 device-PLE gate (F16-029's work, named in both
  docs). Recommendation: **F16 as default** — stated as a recommendation only.
