# LOAD_SURFACE.md — F16-013 extension load-surface audit

**Slice:** F16-013 (Phase 0). **Date:** 2026-12-01 ~23:00 EST.
**Target:** `~/src/gemma4-gufo-extension` on purpleraider, branch
`yrsa/gufo-speedups` @ 4a42e3a3d530bdf6cc9830cea85ed9a5ac2a7914
(read live from the device; files audited in full: config.cpp 325 lines,
weights.cpp 326 lines).
**Method:** every `Fail()` call site enumerated from source (the two
`Fail` definitions — config.cpp:20, weights.cpp:74 — are mechanisms, not
rejection sites, and are not counted). Supplementary loader files
(engine.cpp `Model::Load`, hip/device_model.cpp) audited separately in §4.

## Headline counts

**42 rejection sites in config.cpp + weights.cpp:**
config.cpp 30, weights.cpp 12.
By class: **PLE 1 · per-layer-width 4 · shape 16 · other 21.**

The single PLE site is config.cpp:201 — the Phase 1 gate. But see §5:
removing it alone does NOT make a PLE model load correctly, because
weights.cpp never binds any PLE tensor and the F16 embedding format is
not admitted. Both facts are load-surface, recorded here.

## 1. config.cpp — Reader helpers (8 sites)

| Line | Exact message (prefix) | Trigger | Class |
|---|---|---|---|
| 39 | `missing or invalid GGUF integer <key>` | required U32 metadata absent or wrong type (also: optional key present but invalid) | other |
| 52 | `missing or invalid GGUF float <key>` | required F32 metadata absent, wrong type, or non-finite | other |
| 63 | `missing GGUF array <key>` | required array metadata absent | other |
| 72 | `negative GGUF array value <key>` | signed array entry < 0 | other |
| 78 | `GGUF array must contain integers: <key>` | array element type is neither u64 nor i64 vector | other |
| 89 | `missing GGUF value <key>` | PerLayer key absent entirely | other |
| 100 | `<key> must describe every layer` | PerLayer array length ≠ block_count | per-layer-width |
| 106 | `<key> has an invalid entry` | PerLayer entry is 0 or > 0xFFFFFFFF | other |

## 2. config.cpp — ReadCommon / FromGguf / DraftFromGguf (22 sites)

| Line | Exact message | Trigger | Class |
|---|---|---|---|
| 129 | `gemma4 dimensions must be positive` | block_count, embedding_length, head_count or context_length = 0, or rms_eps ≤ 0 | shape |
| 140 | `per-layer feed-forward widths are not supported` | feed_forward_length differs between layers | per-layer-width |
| 148 | `attention.sliding_window_pattern must describe every layer` | pattern array length ≠ block_count | per-layer-width |
| 161 | `gemma4 requires equal key and value head dimensions` | value_length ≠ key_length, or value_length_swa ≠ key_length_swa | shape |
| 176 | `gemma4 head dimensions must be positive multiples of 64` | head_dim (global or sliding) = 0 or not a multiple of 64 | shape |
| 182 | `gemma4 rope must span the full head dimension` | rope dimension_count ≠ head_dim (either class) | shape |
| 186 | `gemma4 rope bases must be positive` | rope.freq_base or freq_base_swa ≤ 0 | other |
| 190 | `gemma4 sliding window must be positive` | attention.sliding_window = 0 | other |
| 195 | `gemma4 query heads must be a multiple of KV heads in layer <l>` | num_heads % kv_heads[l] ≠ 0 for any layer | shape |
| **201** | **`gemma4 per-layer embeddings are not supported`** | **`embedding_length_per_layer_input` present and ≠ 0** | **PLE** |
| 231 | `GGUF architecture is not gemma4` | general.architecture ≠ `gemma4` (target entry) | other |
| 240 | `gemma4 targets with shared KV layers are not supported` | attention.shared_kv_layers ≠ 0 on a target | other |
| 250 | `per-layer expert widths are not supported` | expert_feed_forward_length differs between layers | per-layer-width |
| 258 | `gemma4 expert routing must use 1..<kMaxExpertsUsed> of at most <kMaxExperts> experts` | experts_used = 0, > expert_count, > kMaxExpertsUsed, or expert_count > kMaxExperts | other |
| 263 | `gemma4 expert tensors without gemma4.expert_count` | blk.0.ffn_gate_inp.weight present but expert_count = 0/absent | other |
| 266 | `gemma4 final logit softcap must not be negative` | final_logit_softcapping < 0 | other |
| 270 | `gemma4 targets need both sliding and global layers` | all layers sliding, or all layers global | other |
| 283 | `GGUF architecture is not gemma4-assistant` | general.architecture ≠ `gemma4-assistant` (draft entry) | other |
| 298 | `gemma4-assistant embedding_length_out must match the target` | draft embedding_length_out ≠ target hidden_size | shape |
| 300 | `gemma4-assistant drafts must share KV in every layer` | draft shared_kv_layers ≠ its block_count, or nextn_predict_layers ≠ block_count | other |
| 307 | `gemma4-assistant attention constants differ from the target` | draft head dims, rope thetas, sliding window or rms_eps ≠ target's | shape |
| 313 | `gemma4-assistant layer <l> cannot attend its target KV source` | no same-class target layer exists, or kv_heads mismatch vs the shared-KV source layer | shape |


## 3. weights.cpp — Binder (12 sites)

All sites are inside `Binder` (weights.cpp:69-237) or its callers in
`ModelWeights::Bind` / `DraftWeights::Bind`. `Get()` (weights.cpp:83)
is the funnel: sites 90/100/112 fire for every tensor the binder
requests, with the tensor name in the message.

| Line | Exact message | Trigger | Class |
|---|---|---|---|
| 90 | `missing tensor <name>` | a required tensor is absent from the GGUF | shape |
| 100 | `tensor <name> has shape [<c>, <r>, <e>], expected [<c>, <r>, <e>]` | tensor dims (cols/rows/experts) ≠ the config-derived expectation, or > 3 dims | shape |
| 112 | `tensor <name> has unsupported format <type>` | tensor type not in the caller's accepted list, OR type unknown to FormatOf (block = 0), OR cols not a multiple of the format block size | shape |
| 137 | `tensor <name> is truncated` | tensor payload runs past the end of its mapped file shard | other |
| 152 | `tensor <name> is not finite` | a 1-element F32 scalar tensor (layer_output_scale) is NaN/Inf | other |
| 168 | `rope_freqs.weight must contain positive finite divisors` | any rope_freqs entry non-finite or ≤ 0 | other |
| 191 | `shared-KV draft layer <l> must not carry K/V projections` | a Q-only draft layer's GGUF still contains attn_k or attn_v | shape |
| 209 | `layer <l> carries experts in a dense model` | ffn_gate_inp.weight present in a layer while the config is dense | other |
| 226 | `tensor blk.<l>.ffn_gate_up_exps.weight is missing; separate gate and up experts are not supported` | expert model without the fused gate/up tensor | shape |
| 268 | `token_embd.weight must be a [hidden, vocab] matrix` | token_embd absent, not 2-D, or vocab rows = 0 / > 0x7FFFFFFF | shape |
| 284 | `sliding layer <l> lacks attn_v` | attn_v absent on a sliding layer (absence is tolerated only on global layers, where V is derived from K) | shape |
| 305 | `gemma4-assistant vocabulary differs from the target` | draft token_embd rows ≠ target vocab_size | shape |

### Format admission surface behind weights.cpp:112
- `FormatOf` (weights.cpp:21-45) knows exactly: F32, F16, BF16, Q8_0,
  Q4_0, Q5_0, Q5_1, Q4_K, Q5_K, Q6_K. **Every other GGUF type —
  including all IQ types, Q2_K, Q3_K, Q8_1 — is rejected** at :112 for
  any tensor the binder requests.
- Accepted lists: projections (attn/FFN) = Q8_0, Q4_0, Q5_0, Q4_K, Q5_K,
  Q6_K, F16, BF16 (weights.cpp:49-51); vectors (norms, router, scales)
  = F32 only (:57); expert gate/up and expert down have their own lists
  (:62-67).
- **Embeddings (:54-56) = BF16, Q8_0, Q4_0, Q4_K, Q5_K, Q6_K — F16 and
  F32 are NOT admitted for token_embd / output.** Consequence for the
  ladder: the F16 rung's `token_embd.weight` is F16, so even with the
  config.cpp:201 PLE gate removed, the F16 rung would next fail at
  weights.cpp:112 with `tensor token_embd.weight has unsupported
  format F16`. (The Q8_0 and Q4_K_M rungs' embeddings pass this list.)

## 4. Supplementary loader files (not in the 42)

- **engine.cpp `Model::Load` — 16 Fail sites** (lines 217, 225, 238,
  247, 251, 257, 263, 269, 276, 282, 288, 294, 301, 307, 321, 332;
  Fail helper at :59). Triggers, in load order: non-positive model
  options (217); GGUF open failure, propagated (225); weight-bind
  failure, propagated from config/weights (238); no native context
  length with `--context 0` (247); requested context > native (251);
  tokenizer creation failure, propagated (257); lookup-speculation
  draft-token bounds ×2 pairs (263/269, 276/282); MTP draft GGUF open
  failure (288); MTP draft bind failure, prefixed `MTP drafter:` (294);
  draft trace requested without a drafter (301); trace-file exception
  (307); device upload failure, propagated (321); executor
  construction exception (332). All class **other** (options /
  propagation / runtime), none PLE/shape of the model file itself.
  The remaining ~31 Fail sites in engine.cpp are session, generation,
  batch and snapshot paths — not load surface, excluded.
- **hip/device_model.cpp — 7 Fail call sites** (107, 129, 148, 183,
  452, 478, 529; helper at :97): device allocation, tensor upload,
  copy, prefill weight packing and grouped-weight scratch failures.
  All class **other** (device/runtime), reached only after config +
  weights binding succeeds.
- tool_syntax.cpp Fail sites concern tool-call text syntax, not model
  loading; excluded.

## 5. The PLE surface, stated whole (for Phase 1)

1. config.cpp:201 is the ONLY explicit PLE rejection: one site.
2. weights.cpp contains **no rejection and no binding** for any PLE
   tensor — `per_layer_token_embd.weight`, `per_layer_model_proj.weight`,
   `per_layer_proj_norm.weight`, `blk.N.inp_gate.weight`,
   `blk.N.proj.weight`, `blk.N.post_norm.weight` are never requested
   (verified: none of these names appears in weights.cpp). Deleting
   the :201 check alone would load a PLE model **silently wrong** —
   the exact defect class F16-018/F16-030 exist to prevent.
   (`blk.N.layer_output_scale.weight` IS handled: optional, read via
   Scalar() at weights.cpp:203-205 when present.)
3. weights.cpp:112 + the kEmbedding list (§3) independently block the
   F16 ladder rung's F16 token_embd — a second, format-class gate
   Phase 1 must cross for the F16 rung specifically.
4. config.cpp:240 rejects shared-KV **targets**; the E4B ladder's
   header pattern (attn_k/attn_v on 24 of 42 layers) is the derived-K
   global-layer pattern, not the `attention.shared_kv_layers` metadata
   the check reads — the ladder does not trip :240 as written. Filed
   here so Phase 1 verifies that reading against the reference instead
   of assuming it.

## 6. Gate statement

Every Fail() call site in config.cpp (30) and weights.cpp (12) is
listed above with file:line, exact message, trigger condition and
class: **PLE 1, per-layer-width 4, shape 16, other 21 — total 42.**
Supplementary load-path sites in engine.cpp (16) and
hip/device_model.cpp (7) are enumerated in §4 and are not folded into
the 42.
