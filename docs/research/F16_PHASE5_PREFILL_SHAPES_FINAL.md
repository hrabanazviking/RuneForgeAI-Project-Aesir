# PREFILL_SHAPES_FINAL.md — F16-085 shape table re-issued at Phase 5 close (F16-100)

**Slice:** F16-100 (Phase 5 close-out). **Date:** 2026-12-05.
**Source table:** PREFILL_SHAPES.md (F16-085 census, in-tree
`docs/internal/PREFILL_SHAPES.md` @ Ugla main
`026964ac6f6eff4f8c0a1c9b9cdf5cb536c82183`; VM copy in this folder,
11,270 B). **Final paths** are taken only from the F16-086…099
slice records in this folder — every row cites its record. Tree at
close: Ugla main `026964ac` (F16-093…098 integrated,
INTEGRATION_2026-12-05_F16-093-098.md; F16-099 measurement-only on
that main, DELTA_PREFILL.md).

**Gate (roadmap F16-100):** the shape table re-issued with every
shape's final path; no silent scalar fallbacks remain unlisted.
**Verdict: GATE PASS** — every shape's final path is named below,
and every scalar fallback that remains is listed loudly in §2
(three attention legs + one GEMM-side leg). None is silent: each
carries its owning record and its road forward.

## 1. The shape table — final paths after Phase 5

| # | Shape (family, heads, kv_heads, head_dim) | KV | F16-085 path | **FINAL path (Phase 5 close)** | Source |
|---|---|---|---|---|---|
| S1 | llama, 8, 4, 8 (stories260K F16) | F32 | scalar fallback — generic kernel | **scalar fallback — generic `AttentionKernel<0>` — UNCHANGED** (target T5 was unowned by any Phase 5 slice; the fixture is also load-blocked, F16-003, carried by F16-151) | F16-085 §2 T5; no 086–099 record touches head_dim 8 |
| S2 | llama, 8, 8, 64 (synth512 F32) | F32 | scalar fallback — templated serial | **batched specialization** — `PrefillAttentionKernel<64>` via `LaunchLlamaPrefillAttention` (owns head_dim {64,96}, telemetry `llama_prefill_batched`, fallback=false). Dispatch-level path: the fixture itself remains load-blocked (tokenizer, F16-003), so no end-to-end run exists — stated, not hidden | F16-091_RECORD.md |
| S3 | llama, 32, 32, 64 (SmolLM2 IQ2_M + IQ1_S) | F32 | scalar fallback — templated serial | **batched specialization** — same F16-091 road as S2; memcmp byte-identical vs the scalar oracle; 5.30× @512 (50,069→265,237 rows/s), 5.41× @2048, 3.05× @4096. **Leaves the scalar-fallback column** | F16-091_RECORD.md |
| S4 | mistral3, 32, 8, 128 (Ministral-3-3B Q4_K_M) | F32 | scalar fallback — templated serial | **GQA group-batched tiling** — `PrefillGqaAttentionKernel<kGroup>` via `LaunchLlamaPrefillGqaAttention` (head_dim 128, group ∈ {2,4,6,8}; KV tile loaded once per group: traffic ÷ group factor); G=4 kernel speedups 2.70× @512 / 2.38× @2048 / 2.75× @4096 vs the per-token road; A-111 vs FP64 oracle ≤3.9e-08. Long-prompt legs measured to 65536 rows at F16-093 (e2e pp65536 TIMEOUT, named there). **Leaves the scalar-fallback column** | F16-092_RECORD.md; F16-093_RECORD.md |
| S5 | qwen3, 32, 8, 128 (Zen 4B, all rungs + F32 oracle) | F16 | tiled (≥1024 visible ctx); scalar-class baseline leg <1024 | **tiled** at ≥1024 visible context — admission now structural: per-kernel predicate tables + `ClassifyPrefillAttention`, a shape admitted nowhere records `prefill_unadmitted` telemetry before the baseline launcher throws (F16-086). **F16 weights admitted to the tiled road** (F16-087: validate-prefill top1_match=yes, tiled telemetry ×108 @ rows 2048). GEMM side: dense F16 WMMA GEMM (F16-088) + shape-keyed hand-vs-library dispatch data (F16-089). **<1024 leg: baseline (scalar-class) launcher — REMAINS, now loud/structural** (see §2) | F16-086 / 087 / 088 / 089_RECORD.md |
| S6 | gemma4 E4B global, 8, 2, 512 (ladder, 7/42 layers) | F16 (q8_0 opt) | WMMA | **WMMA** — head_dim 512 recipe pass at F16-090 (AITER blocking lesson, smaller BLOCK_M; depth-graded at 4096/16384, no fallback taken); PLE gather fused into the prefill norm+combine stage at F16-096 (PLE overhead ≈3.0% of prefill @pp2048) | F16-090_RECORD.md; F16-096_RECORD.md |
| S7 | gemma4 E4B sliding, 8, 2, 256 (ladder, 35/42 layers) | F16 (q8_0 opt) | WMMA | **WMMA — unchanged.** No Phase 5 slice altered this shape's attention road (chunked-prefill pass width beside decoders tuned 512→256 at F16-095 is a scheduling change, not a path change) | F16-085 §1; F16-095_RECORD.md |
| S8 | gemma4 26B global, 16, 2, 512 (resident, 5/30 layers) | F16 (q8_0 opt) | WMMA | **WMMA** — F16-090 covers both production groupings (4 and 8) at head_dim 512; vision-prefill interaction measured with no regression at F16-097 (before/after Phase 5 prefill changes, outputs byte-identical) | F16-090_RECORD.md; F16-097_RECORD.md |
| S9 | gemma4 26B sliding, 16, 8, 256 (resident, 25/30 layers) | F16 (q8_0 opt) | WMMA | **WMMA — unchanged** (as S7) | F16-085 §1 |

**Final tally (prefill attention): WMMA 4 · tiled 1 (with a named
scalar-class short-prompt leg) · batched specialization 2 ·
GQA group-batched tiling 1 · scalar fallback 1 (S1, listed in §2).**
At F16-085 the tally was WMMA 4 · tiled 1 · scalar fallback 4.

## 2. Scalar fallbacks that REMAIN — listed loudly (none silent)

1. **S1 — llama (8,4,8), stories260K head_dim 8: generic-kernel
   scalar fallback, UNCHANGED and UNOWNED.** F16-085 target T5 was
   owned by no Phase 5 slice and no F16-086…099 record touches
   head_dim 8. The fixture also does not load today
   (`unsupported model architecture for prompt`, F16-003); its load
   failure is carried by F16-151 (Phase 9). The path named is the
   road its shape would take.
2. **S5 short-prompt leg — qwen3 (32,8,128) below 1024 visible
   tokens: baseline (scalar-class) launcher.** F16-086 (target T4)
   made this floor structural and loud — per-kernel predicate
   tables, `ClassifyPrefillAttention`, and `prefill_unadmitted`
   telemetry before any throw — it did not remove the leg. It is a
   named, telemetry-visible leg, not a silent fallback.
3. **Non-censused — llama head_dim 256 prefill: per-token loop.**
   No censused fixture serves head_dim 256 in the llama family;
   F16-091 remainder (2) and F16-092's scope statement both record
   it remains on the per-token loop (correct; unbatched). Listed
   here so the loop's survival is on the record, not discovered
   later.
4. **GEMM-side (not attention) — below-floor dense GEMM shapes
   (N<256 chunk tails): rocBLAS fallback in production.**
   DISPATCH_RULES.md (F16-089) assigns these shapes to hipBLASLt in
   the dispatch data (LT-best 13.24–13.66 TFLOPS vs the wired
   rocBLAS fallback's 2.96–3.85), but no F16 hipBLASLt launcher
   exists in-tree (the in-tree `HipblasLtGemm` is BF16-only), so
   they are not yet routed; `ResolveDenseGemmDispatch` already
   returns library ownership, so a future launcher slots in with
   no rule change. Affected GEMMs are launch-scale (~0.06–0.6 ms).

## 3. GEMM-route column at close (F16-085 §4, updated)

- **qwen3:** quant prefill GEMM unchanged in kind (BF16-dequant +
  hipBLAS for the Zen IQ types; F16-099 confirms Zen prefill rates
  unchanged within the ±3% null band). The F16-weight road gained
  the hand dense WMMA GEMM (F16-088: F16-087's named pp4096 gap
  closed — 1571.76 t/s, 115% of the IQ1_S reference) with per-shape
  hand-vs-library dispatch as data (F16-089 / DISPATCH_RULES.md).
- **llama/mistral3:** prefill GEMM remains the dequant road by
  construction, now served by the generalized session
  BF16-expansion cache (F16-094: dequant launches per 5000-token
  prefill 336 uncached → 168 cold → 0 warm; outputs byte-identical
  cached vs disabled). F16-099 measures the family materially
  faster at every comparable cell (SmolLM2 IQ2_M +12.87/+38.13/
  +74.79% at pp512/2048/4096; Ministral Q4_K_M +5.48/+13.90/
  +33.31%) with fidelity PASS 9/9.
- **gemma4:** WMMA-first on GEMM and attention, unchanged in kind;
  PLE gather fused into prefill norm+combine (F16-096).

## 4. Sourcing note

Every final path above traces to a named slice record in this
folder (column 6). No shape's final path had to be marked
UNSOURCED. Where a record's evidence is kernel-level rather than
serve-level (F16-090 remainder 1, F16-091 remainder 1), that
limitation is carried in F16-100_RECORD.md's remainder registry,
not smoothed over here.
