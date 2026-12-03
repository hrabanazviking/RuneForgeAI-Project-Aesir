# GEMV_MAP.md — F16-047 F16 GEMV census-to-kernel map (E4B F16, real F16 path)

**Slice:** F16-047 (Phase 3 opener, measurement only — no code changes, no branch).
**Date:** 2026-12-02. **Machine:** purpleraider (gfx1151, 128 GB unified).
**Build measured:** the crossed build from F16-041/042 — binary
`~/src/gufo-f16-bench/ext-integ/build-gpu/gufo`, sha256
`c839c400df61b2de72db9957a85d913d6848bfd2dc817bc5fc6f8e44be616a99`
(core gufo-dev @ e4a8857b, API 0.3.56 + extension @ 487b3c98). It ran
every bench/profile leg of this slice; no alternative was needed.
**Fixture:** the true F16 rung — `gemma4-e4b-heretic-housetuned.F16.gguf`,
sha256 `b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3`
(re-verified on device before the runs). This is the first GEMV census
on a real F16-weight path; F16-005's substitute-fixture numbers are
carried only as labelled comparison (§4).
**Profiler:** nix rocprofv3 `--kernel-trace` (the working road from
F16-005/F16-033; the chatterbox venv 1.3.0 empty-trace trap avoided).
Traces proven non-empty: d0 trace 46,151,963 B / 155,864 dispatches;
d2048 trace 46,541,040 B / 157,064 dispatches.
**Protocol (F16-004):** `gufo bench -p 128 -n 256 -d <0|2048> -r 1`,
warm, under the flock `~/src/.gufo-sr-gpu.lock`. Decode segment =
the last 255 single-row forwards (segmented on PleGather markers in
Dispatch_Id order — rocprof start timestamps interleave streams and
must NOT be sorted on; Dispatch_Id order is the true launch order).
Every per-layer consumer below counts exactly 10,710 dispatches =
42 layers × 255 tokens, zero unclassified HalfGemv dispatches.
Unprofiled rates on the same build: tg256 **19.75 t/s @ d0**,
**19.29 t/s @ d2048**.
**Roofline denominator:** pure READ **242.2 GB/s** (F16-001).
Achieved GB/s counts the F16 weight stream only (N×K×2 B per
dispatch), the F16-033 convention.
**Resident:** supervisor pid 3666125 alive before/after, never touched.

## 1. The map — decode @ d0 (kernel time 12,460.1 ms / 255 tok = 48.86 ms/tok)

All F16 GEMVs dispatch as `HalfGemvKernel<1>`; the consumer is
identified by grid (= N, the output width) plus sequence position
inside the layer (executor order: QKV → attn_output → gate_up →
down → inp_gate → ple_proj; the three N=2560 GEMVs separate exactly
this way — validated by the exact dispatch counts and by the
per-shape µs pattern).

| Consumer | Shape set (N×K, F16) | Kernel as dispatched | Share of decode kernel time | Avg µs | Weight MB/token | Achieved GB/s | % of 242.2 roofline |
|---|---|---|---:|---:|---:|---:|---:|
| **FFN gate+up (fused)** | 20480×2560 ×42 | HalfGemvKernel<1>, grid 20480 | **43.08%** | 501.19 | 4404.02 | 209.2 | 86.4% |
| **FFN down** | 2560×10240 ×42 | HalfGemvKernel<1>, grid 2560 (2nd per layer) | **18.92%** | 220.11 | 2202.01 | 238.2 | 98.3% |
| **lm_head** (tied embd) | 262144×2560 ×1 | HalfGemvKernel<1>, grid 262144 | **13.04%** | 6371.81 | 1342.18 | 210.6 | 87.0% |
| **Fused QKV** | see §2 ×42 | HalfGemvKernel<1>, grids 2048/3072/4096/6144 | **6.72%** | 78.18 | 660.60 | 201.2 | 83.1% |
| **Attn output** | 2560×2048 ×35 + 2560×4096 ×7 | HalfGemvKernel<1>, grid 2560 (1st per layer) | **4.58%** | 53.27 | 513.80 | 229.7 | 94.8% |
| **PLE ple_proj** | 2560×256 ×42 | HalfGemvKernel<1>, grid 2560 (3rd per layer) | **2.43%** | 28.30 | 55.05 | **46.3** | **19.1%** |
| PLE inp_gate | 256×2560 ×42 | HalfGemvKernel<1>, grid 256 | 0.82% | 9.53 | 55.05 | 137.6 | 56.8% |
| PLE model_proj | 10752×2560 ×1 | HalfGemvKernel<1>, grid 10752 | 0.54% | 265.80 | 55.05 | 207.1 | 85.5% |
| **All HalfGemv** | — | — | **90.13%** | — | 9087.7 | 210.9 blended | 87.1% |

Non-GEMV remainder @ d0: RowSplitAttention 4.52% (both head shapes),
PostFeedForwardNorm 1.73%, PostAttentionNorm 1.19%, QkvPost +
QueryPost ≈1.12%, GeGluPacked 0.37%, PleGateActivate 0.31%,
PleGather 0.04%.

## 2. Sub-shapes (d0; every sub-shape streams at 196–235 GB/s)

Fused QKV (K=2560 throughout; N = q+k+v of the layer's class):
- N=3072 (q2048+k512+v512, 20 own-KV sliding layers): avg 78.00 µs, 201.7 GB/s
- N=2048 (q only, 15 shared-KV sliding layers): avg 53.50 µs, 196.0 GB/s
- N=6144 (q4096+k1024+v1024, 4 own-KV global layers): avg 152.55 µs, 206.2 GB/s
- N=4096 (q only, 3 shared-KV global layers): avg 103.56 µs, 202.5 GB/s

Attn output (N=2560): K=2048 sliding layers avg 46.08 µs, 227.5 GB/s;
K=4096 global layers avg 89.21 µs, 235.1 GB/s.

## 3. Depth @ d2048 — GEMV is depth-flat; attention grows

Decode segment @ d2048: kernel time 12,725.8 ms (49.91 ms/tok).
Every GEMV consumer repeats its d0 numbers within noise
(gate_up 209.4 GB/s / 86.4%, down 238.2 / 98.3%, lm_head 210.2 /
86.8%, QKV 201.5 / 83.2%, attn_output 229.7 / 94.9%, ple_proj
47.3 GB/s / **19.5%**, inp_gate 137.9 / 56.9%, model_proj 206.7 /
85.3%; all HalfGemv 88.19% of kernel time, blended 211.0 GB/s).
The only mover is attention: RowSplitAttention 4.52% → 6.43% of
decode kernel time — the Phase 4 slope, unchanged by anything in
Phase 3's GEMV list.

## 4. Comparison — F16-005 substitute fixtures (labelled, different kernels)

F16-005 ran quant fixtures because no F16 fixture loaded then:
SmolLM2 IQ2_M decode @ d0 was 77.1% GemvQuant; Zen IQ3_XXS was
84.0% GEMV-class summed. The real F16 path is *more* GEMV-bound
than either substitute suggested: **90.13% HalfGemv @ d0**. Zen's
once-per-token lm_head-shaped GEMV read ~1.49 ms/token there;
the E4B F16 lm_head is 6.37 ms/token (262,144 vocab × 2560 —
1.34 GB/token, 13.04% of decode) — the F16-052 candidate is
bigger on the real path than the substitute census implied, but
it already streams at 87.0% of roofline (see §5).

## 5. Gate verdict + named slice candidates

**Gate: PASS.** Per-kernel shape set, time share, achieved GB/s
and % of the 242.2 GB/s roofline are filed above at d0 and d2048
on the real F16 path, from non-empty traces with exact dispatch
counts.

**Under 50% of roofline — exactly one kernel:**

- **ple_proj (2560×256) — 46.3 GB/s, 19.1% of roofline @ d0;
  47.3 GB/s, 19.5% @ d2048.** The same 1.31 MB weight stream as
  inp_gate, transposed: inp_gate (256×2560) runs the identical
  bytes at 137.6 GB/s. The short-K shape (K=256, one 256-wide
  dot per output, 2560 outputs) is latency/occupancy-bound, not
  bandwidth-bound — wide streaming loads alone (F16-048's main
  lever) will not close a 5× gap on a 1.31 MB read. **Named
  candidates:** (a) a short-K specialization under **F16-048**
  (vectorized F16 streaming, per-shape verdict owed for K=256);
  (b) a fusion candidate in the **F16-050** family — fuse
  ple_proj with the PleGateActivate that feeds it and the fused
  finish that consumes it (the F16-033 naming), removing two
  launch+latency boundaries per layer ×42. This confirms and
  quantifies on the crossed build the candidate F16-033 named
  on the F16-029 build (there 42.06 µs / ~31 GB/s; here 28.30 µs
  / 46.3 GB/s — improved, still the map's lone pocket).

**Above the gate line, stated so nobody re-files them as pockets:**
ffn_down at 98.3% of the pure-read roofline is effectively *at*
its limit (F16-052's gate logic applies in reverse: no streaming
win is available where the stream is already saturated);
gate_up (86.4%), lm_head (87.0%, so **F16-052**'s expected win is
small — its gate asks within 15% of the F16-001 streaming rate,
already met at 87.0%), QKV (83.1%) and attn_output (94.8%) all
stream within ~17% of roofline. **F16-048**'s ≥10% kernel-time
cut, if it comes, must come from the ple_proj shape and the
83–87% band, not from down/attn_output. inp_gate (56.8%) clears
the 50% gate but is the second-weakest shape — watch-listed for
F16-048's per-shape verdicts.

**Shape-set scope note:** exactly one true F16 fixture exists
(the E4B ladder rung), so the shape set is E4B's. The Q8_0 /
Q4_K_M rungs share these shapes but dispatch quant GEMV kernels
— out of this slice's F16 scope, as in F16-033.

## 6. Evidence (on purpleraider, ~/src/gufo-f16-bench/gemv-map/)

`run.sh` + `run.log` + `state.txt` (flock, resident, MemAvailable,
binary + fixture sha256); `bench_{d0,d2048}_{plain,prof}.log`;
`prof_dec_d0/`, `prof_dec_d2048/` (kernel-trace CSVs);
`agg.py` (Dispatch_Id-order sequence attribution) + `agg.txt` +
`agg_result.json`; `agg_sub.py` + `agg_sub.txt` (sub-shapes).
