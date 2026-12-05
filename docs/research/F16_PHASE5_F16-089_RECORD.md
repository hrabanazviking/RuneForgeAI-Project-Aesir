# F16-089 RECORD — hipBLASLt yardstick integration (Phase 5)

**Date:** 2026-12-04 ~23:55 – 2026-12-05 ~00:15 EST. **Worker:** keeper-dispatched slice worker.
**Base:** F16-088 branch head `ed5db0ab51ad4bfd58d2b143a374c5f37ba5e509` (088 banked, not yet integrated; the dispatch rule builds on its WMMA kernel, as briefed).
**Branch:** `yrsa/f16-089-yardstick-dispatch` @ **fda10701f06ac24cb28a3a43fe53ad4587de2ee6** (ls-remote verified; fork main untouched at b05c2d2d).
**Worktree:** `~/src/gufo-f16-yardstick89` (purpleraider). **Bench/evidence:** `~/src/gufo-f16-bench/yardstick89/` (yardstick_bench.hip/.csv validate+sweep, build_bench.log, build-gpu/ + build.log, after/ battery+e2e).
**Machine:** purpleraider, gfx1151, up 20 days, MemAvailable ~115 GiB (120,855,488 kB at close). GPU flock `~/src/.gufo-sr-gpu.lock` held for every GPU run, free at close. Resident Gufo supervisor pid **3453405** verified alive before and after, untouched. Ollama :11437 untouched.

## What was built

A fresh yardstick bench (expanded from F16-088's rig): hipBLASLt first-result and best-of-heuristic, rocBLAS GemmEx, and WMMA variants {1,2,7,10} on **23 shapes** — the five Zen 4B census projections at N=512/2048/4096, the square (2560,2560), the 8192³ yardstick, (1024,1024,1024), the edge-masked (300,400,528), the admission floor (256,256,256) and (256,4096,2560), and two below-floor shapes (128,4096,2560), (64,2560,2560).

The dispatch rule is now **data in the tree**: `src/families/qwen/hip_common/gemm_dispatch_rules.hpp` — `kDenseGemmDispatchTable` (21 exact measured rows: owner + winning variant + hand/LT TFLOPS), `ResolveDenseGemmDispatch(batch,m,k)` (exact row → general variant rule → library below the F16-088 admission floor), and `SelectDenseWmmaVariantGeneral`. Production wiring: `LaunchBatchedDenseGEMMF16` in `prefill_dense_wmma.hip` now selects its variant through the dispatch (guarded to the engine build; the standalone bench build keeps the adopted variant). `gemm_route_test.cpp` gained `TestDenseGemmDispatchRules`: every table row hand-owned, no row leaves a >20% library win unrouted, resolve == table on census shapes, owner == `UseDenseWmmaGemm` admission on a coarse grid, general-rule spot checks. Human record: `docs/internal/DISPATCH_RULES.md` in-tree, copied to this folder as `DISPATCH_RULES.md`.

Commits: `c1530dfa` dispatch data + launcher wiring + tests; `fda10701` DISPATCH_RULES.md.

## Fidelity (A-111, library path graded before any routing)

Validate mode vs the CPU FP32 scalar oracle (max rel err, F16-088 metric): hipBLASLt-first 1.54e-06…1.14e-05, hipBLASLt-best 1.54e-06…1.12e-05 across the six validate shapes — the same band as the hand kernel's own oracle error at the same shapes (1.52e-06…1.12e-05; both are FP32-accumulation reassociation noise growing with K). **Library path A-111: PASS.** Filed plainly: at K=2560 shapes both roads sit at ~1.1e-05, above F16-088's 4.9e-06 figure, which was measured at 088's own (smaller-K) validate shapes. End-to-end: `gufo bench -m zen-4b.F16.gguf --validate-prefill 1024` → **top1_match=yes** (271/271, finite=yes).

## Results (full table in DISPATCH_RULES.md)

- **Hand WMMA owns every admitted census shape.** Best hand variant beats hipBLASLt-best on 22 of 23 shapes; the one exception, (256,256,256), is LT +6% (2.58 vs v1 2.43) — under the gate's 20% routing threshold, stays hand-owned.
- **The real finding is variant selection, not ownership.** Against F16-088's v7-everywhere production config, LT-best won by >20% at four shapes: (512,1024,2560) +38% (v7 18.29 — the 256-tile stack is genuinely poor at N=512 narrow-M), (300,400,528) +125%, (256,256,256) +105%, (64,2560,2560) +145%. At the first three a hand variant (v10/v1) beats the library outright; production now routes by the dispatch data: **v10 owns M==1024 kv projections and edge-masked shapes, v2 owns the wide-FFN rows, v1 owns cubes and tiny shapes, v7 the rest.**
- **Yardstick (F16-088 remainder #1):** 39.07 TFLOPS again NOT reproduced — heuristic returns only 7 algorithms even when 32 are requested; LT-best at the cube 17.16, LT-first 5.43; the nix benchmark package's `hipblaslt-bench` binary fails with the same liblapack `cherk_64_` symbol error (re-verified this slice), so no exhaustive Tensile search exists on this build. Hand v1 at the cube: 24.80, ≥44% above every live library number.
- **E2E (Zen 4B F16, after/ vs F16-088 after_e2e/):** pp512 1228.96 → **1279.76** (+4.1%), pp2048 1897.72 → **1902.03** (+0.2%), pp4096 1571.76 → **1586.92** (+1.0%) — no regression; the gains are the kv/edge variant routing at chunk shapes.
- **Battery:** GPU build exit 0; the F16-088 neighbour set **8/8 rc=0** (qwen_gemm_route_test incl. the new dispatch checks, attention policy/prefill-decode-consistency/WMMA-prefill-ops/chunked-boundary/regression, prefill quant GEMM ops, long-context ops).

## Gate verdict

**PASS with one named remainder.** DISPATCH_RULES.md filed with per-shape winners (in-tree + this folder); the library path was A-111-graded before any routing; every >20% library win over the previous production config is either routed (to the winning hand variant, via the dispatch data production now consults) or is the filed exception below. **Remainder:** below-floor shapes (N<256 chunk tails) are library-owned in the data — LT-best measures 13.24–13.66 TFLOPS vs the wired rocBLAS fallback's 2.96–3.85 — but are NOT yet routed in production, because no F16 hipBLASLt launcher exists in-tree (the in-tree `HipblasLtGemm` is BF16-only); wiring one is a new plan/cache path in the prefill chunk, not a dispatch change, and the affected GEMMs are launch-scale (~0.06–0.6 ms). `ResolveDenseGemmDispatch` already returns library ownership for them, so the future launcher slots in with no rule change. Also noted for a future slice: at below-floor shapes the un-admitted WMMA v10 measures 14.57–25.65 TFLOPS — lowering the admission floor is an alternative remedy, deliberately not taken here (no e2e evidence at chunk-tail shapes this slice).
