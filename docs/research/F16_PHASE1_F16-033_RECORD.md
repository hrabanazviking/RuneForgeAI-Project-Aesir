# F16-033_RECORD.md — PLE performance first read

**Slice:** F16-033 (Phase 1). **Date:** 2026-12-02. **Machine:** purpleraider (homelink-775910).
**Base:** `yrsa/f16-029-quant-ple` @ 84ddb8b6238829d033b0237b14403c3e644d9c46 (per task brief, ls-remote verified by coordinator).
**Branch:** `yrsa/f16-033-ple-cost`. **Worktree (device):** `~/src/gufo-f16-ext-cost`.
**Evidence dir (device):** `~/src/gufo-f16-bench/ple-cost/`.
**Resident:** supervisor pid 3666125 verified alive at start (06:10 EST, cmdline unchanged); never touched.
**Machine state at start:** MemAvailable 120,724,132 kB; up 17 days (not freshly booted); load ~0.2.

## Method (from F16-005/006 census discipline)

- Profiler: nix rocprofv3 ONLY (the venv rocprofv3 1.3.0 silently emits EMPTY traces — F16-005 trap). Trace non-emptiness proven before any number is trusted.
- Binary: the F16-029 build of the exact base commit already on device — `~/src/gufo-f16-bench/quantple/build-gpu/gufo`, sha256 `06eb246e91e6df83…` (built from 84ddb8b6). The F16-033 worktree is the same commit; no code changes are needed for a measurement slice, so no rebuild (any rebuild would be bit-equivalent source).
- Model: E4B F16 rung `/mnt/vault/finetune-master/gguf-ladder/gemma4-e4b-heretic-housetuned.F16.gguf`.
- Runs (all under flock `~/src/.gufo-sr-gpu.lock`, bench driver, never the resident):
  - DECODE: `gufo bench -p 128 -n 256 -d 0 -r 1` under rocprofv3 `--kernel-trace`; decode segment = trailing time window (bench tg), per the F16-005 addendum method.
  - PREFILL: `gufo bench -p 512 -n 1` and `-p 2048 -n 1` (pure prefill traces).
- PLE kernel map (from source at 84ddb8b6, read on device):
  - gather: `PleGatherF16Kernel` (hip/ple_gather.hip.cpp)
  - projection (per_layer_model_proj): decode = `LaunchHalfGemv` → HalfGemvKernel family (grid identifies the 10752-row PLE projection); prefill batched = `UnquantizedF16Gemm` (RoutedF16GEMMKernel family) + `NarrowKernel`
  - norm+combine: `PleNormCombineKernel` (hip/ple_proj.hip.cpp)
  - gate-activate: `PleGateActivateKernel` (hip/ple_inject.hip.cpp)
  - per-layer projections (inp_gate 2560→256, proj 256→2560): generic Project GEMV kernels, 42×2 per token, shape-identified by grid/workgroup in the trace
  - injection add + post_norm: fused inside `PostFeedForwardNormKernel` (hip/kernels.hip.cpp) — NOT separable from the dense finish norm in the trace; reported as fused, with the PLE-attributable increment bounded by dispatch-count comparison where possible.
- Gather bandwidth: 21,504 B/token table traffic (F16-023 §1) ÷ measured per-token gather kernel time; denominator = pure-READ roofline 242.2 GB/s (F16-001).

## Results (full tables in PLE_COST.md)

- Runs completed 06:11–06:12 EST under flock, all exit 0: unprofiled bench (tg256 19.31 t/s), profiled decode (trace 45,995,338 B / 155,864 dispatches — non-empty, trap avoided), profiled pp512 (2156 t/s) and pp2048 (2735 t/s). Aggregators: `agg.py`/`agg3.py`/`agg4.py`/`agg5.py` in the evidence dir.
- Decode segment isolated structurally (after last prefill-signature dispatch; impurity check = 0 prefill GEMM/WMMA inside): 152,234 dispatches, 11,988.5 ms kernel, 253.7 forwards by gate count.
- Attribution methods: named kernels exact; ple_proj by sequence attribution (first 2560-row HalfGemv after each PleGateActivate; wide window x10,070 of 10,657 sites, ceiling stated); prefill PLE GEMMs not name-attributable in-trace → weight-stream estimate, labeled as such in PLE_COST.md; NarrowKernel proven shared (executor.cpp:548, 809) and NOT charged to PLE.
- **Decode PLE shares:** ple_proj GEMV **3.53%**, inp_gate GEMV 0.84%, model_proj GEMV 0.54%, gate-activate 0.31%, gather 0.035%, norm-combine 0.009% → named total **5.26%**; + fused-finish increment ≈0.88% → **PLE ≈6.1% of decode**. Context: all HalfGemvKernel<1> = 90.06% of decode kernel time.
- **Prefill PLE shares:** named kernels 0.39% (pp512) / 0.46% (pp2048); with GEMM-stream estimate + fused increment ≈**2.7% / ≈3.7%** total.
- **Gather bandwidth:** decode 1.24 GB/s read-only (0.51% of 242.2 roofline — latency-bound, 1 workgroup, 17.38 µs/row); prefill batched 79.7 GB/s @ 512 rows, 82.7 GB/s @ 2048 rows (32.9% / 34.1% of roofline).
- **>5% gate:** NO single PLE kernel >5% of decode. Largest = ple_proj GEMV shape 3.53%, named in PLE_COST.md as the Phase 3/5 candidate (only ~31 GB/s on its stream vs ~207 GB/s for model_proj GEMV — short-K shape is latency-bound).

## Banking + resident

- Worktree `~/src/gufo-f16-ext-cost` on purpleraider, branch `yrsa/f16-033-ple-cost` — **zero code changes** (measurement slice, stated plainly per the brief); branch pushed with explicit refspec to `fork` and `git ls-remote` verified at 84ddb8b6238829d033b0237b14403c3e644d9c46 (the base commit). The bank is PLE_COST.md + this record.
- Resident supervisor pid 3666125 verified alive with unchanged cmdline before, during, and after all runs; never touched. Rung sha256 prefix `b1945ca2bf4b1855…` re-verified after all runs — untouched.
- Note: MemAvailable read 111,585,956 kB at close vs 120,724,132 kB at start — my processes had all exited (runs ended 06:12, close check 06:16); sibling F16-031/032 crews run in parallel on this box per the brief, and no process of this slice remains.

## Status: COMPLETE — GATE PASSED (PLE_COST.md filed; >5% naming done — none over, ple_proj named as candidate).
