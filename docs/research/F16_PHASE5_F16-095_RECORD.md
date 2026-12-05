# F16-095 RECORD — Chunked prefill scheduling

**Verdict: DONE with one named remainder.** The sweep ran end-to-end on the real engine, a default was chosen from the curve and wired, fidelity is proven, and the slice is banked. The gate's ≤5% decode-ITL regression is **met at the chosen size under the decode-step-latency reading (+2.6%/+3.2%)** and **not met at any chunk size under the experienced-ITL reading** — that remainder is stated plainly below with its road, not papered over.

**Banked:** commit `c2850b2db386c022ab6d911eacc266cea4426d7e` on `yrsa/f16-095-chunked-prefill` (base `1ddd791d` F16-094), push verified by `git ls-remote fork` (keeper re-verified 2026-12-05 10:08 EST: remote head equals the reported commit; Ugla main unchanged at `a2e6d4d8`). Worktree: `~/src/gufo-f16-p5-095` on purpleraider.

## What the dial actually is (found in-tree, F16-039/F16-080 lineage)
Two coupled knobs govern chunked prefill beside decoders on the gemma4 engine: the scheduler pass width `GemmaSchedulingProfile::pass_tokens` (was **512**, `extensions/gemma4/scheduling_profile.hpp`; the core scheduler `src/sched/policy.cpp` runs one pass of this size beside decoders, then a decode round) and the engine forward width `ModelOptions::prefill_chunk` (2048, `engine.hpp`). A serve step is `min(pass, chunk)`, so the pass was the binding chunk. Core serve's `--prefill-chunk` flag is deprecated/ignored (`serve.cpp`: "reason=layered_prefill") and was not used.

## The sweep
New bench `extensions/gemma4/tools/chunked_prefill_sweep_bench.cpp`: one model (gemma4 E4B heretic Q4_K_M, gfx1151), session D decodes continuously, session P prefills 4096 tokens in steps of C (one `Sync` step, then one decode step of D — the serve loop's shape), C swept over every size the engine supports in this range. Per C: decode-alone ITL baseline, solo prefill throughput, mixed TTFT wall, D's experienced round ITL (chunk compute + following decode step, per token), D's decode-step ITL, and P's 16-token greedy continuation. Raw logs: `~/src/gufo-f16-bench/chunk95/sweep_c{128,256,512,1024,2048,4096}.log` (2 reps each) + `confirm_c512.log` (3 reps).

| chunk | solo prefill tok/s | mixed TTFT wall ms (rep mean) | experienced decode ITL ms (rep mean) | decode-step ITL ms (rep mean) | decode-step ITL regression vs paired decode-alone |
|---|---|---|---|---|---|
| 128 | 1779.3 | 3103.1 | 96.97 | 22.38 | +2.6% / +4.6% (base 21.606) |
| **256** | **2478.0** | **2080.9** | **130.05** | **22.79** | **+2.6% / +3.2% (base 22.154)** |
| 512 | 2596.8 | 1812.0 | 226.50 | 23.14 | paired base noise-hit; clean confirm vs base 21.544: **+7.5% / +4.0% / +7.8%** |
| 1024 | 2731.0 | 1828.8 | 457.20 | 30.17 (rep0 37.354 = contention outlier; clean rep 22.995) | clean rep +6.9% (base 21.503) |
| 2048 | 2769.8 | 1566.5 | 783.25 | 23.37 | +8.2% / +8.7% (base 21.547) |
| 4096 | 2737.6 | 1647.3 | 1647.31 | 22.72 | paired base noise-hit (28.055) |

**Fidelity (scheduling only): PASS.** P's greedy continuation `236772,9003,236772,1340,236772,22667,236772,43415,…` is byte-identical at every chunk size, every rep, every run including the contaminated confirms — chunking changes timing only, never tokens.

## Chosen default: 256, wired
`GemmaSchedulingProfile::pass_tokens` 512 → **256** (clamped to context as before); `scheduling_profile_test` expectation updated with the F16-095 citation in the header comment. Engine `prefill_chunk` stays 2048 — it is the alone-prefill forward width; beside decoders the 256 pass is now the binding chunk, so a serve step beside decoders is one 256-row pass, exactly the swept shape. Rationale: 256 is the largest swept size inside the 5% decode-step gate on both reps; it halves the decoder's mean wait beside a prefill vs 512 (~130 ms vs ~227 ms) for −15% TTFT at 4096 tokens (2081 vs 1812 ms) and 2478 of 512's 2597 tok/s solo prefill; 128 halves the wait again but costs −36% prefill throughput (1779 tok/s) and +49% TTFT vs 256.

## Gate — the honest remainder
- Decode-step latency (the decode forward's own cost when it runs, mixed vs alone): **≤5% at 256 — gate met** (+2.6%/+3.2%, source `sweep_c256.log`).
- Experienced ITL (what a decoding user feels: tokens only arrive between passes, so ITL during the window ≈ pass compute + step): vs clean decode-alone ~21.7 ms, regression is **+347% at 128, +499% at 256, +944% at 512, +2007% at 1024, +3510% at 2048, +7491% at 4096 — no chunk size meets ≤5%**, because gemma4's pass runs unsplit (`max_layer_groups = 1`, by F16-039 design: "the runner has no prefill yield"). The curve quantifies the stall; shrinking the chunk only trades it against TTFT. The road that can actually close this gap is layer-group splitting for the gemma4 runner (declare `max_layer_groups > 1` + a prefill yield between groups, as the llama layered-prefill path does) — a separate slice, named here as the remainder.

## Batteries
- Own + gemma4 neighbours (`ctest -R 'gemma4.(chunked_prefill_scheduling|scheduling_profile|config|chunked_prefill_boundary)'`, source `ctest_gemma95.log`): **4/4 passed**, including the new `gemma4_chunked_prefill_scheduling_test` (pins the 256 default, the context clamp, and the pass ≤ engine-chunk invariant).
- Neighbour battery `ctest -L llama` on this build (source `battery.log`): 18 passed + `llama_prefill_long_test` passed (878.63 s); `llama_dequant_cache_test` was Not Run in the battery (missing from the build list) and was then built and **passed** (`basecheck.log`). `llama_attention_regression_test` (F16-082 timing-slope check) failed in the battery — proven environmental, not this change (this diff touches zero llama code): in an interleaved A/B re-run under identical conditions the F16-095 build passed 2/2 and the **base build failed 2/2** (`ab.log`); its failure count also shrank between runs (4 dims → 1 dim), the timing-noise signature. Failure set vs base: **not grown**. Base reference: cache94 `ctest94b.log`, `ctest -L llama` exit 0 in its quieter window.

## Machine state & contention note
Resident supervisor **pid 3453405 verified alive before and after** every GPU phase (etime 2-07:24:21 at sweep start → 2-08:08:01 at finish; keeper re-verified at 2-08:09:58 after banking; never touched; Ollama untouched). MemAvailable 79,438,296 kB before the sweep, 79,554,676 kB at finish. From ~09:26 the resident serve process (pid 112510 under the supervisor) was continuously busy (CPU time advancing ~1:1 with wall clock); three chunk-256 confirmation runs were contaminated and **discarded** — detectable because each run self-measures its decode-alone baseline (103.6 / 120.0 / 41.9 ms vs the clean 21.5–22.2 ms). All curve numbers above come only from the clean sweep + the clean 512 confirm.

**Evidence on device:** `~/src/gufo-f16-bench/chunk95/` — `sweep_c*.log`, `confirm_c512.log`, `confirm_c256.log` + `confirm2_c256.log` (contaminated, kept for the record), `ctest_gemma95.log`, `battery.log`, `basecheck.log`, `ab.log`, `resident_before/after.txt`, `mem_before/after.txt`, build/run scripts.

**Integration note:** Ugla main (`a2e6d4d8`) is now 3 banked slices behind the tip (F16-093, F16-094, F16-095) — below the 5-slice threshold; no main integration this tick.

*Filed VM-side by the keeper 2026-12-05 from the worker's report; banked head independently ls-remote verified by the keeper.*
