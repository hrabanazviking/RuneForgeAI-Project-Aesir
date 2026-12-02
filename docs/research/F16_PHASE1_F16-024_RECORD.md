# F16-024_RECORD.md — PLE at prefill (batched path)

**Slice:** F16-024 (Phase 1). **Date:** 2026-12-02. **Machine:** purpleraider (homelink-775910).
**Branch:** `yrsa/f16-024-ple-prefill` from `3b7daa77` (F16-023, ls-remote verified).
**Worktree:** `~/src/gufo-f16-ext-prefill` on purpleraider. **Logs + dumps:** `~/src/gufo-f16-bench/ext-prefill/`.
**Resident:** supervisor pid 3666125 verified alive before work; never touched.
**Merge:** `yrsa/f16-025-ple-boundaries` @ `26026465` merged early (merge commit `c57243d`); clean ort merge, no conflicts — `tests/ple_boundaries_test.cpp` + its registrations landed whole.

## 1. Chunk shapes the serve path actually uses (profiled from source)

- Engine default `prefill_chunk = 2048` (engine.hpp:58); executor `max_rows = prefill_chunk + kSplitRows = 2064` (engine.cpp:328).
- Session::Extend forwards: full 2048-row chunks; a remainder of ≤ kSplitRows (16) rows joins the previous chunk, so forwards run **1…2064 rows**, dominated by **2048**.
- Decode: 1 row. Speculative verification: ≤16 rows (kSplitRows == kMaxHalfGemvRows == 16).
- So the PLE prefill path must serve 17…2064 rows in ONE forward; the F16-023 path chunked the projection at 16 rows: **128 sequential LaunchHalfGemv passes for a 2048 chunk, each re-streaming the [10752][2560] F16 projection weight (55,050,240 B) = 7.05 GB of re-reads per chunk**, plus 128 kernel-launch pairs. The gather itself was already a single launch (one workgroup per row, each table row read exactly once: 21,504 B/token) and stays as-is.

## 2. Design

Mirror the executor's own F16 prefill road (ProjectHalf): rows ≤16 keep the HalfGemv path bit-for-bit (decode/verification rows round like single tokens); rows >16 take ONE batched pass — NarrowActivations (FP32→F16, as every binary16 prefill projection does) + UnquantizedF16Gemm over all rows (weight streamed once) + the existing PleNormCombine kernel launched once over rows×layers slices. New executor scratch `ple_half` ([max_rows][hidden] F16). If the batched GEMM declines a shape, the executor falls back to the F16-023 chunked loop (same results class, never a silent skip).

## 3. Implementation

- **`hip/ple_proj.hpp` / `hip/ple_proj.hip.cpp`:** new `PleProjectPerLayerInputsBatched`. Rows ≤16 delegate to the sequential op unchanged (bit-identical). Rows >16: `NarrowActivations` + one `UnquantizedF16Gemm` over all rows (wide_from=128, mirroring ProjectHalf) + the shared `LaunchPleNormCombine` helper (extracted from the sequential op, arithmetic unchanged). A declined GEMM shape returns false before any output is written.
- **`hip/executor.cpp` / `hip/executor.hpp`:** scratch gains `ple_half` ([max_rows][hidden] F16, PLE models only). Forward calls the batched entry once per forward; on false it falls back to the F16-023 chunked loop (same computation, never a skip).
- **`tests/ple_prefill_ops_test.cpp` (new, `gemma4.ple_prefill_ops`, hip;gpu;gfx1151):** batched vs sequential at rows 16 (bit-identical), 17, 64, 512, 2048 (per-row cosine ≥ 0.999), gather bit-identity at 2048 rows, and per-path timing at 2048. Registered in `extension.cmake` + `extension.json`.
- Gate harness: `~/src/gufo-f16-bench/ext-prefill/prefill_probe.cpp` — deterministic 2048-token prompt, engine `prefill_chunk` selectable (2048 batched / 16 sequential), dumps last-row logits + 32-token greedy continuation through the decode path.

## 4. Gate verdict — PASS (harness `~/src/gufo-f16-bench/ext-prefill/prefill_probe.cpp`)

Deterministic 2048-token prompt (LCG seed 0xF16024, ids 100…200099) on the E4B F16 rung (sha256 prefix `b1945ca2bf4b1855…` re-verified after all runs), evaluated through `Session::Sync` — the serve path, which chunks by `prefill_chunk`. Batched run: `prefill_chunk=2048` (single forward). Sequential run: `prefill_chunk=16` (2048 % 16 == 0, so every forward is exactly 16 rows — the F16-023 path throughout).

- **(a) Prefill of 2048 tokens completes with PLE active:** batched **741.6 ms** vs sequential-chunked **14174.3 ms** (19.1× end-to-end; `gate_batched.log` / `gate_seq.log`). Op-level profile (synthetic 1024×512 shape, `ple_prefill_ops.log`): projection 0.240 ms batched vs 4.679 ms sequential at 2048 rows.
- **(b) validate-prefill top1_match = yes:** both paths' last-row argmax = **4585**; logits cosine **0.9999976**, max_abs 0.0379 (whole-model chunking arithmetic, the F16-023 device class).
- **(c) Fidelity:** 32-token greedy continuation from the batched prefill vs from the sequential prefill, both continued through the single-token decode path — **byte-identical** (`cmp batched_continuation.i32 seq_continuation.i32` clean).
- Op gate: rows=16 bit-identical to sequential; rows 17/64/512/2048 worst per-row cosine ≥ 0.999 (printed 1.0, max_abs ≤ 1.14e-3 at the synthetic shape); gather at 2048 rows bit-identical.
- Lesson filed: `Session::EvaluateAll` chunks by `min(max_rows, max_logit_rows)`, NOT `prefill_chunk` — the first gate attempt compared two 64-row runs and read bit-identical for the wrong reason. The gate above runs on `Sync`.

## 5. Battery

- GPU build (`build-gpu`): `ctest -L gemma4` — **100% passed out of 31** (1 skipped, `gemma4.artifact`), exit 0 (`gpu_ctest.log`). Includes the merged `gemma4.ple_boundaries` guard and the new `gemma4.ple_prefill_ops`.
- CPU build (`build-cpu`): `ctest -L gemma4` — **100% passed out of 16** (1 skipped), exit 0 (`ctest_cpu.log`).
- All GPU runs under `flock ~/src/.gufo-sr-gpu.lock`, MemAvailable checked before (120.7 GB) and recovered after (120.67 GB).

## 6. Banking + resident

- Commits: merge `c57243d` (F16-025) + `eb58110` (F16-024) on `yrsa/f16-024-ple-prefill`; pushed with explicit refspec to `fork`; `git ls-remote` verified the branch at `eb58110e5eefa6e882928f286de47f1b10ae1d1c`.
- Resident supervisor pid 3666125 verified alive with unchanged cmdline before, during and after; never touched. Rung untouched.
- Named remainder: forwards of 17…2064 rows whose GEMM shape the WMMA road declines fall back to the sequential chunked loop (correct, slower); no admitted E4B shape declines. Prefill speed optimisation of the batched path itself is F16-088 territory per the roadmap.
