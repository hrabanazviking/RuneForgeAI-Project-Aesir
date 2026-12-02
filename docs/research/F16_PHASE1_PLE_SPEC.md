# PLE_SPEC.md — F16-016 PLE data-flow spec (reference-behaviour study)

**Slice:** F16-016 (Phase 1 gate). **Date:** 2026-12-02. **Type:** desk study only —
no GPU, no engine code, no model loads were used or are required by this spec.
**Contract:** Phase 1 implementation must match this document. Every semantic claim
carries a source `file:line` in a reference implementation read on the box.
Any tension with PLE_CENSUS.md is an open question in §10, never smoothed over.

## 0. Provenance — what was actually read

| Reference | Location on purpleraider (homelink-775910) | Version pin |
|---|---|---|
| llama.cpp gemma4 | `~/llama.cpp-build/src/models/gemma4.cpp` (560 lines, read in full) | git HEAD `a956a85` ("Fix ctz64 on 32bit (#32273)"), origin `github.com/ggml-org/llama.cpp` |
| llama.cpp arch tables | `~/llama.cpp-build/src/llama-arch.cpp` | same checkout |
| transformers gemma4 | `~/ai/ai-toolkit/venv/lib/python3.12/site-packages/transformers/models/gemma4/modeling_gemma4.py` (2594 lines; PLE spans read: 157–175, 1016–1028, 1140–1240, 1330–1420, 1500–1696) + `configuration_gemma4.py` | transformers 5.5.3 |
| HF E4B config | `~/.cache/huggingface/hub/models--google--gemma-4-E4B-it/snapshots/*/config.json` (`text_config`) | google/gemma-4-E4B-it cache on the box |

Both references named in the brief were found locally; **no claim in this spec
rests on a missing reference, on memory, or on the web.** No code is copied from
either reference (llama.cpp is MIT, transformers is Apache-2.0); this document
states behaviour and cites locations only. Census ground truth:
`PLE_CENSUS.md` (F16-015) in this folder; load surface: `LOAD_SURFACE.md` (F16-013).

Notation: `H = 2560` (hidden), `P = 256` (PLE dim), `L = 42` (blocks),
`V = 262144` (vocab). GGUF shapes are in census (ne) order.
Citations below shorten the two main files to **LC** = llama.cpp
`src/models/gemma4.cpp` and **HF** = transformers `modeling_gemma4.py`;
**CFG** = HF E4B `config.json` `text_config`; **ARCH** = `llama-arch.cpp`.

## 1. Gate verdict

**SPEC COMPLETE.** The PLE data flow is fully pinned by two independent
references that agree on every ordering and scaling point, including the two
points the brief singled out:

- **Injection point:** exactly once per block, **after** the FFN residual add,
  as its own residual add — HF:1401–1408 after HF:1399; LC:399–420 after LC:397.
- **`layer_output_scale` application point:** multiplied into the **whole block
  output, after the PLE residual add**, as the last operation of the block —
  HF:1410; LC:422–426. It does **not** scale only the PLE branch, and it is
  **not** applied before the residuals.

UNVERIFIED claims: **1** (the multimodal/embedding-only PLE path, §9.3 — the
reference itself marks it TODO). All other claims are cited.

## 2. Tensor surface the flow consumes (census ↔ reference agreement)

| GGUF tensor (census §3) | Shape | HF module | llama.cpp binding |
|---|---|---|---|
| `per_layer_token_embd.weight` | [10752, 262144] = [L·P, V] | `embed_tokens_per_layer` (vocab × L·P) HF:1526–1531 | LC:65 `{n_embd_per_layer * n_layer, n_vocab}` |
| `per_layer_model_proj.weight` | [2560, 10752] = [H, L·P] | `per_layer_model_projection` Linear(H → L·P) HF:1533–1537 | LC:66 `{n_embd, n_embd_per_layer * n_layer}` |
| `per_layer_proj_norm.weight` | [256] = [P] | `per_layer_projection_norm` RMSNorm(P) HF:1539 | LC:67 `{n_embd_per_layer}` |
| `blk.i.inp_gate.weight` | [2560, 256] = [H, P] | `per_layer_input_gate` Linear(H → P) HF:1342 | LC:143 `{n_embd, n_embd_per_layer}` |
| `blk.i.proj.weight` | [256, 2560] = [P, H] | `per_layer_projection` Linear(P → H) HF:1343 | LC:144 `{n_embd_per_layer, n_embd}` |
| `blk.i.post_norm.weight` | [2560] = [H] | `post_per_layer_input_norm` RMSNorm(H) HF:1344 | LC:145 `{n_embd}` |
| `blk.i.layer_output_scale.weight` | [1] F32 | `layer_scalar` buffer HF:1337 | LC:98 `{1}`, `TENSOR_NOT_REQUIRED` |

All census shapes match both references exactly — no tension. Name mapping is
ARCH:713–720 (`per_layer_token_embd`, `per_layer_model_proj`,
`per_layer_proj_norm`, `blk.%d.inp_gate`, `blk.%d.proj`, `blk.%d.post_norm`).
PLE exists **iff** `embedding_length_per_layer_input > 0`: HF gates every PLE
module on `hidden_size_per_layer_input` (HF:1524–1525, 1339–1340); LC gates on
`n_embd_per_layer > 0` (LC:64, 142). For the E4B ladder that value is 256
(census §2; CFG `hidden_size_per_layer_input = 256`).

**Tied embedding:** there is no `output.weight` (census §5). HF CFG
`tie_word_embeddings = true`; LC creates `output` as NOT_REQUIRED and falls
back to a duplicated `token_embd` when absent (LC:58–62). The LM head therefore
reads `token_embd.weight`. PLE does not change this.

## 3. Step 0 — the two embeddings of the CURRENT token

For each position t in the current forward call, with token id `id[t]`:

1. **Main embedding:** `x0[t] = token_embd[id[t]] · √H` — the √H factor is the
   embedding's own scale: HF constructs `embed_tokens` with
   `embed_scale = hidden_size**0.5` (HF:1513–1515) and the scaled-embedding
   forward multiplies by it (HF:1419–1425); LC builds the input embedding with
   scale `sqrtf(n_embd)` (LC:175).
2. **Per-layer embedding (raw):** `ple_raw[t] = per_layer_token_embd[id[t]]`,
   a single row of width L·P = 10752, conceptually split into L chunks of P:
   `ple_raw[t][i] = ple_raw[t][i·P … (i+1)·P]` is block i's slice.
   HF: `embed_tokens_per_layer(input_ids)` then reshape to
   `(..., num_hidden_layers, hidden_size_per_layer_input)` (HF:1668–1672).
   LC: `ggml_get_rows(per_layer_tok_embd, ubatch tokens)` (LC:514), later
   reshaped to `[P, L, n_tokens]` (LC:194).

   The source is the **current token at the same position** — the ids of the
   forward call itself, never the hidden state, never a previous position.
   In decode that is the single newly sampled token; in prefill, every prompt
   token (§8). HF's multimodal wrapper pre-computes these rows from the
   original `input_ids` before soft tokens are merged (HF:1567–1572,
   HF:2218–2223) — same source, earlier timing.

3. **Per-layer embedding scale √P:** HF's `embed_tokens_per_layer` is itself a
   scaled embedding with `embed_scale = hidden_size_per_layer_input**0.5`
   = √256 = 16 (HF:1526–1531), so the value entering §4 is
   `ple_raw · √P`. LC applies the mathematically combined factor in §4
   instead (LC:191–193); see §4 for the equivalence.

## 4. Step 1 — project_per_layer_inputs: building the per-layer input (once per forward)

Computed **once**, before the block loop, from `x0` (the scaled main embedding
of §3.1 — HF passes `inputs_embeds` after `embed_tokens`, HF:1578–1583; LC
passes `inpL`, LC:197). Per position t, producing one P-vector per block:

```
proj       = per_layer_model_proj · x0[t]            # [L·P], reshape to [L, P]
proj       = proj · H**-0.5                          # per_layer_model_projection_scale
proj[i]    = RMSNorm_P(proj[i]) · per_layer_proj_norm.weight     # per block slice
ple_in[t][i] = (proj[i] + ple_raw[t][i] · √P) · 2**-0.5          # per_layer_input_scale
```

HF, in order: projection × `per_layer_model_projection_scale`
(= `hidden_size**-0.5`, HF:1538) at HF:1685; reshape (HF:1686–1690);
`per_layer_projection_norm` (HF:1691); then
`(per_layer_projection + per_layer_inputs) * per_layer_input_scale` with
`per_layer_input_scale = 2.0**-0.5` (HF:1532) at HF:1696. If no token-derived
`per_layer_inputs` exist, the normed projection alone is returned (HF:1693–1694).

**llama.cpp computes the same value by folding the constants differently**
(LC:537–560, function comment "equivalent to project_per_layer_inputs()",
LC:532). An implementation may use either arrangement; the result must match:

- `1/√H` is folded into the RMSNorm epsilon: `proj_eps = eps / scale²`
  = `eps · H` (LC:538, 550–551). RMSNorm is invariant to a positive input
  scale except through eps, so norming the unscaled projection with the
  inflated eps equals norming the scaled projection with the true eps.
- `1/√2` is folded into the norm weight: `proj_norm_w = per_layer_proj_norm
  · (1/√2)` (LC:539, 543), applied after the norm (LC:552).
- The token branch receives the combined factor up front:
  `tok_embd_scale = √P / √2` applied to `ple_raw` (LC:191–193), so the final
  add (LC:555) yields `(proj·(1/√2) + ple_raw·√P·(1/√2))` — identical to HF.
- The main embedding's √H (§3.1) is **not** divided out before
  `per_layer_model_proj` in either reference: HF multiplies the projection
  result by H^-0.5 after the matmul (HF:1685); LC's eps folding absorbs it
  the same way. Do not add a second √H anywhere.

**Norm semantics (all RMSNorms in this spec):** Gemma4RMSNorm computes in
float, `x · (mean(x²) + eps)^-0.5`, then multiplies by the weight when the
norm has one (HF:157–175). `eps` is the config `rms_norm_eps` = 1e-6
(census §2 GGUF `gemma4.attention.layer_norm_rms_epsilon`).

LC schedules the PLE row-gather first in the graph "to guarantee it is done
in the host buffer" (LC:166–172) — a scheduling note, not a semantic one.

## 5. Step 2 — inside each block: where PLE injects

Block order (dense E4B path; `enable_moe_block = false` in CFG, so the MoE
branch HF:1384–1396 / LC:324–376 is not taken by this model):

```
h = x
h = post_attention_layernorm( attn( input_layernorm(h) ) );  h = x + h      # attn residual
x = h
h = post_feedforward_layernorm( mlp( pre_feedforward_layernorm(h) ) ); h = x + h   # FFN residual
# ── PLE injection: exactly here, exactly once ──
g = gelu( inp_gate · h )            # [P]
g = g * ple_in[t][i]                # this block's slice of §4
g = post_norm( proj · g )           # RMSNorm_H, [H]
h = h + g
h = h * layer_output_scale[i]       # §6 — last operation of the block
x = h                               # input to block i+1
```

HF evidence, in execution order: attention residual add HF:1377–1378; FFN
residual add HF:1398–1399; PLE block HF:1401–1408 (`residual = hidden_states`
at 1402, gate at 1403, activation at 1404, `* per_layer_input` at 1405,
projection at 1406, `post_per_layer_input_norm` at 1407, residual add at 1408);
scalar at HF:1410.
LC evidence: FFN post-norm LC:391–394; FFN residual add LC:397; PLE block
LC:399–420 (`pe_in = cur` LC:401, `inp_gate` matmul LC:404, `ggml_gelu`
LC:405, slice select LC:407, `ggml_mul` LC:413, `proj` matmul LC:414,
post-norm LC:415, residual add `ggml_add(pe_in, cur)` LC:419); scalar
LC:422–426.

Non-negotiables for Phase 1:

- **The gate's input is the post-FFN-residual hidden state** `h` — not the
  pre-FFN state, not the attention output. (HF:1402–1403; LC:401–404.)
- **Order inside the branch is gate → gelu → × ple_in → proj → RMSNorm →
  add.** The elementwise multiply by `ple_in[t][i]` happens in P-space,
  **before** `proj` lifts back to H. (HF:1403–1407; LC:404–415.)
- **Exactly one injection per block.** Any diagram or implementation that
  also injects after the attention residual is wrong: neither reference has
  a PLE term in the attention half of the block.
- The branch's residual add uses the same `h` the gate read (HF:1402, 1408;
  LC:401, 419) — the PLE branch is a residual branch, not a replacement.
- Activation: HF uses `ACT2FN[config.hidden_activation]` (HF:1341, 1404)
  with `hidden_activation = "gelu_pytorch_tanh"` (CFG; configuration default
  `configuration_gemma4.py:152`). LC uses `ggml_gelu` (LC:405). See OQ-2, §10.

## 6. `layer_output_scale` — the application point (pinned)

- The scalar for block i is the census tensor `blk.i.layer_output_scale.weight`
  [1] F32 (values in PLE_CENSUS.md §4: 0.06103515625 at blk.0 …
  0.88671875 at blk.37; identical across all three rungs).
- **It multiplies the entire block output `h` after the PLE residual add, as
  the final operation of the block, before the result becomes the next
  block's input.** HF: `hidden_states *= self.layer_scalar` at HF:1410,
  immediately after the PLE block (HF:1401–1408) and after both residuals.
  LC: `cur = ggml_mul(cur, out_scale)` at LC:423–425, immediately after the
  PLE residual add (LC:419), then `inpL = cur` for the next block (LC:432).
- It does **not** scale only the PLE branch, only the FFN branch, or the
  pre-residual state. An implementation that applies it anywhere else will
  diverge from both references.
- Provenance of the values: HF registers `layer_scalar` as a buffer
  initialised to ones (HF:1337; init at HF:1486), so the non-1.0 census
  values arrive from the checkpoint/GGUF, not from code. LC binds the tensor
  as optional (LC:98); the extension already reads it the same way
  (LOAD_SURFACE.md §5.2: `weights.cpp:203–205`). A loader that defaults a
  present tensor to 1.0 is wrong (census §4).

## 7. Interaction with shared-KV and global (full-attention) layers

- **PLE is unconditional across layer kinds.** Every one of the 42 blocks —
  sliding, full-attention, own-KV, shared-KV — carries the full per-block PLE
  family (census §3, §5: `inp_gate`/`proj`/`post_norm`/`layer_output_scale`
  ×42) and runs the §5 injection. HF constructs the PLE modules for every
  decoder layer whenever `hidden_size_per_layer_input` is set (HF:1339–1344),
  with no layer-type or KV-sharing condition; LC likewise binds them for
  every layer (LC:141–146) and injects whenever `inp_per_layer` exists
  (LC:400).
- **Shared-KV geometry:** the last `num_kv_shared_layers = 18` blocks share
  KV (CFG; HF:1148–1149 `first_kv_shared_layer_idx = 42 − 18 = 24`), so
  blocks 24–41 hold no `attn_k`/`attn_v`/`attn_k_norm` — exactly the census
  ×24 pattern. A shared block reuses the K/V of the **last non-shared block
  of the same layer type** (HF:1151–1153, used at HF:1207–1208; LC derives
  `kv_source` the same way, LC:11, 16–18, and branches on `has_kv` at
  LC:267, 302–307). Shared blocks have no k/v projections or k-norm at all
  (HF:1167–1179; load-ignore list HF:1541–1547).
- **PLE × shared-KV:** none. Sharing changes only where attention reads K/V
  from. `ple_in` is computed once (§4) for all 42 blocks before the loop
  (HF:1580–1583; LC:189–198), and shared blocks consume their slice exactly
  like own-KV blocks. There is no per-shared-layer recomputation and no
  PLE state in the KV cache.
- **Global vs sliding:** CFG `layer_types` = 35 × `sliding_attention` +
  7 × `full_attention` in a repeating SSSSSF pattern (full at blocks
  5, 11, 17, 23, 29, 35, 41). PLE does not branch on layer type in either
  reference. (The two attention geometries in census §5 — head_dim 256
  sliding / 512 global — are attention-internal and do not touch PLE.)
- **V-norm note (consistency check, not PLE):** the census has no separate
  v-norm weight family; both references norm V without a weight (HF
  `v_norm` with `with_scale=False`, HF:1170; LC bare `ggml_rms_norm`,
  LC:290). Census and references agree — no missing tensor.

## 8. Prefill vs decode

The data flow is **identical**; only the number of positions in the forward
call changes. There is no separate decode formula in either reference.

| Aspect | Prefill | Decode (per step) |
|---|---|---|
| Positions in call | all prompt tokens | 1 (the just-sampled token) |
| `ple_raw` rows | one row per prompt token, gathered by that token's id (LC:509–515; HF:1668–1672 over the full `input_ids`) | one row, gathered by the new token's id |
| §4 projection | per position, from that position's `x0` (HF:1580–1583 runs on the whole `inputs_embeds`) | per the single position |
| `ple_in` lifetime | built for the whole sequence, consumed slice-by-slice in the block loop (HF:1619–1620) | built for the single position, consumed the same way |
| KV cache | shared-KV blocks write nothing (HF:1223–1226; LC §7 source rule) | same; PLE never enters the cache in either phase |
| Position ids | 0…n−1 | `past_seen_tokens` offset (HF:1588–1591) — affects RoPE only, never PLE |

Implementation warnings from the LC graph:

- LC computes the full §3–§4 PLE tensors **before** its shared-KV row-pruning
  optimisation (pruning at LC:200–228 rewrites `inpL`/positions at the first
  shared block, LC:211–213). The per-layer slice for a pruned (shared-KV or
  final) block is re-indexed to the surviving rows at consumption time
  (LC:409–411). Phase 1 may skip the optimisation, but if it prunes rows it
  must prune the PLE slices identically, or `ple_in` rows will misalign
  with hidden-state rows from block 24 onward.
- PLE rows are gathered from the **ubatch tokens of this call** (LC:471–488);
  a decode step must not reuse the previous step's `ple_in` — each step's
  per-layer input belongs to that step's token alone.

## 9. Edge cases the references define

1. **No-PLE models:** if `embedding_length_per_layer_input` is 0/absent,
   none of §§3–5 exists and blocks end at the FFN residual (HF:1524;
   LC:64, 189, 400 guards). Not applicable to the E4B ladder (value 256).
2. **`inputs_embeds`-only calls (HF):** HF recovers `input_ids` by exact
   reverse-lookup against the scaled main embedding before gathering PLE
   rows, and raises if recovery fails (HF:1647–1666). Behaviour defined;
   Gufo's text path always has token ids, so Phase 1 need not implement
   the reverse lookup — but must not silently substitute another token.
3. **Multimodal / embedding-only ubatch (LC) — UNVERIFIED (1 claim):** when
   the ubatch carries no token ids, LC gathers the PLE row of padding
   token 0 (LC:516–526) under the in-source comment "TODO: verify if this
   is the correct behavior in transformers implementation" (LC:518). This
   spec records the behaviour as implemented in LC and marks it
   **UNVERIFIED** against HF. It does not affect the text-only E4B ladder.
4. **Final logits:** after the last block, output norm then LM head over the
   tied embedding (§2). CFG carries `final_logit_softcapping = 30.0`; LC
   applies softcapping only if the GGUF value is present and non-zero
   (LC:457–461). Not part of PLE; recorded so Phase 1 does not conflate it
   with `layer_output_scale`.

## 10. Open questions (tensions flagged, not smoothed over)

- **OQ-1 — census vs LOAD_SURFACE on shared-KV:** LOAD_SURFACE.md §5.4
  worried the ladder might trip the extension's shared-KV rejection. The
  references settle the semantics (the ladder's pattern is the standard
  last-18 sharing of §7, and LC reads the same GGUF key at LC:8–11), but
  whether the *extension's* `config.cpp:240` check reads the metadata the
  same way is an extension question, outside this desk study's scope.
- **OQ-2 — gelu flavour:** HF's PLE gate activation is
  `gelu_pytorch_tanh` (CFG `hidden_activation`); LC calls `ggml_gelu`
  (LC:405). This study did not read ggml's `ggml_gelu` kernel definition,
  so exact numerical equivalence of the two gelu variants is **not**
  established here. Phase 1 must pick the variant its parity fixtures
  (F16-018) are generated against and record the choice.
- **OQ-3 — none on shapes or scales:** every census shape and every scalar
  application point in §§2–6 was confirmed against both references; no
  census/reference tension was found in the PLE surface itself.

## 11. Phase 1 checklist (derived, each line traceable above)

1. Gather `ple_raw` per current-call token id; split [L·P] → [L][P] (§3).
2. Apply √P to the token branch and 1/√2 to the summed per-layer input,
   in either the HF arrangement or the LC folded arrangement (§4).
3. Project `x0` (already √H-scaled) through `per_layer_model_proj`,
   RMSNorm_P with `per_layer_proj_norm`; the H^-0.5 factor must appear
   exactly once — as a multiply (HF) or as the eps fold (LC) (§4).
4. Per block, after the FFN residual add only: gate → gelu → × slice →
   proj → RMSNorm_H(`post_norm`) → residual add (§5).
5. Multiply the whole block output by `blk.i.layer_output_scale.weight`
   last; never default a present scalar to 1.0 (§6).
6. Run PLE identically on sliding, full, own-KV and shared-KV blocks;
   keep PLE state out of the KV cache (§7).
7. Recompute §§3–4 fresh for every decode step's token; if rows are
   pruned at the shared-KV boundary, prune PLE slices identically (§8).
