# Llama F1 -- Gufo llama family skeleton (Aesir-side record, 2026-11-30)

Summary of the Gufo forward-work campaign's slice F1 (the T6
dossier's build plan, steps S + the skeleton half of M), banked on
the Gufo fork as branch `yrsa/llama-family-f1` @ `8787dfae`
(off the integrated forward-work head `84d6f553`). Full record:
Gufo repo `docs/internal/models/smollm2/F1_RECORD.md` + `CENSUS.md`.
This file is the Aesir-side summary only (docs-only branch, per the
campaign's bank-both-ways rule); Aesir's build roadmap stays paused
at 127/216 -- this is the knowledge vault being fed, as ordered.

## What landed in Gufo

- The fork's first genuinely new model family: `src/families/llama/`
  (config library) + `src/models/llama/` (extension), mirroring the
  qwen shape. Probe (`ProbeLlamaGguf`) admits arch `llama` on
  facts-derived consistency (no shape list); `ExtractLlamaConfig`
  reads every fact from the file's own metadata (rule L-4).
- Honest boundary: no weights binding (F2), no forward (F3). Past
  the probe, drivers stop at a named not-yet-implemented refusal --
  proven through the built CLI on the real file. Nothing servable.
- Battery: cpu-test 239/241, only the two proven base failures
  (http_server_test, qwen_chat_template_test).

## Census facts Aesir's record predicted, now read from the files

SmolLM2-1.7B-Instruct-heretic i1, both files: 218 tensors / 52 KV
pairs, llama arch, 2048 hidden, 24 layers, 32 heads, 32 KV heads
(MHA), head_dim 64, ffn 8192, ctx 8192, RoPE theta 130000 /
rotary 64, GPT-2 BPE (`pre=smollm`, BOS 1, EOS 2, add_bos false),
tied head (no `output.weight`).

- IQ2_M file (sha256 71b43b8b..., 614,815,872 B): IQ2_S x117 +
  IQ3_S x51 + Q5_K x1 + F32 x49.
- IQ1_S file (sha256 ba83f02c..., 412,309,632 B): IQ1_S x117 +
  IQ2_XXS x24 + Q2_K x27 + Q5_K x1 + F32 x49.
- **Rule L-5 confirmed live in the wild:** `token_embd.weight` is
  Q5_K in BOTH files -- the single Q5_K tensor in each census, not
  the headline IQ type. F2's embedding binding inherits this first.
- Full HF pin verified: repo
  `mradermacher/SmolLM2-1.7B-Instruct-heretic-i1-GGUF` @
  `a8f47ee57219692c133d28e1dfccc9d9168c8494`; tree sizes/LFS ids
  equal the on-disk hashes exactly.

## Carried forward (unchanged from the dossier)

- F3 inherits the head_dim-64 attention question (qwen's graph
  kernel dispatches only {128, 256} and no-ops outside it -- the
  llama probe deliberately does not copy that refusal).
- IQ1_S grades by coherence (T3 criteria), never token-exact (D-01).
- D-03 (Oprius-i1 IQ1_S step-1 anomaly) stays OPEN with its
  comparator-stability re-open path.
