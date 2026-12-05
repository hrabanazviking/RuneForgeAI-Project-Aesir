# F16-092 RECORD — GQA-aware prefill tiling (Phase 5)

**Date:** 2026-12-05 ~05:10–05:45 EST. **Worker:** keeper-dispatched slice worker.
**Base:** F16-091 branch head `23c262d82d4898a2cdd3d616263d22d91344ce34` (branch `yrsa/f16-091-prefill-attn-64-96`, ls-remote verified at dispatch; 091 banked, not yet integrated; fork main untouched at b05c2d2d — 088–092 now 5 banked slices ahead of main, at the integration threshold; this slice did NOT integrate, per its brief).
**Branch:** `yrsa/f16-092-gqa-prefill` @ **a2e6d4d8ea3d0ad222c1d4af6a65788be391626d** (ls-remote verified; single commit, 5 files, +453/−5).
**Worktree:** `~/src/gufo-f16-gqa92` (purpleraider). **Bench/evidence:** `~/src/gufo-f16-bench/gqa92/` (build.log build_exit=0, `final/` battery + regression solo rerun).
**Machine:** purpleraider, gfx1151, up 20 days, MemAvailable ~115 GiB. GPU flock `~/src/.gufo-sr-gpu.lock` held for every GPU run, free at close. Resident Gufo supervisor pid **3453405** verified alive before and after, untouched. Ollama :11437 untouched.

## Scope, stated plainly (base/scope per the brief)

F16-091's record names head_dim 128 prefill as this slice's territory
(remainder 2: "head_dim 128/256 prefill still takes the per-token
loop — F16-092's GQA tiling owns the 128 shape (S4)"). This slice
therefore works the **llama family's head_dim 128 prefill** — the
roadmap's "tiled kernel" for this family is the llama prefill
attention schedule F16-091 built (its 128 shape was never batched).
The group-batched tile schedule is implemented there, templated on
the GQA group, measured at the roadmap's G=4 and G=6. head_dim 256
prefill remains on the per-token loop (correct; not this slice).

## Starting truth

Both existing prefill schedules re-load the same KV tile once per
query head: the per-token `LaunchLlamaAttention` loop launches one
block per head, and F16-091's batched kernel one block per
(token, head) — a GQA group of G heads therefore reads its KV head's
tile G times per token in the schedule. For head_dim 128 (Llama-3
class, G=4 in production) prefill additionally had no batched road
at all: it took the per-token loop.

## What was built

1. **`PrefillGqaAttentionKernel<kGroup>`** (`llama_ops.hip`,
   head_dim 128): one block per (token, kv_head). The block stages
   the group's Q rows in shared memory once, then walks
   1024-position tiles a single time for all kGroup heads: each K
   element is read once per block and dotted against every head of
   the group from the staged Q; each V element is read once per
   block (by the thread owning its dimension) and accumulated into
   every head. Online softmax keeps the serial kernel's per-tile
   structure (thread-0 pass, same expf, per-head alpha/sum/max
   published through shared meta and folded redundantly by every
   thread, mirroring the serial kernel's replicated state).
2. **`LaunchLlamaPrefillGqaAttention`** (ops.hpp + llama_ops.hip):
   owns head_dim 128 with group ∈ {2, 4, 6, 8} only; declines
   (returns false) for any other head_dim or group, group 1, an
   empty batch, a non-divisible head count, or the F16-074 DPP
   experiment. Telemetry `llama_prefill_gqa_grouped`, fallback=false.
3. **Prefill wiring** (`gpu_forward.cpp`): the chunk attention step
   tries the group-batched road first (all chunk K/V already stored
   by `LaunchLlamaStoreKv`); any decline falls through to F16-091's
   batched road, then to the original per-token loop, both unchanged.
4. **New standing battery** `llama_prefill_attention_gqa_test`:
   A-111 grading + decline checks + telemetry proof + benches with
   the schedule KV-traffic model printed per shape.

## Gate evidence (final battery, under the flock)

**Fidelity — A-111 band (roadmap rule): FP64 oracle, prefill band
1e-2; max abs err over sampled rows × heads:**

| shape (heads, kv, dim) | pos0 / rows | FP64 oracle max abs | vs serial oracle max abs |
|---|---|---|---|
| 32, 8, 128 (G=4) | 0 / 300 | 3.945e-08 | 2.980e-08 |
| 32, 8, 128 (G=4, tile edges) | 2500 / 200 | 3.453e-08 | 6.519e-08 |
| 24, 4, 128 (G=6) | 0 / 300 | 3.224e-08 | 2.980e-08 |
| 24, 4, 128 (G=6, tile edges) | 1900 / 200 | 3.961e-08 | 6.706e-08 |
| 16, 2, 128 (G=8 sanity) | 0 / 64 | 4.197e-08 | 2.980e-08 |

All five shapes PASS with ~5 orders of magnitude of margin — the
1024-tile online-softmax rescaling cadence is the only arithmetic
difference from the serial oracle, and it rounds at float noise.
Telemetry asserted per shape: last record
`llama_prefill_gqa_grouped`, fallback count 0. Declines verified:
group 3, group 1, head_dim 64, empty batch all return false.

**KV DRAM traffic per prefill token — the gate's headline:** in the
schedule, the grouped kernel loads each KV tile exactly once per
group where the per-head schedules load it G times, so traffic per
token falls by exactly the group factor (mean over a causal chunk
from position 0; bytes/token at rows=4096: G=4 — 8,390,656 per-head
→ 2,097,664 grouped, ratio 4.0×; G=6 — 12,585,984 → 2,097,664,
ratio 6.0×; the battery prints the model per bench row). This is a
schedule-exact count (loads per block by construction), not a
hardware counter: DRAM-level counters were not collected this
slice, and L2 residency already absorbs part of the per-head
redundancy in practice — which is why the measured time gains
below sit under the traffic factor, filed plainly.

**Speed — pp gains filed (kernel-level full-prefill attention,
min-timed; TF counts QK+PV causal; baseline = the per-token
production road for head_dim 128):**

| shape | rows | serial | grouped | speedup |
|---|---|---|---|---|
| (32,8,128) G=4 | 512 | 10.77 ms · 47,526 rows/s · 0.200 TF | 3.99 ms · 128,317 rows/s · 0.539 TF | **2.70×** |
| (32,8,128) G=4 | 2048 | 151.05 ms · 13,559 rows/s · 0.228 TF | 63.41 ms · 32,298 rows/s · 0.542 TF | **2.38×** |
| (32,8,128) G=4 | 4096 | 802.47 ms · 5,104 rows/s · 0.171 TF | 291.66 ms · 14,044 rows/s · 0.471 TF | **2.75×** |
| (24,4,128) G=6 | 512 | 8.97 ms · 57,105 rows/s · 0.180 TF | 3.64 ms · 140,471 rows/s · 0.443 TF | **2.46×** |
| (24,4,128) G=6 | 2048 | 133.19 ms · 15,376 rows/s · 0.194 TF | 60.16 ms · 34,041 rows/s · 0.429 TF | **2.21×** |
| (24,4,128) G=6 | 4096 | 544.56 ms · 7,522 rows/s · 0.189 TF | 243.73 ms · 16,805 rows/s · 0.423 TF | **2.23×** |

**Battery: 12/12 green** — llama_prefill_attention_gqa (new),
llama_prefill_attention_small (F16-091 neighbour), llama_attention_kernel,
llama_attention_head_dim_small, llama_attention_telemetry,
llama_attention_regression, llama_attention_consistency,
llama_chunked_prefill_boundary, llama_gpu_forward,
llama_attention_context, llama_attention_wide_head,
gemma4_prefill_attention_512 (F16-090 neighbour). GPU build exit 0.
One honest note: in the battery sequence,
llama_attention_regression's dim-64 marginal-slope timing check
tripped (5.46 GB/s, a decode-path check this slice does not touch)
immediately after the heavy gqa/small prefill tests; the solo
rerun under the flock PASSED (17.97 GB/s, rc=0,
`final/regression_rerun1.log`) — classified a load/contention
artifact of the sequence, in the campaign's established pattern,
not a regression.

## Gate verdict

**PASS.** Prefill attention at head_dim 128 now exploits GQA
grouping in its tile schedule: KV traffic per prefill token drops
by exactly the group factor in the schedule (4.0× at G=4, 6.0× at
G=6), pp gains of 2.21–2.75× are filed at both roadmap shapes,
and fidelity grades A-111 with ~1e-8 errors against the FP64
oracle. Named remainders: (1) gate evidence is kernel-level (the
Phase 4/5 attention-slice precedent) plus the end-to-end
llama_gpu_forward + chunked-prefill batteries — no serve-level
pp4096 run was made this slice; (2) DRAM hardware counters were
not collected — the traffic claim is schedule-exact, with the L2
caveat filed above; (3) head_dim 256 prefill and groups {1,3,5,7}
remain on the prior roads by design; (4) fork main is now 5
banked slices behind the phase tip (088–092) — the keeper's
main-integration duty threshold is reached; integration itself
was outside this slice's brief.
