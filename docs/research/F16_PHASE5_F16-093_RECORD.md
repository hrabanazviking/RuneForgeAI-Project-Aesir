# F16-093 RECORD — Long-prompt prefill (16k–64k)

**Verdict: SLICE COMPLETE, gate met with one named NON-COMPLETION cell (pp65536 Ministral e2e, TIMEOUT — F16-012 precedent).** Kernel scaling table to 65536 complete for both production llama prefill roads; fidelity validate-prefill at 16384 PASS; superlinear term named with candidate (below).

**Banked:** commit `6bbcc7565d835d509df95a70c8b5a5afa3d825ee` on `yrsa/f16-093-long-prefill` (fork = hrabanazviking/RuneForgeAI-Ugla), base `a2e6d4d8`. Files: `tests/models/llama/prefill_long_test.cpp` (new) + `tests/models/llama/CMakeLists.txt` (+8) — 251 insertions. Push used explicit refspec after fetch + remote-diff (fork main unchanged at `a2e6d4d8`); ls-remote verifies: `6bbcc7565d835d509df95a70c8b5a5afa3d825ee refs/heads/yrsa/f16-093-long-prefill`.

## Kernel scaling table (llama_prefill_long_test, best-of-reps, gfx1151)

| Road | rows | total ms | rows/s | TFLOPS | µs/token | µs/token ratio |
|---|---|---|---|---|---|---|
| dim128 GQA 32/8/128 (F16-092) | 16384 | 6,997.1 | 2,342 | 0.314 | 427.1 | — |
| | 32768 | 34,582.5 | 948 | 0.254 | 1,055.4 | ×2.471 |
| | 65536 | 142,896.4 | 459 | 0.246 | 2,180.4 | ×2.066 |
| dim64 MHA 32/32/64 (F16-091) | 16384 | 8,828.3 | 1,856 | 0.125 | 538.8 | — |
| | 32768 | 36,807.6 | 890 | 0.119 | 1,123.3 | ×2.085 |
| | 65536 | 150,161.0 | 436 | 0.117 | 2,291.3 | ×2.040 |

Total-time exponents: dim128 ×4.942 (exp 2.30) then ×4.132 (exp 2.05); dim64 ×4.169 (exp 2.06) then ×4.080 (exp 2.03).

**Fidelity (validate-prefill at 16384):** dim128 — serial_ok 1, road_ok 1, oracle_max_abs 3.812e-08 (A-111 band 1e-02) PASS; dim64 — BYTE-IDENTICAL vs serial oracle PASS. Overall: "F16-093 long-prefill PASS (failures 0)", long_test rc=0.

## E2E scaling table (gufo bench, ROCm/HIP, gfx1151)

| Fixture | pp16384 | pp32768 | pp65536 |
|---|---|---|---|
| Ministral-3-3B Q4_K_M (hd128 GQA grouped, 26 layers) | 53.97 t/s → 303.7 s, rc=0 | 29.83 t/s → 1,098.6 s, rc=0 (total ×3.617, exp 1.86; per-token ×1.809) | **rc=124 TIMEOUT — NON-COMPLETION** at the 3000 s harness cap |
| Zen-4B IQ3_XXS | 597.09 t/s → 27.44 s, rc=0 | 267.34 t/s → 122.57 s, rc=0 (total ×4.467, exp 2.16; per-token ×2.234) | **NOT SCHEDULED** — run_all.sh contains no zen pp65536 leg by suite design (only Ministral carried a 65536 leg); recorded as a design omission, not a result |

**pp65536 Ministral partial progress (from dispatch log):** all 26 layers completed 4096-row chunks through sequenceLength 53248 (81.25% of the prompt fully processed); the chunk ending at 57344 was dispatched for 13/26 layers (frontier 87.5%) when the cap killed it. It was progressing, not hung. The leg was NOT re-run and the timeout was NOT raised.

## Superlinear term — named, with candidate

- **Inherent term (expected, not a defect):** causal attention is O(S²) total / O(S) per token — µs/token ×2.000 per doubling — present in every fixture.
- **Named anomalous excess:** the dim128 GQA grouped kernel's µs/token ratio of **×2.471 at 16384→32768 is +23.6% over the pure-attention ×2.000** (dim64 excess is only +4.3%/+2.0%; dim128 settles back to +3.3% at 32768→65536). **Candidate cause:** `llama_prefill_gqa_grouped` (F16-092) re-streams the full KV prefix per 4096-row chunk per layer with no KV-side blocking; the per-layer KV footprint (8 KV heads × S × 128) crosses cache residency between 16k and 32k (K tensor alone ≈67 MB @16k → ≈134 MB @32k), so that one step pays a cache-residency cliff on top of the quadratic term; once DRAM-bound the ratio returns toward ×2. Candidate fix for a later slice: KV-blocked (flash-style tiled) attention in the grouped GQA kernel.
- **E2E consistency check:** fitting Ministral per-token cost as a + b·S/2 to the 16k/32k points predicts T(65536) ≈ 4,163 s (> 3000 s cap) and ≈55,340 tokens completed at the cap — matching the observed frontier (53,248 complete + chunk to 57,344 in flight). The timeout is fully accounted by the quadratic term plus the named excess; no hang, no crash.

## Slice battery

`ctest -L llama` on the worktree build (~/src/gufo-f16-bench/long93/build-gpu): **19/19 PASS** — `llama_prefill_long_test` Passed 879.25 s on re-run, plus all 18 neighbours. Note: 7 neighbours first showed "Not Run" because their executables had never been built in this bench tree, and `llama_hip_quant_ops_test`'s .hip compile fails outside the `nix develop` env ("cannot find ROCm device library") — a pre-existing environment quirk unrelated to this slice; after building them inside `nix develop`, all 7 passed. **Failure set vs base a2e6d4d8: no growth** (zero failures in the llama set; the documented pre-existing `gemma4.artifact` failure is outside this slice's label set and untouched by it).

## Machine state

Resident Gufo supervisor **pid 3453405 verified alive before (etime 2-05:54:54) and after (etime 2-06:16:57), never touched**. MemAvailable ≈120.9 GiB at start and end. GPU flock free at end. Transient Ollama on :11437 never touched. Evidence on device: `~/src/gufo-f16-bench/long93/` (long_test.log, e2e_*.log, e2e.rc, run_all.sh, battery.log, battery2.log).

**Integration note:** Ugla main is now 1 banked slice behind the tip — below the 5-slice threshold; no main integration this tick.

*Filed VM-side by the keeper 2026-12-05 from the continuation worker's verified report.*
