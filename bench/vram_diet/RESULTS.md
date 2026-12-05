# V-1 — VRAM DIET (host-side placement for lookup-only tensors) — RESULTS

Base: unified `main` @ `70f43383` (ls-remote verified). Branch
`yrsa/vram-diet`, worktree `~/ai/aesir-vdiet-wt` on purplelongship
(RTX 2060, sm_75). Model: llmfan46 gemma-4-E2B heretic Q4_K_M,
3,427,879,136 B file. Evidence: laptop
`~/aesir-speed-benchmark/results/vram-diet/`. Volmarr's blanket
implementation permission (2026-12-05 ~00:42 EST) covers this slice.

## 1. Footprint census (GGUF tensor table, parsed from disk)

Total tensor bytes 3,412,060,300 (3,254.0 MiB); the serve's device
footprint OFF was 3,502 MiB per-process (nvidia-smi; 3,478 MiB
whole-GPU sampling at Checkpoint 3 / F-1) = weights 3,254 MiB +
KV 108 MiB (ctx 8192) + activations/sampler/scratch ~140 MiB.

| class | bytes | MiB | placement verdict |
|---|---|---|---|
| per_layer_token_embd (PLE), Q6_K 262144x8960 | 1,926,758,400 | 1,837.5 | **LOOKUP-ONLY** — read only by `embed()` gather, one 8,960-element row per token |
| token_embd, Q6_K 262144x1536 | 330,301,440 | 315.0 | NOT lookup-only: tied lm_head — `matvec("token_embd.weight", ...)` streams it every token (line 1234); stays device-resident |
| per_layer_model_proj, BF16 | 27,525,120 | 26.3 | matvec; stays |
| ffn_gate/up (35 layers) | — | 556.9 | matvec; stays |
| ffn_down | — | 341.1 | matvec; stays |
| attention (q/k/v/o) | — | 161.7 | matvec; stays |
| norms / rope / misc | — | 41.8 | stays |

The lookup-only set is exactly the PLE table: **1,837.5 MiB, 54% of
all tensor bytes**. This matches llama.cpp's split for the same file
(CPU-mapped 2,152.50 MiB = PLE 1,837.5 + token_embd lookup copy
315.0; Aesir needs no host copy of token_embd because its device
copy already serves both the input gather and the lm_head matvec).

## 2. The change

`--vram-diet on|off` (chat + serve CLIs; `VramDietConfig` in the
established flag style; configuration logged at serve start).
When ON, at session construction: the device weights buffer is
allocated compacted (file bytes minus the PLE span), uploaded in
two segments via the existing `upload_cuda_bytes_at`, and every
tensor stored after the PLE span has its device offset shifted by
the PLE byte count (the PLE entry keeps its file offset — its only
reader becomes the host gather). `embed()` for the PLE tensor
dequantizes the token's row on the host from the file mmap using
`packed_value` — the device kernel's own per-element arithmetic,
no reduction — into a pinned host buffer (8,960 floats, 35 KiB),
copies it into the activation arena on the session stream, and
synchronizes before the buffer can be reused. Values are therefore
bit-identical by construction. Everything else stays
device-resident; no kernel changed. Diet ON with no PLE tensor
raises loudly (no silent fallback).

## 3. Correctness gate — ALL PASS

- Greedy chat (temp 0, short prompt): byte-identical ON vs OFF at
  512 AND 1024 tokens, two ABBA rounds, each side self-stable.
- Deep prompt (~1.8k tokens, pack doc 4 text): byte-identical ON
  vs OFF over prefill + 512 greedy tokens (walls 205.28 vs 206.76 s).
- `test_gemma4_prefill` PASS (262,144 logits bit-exact) — run
  diet-OFF on the flag build and re-run after the default flip
  (diet-ON inside) — see section 5.
- `test_local_protocol` PASS · `test_gemma4_prompt_prefix` PASS ·
  `test_dense_residency` PASS (S-050 discipline, CUDA_VISIBLE_DEVICES=).
- Pack ON (full 29-doc, production payload, one serve, flash ON):
  **26/29 parses, 632 entities, failure set {1994 malformed, 3188
  malformed, 3785 http_error} — identical to Checkpoint 3 in every
  particular.** Zero refusals. Doc wall sum 1,159.5 s.

## 4. The trade table (measured, flash ON both sides)

| measure | OFF | ON | delta |
|---|---|---|---|
| Serve VRAM (per-process, nvidia-smi) | 3,502 MiB | **1,664 MiB** | **-1,838 MiB (-52.5%)** = the PLE bytes exactly |
| Device weights buffer | 3,427,879,136 B | 1,501,120,736 B | -1,926,758,400 B |
| Decode marginal (chat-CLI ABBA x2, 512/1024) | mean 1024-wall 33.77 s | mean 33.28 s | within noise (pair spread +/-4.5% from box contention; no cost resolvable) |
| TTFT (pack doc 4, streamed, serve) | 31.58 s | 31.93 s | +0.35 s (+1.1%), noise class |
| Pack doc wall sum | 1,234.5 s (CP3 total) | 1,159.5 s | no regression |
| Host RAM cost | — | PLE stays in the file mmap (demand-paged; ~2 pages touched per token gather) + 35 KiB pinned staging buffer | — |
| Per-token gather traffic over PCIe | 0 | 35 KiB H2D (one 8,960-float row) | negligible vs 1.48 GB/token device weight stream |

## 5. Ship verdict — DEFAULT ON

Footprint materially down (-52.5% of serve VRAM) AND decode within
noise on every measure taken -> per the slice's ship terms the
diet ships as the default (`VramDietConfig` default ON;
`--vram-diet off` restores the all-resident placement exactly and
is proven byte-identical to it). Post-flip verification: engine
rebuilt, `test_gemma4_prefill` re-run with the diet active inside
(bit-exact PASS), no-flag chat byte-identical to explicit-ON and
to explicit-OFF outputs, no-flag serve VRAM spot 1,664 MiB class.

Named rows: **V1-CENSUS-1** (token_embd is NOT lookup-only on this
engine — the tied lm_head matvec streams it; any future diet
extension that moves it must split the lm_head copy from the
lookup copy as llama.cpp does). **V1-NOISE-1** (chat-CLI marginal
on this box carries +/-4.5% pair spread under neighbouring crews'
CPU load; the campaign's decode verdicts should keep using ABBA
means, never single pairs).

Cleanup: worktree clean, no serves, :11440 free, GPU 1 MiB,
production Ollama (pid 2509) untouched; bifrost.service not
touched (not observed this slice). Clock/governor changes skipped
(root prompt); conditions identical across compared runs. No
Docker, no permanent services, no force-push, no history rewrite.
