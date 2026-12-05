# F16-094 RECORD — BF16-expansion cache, generalized

**Verdict: SLICE COMPLETE, gate met.** The llama prefill path's repeated quant→FP32/BF16 expansion of invariant GEMM tensors is now served by a session dequant-expansion cache in `GemmDeq` (gpu_forward.cpp/.hpp), generalizing the item-2 session-cache pattern. Gate evidence: profile shows the repetition removed (dequant launches per 5000-token prefill: uncached 336 → cached cold 168 → cached warm 0) and outputs are byte-identical cached vs disabled.

**Banked:** commit `1ddd791d021ea3935d20f8d1155b27dfffaa5b60` on `yrsa/f16-094-bf16-cache` (fork = hrabanazviking/RuneForgeAI-Ugla), base `6bbcc756` (F16-093). Files: `src/models/llama/gpu_forward.cpp` + `src/models/llama/gpu_forward.hpp` + `tests/models/llama/CMakeLists.txt` + new `tests/models/llama/dequant_cache_test.cpp` — 272 insertions, 2 deletions. The slice's crew finished the build + battery but stopped before banking; the keeper verified all evidence from disk and banked it this tick (fetch + remote-diff first — remote branch did not exist, fork main unchanged at `a2e6d4d8`; explicit refspec push; ls-remote verifies: `1ddd791d021ea3935d20f8d1155b27dfffaa5b60 refs/heads/yrsa/f16-094-bf16-cache`).

## Profile (llama_dequant_cache_test, test94.log on device, EXIT=0)

- Cold prefill: misses 168, hits 168, fallbacks 0, entries 168, bytes 6,442,450,944 — one miss per GEMM tensor; chunk 2 served entirely by cache; no scratch fallbacks.
- Warm prefill: misses +0, hits 504 — no new misses, both chunks hit.
- Disabled (pre-fix path): hits 0, misses 0 — cache fully off, exact scratch path.
- Dequant launches per 5000-token prefill: **uncached 336, cached cold 168, cached warm 0** — the repetition the cache removes, counted.
- Wall times (single run, filed plainly): cold 40.753 s, warm 35.075 s, disabled 33.893 s. **Honest note:** warm beats cold by 5.7 s but does NOT beat the disabled path on this single run (−3.5% vs disabled, i.e. warm is ~1.2 s slower) — removing the dequant launches does not translate into a wall win at this shape; the expansion is not the wall bottleneck here and cache residency/traffic likely offsets it. The gate (profile-proven repetition removal + byte-identical outputs) is met; no speed claim is made beyond the launch counts.

## Fidelity

- Logits cold vs warm: **BYTE-IDENTICAL**.
- Last-hidden cold vs warm: **BYTE-IDENTICAL**.
- Logits cached vs disabled: **BYTE-IDENTICAL**.
- Last-hidden cached vs disabled: **BYTE-IDENTICAL**.
- Test verdict: "F16-094 dequant cache PASS (failures 0)".

## Slice battery

- Own test: `llama_dequant_cache_test` Passed 106.68 s (ctest94.log).
- Neighbour battery after the full build (build3.log): `ctest -L llama` subset in ctest94b.log — **18/18 PASS**, including `llama_runner_test` Passed 1022.63 s, `llama_gpu_forward_test` Passed 166.61 s. (The first ctest94 run showed 15 "Not Run" rows because their executables had not yet been built in that bench tree — the same pre-existing bench-tree quirk recorded in F16-093; after build3 completed they all ran and passed in ctest94b.) **Failure set vs base: no growth.**

## Machine state

Resident Gufo supervisor **pid 3453405 verified alive before and after (etime 2-07:14:33 at banking), never touched**. MemAvailable ≈75.7 GiB at banking (resident + leftovers of the bench load; ~120 GiB class when idle). GPU flock free at end. Transient Ollama on :11437 never touched. Evidence on device: `~/src/gufo-f16-bench/cache94/` (test94.log, ctest94.log, ctest94b.log, build*.log).

**Integration note:** Ugla main (`a2e6d4d8`) is now 2 banked slices behind the tip (F16-093, F16-094) — below the 5-slice threshold; no main integration this tick.

*Filed VM-side by the keeper 2026-12-05 from on-disk device evidence it verified itself.*
