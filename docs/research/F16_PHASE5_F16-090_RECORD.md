# F16-090 RECORD — Prefill attention for head_dim 512 (Phase 5)

**Date:** 2026-12-05 ~02:05–02:50 EST. **Worker:** keeper-dispatched slice worker.
**Base:** F16-089 branch head `fda10701f06ac24cb28a3a43fe53ad4587de2ee6` (089 banked, not yet integrated; fork main untouched at b05c2d2d).
**Branch:** `yrsa/f16-090-prefill-attn-512` @ **3e33baf16fc83b792ae0ee988f720b0c1e2ec8f7** (ls-remote verified; commits eb50d810 kernel + 3e33baf1 battery/registration).
**Worktree:** `~/src/gufo-f16-attn512-90` (purpleraider). **Bench/evidence:** `~/src/gufo-f16-bench/attn512-90/` (base_v4_1.log, sweep_*.log/.build.log, waves*.log, final/ battery).
**Machine:** purpleraider, gfx1151, up 20 days, MemAvailable ~115 GiB. GPU flock `~/src/.gufo-sr-gpu.lock` held for every GPU run, free at close. Resident Gufo supervisor pid **3453405** verified alive before and after, untouched. Ollama :11437 untouched.

## Starting truth (from the tree, F16-085 census §3)

The gemma4 WMMA prefill kernel already admitted head_dim 512
(`Launch<512, 4, 1>` in `extensions/gemma4/hip/attention_wmma.hip.cpp`);
no censused 512 shape was declined for its geometry. The slice's work
was therefore the roadmap's actual ask: apply AITER's blocking lesson,
profile at depth (4096/16384, not at 512), prove no fallback, grade
A-111 at both depths — and fix what the profile exposed.

## What was built

1. **New standing battery** `gemma4_prefill_attention_512_test`
   (registered in extension.cmake + extension.json): for the three
   production global shapes — E4B ladder global (8/2, derived keys,
   rope_pairs 64), 26B-A4B global (16/2, derived), plain global
   (32,4, full K cache) — at depths **4096 and 16384**:
   - fidelity: a 512-row prefill segment ending at the depth, graded
     against an FP64 oracle over the binary16 cache values (16 sampled
     rows × all heads), in the suite's prefill band;
   - path proof: `AttentionPathTelemetry` must count every launch on
     the WMMA prefill road; the single-pass fallback and split counts
     must not move;
   - bench: full prefill (rows == depth, causal from position 0),
     median of 5 hipEvent-timed launches.
2. **Kernel fix (the profile's finding):** the non-global D=512 WMMA
   instantiation requested `amdgpu_waves_per_eu(1)` while the global
   template and all D=256 shapes request 8. It now requests **4**:
   measured +8–19% at pp4096 on the plain (32,4) shape, neutral at
   16384; the global/derived shapes and D=256 are untouched by that
   branch (kGlobal / D==256 legs still give 8).

## The blocking sweep (AITER lesson, applied and measured)

- BLOCK_M in this kernel is already minimal: 16 queries per block at
  (4 heads × 1 query block). A static_assert in the kernel's staging
  (`kStage == 2 && kThreads == 512` at D=512: a thread's chunks must
  pair dims d and d + D/2) fixes the thread count at 512, so the only
  legal redistributions are **(4,1), (2,2), (1,4)**. All three were
  built and measured at both depths on all three shapes: **within
  noise of each other everywhere** (derived 25.6–27.4 TFLOPS; plain
  13.9–17.7) — the kernel is K/V-traffic bound, not blocking bound.
  The original (4,1) stands, with the verdict recorded in-tree.
  (Variants (2,1)/(1,1)/(1,2) do not compile against the assert;
  their sweep slots re-ran the stale binary and are used in the
  evidence only as extra baseline noise samples — build rc=1 is on
  record in sweep_*.build.log.)
- waves_per_eu for the plain template: 8 **spills** (plain 16384
  13.95 → 9.94 TFLOPS, −29%), 2 is mixed (4096 −11%, 16384 +5%),
  **4 wins** (adopted).

## Gate evidence (final battery, adopted config)

Full-prefill bench (median of 5; TFLOPS counts QK+PV, causal):

| shape | pp4096 | pp16384 |
|---|---|---|
| E4B ladder global (8,2) derived | 5,291 µs · 774,091 rows/s · **25.98 TF** | 80,726 µs · 202,958 rows/s · **27.24 TF** |
| 26B global (16,2) derived | 10,318 µs · 396,985 rows/s · **26.65 TF** | 167,463 µs · 97,837 rows/s · **26.26 TF** |
| plain global (32,4) | 28,898 µs · 141,738 rows/s · **19.03 TF** | 624,733 µs · 26,226 rows/s · **14.08 TF** |

Baseline (4,1)/waves-1 samples for the plain shape: 17.57 / 18.39 /
17.70 TFLOPS at pp4096 across three runs — the adopted config's two
waves-4 draws (20.96, 19.03) sit above every baseline sample at
4096; at 16384 the adopted 14.08 is inside the baseline band
(13.95–14.28), i.e. neutral, as filed. Derived shapes are
unchanged vs baseline within noise at both depths (they never took
the edited branch).

**No fallback taken:** the battery asserts per launch that
`wmma_prefill_launches` increments exactly by the number of
`Attention()` calls and `single_pass_launches` / `split_launches`
do not move — PASS at both depths on all three shapes (the test
fails otherwise; rc=0).

**Fidelity (A-111 filing, FP64 oracle, prefill band 1e-2):**
max abs err — E4B derived 0.00494 @4096, 0.00525 @16384; 26B
derived 0.00536 @4096, 0.00497 @16384; plain 0.00553 @4096,
0.00579 @16384. All inside the band at both depths; the errors are
bit-identical before/after the waves change (occupancy hint only,
no arithmetic change).

**Battery:** GPU build exit 0; neighbour set **7/7 rc=0** —
gemma4_prefill_attention_512 (new), gemma4_attention_ops,
gemma4_attention_regression, gemma4_prefill_decode_consistency,
gemma4_chunked_prefill_boundary, gemma4_kernel_ops,
gemma4_ple_prefill_ops (logs in `final/`).

## Gate verdict

**PASS.** pp at 4096/16384 measured on all three production 512
shapes with telemetry proving no fallback; A-111 graded at both
depths; the one under-occupied road the profile exposed (plain
512 at waves 1) fixed and re-measured. Named remainders:
(1) gate evidence is kernel-level (full-prefill launches through
the production `Attention` dispatcher), the Phase 4 attention-slice
precedent — no serve-level E4B pp16384 run was made this slice;
(2) the group-2-at-512 WMMA decline filed by F16-081 (heads/kv = 2
with kv_heads = 4, a non-production grouping) is unchanged — both
production groupings (4 and 8) are WMMA-covered; (3) the plain
shape's 16384 leg remains the slowest 512 road (14.08 TFLOPS vs
~27 derived) — it is K/V-traffic bound at 512 threads by the
staging assert; widening it means reworking the paired-dim
staging, a future slice's call, not this one's.
