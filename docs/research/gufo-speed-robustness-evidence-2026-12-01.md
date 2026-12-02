# Aesir evidence — Gufo Speed + Robustness campaign, post-hold session (2026-12-01)

Prepared by the successor coordinator for banking into Project Aesir
`docs/research/` on a `yrsa/` evidence branch (Aesir main untouched; the
build stays PAUSED at 127/216 — vault participation only). Banking of this
file itself is pending Volmarr's word alongside the campaign integrations
(see CAMPAIGN_STATE.md close-out entry, 2026-12-01).

## 1. Decode attention is latency-bound on KV walk window (item 3)

`QwenDecodeOnlineAttentionHalfPtrKernel<128>` walked the KV cache
serially, one wavefront per head, with a 2-position load window:
~0.95 µs/position/launch, linear in context depth, on every path (serve
and bench alike). Widening the load window to 8 positions for
head_dim ≤ 128 (arithmetic order unchanged, output byte-identical)
took serve tg 12.6–15.5 → 30.3 t/s and the depth slope from ~31 to
~11 µs/depth-token. Transferable lesson: at small head_dim the decode
attention cost is load latency, not bandwidth or FLOPs — window width
is the lever. Measurement lesson: the bench's depth-0 tg rows Reset()
and generate from a 16-token prompt, which had manufactured a false
"serve is slower than bench" contrast; depth-matched sweeps on both
paths agreed exactly.

## 2. Tiled prefill admission is a predicate problem (item 6 #1)

Dense Qwen3 (32 Q heads, 8 KV heads, head_dim 128, GQA 4) fell to a
scalar prefill kernel — 89.3% of kernel time at pp4096 — because the
shared admission predicate `IsTiledAttentionSupported` encoded exactly
one shape (24,4,256). Admitting (32,8,128) to the tiled path with the
kernel templated on <HeadDim, Gqa> and scale 1/sqrt(head_dim) gave
pp4096 214.7 → 1195.8 t/s (~5.6×) with greedy output byte-identical to
the scalar oracle. Trap recorded: WMMA shared the same predicate —
widening it alone would have admitted head_dim 128 into a kernel
compiled for 256. A separate `IsWmmaAttentionSupported` now keeps WMMA
at exactly (24,4,256). Any engine with shape-specialised kernels and
shared admission predicates has this same failure shape.

## 3. Ledger category discipline on host-allocator paths (item 6 #2)

`ResourceLedger::Reserve()` throws on the pool-only categories
kBackingAssigned/kBackingMaterialized. The llama runner's hand-rolled
host allocator passed capture payload requests (category
kBackingAssigned) straight to Reserve(), so every component-cache
capture on the llama serve path threw and prefix reuse silently never
happened (captures=0, no error surfaced to the client). Admitting
kBackingAssigned via `ReserveShared()` fixed it: captures succeed on
every request; a 329-token shared-prefix repeat restores 264 tokens
from RAM, repeat prefill 1506 → 469 ms (~3.2×), outputs byte-identical.
Lesson: hand-rolled allocators beside a pooled ledger must translate
categories, and a capture path that fails silently will hide a total
feature loss behind correct-looking outputs. The suite missed it
because no test ran Capture through the runner's real allocate lambda —
proofs must exercise the production wiring, not a parallel one.

## 4. Gemma 4 E4B per-layer embeddings gate the finetune bench (item 11)

The housetuned finetune (Gemma 4 E4B) could not be served by the house
Gufo build at any quantization: the gemma4-gufo-extension rejects
per-layer-embedding (PLE) models at load ("gemma4 per-layer embeddings
are not supported", config.cpp:201) in every branch; its supported set
is the PLE-free 31B / 26B-A4B only. F16 vs Q8_0 vs Q4_K_M on Gufo is
therefore unmeasurable until PLE support lands — registered as an
item 6-style candidate, harness preserved
(~/src/gufo-item11-work/run_rung.sh + bench.py on purpleraider).
Adjacent finding: the resident's extension checkout speaks Extension
API 0.2.14 while mainline d88c9dea speaks 0.3.56 and refuses the old
extension at configure time (a pre-recorded open item in the extension
repo's STATE.md); the bench build used the extension's upstream
API-0.3.x port branch (ext 0.2.0 @ 4b11c6bf). Any future mainline
redeploy of the resident must cross this API gap deliberately.
