# F16-063 — Achieved-bandwidth dashboard — RECORD

Gate: bench runs print the dashboard; the Phase 0 baseline table is re-issued in roofline terms. Tooling only; no numeric-path changes.

## Banked
- Branch `yrsa/f16-063-bandwidth-dashboard` @ `107eeb92d6b79b359be12fd56b86c373697cc852` (fork ls-remote verified), base f860b8c1 (F16-061). Worktree ~/src/gufo-f16-dash63.
- Diff = 2 added files, 227 insertions, 0 modifications: `tools/bandwidth_dashboard.py`, `tools/run_bandwidth_dashboard.sh`. README untouched.
- Runner: standard fixtures (E4B F16, p128 n256, d0 + d2048) plain + nix rocprofv3 kernel trace under the campaign flock, then prints the dashboard as part of the bench output (dashboard.txt / dashboard.json in this dir).

## Dashboard design
- Roofline denominator 242.2 GB/s pure READ (F16-001). Bytes are shape-derived only; kernels whose traffic is not a pure function of dispatch shape (attention KV scans, norms) print time share with GB/s = n/a — never fabricated.
- Two trace dialects: legacy (F16-047-era, sequence attribution) and fused (current). Fused-dialect attribution, all derived from grid + kernel source shapes at f860b8c1: FusedSwiGluKernel = ffn_gate_up (blocks x 2 twin rows x 2560 x 2B); AttnOutputEpilogueKernel = attn_output (2560 rows x QDim 2048/4096 by layer cycle); FusedQkvKernel<hd> = blocks x hd x 2560 x 2B; HalfGemvShortKKernel = ple_proj (2560 x 256); HalfGemv by grid: 262144 lm_head, 10752 ple_model_proj, 2560 ffn_down, 256 ple_inp_gate, 2048/4096 attn_q.
- Cross-validation: attributed bytes/token = 9.288 GB in BOTH dialects (the F16-047 total), zero anomalies at f860b8c1; on the banked F16-047 traces the dashboard reproduces blended 210.89 GB/s = 87.1% of roofline @ d0 exactly (smoke_old_traces.txt).

## Headline numbers — current build f860b8c1 + dashboard tooling (107eeb9), source: dashboard.txt (prof traces prof_dec_d0, prof_dec_d2048), gufo sha256 7317f411..., model sha256 b1945ca2...
Fixture: gufo bench -p 128 -n 256, E4B F16 rung. Plain tg256: d0 16.03 t/s, d2048 15.58 t/s (bench_d*_plain.log).

| consumer | d0 GB/s | d0 %roof | d2048 GB/s | d2048 %roof |
|---|---|---|---|---|
| ffn_gate_up (FusedSwiGlu) | 201.77 | 83.3% | 200.73 | 82.9% |
| ffn_down (HalfGemv) | 199.42 | 82.3% | 199.20 | 82.2% |
| lm_head (HalfGemv) | 186.69 | 77.1% | 186.42 | 77.0% |
| ple_model_proj | 176.35 | 72.8% | 174.25 | 71.9% |
| attn_q (HalfGemv) | 154.24 | 63.7% | 151.34 | 62.5% |
| attn_output (AttnEpilogue, weight bytes only) | 105.26 | 43.5% | 103.53 | 42.7% |
| fused_qkv (weight bytes only) | 98.90 | 40.8% | 96.50 | 39.8% |
| ple_inp_gate | 67.46 | 27.9% | 64.69 | 26.7% |
| ple_proj (ShortK) | 65.40 | 27.0% | 64.18 | 26.5% |
| BLENDED attributed | 175.94 | 72.6% | 174.58 | 72.1% |
| WHOLE-DECODE effective | 156.96 | 64.8% | 154.21 | 63.7% |

Attributed share of kernel time: 89.21% (d0) / 88.33% (d2048). Kernel ms/token (profiled): 59.174 (d0), 60.226 (d2048).
Note: attn_output / fused_qkv GB/s count weight reads only; those kernels also do norm / QKV-post work, so their figures are floors, marked as such in the tool output design (per-kernel table carries the full time shares).

## Phase 0 baseline in roofline terms
BASELINE_ROOFLINE.md in this dir (generator make_baseline_roofline.py, source baseline/results.json F16-012): decode effective GB/s = GGUF file bytes x tg. Quantized dense fixtures at d0: smol_iq1_s 43.9 GB/s (18.1%), smol_iq2_m 56.1 (23.2%), zen_iq2_s 73.9 (30.5%), zen_iq2_xs 75.3 (31.1%), zen_iq2_m 80.1 (33.1%), zen_iq3_xxs 87.5 (36.1%), ministral_q4km 116.0 (47.9%). The zen_f32 row exceeds 100% on the proxy, which falsifies the file-size proxy for F32 (embedding not streamed per token) — stated in the table file; exact bytes need shape attribution, which the dashboard now provides for the E4B F16 rung.

## Battery (this dir: ctest_cpu.log, gpu_battery.log, gpu_model.log)
- CPU ctest -L gemma4: 100% passed (18/18; gemma4.artifact Skipped, as base). exit 0.
- GPU ctest -L gemma4 (no model): 100% passed (36/36). exit 0.
- GPU model-backed: 97% (35/36); sole failure gemma4.artifact (documented pre-existing); vision_encoder/vision_session Skipped — identical failure set to the f860b8c1 base (batch61).
- Full build exit=1 with the same two pre-existing unrelated qwen test-target compile failures as the base build (qwen_image_21 weights_test, qwen27b serving_test); the gufo binary and all gemma4 targets built.

## Fidelity
Greedy prompt (counting prompt, -t 0 -s 42 -n 256), dash63 binary vs base (batch61) binary: token bytes byte-identical, sha256 ecd355c5a85475871d06bb2d6e193e36862d04cc20caf28942e8f1de2f38520d (257 bytes; greedy2_*.tokens). The short capital prompt also matches (81188d9b...). Raw stdout differs only in the [Model Load] wall-clock line.

## Discipline
- Resident supervisor pid 3453405 alive before and after every GPU run (state.txt, battery logs); never touched. Ollama :11437 untouched.
- All heavy GPU work under flock ~/src/.gufo-sr-gpu.lock, one job at a time; MemAvailable 106 GB at dispatch, >= 96 GB during runs.
- No execution-risk flag encountered.

## Named remainders
1. On the identical plain fixture (tg256 d0), the F16-047-era binary read 19.75 t/s vs 16.03 t/s at f860b8c1, and blended attributed bandwidth fell 210.9 -> 175.9 GB/s. The dashboard makes the regression per-kernel visible (FusedSwiGlu absorbs the GeGLU pass yet reads 201.8 vs 209.2 GB/s for gate_up alone in the old dialect; the fused QKV and epilogue kernels carry non-weight work). Chasing it is a later optimization slice, not a dashboard defect.
2. Attention KV-scan bandwidth stays n/a by design (traffic depends on live depth/layout, not dispatch shape alone); a future slice could attribute it from KV-cache geometry per depth fixture.
3. BASELINE_ROOFLINE.md F32 row is proxy-invalid by construction and says so in place.

*(VM-side copy filed by the keeper 2026-12-03 from the on-device original in ~/src/gufo-f16-bench/dash63/ — byte content as read from disk.)*
