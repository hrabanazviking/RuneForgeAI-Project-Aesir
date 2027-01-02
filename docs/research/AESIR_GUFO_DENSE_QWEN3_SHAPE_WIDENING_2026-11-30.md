# Aesir ⇄ Gufo — Dense Qwen3 Shape Widening Record (2026-11-30)

Forward-work campaign, expansion plan item 4 (dense Qwen3 shape
widening). Gufo fork branch `yrsa/dense-shape-widening` off the
integrated forward-work head 5438fa98. Aesir side: docs/research
only; Aesir's build campaign stays PAUSED at 127/216.

## The generalized admission rule

The Qwen provider probe (`ProbeQwenGguf`) no longer admits dense
qwen3 at exactly one listed shape (2560/36, the Zen-4B shape).
Admission now follows from the dense facts in the file:

- arch `qwen3` AND no `qwen3.full_attention_interval` key AND no
  `qwen3.ssm.*` keys (a qwen3 file with either is hybrid-shaped and
  stays refused by the dense rule);
- geometry present and internally consistent: embedding, block
  count, feed-forward length, attention head count and KV head
  count all present and non-zero; KV heads divide head count;
  head_dim exact (key_length, or embedding/heads); value_length ==
  key_length when present; rope dimension even and <= head_dim
  when present;
- head_dim restricted to {128, 256} — the graph-decode
  online-attention kernel's dispatch set (see audit);
- the extracted config must validate as dense
  (`ExtractQwenConfig` + `ModelConfig::IsDenseQwen()`), so probe
  and config machinery cannot disagree.

Hybrid qwen/qwen2/qwen35/qwen38 admission is byte-identical.
Deliberate test-expectation change, recorded in the test header:
the old "qwen3/2560/28 REFUSE" case was a shape-list artifact; a
consistent dense 2560/28 now ADMITs.

## Silent-no-op audit (standing checklist item 3)

- Graph decode online attention (attention_decode_graph.hip) is
  instantiated only for head_dim 128/256 (head_dim/128 float4
  vectors per lane); other head_dims fall to a telemetry-only
  "none / unsupported_shape" branch leaving output stale — the
  head_dim hazard class from the dense slice. Filed; closed for
  admitted models by construction (the facts rule refuses other
  head_dims). A future 64/96 admission must extend the kernel first.
- Non-graph decode falls back to a generic runtime-head_dim
  baseline kernel (real fallback). Batched long-context attention
  THROWS for head_dim != 256 (loud). Tiled prefill is policy-gated
  with a baseline fallback chain. Fused QK-norm <= 256 with unfused
  fallback. Hybrid 5120 specializations carry generic fallbacks;
  5120 checks in drivers/runner are vision-only.

## Gate results (one per new size class)

Method: census before grading; probe admit on the real file;
in-process bench pp2048/tg128 (gufo bench -r 3, warm, f16 KV);
teacher-forced matched-token spot grade vs llama.cpp CPU
(llama-completion, RAW prompts, -ngl 0, -no-cnv; oracle backend
recorded per row in the evidence JSONs) on the iq2s-regrade-v1
prompts with references generated fresh per model; >= 95% band
(rank <= 2 and sub-logit gap); HTTP side instance on a spare port,
torn down. Evidence JSONs: Gufo fork
`docs/internal/models/qwen3.8-27b/dense-widening-gate/`.

- **Qwen3-0.6B Q8_0** (small class): pin Qwen/Qwen3-0.6B-GGUF @
  23749fef, 639,446,688 B, sha256 9465e63a22add5354d9bb4b99e9011
  7043c7124007664907259bd16d043bb031 (verified exact). Census:
  310 tensors (Q8_0 x197, F32 x113); hidden 1024, 28 layers, ffn
  3072, heads 16/8, head_dim 128, ctx 40960; no interval/ssm keys.
  Bench pp2048 1767.28 ± 16.93 / tg128 140.26 ± 8.97 tok/s.
  Grade: 343 scored, 96.8% in band, median |gap| 0.0 — FAITHFUL.
- **Qwen3-8B Q4_K_M** (large class): pin Qwen/Qwen3-8B-GGUF @
  7c41481f, 5,027,783,488 B, sha256 d98cdcbd03e17ce47681435b51
  50e34c1417f50b5c0019dd560e4882c5745785 (verified exact). Census:
  399 tensors (Q4_K x217, Q6_K x37, F32 x145); hidden 4096, 36
  layers, ffn 12288, heads 32/8, head_dim 128, ctx 40960; dense
  facts. Bench pp2048 491.80 ± 5.72 / tg128 29.32 ± 0.09 tok/s.
  Grade: 286 scored, 96.5% in band, median |gap| 0.0 — FAITHFUL.
- **Zen 2560/36 regression (IQ2_XS, same battery):** 281 scored,
  95.7% in band, median |gap| 0.0 — FAITHFUL; bench 520.21/49.48
  consistent with the banked dense gate. A 3-prompt spot read
  93.8% first; the full battery classifies it as small-sample
  fixture variance (the slice's C++ diff is probe + tests only).

Regression battery (integrated tree + this slice): cpu-test
238/240 — the only failures are the two proven base failures
(http_server_test, qwen_chat_template_test). qwen_probe_test,
qwen_config_test, qwen_dense_weights_test, iq_fixture_gate_test,
qwen_gemm_route_test all pass; the HIP IQ lowbit parity test
passes on the gpu-test build.

Speculative == AR: not behaviourally checkable on either new
artifact (no MTP/nextn tensors); no claim made.

## Lessons banked back to Aesir

1. Shape-list admission rots: every new size becomes a new probe
   patch. Facts-derived admission (presence + consistency +
   config-machinery validation) scales with the family.
2. The silent-no-op audit must include the ADMISSION side: a probe
   that admits a shape whose kernels silently no-op manufactures
   corrupt output. Constrain admission to the dispatch set, or
   extend the kernel — never admit past it.
3. Small spot grades lie by variance: a 146-position spot read
   93.8% where the 281-position battery reads 95.7% on identical
   code. Grade verdicts need a stated minimum sample.
