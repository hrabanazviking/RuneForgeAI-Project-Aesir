# PREFILL_SHAPES.md — F16-085 prefill shape census (Phase 5 opener)

**Slice:** F16-085. **Date:** 2026-12-04. **Base:** Ugla main
`4a36218b96ef46d7ee9a8c0664c5cc7541f63eef` (worktree
`~/src/gufo-f16-prefill85`, branch `yrsa/f16-085-prefill-shape-census`).
**Machine:** purpleraider (gfx1151). **Fidelity: census** — headers and
dispatch code only; no model was loaded, no GPU work ran. Resident Gufo
supervisor pid 3453405 verified alive and untouched before and after.

## Method

- Shapes counted from GGUF headers on-device with the campaign's
  pure-Python GGUF v3 parser (`~/src/gufo-f16-bench/prefill85/gguf_census.py`),
  never from filenames (the K12 rule; FIXTURES.md's traps stand). Files:
  the 14 FIXTURES.md files (sha256 pins in FIXTURES.md, F16-003) plus the
  resident's model. Zen's five rungs and the F32 oracle share one geometry;
  the ladder's three rungs share one geometry.
- KV dtype is an engine property, not a GGUF property: it is read from
  the tree's cache code (per family, cited per row) and, for the
  resident, from the supervisor's own default (see row R1 note).
- Each shape's current prefill path is named from the dispatch code at
  the base commit, cited file:line per family in §3. "Path" means the
  prefill **attention** road — WMMA / tiled / scalar fallback — with the
  prefill GEMM route noted separately in §4.

## 1. The shape table — every shape the house serves

| # | Shape (family, heads, kv_heads, head_dim) | KV dtype | Served by | Prefill attention path |
|---|---|---|---|---|
| S1 | llama, 8, 4, **8** (derived, see note) | F32 | stories260K F16 (5 layers) | **scalar fallback** — generic kernel |
| S2 | llama, 8, 8, 64 | F32 | synth512 F32 (2 layers) | **scalar fallback** — templated serial |
| S3 | llama, 32, 32, 64 | F32 | SmolLM2 IQ2_M + IQ1_S (24 layers) | **scalar fallback** — templated serial |
| S4 | mistral3, 32, 8, 128 | F32 | Ministral-3-3B Q4_K_M (26 layers) | **scalar fallback** — templated serial |
| S5 | qwen3, 32, 8, 128 | F16 | Zen 4B, all 5 rungs + F32 oracle (36 layers) | **tiled** (conditional, see note) |
| S6 | gemma4 E4B global, 8, 2, 512 | F16 (q8_0 optional) | ladder F16 / Q8_0 / Q4_K_M (7 of 42 layers) | **WMMA** |
| S7 | gemma4 E4B sliding, 8, 2, 256 | F16 (q8_0 optional) | ladder, all 3 rungs (35 of 42 layers) | **WMMA** |
| S8 | gemma4 26B global, 16, 2, 512 | F16 (q8_0 optional) | resident 26B-A4B Q8_0 (5 of 30 layers) | **WMMA** |
| S9 | gemma4 26B sliding, 16, 8, 256 | F16 (q8_0 optional) | resident 26B-A4B Q8_0 (25 of 30 layers) | **WMMA** |

**9 distinct shapes.** Path tally (prefill attention): **WMMA 4 ·
tiled 1 · scalar fallback 4** — plus S5's short-prompt leg, which is
scalar (below).

Notes per row:

- **S1 head_dim 8 is derived, not stated:** stories260K's header carries
  no `attention.key_length`; the llama config derives
  `head_dim = hidden_size / num_attention_heads` = 64/8
  (`src/families/llama/llama_config/llama_config.cpp:71-77`). The file
  also currently refuses to load (`unsupported model architecture for
  prompt`, F16-003 load checks; carried by F16-151) — the path named is
  the road its shape would take.
- **S2** likewise does not load today (tokenizer refuses its
  `ggml.model 'llama'`, F16-003) — censused anyway; the shape is real
  header geometry and the dispatch answer is deterministic.
- **S5 tiled is conditional:** the tiled launcher is attempted only
  when visible context >= 1024 (`kOptimizedAttentionMinBatch`,
  attention_policy.hpp:12) and the shape + F16 KV plane admit it
  (attention_policy.hpp:98-111). Below 1024 visible tokens the same
  shape takes the baseline (scalar-class) launcher — a named leg, not
  a silent one: F16-081 telemetry records it `prefill_baseline` /
  `prefill_online_fp32|fp16`. WMMA attention never takes S5: its
  predicate admits only (24,4,256) (attention_policy.hpp:115-125).
- **S6–S9 KV dtype:** the gemma4 cache format is a runtime option
  (`--kv-cache-type` / `GUFO_KV_CACHE_TYPE`; `kv_cache_format.hpp:19-31`:
  kF16 / kQ8_0 / kQ4_0-reserved), uniform across layers
  (`KvCacheLayerFormat`, kv_cache_format.hpp:297-301). The resident
  runs the F16 default: its supervisor documents "f16 default;
  production KV on this machine is non-compressed"
  (gufo_supervisor.py:25,119-125) and no `GUFO_KV_CACHE_TYPE` is set in
  the resident process environment (read from /proc, this census).
  Both cache formats reach the WMMA prefill stage (the q8_0 road via
  its dequant-tile stage), so the path name does not change with the
  option.
- **S6/S7 layer split:** the ladder header states key_length 512 +
  key_length_swa 256 and a 5-sliding : 1-global pattern
  (`sliding_window_pattern` [T,T,T,T,T,F] repeating; config.cpp:238-239
  reads both dims; config.hpp:33-34,69-70 selects per layer). Global
  layers are 7 of 42 (every 6th), sliding 35. Shared-KV tail: 18 layers
  (header `attention.shared_kv_layers`), PLE dim 256.
- **S8/S9 layer split:** resident header: key_length 512 /
  key_length_swa 256, head_count_kv per-layer [8 x5, 2] repeating with
  the same 5:1 pattern — sliding layers (25 of 30) are (16,8,256),
  global layers (5 of 30) are (16,2,512). Sliding window 1024.
- **S3 is MHA, not GQA** (32 kv_heads = 32 heads, group 1) — it gets
  no grouping benefit from any GQA-aware tiling (matters for F16-092).

## 2. Named scalar-fallback targets (the Phase 5 work list)

Every scalar-fallback shape, named against the slice that owns it:

| Target | Shape(s) | Owning slice |
|---|---|---|
| T1 — llama-family head_dim 64 prefill attention (per-token serial today) | S3 (32,32,64), S2 (8,8,64) | **F16-091** (head_dim 64/96 tiled instantiation or proven-fast specialization) |
| T2 — llama-family head_dim 128 prefill attention, GQA G=4 | S4 (32,8,128) | **F16-092** (GQA-aware prefill tiling), with F16-087's (32,8,128) tile work as the qwen-side sibling |
| T3 — llama-family long-prompt prefill: the per-token loop is quadratic in prompt length on every llama/mistral3 shape | S1–S4 at pp16384-65536 | **F16-093** (long-prompt prefill) |
| T4 — qwen short-prompt baseline leg: S5 falls to the baseline launcher below 1024 visible tokens | S5 (32,8,128), prompts < 1024 | **F16-086** (per-kernel predicate refactor — the floor becomes structural and loud, per F16-081) |
| T5 — stories260K head_dim 8 generic-kernel road | S1 (8,4,8) | **UNOWNED by any Phase 5 slice** — no slice in F16-086…100 targets head_dim 8. Carried as a named remainder to the F16-100 close-out registry; its load failure is separately carried by F16-151 (Phase 9). |

Conditional (non-scalar today, named so the phase watches them):

- gemma4 WMMA prefill declines — for siblings / shared-position /
  live-pack rows, and on the q8_0 road when the V store is absent
  (attention_wmma.hip.cpp:1411-1415) — fall to the KV-11 split
  (tiled-class) road or the single-pass kernel
  (kernels.hip.cpp:1751-1874). Those declines are shape-external
  (drafting/pack state), not shape-based: no censused shape is
  declined for its (heads, kv_heads, head_dim). F16-096 (PLE prefill)
  and F16-090 (hd512 prefill) therefore start from a WMMA-covered
  table: their gates are measurement and overhead, not fallback
  removal — stated plainly so neither slice claims a rescue that
  was not needed.
- qwen WMMA attention admits exactly one shape, (24,4,256), and no
  censused fixture serves it (it is the Qwen 24-head production
  shape, not a fixture shape). F16-088's WMMA GEMM recipe pass is
  GEMM-side; no Phase 5 slice widens WMMA *attention* admission —
  recorded as a census fact, not a gap claim.

## 3. Dispatch evidence (base 4a36218b, read from the tree)

**qwen3 (S5)** — `src/models/qwen/hip/prefill_chunk.cpp`: WMMA tried
first (:379, `LaunchQwenWmmaAttention`); on decline,
`detail::DispatchPrefillAttention` (:397) tries tiled
(`LaunchBatchedAttentionTile`, :400) only at visible_context >= 1024,
else the baseline `LaunchBatchedAttention` (:414). Predicates:
`src/families/qwen/hip_common/attention_policy.hpp` — tiled :98-111
(shapes (24,4,256) and (32,8,128), F16 K+V cache planes required),
WMMA :115-125 ((24,4,256) only), min-batch :12. Kernel-side gates:
`attention_tile.hip:470`, `attention_wmma.hip:663`. KV: the F16
attention plane is the production policy's cache
(`src/models/qwen/hip/arena.cpp:632,913`); F16-009's arithmetic
(147,456 B/token = 36 x 8 x 128 x K+V x 2 B) independently confirms
F16 KV for this shape.

**llama / mistral3 (S1–S4)** — one road for both arches
(`llama_config.cpp:12,58` admits `llama` and `mistral3` to the same
config + forward). Prefill is a per-token loop over the decode
attention launcher: `src/models/llama/gpu_forward.cpp` Prefill calls
`LaunchLlamaAttention` once per token (:470, inside the chunk loop;
decode calls the same launcher at :365). The launcher
(`src/families/llama/kernels/llama_ops.hip`, `LaunchLlamaAttention`)
instantiates templated serial kernels for head_dim {64, 96, 128, 256}
and the generic `AttentionKernel<0>` for every other head_dim; the
F16-081 telemetry in the same function names the generic road
`fallback=true`. There is no WMMA and no batched/tiled prefill
attention anywhere in the llama family (0 `wmma` hits in
llama_ops.hip). KV cache is F32: `float* k_cache` /
`v_cache` (gpu_forward.cpp:36; F16-009 measured SmolLM2 at
393,216 B/token = 24 x 32 x 64 x K+V x 4 B).

**gemma4 (S6–S9)** — `extensions/gemma4/hip/kernels.hip.cpp`:
`Attention` dispatches head_dim 256 / 512 only (:2109-2128, other
dims are a loud throw, as is any grouping outside {2,4,8} in
`LaunchAttention`, :1876-1901). For rows > kSplitRows (16,
kernels.hpp:248) — i.e. prefill — `LaunchAttentionGrouped` (:1751)
first tries `LaunchWmmaPrefillAttention`
(`hip/attention_wmma.hip.cpp:1401-1427`: admits head_dim 256 and
512 for any even grouping, F16 cache directly, q8_0 cache through
the dequant-tile stage), then the KV-11 split road, then the
single-pass kernel. Groupings served: E4B G=4 at both dims,
26B G=2 (sliding) and G=8 (global).

## 4. Prefill GEMM route (context, not the gate)

- qwen3: quant prefill GEMM routes through the BF16-dequant fallback
  + hipBLAS GEMM, not the WMMA GEMM, for the Zen IQ types
  (`src/families/qwen/hip_common/gemm_route.hpp:96-99,111-114`).
  F16-087/F16-088 own this column.
- llama/mistral3: prefill GEMM is the dequant fallback by
  construction — `GemmDeq` dequantizes into F32 scratch, then the
  scalar `DenseGemmKernel` (gpu_forward.cpp:99-112;
  llama_ops.hip:63, launch :569-574). No WMMA GEMM exists in-family.
- gemma4: prefill projections take the WMMA GEMM roads for admitted
  formats (binary16 packed prefill + W8A8; executor.cpp:616-690,
  :730-738) — the extension is WMMA-first on both GEMM and
  attention.

## 5. Gate statement

PREFILL_SHAPES.md names every censused shape's current prefill
path: **9 distinct shapes across 15 files** (14 fixtures + the
resident model; ladder and Zen geometries each counted once) —
**4 WMMA, 1 tiled (with a named scalar short-prompt leg), 4 scalar
fallback**. Every scalar fallback is a named target in §2
(T1–T5); the one target no Phase 5 slice owns (T5, head_dim 8) is
named as such and carried to F16-100. Gate: **PASS**.
