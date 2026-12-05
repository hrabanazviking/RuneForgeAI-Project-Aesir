# F16-091 RECORD — Prefill attention for head_dim 64/96 (Phase 5)

**Date:** 2026-12-05 ~04:53–05:15 EST. **Worker:** keeper-dispatched slice worker.
**Base:** F16-090 branch head `3e33baf16fc83b792ae0ee988f720b0c1e2ec8f7` (090 banked, not yet integrated; fork main untouched at b05c2d2d).
**Branch:** `yrsa/f16-091-prefill-attn-64-96` @ **23c262d82d4898a2cdd3d616263d22d91344ce34** (ls-remote verified; single commit, 5 files, +327/−5).
**Worktree:** `~/src/gufo-f16-attn64-91` (purpleraider). **Bench/evidence:** `~/src/gufo-f16-bench/attn64-91/` (build.log build_exit=0, `final/` battery).
**Machine:** purpleraider, gfx1151, up 20 days, MemAvailable ~115 GiB. GPU flock `~/src/.gufo-sr-gpu.lock` held for every GPU run, free at close. Resident Gufo supervisor pid **3453405** verified alive before and after, untouched. Ollama :11437 untouched.

## Starting truth (F16-085 census §2/§3)

The llama-family small end sat in the scalar-fallback column: S3 SmolLM2
(32,32,64), S2 synth (8,8,64), and the templated head_dim 96 road all
prefilled through a per-token loop in `LlamaGpuForward::Prefill` calling
the single-query decode kernel `LaunchLlamaAttention` once per token —
num_heads blocks of head_dim threads per launch, GPU nearly empty, and
quadratic in prompt length. No censused head_dim 96 fixture exists; 96
is the templated instantiation F16-072 added, covered here at kernel
level like the 64 shapes.

## Decision by profile (roadmap: tiled vs scalar, decided by numbers)

The prefill chunk loop already stores the whole chunk's K/V
(`LaunchLlamaStoreKv` with tcount) before the attention loop, so the
serial kernel's per-token work is embarrassingly parallel across
tokens. The chosen road is therefore a **proven-fast scalar
specialization**: a batched launch whose every block runs the serial
kernel's exact arithmetic — no tiled/WMMA rewrite, whose different
reduction order could not meet this slice's byte-identical fidelity
rule. Bench (below) confirms the choice: 3.05–5.41× on the MHA 64
shape, 26.06× on the GQA 96 shape, from occupancy alone.

## What was built

1. **`PrefillAttentionKernel<64>` / `<96>`** (`llama_ops.hip`): one
   block per (token, head); same 2048-position tile loop, same
   thread-0 serial softmax pass, same scalar-register accumulation
   order as `AttentionKernel<kHeadDim>` (non-DPP production path).
2. **`LaunchLlamaPrefillAttention`** (ops.hpp + llama_ops.hip): owns
   head_dim {64, 96} only; declines (returns false) for any other
   head_dim, an empty batch, or the F16-074 DPP experiment (no batched
   instantiation; its reduction order differs from the serial oracle).
   Records telemetry `llama_prefill_batched`, fallback=false.
3. **Prefill wiring** (`gpu_forward.cpp`): the chunk attention loop
   first tries the batched road (all chunk K/V already stored); any
   decline keeps the original per-token loop, unchanged.
4. **New standing battery** `llama_prefill_attention_small_test`:
   byte-identity vs the per-token serial oracle + telemetry proof +
   depth benches (below).

## Gate evidence (final battery, under the flock)

**Fidelity — byte-identical vs scalar oracle (memcmp over the full
output), roadmap rule met exactly:**

| shape (heads, kv, dim) | pos0 / rows | result |
|---|---|---|
| 32, 32, 64 (S3 SmolLM2) | 0 / 300 | BYTE-IDENTICAL |
| 8, 8, 64 (S2 synth) | 100 / 129 | BYTE-IDENTICAL |
| 32, 32, 64 (S3, across the 2048 tile edge) | 2500 / 200 | BYTE-IDENTICAL |
| 8, 2, 96 (GQA, across the tile edge) | 1900 / 200 | BYTE-IDENTICAL |
| 32, 8, 96 (GQA group 4) | 0 / 64 | BYTE-IDENTICAL |

Telemetry asserted per shape: last record `llama_prefill_batched`,
fallback count 0.

**Speed — the shapes leave the scalar-fallback column with numbers**
(kernel-level full-prefill attention, min-timed; TF counts QK+PV causal):

| shape | rows | serial | batched | speedup |
|---|---|---|---|---|
| (32,32,64) | 512 | 10.23 ms · 50,069 rows/s · 0.105 TF | 1.93 ms · 265,237 rows/s · 0.557 TF | **5.30×** |
| (32,32,64) | 2048 | 198.98 ms · 10,292 rows/s · 0.086 TF | 36.81 ms · 55,640 rows/s · 0.467 TF | **5.41×** |
| (32,32,64) | 4096 | 1044.75 ms · 3,921 rows/s · 0.066 TF | 343.00 ms · 11,942 rows/s · 0.200 TF | **3.05×** |
| (8,2,96) | 2048 | 152.68 ms · 13,413 rows/s · 0.042 TF | 5.86 ms · 349,508 rows/s · 1.100 TF | **26.06×** |

**Battery: 11/11 rc=0** — llama_prefill_attention_small (new),
llama_attention_kernel, llama_attention_head_dim_small,
llama_attention_telemetry, llama_attention_regression,
llama_attention_consistency, llama_chunked_prefill_boundary,
llama_gpu_forward, llama_attention_context,
llama_attention_wide_head, gemma4_prefill_attention_512 (F16-090
neighbour). GPU build exit 0.

## Gate verdict

**PASS.** The F16-085 scalar-fallback shapes for head_dim 64 (S2, S3)
and the templated 96 road now take a batched prefill launch with
measured 3.05–26.06× attention speedups, byte-identical to the scalar
oracle on every graded shape. Named remainders: (1) gate evidence is
kernel-level (the Phase 4/5 attention-slice precedent) plus the
end-to-end llama_gpu_forward + chunked-prefill batteries — no
serve-level SmolLM2 pp run was made this slice; (2) head_dim 128/256
prefill still takes the per-token loop — F16-092's GQA tiling owns
the 128 shape (S4) and the loop remains correct for 256; (3) the
batched kernel inherits the serial kernel's per-block score-tile
design, so very deep single-chunk positions still tile at 2048 —
long-prompt behaviour is F16-093's column.
