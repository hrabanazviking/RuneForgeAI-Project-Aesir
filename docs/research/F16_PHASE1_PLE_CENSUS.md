# PLE_CENSUS.md - F16-015 PLE GGUF census of the E4B ladder

**Slice:** F16-015 (Phase 1 gate). **Date:** 2026-12-02. **Machine:** purpleraider (homelink-775910).
**Method (K12, headers only):** pure-Python GGUF v3 header parser run on the device
(`/tmp/f16015_census.py`, extending the F16-003 parser) - magic/version/KV/tensor-info read
from the header; no model load, no GPU work, no inference; resident Gufo untouched.
Tensor byte sizes computed from GGML quant block sizes (elements/block x bytes/block).
The only data-section reads were the 42 `layer_output_scale` scalars per rung (4 B each,
read via header offsets) to report their values. File pins re-verified with `sha256sum`
on the device (`/tmp/f16015_sha.log`). Shapes below are in **GGUF stored (ne) order**,
the same convention FIXTURES.md uses. Full per-tensor CSV/JSON dumps: `/tmp/f16015_out/`
on purpleraider (`{F16,Q8_0,Q4_K_M}.{csv,json}`, 666 rows each).

## 1. Gate verdict

**CENSUS COMPLETE.** All three rungs censused exactly; the PLE surface is fully specified
below and Phase 1 loader work (F16-017) can code against it. All three sha256 pins match
FIXTURES.md byte-for-byte (see S2). The FIXTURES.md summary (666 tensors, PLE dim 256,
full PLE surface) is **confirmed exactly** - no discrepancies (see S7).

## 2. Rungs and pins

| Rung | File (in /mnt/vault/finetune-master/gguf-ladder/) | Bytes | sha256 (re-verified 2026-12-02) | Pin vs FIXTURES.md | Header type counts | Sum of tensor bytes |
|---|---|---|---|---|---|---|
| F16 | gemma4-e4b-heretic-housetuned.F16.gguf | 14942970048 | `b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3` | MATCH | F16 x345, F32 x321 | 14927148200 |
| Q8_0 | gemma4-e4b-heretic-housetuned.Q8_0.gguf | 7972724928 | `dad677cd492c0888d9a15f52a67b2e5a7a57e88805bdbac2b3d3e33523fc351e` | MATCH | Q8_0 x344, F32 x321, F16 x1 | 7956903080 |
| Q4_K_M | gemma4-e4b-heretic-housetuned.Q4_K_M.gguf | 5302272192 | `1851c85562830bb01cb8cf6109bc26475cab9eb13ac69180c80394449a829372` | MATCH | Q4_K x309, Q6_K x35, F32 x321, F16 x1 | 5286450344 |

Common header (all three rungs, from GGUF KV): GGUF v3, 42 KV pairs, arch `gemma4`,
`gemma4.block_count` = 42, `gemma4.embedding_length` = 2560,
`gemma4.embedding_length_per_layer_input` = **256** (the PLE dim, and the value that trips
the extension gate at config.cpp:201), `gemma4.feed_forward_length` = 10240,
`gemma4.context_length` = 131072, `gemma4.attention.head_count` = 8,
`gemma4.attention.head_count_kv` = 2, `gemma4.attention.key_length` = 512,
`gemma4.attention.value_length` = 512, `gemma4.attention.shared_kv_layers` = 18,
`gemma4.attention.layer_norm_rms_epsilon` = 9.999999974752427e-07, `general.alignment` = 32.
Per-rung metadata differences are only `general.file_type` (F16=1, Q8_0=7, Q4_K_M=15) and
`general.name` (`Hf` in F16/Q8_0, `Tuned Hf` in Q4_K_M). No metadata key carries a
layer scalar (checked: no `*scalar*` / `*layer_output*` KV key in any rung).

## 3. The PLE surface (loader contract)

**171 PLE tensors per rung** = 3 global + 42 blocks x 4 per-block. Every block 0..41 is
complete in every rung for every per-block family (verified programmatically, no gaps).

- `per_layer_token_embd.weight` - ne [10752, 262144]: 10752 = 42 blocks x 256 PLE dim; vocab 262144.
- `per_layer_model_proj.weight` - ne [2560, 10752]: hidden 2560 x (42 x 256). **F16 in all three rungs** (it is the single F16 tensor in both quantized rungs).
- `per_layer_proj_norm.weight` - ne [256], F32 in all rungs.
- `blk.{i}.inp_gate.weight` - ne [2560, 256] (hidden x PLE dim), x42.
- `blk.{i}.proj.weight` - ne [256, 2560] (PLE dim x hidden), x42.
- `blk.{i}.post_norm.weight` - ne [2560], F32 in all rungs, x42. (Distinct from the non-PLE
  `blk.{i}.post_attention_norm.weight` and `blk.{i}.post_ffw_norm.weight`, also [2560] F32 x42.)
- `blk.{i}.layer_output_scale.weight` - ne [1], F32, x42 - the layer_scalar family (S4).

Quantization of the PLE matmuls per rung: F16 rung = all F16. Q8_0 rung = `per_layer_token_embd`,
all `inp_gate` and all `proj` are Q8_0. Q4_K_M rung = all `inp_gate`/`proj` are Q4_K, but
**`per_layer_token_embd` is Q6_K** (not Q4_K) - a loader that assumes rung-uniform PLE types will misread it.

## 4. layer_scalar (layer_output_scale) - presence and values

Present in **all three rungs as tensors only**: `blk.{i}.layer_output_scale.weight`, ne [1],
F32, 4 bytes, x42, blocks 0..41 complete. No metadata form exists in any rung.
Values (read from the tensor data via header offsets) are **identical in all three rungs**,
block 0..41 in order:

`0.06103515625, 0.16015625, 0.83984375, 0.7109375, 0.5859375, 0.60546875, 0.55859375, 0.671875, 0.228515625, 0.4140625, 0.62109375, 0.51953125, 0.74609375, 0.7109375, 0.671875, 0.5390625, 0.63671875, 0.423828125, 0.54296875, 0.51171875, 0.431640625, 0.4609375, 0.1572265625, 0.0654296875, 0.50390625, 0.71484375, 0.71484375, 0.69140625, 0.61328125, 0.419921875, 0.7109375, 0.81640625, 0.8515625, 0.82421875, 0.8359375, 0.8359375, 0.85546875, 0.88671875, 0.8828125, 0.85546875, 0.80859375, 0.4453125`

Range 0.06103515625 (blk.0) to 0.88671875 (blk.37). These are per-block output scales the
Phase 1 forward path must multiply in; they are NOT 1.0 and not uniform, so a loader that
defaults them to 1.0 will produce wrong outputs even if it loads.

## 5. Non-PLE anchors (validation surface)

Global: `token_embd.weight` ne [2560, 262144] (F16 1342177280 B / Q8_0 713031680 B / Q6_K 550502400 B);
`output_norm.weight` ne [2560] F32 10240 B; **`output.weight` ABSENT in all rungs (tied embedding)**;
`rope_freqs.weight` ne [256] F32 1024 B.

Per-block non-PLE families (counts identical in all rungs): attn_q x42, attn_q_norm x42,
attn_norm x42, attn_output x42, ffn_gate/up/down x42 each, ffn_norm x42,
post_attention_norm x42, post_ffw_norm x42. **Shared-KV: attn_k, attn_v, attn_k_norm appear
only x24** (blocks 0..23 own their KV; blocks 24..41 have none - consistent with
`shared_kv_layers` = 18 plus the pattern below). Two attention geometries coexist:

- 35 blocks: attn_q ne [2560, 2048], attn_q_norm ne [256], attn_output ne [2048, 2560].
- 7 blocks: attn_q ne [2560, 4096], attn_q_norm ne [512], attn_output ne [4096, 2560].
- Of the 24 own-KV blocks: 20 have attn_k/attn_v ne [2560, 512] with attn_k_norm ne [256];
  4 have attn_k/attn_v ne [2560, 1024] with attn_k_norm ne [512].
- FFN uniform in every block: ffn_gate/ffn_up ne [2560, 10240], ffn_down ne [10240, 2560];
  all block norms ne [2560] F32.

Q4_K_M mixed-type note (non-PLE): token_embd and 12 of 24 attn_v + 21 of 42 ffn_down are Q6_K,
the rest of the quantized anchors are Q4_K - the standard Q4_K_M recipe, recorded here so
Phase 1 validation does not mistake it for corruption.

Full family census per rung (name pattern -> count): token_embd x1, output_norm x1,
rope_freqs x1, per_layer_* x3, and per block x42: attn_q, attn_q_norm, attn_norm,
attn_output, ffn_gate, ffn_up, ffn_down, ffn_norm, post_attention_norm, post_ffw_norm,
inp_gate, proj, post_norm, layer_output_scale; plus attn_k/attn_v/attn_k_norm x24.
Total: 6 + 42x14 + 24x3 = 666 tensors per rung.

## 6. Rung-to-rung diff (headline)

- **Tensor names: identical** across all three rungs (0 added, 0 missing, either direction).
- **Shapes: identical** for every tensor (0 shape diffs in either comparison).
- **Counts: identical** - 666 tensors, 42 KV, 171 PLE tensors, every family count equal.
- **Types: differ only by quantization** - F16 vs Q8_0: 344 tensors change type (F16 -> Q8_0);
  F16 vs Q4_K_M: 344 change (309 F16 -> Q4_K, 35 F16 -> Q6_K). The other 322 tensors
  (321 F32 + per_layer_model_proj F16) keep the same type in every rung.
- **layer_output_scale values: identical** in all three rungs (S4 list).
- Metadata: only `general.file_type` and (Q4_K_M only) `general.name` differ (S2).

So Phase 1 writes ONE loader for one tensor surface and inherits all three rungs;
only the dequantization types vary.

## 7. Cross-check against FIXTURES.md S3

**Full agreement, no discrepancies.** 666 tensors per rung - confirmed. PLE dim 256
(`gemma4.embedding_length_per_layer_input`) - confirmed. Global PLE shapes as FIXTURES.md
lists them ([10752, 262144], [2560, 10752], [256]) - confirmed in the same ne order.
Per-block PLE families x42 each including the layer_scalar family - confirmed, and now
with exact shapes/types/bytes and scalar values. Header type counts per rung - confirmed
exactly (F16 345/321; Q8_0 344/321/1 with the F16 singleton = per_layer_model_proj;
Q4_K_M 309/35/321/1). Shared-KV x24 pattern - confirmed. Geometry (42 blocks, hidden
2560, FFN 10240, heads 8 / KV 2, ctx 131072) - confirmed. This census adds what the
summary did not carry: per-tensor bytes, the Q6_K type of Q4_K_M's per_layer_token_embd,
the two attention geometries, and the 42 layer_output_scale values.

## Appendix - F16 rung: complete PLE tensor table (171 tensors)

File `gemma4-e4b-heretic-housetuned.F16.gguf` - sha256 `b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3` - general.file_type 1.

| tensor | shape (GGUF ne order) | type | bytes |
|---|---|---|---|
| per_layer_token_embd.weight | 10752x262144 | F16 | 5637144576 |
| per_layer_model_proj.weight | 2560x10752 | F16 | 55050240 |
| per_layer_proj_norm.weight | 256 | F32 | 1024 |
| blk.0.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.0.proj.weight | 256x2560 | F16 | 1310720 |
| blk.0.post_norm.weight | 2560 | F32 | 10240 |
| blk.0.layer_output_scale.weight | 1 | F32 | 4 |
| blk.1.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.1.proj.weight | 256x2560 | F16 | 1310720 |
| blk.1.post_norm.weight | 2560 | F32 | 10240 |
| blk.1.layer_output_scale.weight | 1 | F32 | 4 |
| blk.2.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.2.proj.weight | 256x2560 | F16 | 1310720 |
| blk.2.post_norm.weight | 2560 | F32 | 10240 |
| blk.2.layer_output_scale.weight | 1 | F32 | 4 |
| blk.3.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.3.proj.weight | 256x2560 | F16 | 1310720 |
| blk.3.post_norm.weight | 2560 | F32 | 10240 |
| blk.3.layer_output_scale.weight | 1 | F32 | 4 |
| blk.4.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.4.proj.weight | 256x2560 | F16 | 1310720 |
| blk.4.post_norm.weight | 2560 | F32 | 10240 |
| blk.4.layer_output_scale.weight | 1 | F32 | 4 |
| blk.5.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.5.proj.weight | 256x2560 | F16 | 1310720 |
| blk.5.post_norm.weight | 2560 | F32 | 10240 |
| blk.5.layer_output_scale.weight | 1 | F32 | 4 |
| blk.6.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.6.proj.weight | 256x2560 | F16 | 1310720 |
| blk.6.post_norm.weight | 2560 | F32 | 10240 |
| blk.6.layer_output_scale.weight | 1 | F32 | 4 |
| blk.7.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.7.proj.weight | 256x2560 | F16 | 1310720 |
| blk.7.post_norm.weight | 2560 | F32 | 10240 |
| blk.7.layer_output_scale.weight | 1 | F32 | 4 |
| blk.8.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.8.proj.weight | 256x2560 | F16 | 1310720 |
| blk.8.post_norm.weight | 2560 | F32 | 10240 |
| blk.8.layer_output_scale.weight | 1 | F32 | 4 |
| blk.9.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.9.proj.weight | 256x2560 | F16 | 1310720 |
| blk.9.post_norm.weight | 2560 | F32 | 10240 |
| blk.9.layer_output_scale.weight | 1 | F32 | 4 |
| blk.10.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.10.proj.weight | 256x2560 | F16 | 1310720 |
| blk.10.post_norm.weight | 2560 | F32 | 10240 |
| blk.10.layer_output_scale.weight | 1 | F32 | 4 |
| blk.11.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.11.proj.weight | 256x2560 | F16 | 1310720 |
| blk.11.post_norm.weight | 2560 | F32 | 10240 |
| blk.11.layer_output_scale.weight | 1 | F32 | 4 |
| blk.12.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.12.proj.weight | 256x2560 | F16 | 1310720 |
| blk.12.post_norm.weight | 2560 | F32 | 10240 |
| blk.12.layer_output_scale.weight | 1 | F32 | 4 |
| blk.13.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.13.proj.weight | 256x2560 | F16 | 1310720 |
| blk.13.post_norm.weight | 2560 | F32 | 10240 |
| blk.13.layer_output_scale.weight | 1 | F32 | 4 |
| blk.14.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.14.proj.weight | 256x2560 | F16 | 1310720 |
| blk.14.post_norm.weight | 2560 | F32 | 10240 |
| blk.14.layer_output_scale.weight | 1 | F32 | 4 |
| blk.15.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.15.proj.weight | 256x2560 | F16 | 1310720 |
| blk.15.post_norm.weight | 2560 | F32 | 10240 |
| blk.15.layer_output_scale.weight | 1 | F32 | 4 |
| blk.16.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.16.proj.weight | 256x2560 | F16 | 1310720 |
| blk.16.post_norm.weight | 2560 | F32 | 10240 |
| blk.16.layer_output_scale.weight | 1 | F32 | 4 |
| blk.17.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.17.proj.weight | 256x2560 | F16 | 1310720 |
| blk.17.post_norm.weight | 2560 | F32 | 10240 |
| blk.17.layer_output_scale.weight | 1 | F32 | 4 |
| blk.18.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.18.proj.weight | 256x2560 | F16 | 1310720 |
| blk.18.post_norm.weight | 2560 | F32 | 10240 |
| blk.18.layer_output_scale.weight | 1 | F32 | 4 |
| blk.19.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.19.proj.weight | 256x2560 | F16 | 1310720 |
| blk.19.post_norm.weight | 2560 | F32 | 10240 |
| blk.19.layer_output_scale.weight | 1 | F32 | 4 |
| blk.20.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.20.proj.weight | 256x2560 | F16 | 1310720 |
| blk.20.post_norm.weight | 2560 | F32 | 10240 |
| blk.20.layer_output_scale.weight | 1 | F32 | 4 |
| blk.21.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.21.proj.weight | 256x2560 | F16 | 1310720 |
| blk.21.post_norm.weight | 2560 | F32 | 10240 |
| blk.21.layer_output_scale.weight | 1 | F32 | 4 |
| blk.22.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.22.proj.weight | 256x2560 | F16 | 1310720 |
| blk.22.post_norm.weight | 2560 | F32 | 10240 |
| blk.22.layer_output_scale.weight | 1 | F32 | 4 |
| blk.23.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.23.proj.weight | 256x2560 | F16 | 1310720 |
| blk.23.post_norm.weight | 2560 | F32 | 10240 |
| blk.23.layer_output_scale.weight | 1 | F32 | 4 |
| blk.24.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.24.proj.weight | 256x2560 | F16 | 1310720 |
| blk.24.post_norm.weight | 2560 | F32 | 10240 |
| blk.24.layer_output_scale.weight | 1 | F32 | 4 |
| blk.25.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.25.proj.weight | 256x2560 | F16 | 1310720 |
| blk.25.post_norm.weight | 2560 | F32 | 10240 |
| blk.25.layer_output_scale.weight | 1 | F32 | 4 |
| blk.26.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.26.proj.weight | 256x2560 | F16 | 1310720 |
| blk.26.post_norm.weight | 2560 | F32 | 10240 |
| blk.26.layer_output_scale.weight | 1 | F32 | 4 |
| blk.27.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.27.proj.weight | 256x2560 | F16 | 1310720 |
| blk.27.post_norm.weight | 2560 | F32 | 10240 |
| blk.27.layer_output_scale.weight | 1 | F32 | 4 |
| blk.28.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.28.proj.weight | 256x2560 | F16 | 1310720 |
| blk.28.post_norm.weight | 2560 | F32 | 10240 |
| blk.28.layer_output_scale.weight | 1 | F32 | 4 |
| blk.29.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.29.proj.weight | 256x2560 | F16 | 1310720 |
| blk.29.post_norm.weight | 2560 | F32 | 10240 |
| blk.29.layer_output_scale.weight | 1 | F32 | 4 |
| blk.30.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.30.proj.weight | 256x2560 | F16 | 1310720 |
| blk.30.post_norm.weight | 2560 | F32 | 10240 |
| blk.30.layer_output_scale.weight | 1 | F32 | 4 |
| blk.31.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.31.proj.weight | 256x2560 | F16 | 1310720 |
| blk.31.post_norm.weight | 2560 | F32 | 10240 |
| blk.31.layer_output_scale.weight | 1 | F32 | 4 |
| blk.32.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.32.proj.weight | 256x2560 | F16 | 1310720 |
| blk.32.post_norm.weight | 2560 | F32 | 10240 |
| blk.32.layer_output_scale.weight | 1 | F32 | 4 |
| blk.33.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.33.proj.weight | 256x2560 | F16 | 1310720 |
| blk.33.post_norm.weight | 2560 | F32 | 10240 |
| blk.33.layer_output_scale.weight | 1 | F32 | 4 |
| blk.34.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.34.proj.weight | 256x2560 | F16 | 1310720 |
| blk.34.post_norm.weight | 2560 | F32 | 10240 |
| blk.34.layer_output_scale.weight | 1 | F32 | 4 |
| blk.35.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.35.proj.weight | 256x2560 | F16 | 1310720 |
| blk.35.post_norm.weight | 2560 | F32 | 10240 |
| blk.35.layer_output_scale.weight | 1 | F32 | 4 |
| blk.36.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.36.proj.weight | 256x2560 | F16 | 1310720 |
| blk.36.post_norm.weight | 2560 | F32 | 10240 |
| blk.36.layer_output_scale.weight | 1 | F32 | 4 |
| blk.37.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.37.proj.weight | 256x2560 | F16 | 1310720 |
| blk.37.post_norm.weight | 2560 | F32 | 10240 |
| blk.37.layer_output_scale.weight | 1 | F32 | 4 |
| blk.38.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.38.proj.weight | 256x2560 | F16 | 1310720 |
| blk.38.post_norm.weight | 2560 | F32 | 10240 |
| blk.38.layer_output_scale.weight | 1 | F32 | 4 |
| blk.39.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.39.proj.weight | 256x2560 | F16 | 1310720 |
| blk.39.post_norm.weight | 2560 | F32 | 10240 |
| blk.39.layer_output_scale.weight | 1 | F32 | 4 |
| blk.40.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.40.proj.weight | 256x2560 | F16 | 1310720 |
| blk.40.post_norm.weight | 2560 | F32 | 10240 |
| blk.40.layer_output_scale.weight | 1 | F32 | 4 |
| blk.41.inp_gate.weight | 2560x256 | F16 | 1310720 |
| blk.41.proj.weight | 256x2560 | F16 | 1310720 |
| blk.41.post_norm.weight | 2560 | F32 | 10240 |
| blk.41.layer_output_scale.weight | 1 | F32 | 4 |

## Appendix - Q8_0 rung: complete PLE tensor table (171 tensors)

File `gemma4-e4b-heretic-housetuned.Q8_0.gguf` - sha256 `dad677cd492c0888d9a15f52a67b2e5a7a57e88805bdbac2b3d3e33523fc351e` - general.file_type 7.

| tensor | shape (GGUF ne order) | type | bytes |
|---|---|---|---|
| per_layer_token_embd.weight | 10752x262144 | Q8_0 | 2994733056 |
| per_layer_model_proj.weight | 2560x10752 | F16 | 55050240 |
| per_layer_proj_norm.weight | 256 | F32 | 1024 |
| blk.0.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.0.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.0.post_norm.weight | 2560 | F32 | 10240 |
| blk.0.layer_output_scale.weight | 1 | F32 | 4 |
| blk.1.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.1.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.1.post_norm.weight | 2560 | F32 | 10240 |
| blk.1.layer_output_scale.weight | 1 | F32 | 4 |
| blk.2.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.2.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.2.post_norm.weight | 2560 | F32 | 10240 |
| blk.2.layer_output_scale.weight | 1 | F32 | 4 |
| blk.3.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.3.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.3.post_norm.weight | 2560 | F32 | 10240 |
| blk.3.layer_output_scale.weight | 1 | F32 | 4 |
| blk.4.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.4.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.4.post_norm.weight | 2560 | F32 | 10240 |
| blk.4.layer_output_scale.weight | 1 | F32 | 4 |
| blk.5.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.5.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.5.post_norm.weight | 2560 | F32 | 10240 |
| blk.5.layer_output_scale.weight | 1 | F32 | 4 |
| blk.6.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.6.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.6.post_norm.weight | 2560 | F32 | 10240 |
| blk.6.layer_output_scale.weight | 1 | F32 | 4 |
| blk.7.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.7.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.7.post_norm.weight | 2560 | F32 | 10240 |
| blk.7.layer_output_scale.weight | 1 | F32 | 4 |
| blk.8.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.8.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.8.post_norm.weight | 2560 | F32 | 10240 |
| blk.8.layer_output_scale.weight | 1 | F32 | 4 |
| blk.9.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.9.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.9.post_norm.weight | 2560 | F32 | 10240 |
| blk.9.layer_output_scale.weight | 1 | F32 | 4 |
| blk.10.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.10.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.10.post_norm.weight | 2560 | F32 | 10240 |
| blk.10.layer_output_scale.weight | 1 | F32 | 4 |
| blk.11.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.11.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.11.post_norm.weight | 2560 | F32 | 10240 |
| blk.11.layer_output_scale.weight | 1 | F32 | 4 |
| blk.12.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.12.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.12.post_norm.weight | 2560 | F32 | 10240 |
| blk.12.layer_output_scale.weight | 1 | F32 | 4 |
| blk.13.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.13.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.13.post_norm.weight | 2560 | F32 | 10240 |
| blk.13.layer_output_scale.weight | 1 | F32 | 4 |
| blk.14.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.14.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.14.post_norm.weight | 2560 | F32 | 10240 |
| blk.14.layer_output_scale.weight | 1 | F32 | 4 |
| blk.15.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.15.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.15.post_norm.weight | 2560 | F32 | 10240 |
| blk.15.layer_output_scale.weight | 1 | F32 | 4 |
| blk.16.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.16.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.16.post_norm.weight | 2560 | F32 | 10240 |
| blk.16.layer_output_scale.weight | 1 | F32 | 4 |
| blk.17.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.17.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.17.post_norm.weight | 2560 | F32 | 10240 |
| blk.17.layer_output_scale.weight | 1 | F32 | 4 |
| blk.18.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.18.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.18.post_norm.weight | 2560 | F32 | 10240 |
| blk.18.layer_output_scale.weight | 1 | F32 | 4 |
| blk.19.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.19.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.19.post_norm.weight | 2560 | F32 | 10240 |
| blk.19.layer_output_scale.weight | 1 | F32 | 4 |
| blk.20.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.20.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.20.post_norm.weight | 2560 | F32 | 10240 |
| blk.20.layer_output_scale.weight | 1 | F32 | 4 |
| blk.21.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.21.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.21.post_norm.weight | 2560 | F32 | 10240 |
| blk.21.layer_output_scale.weight | 1 | F32 | 4 |
| blk.22.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.22.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.22.post_norm.weight | 2560 | F32 | 10240 |
| blk.22.layer_output_scale.weight | 1 | F32 | 4 |
| blk.23.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.23.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.23.post_norm.weight | 2560 | F32 | 10240 |
| blk.23.layer_output_scale.weight | 1 | F32 | 4 |
| blk.24.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.24.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.24.post_norm.weight | 2560 | F32 | 10240 |
| blk.24.layer_output_scale.weight | 1 | F32 | 4 |
| blk.25.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.25.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.25.post_norm.weight | 2560 | F32 | 10240 |
| blk.25.layer_output_scale.weight | 1 | F32 | 4 |
| blk.26.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.26.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.26.post_norm.weight | 2560 | F32 | 10240 |
| blk.26.layer_output_scale.weight | 1 | F32 | 4 |
| blk.27.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.27.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.27.post_norm.weight | 2560 | F32 | 10240 |
| blk.27.layer_output_scale.weight | 1 | F32 | 4 |
| blk.28.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.28.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.28.post_norm.weight | 2560 | F32 | 10240 |
| blk.28.layer_output_scale.weight | 1 | F32 | 4 |
| blk.29.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.29.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.29.post_norm.weight | 2560 | F32 | 10240 |
| blk.29.layer_output_scale.weight | 1 | F32 | 4 |
| blk.30.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.30.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.30.post_norm.weight | 2560 | F32 | 10240 |
| blk.30.layer_output_scale.weight | 1 | F32 | 4 |
| blk.31.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.31.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.31.post_norm.weight | 2560 | F32 | 10240 |
| blk.31.layer_output_scale.weight | 1 | F32 | 4 |
| blk.32.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.32.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.32.post_norm.weight | 2560 | F32 | 10240 |
| blk.32.layer_output_scale.weight | 1 | F32 | 4 |
| blk.33.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.33.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.33.post_norm.weight | 2560 | F32 | 10240 |
| blk.33.layer_output_scale.weight | 1 | F32 | 4 |
| blk.34.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.34.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.34.post_norm.weight | 2560 | F32 | 10240 |
| blk.34.layer_output_scale.weight | 1 | F32 | 4 |
| blk.35.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.35.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.35.post_norm.weight | 2560 | F32 | 10240 |
| blk.35.layer_output_scale.weight | 1 | F32 | 4 |
| blk.36.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.36.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.36.post_norm.weight | 2560 | F32 | 10240 |
| blk.36.layer_output_scale.weight | 1 | F32 | 4 |
| blk.37.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.37.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.37.post_norm.weight | 2560 | F32 | 10240 |
| blk.37.layer_output_scale.weight | 1 | F32 | 4 |
| blk.38.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.38.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.38.post_norm.weight | 2560 | F32 | 10240 |
| blk.38.layer_output_scale.weight | 1 | F32 | 4 |
| blk.39.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.39.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.39.post_norm.weight | 2560 | F32 | 10240 |
| blk.39.layer_output_scale.weight | 1 | F32 | 4 |
| blk.40.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.40.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.40.post_norm.weight | 2560 | F32 | 10240 |
| blk.40.layer_output_scale.weight | 1 | F32 | 4 |
| blk.41.inp_gate.weight | 2560x256 | Q8_0 | 696320 |
| blk.41.proj.weight | 256x2560 | Q8_0 | 696320 |
| blk.41.post_norm.weight | 2560 | F32 | 10240 |
| blk.41.layer_output_scale.weight | 1 | F32 | 4 |

## Appendix - Q4_K_M rung: complete PLE tensor table (171 tensors)

File `gemma4-e4b-heretic-housetuned.Q4_K_M.gguf` - sha256 `1851c85562830bb01cb8cf6109bc26475cab9eb13ac69180c80394449a829372` - general.file_type 15.

| tensor | shape (GGUF ne order) | type | bytes |
|---|---|---|---|
| per_layer_token_embd.weight | 10752x262144 | Q6_K | 2312110080 |
| per_layer_model_proj.weight | 2560x10752 | F16 | 55050240 |
| per_layer_proj_norm.weight | 256 | F32 | 1024 |
| blk.0.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.0.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.0.post_norm.weight | 2560 | F32 | 10240 |
| blk.0.layer_output_scale.weight | 1 | F32 | 4 |
| blk.1.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.1.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.1.post_norm.weight | 2560 | F32 | 10240 |
| blk.1.layer_output_scale.weight | 1 | F32 | 4 |
| blk.2.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.2.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.2.post_norm.weight | 2560 | F32 | 10240 |
| blk.2.layer_output_scale.weight | 1 | F32 | 4 |
| blk.3.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.3.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.3.post_norm.weight | 2560 | F32 | 10240 |
| blk.3.layer_output_scale.weight | 1 | F32 | 4 |
| blk.4.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.4.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.4.post_norm.weight | 2560 | F32 | 10240 |
| blk.4.layer_output_scale.weight | 1 | F32 | 4 |
| blk.5.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.5.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.5.post_norm.weight | 2560 | F32 | 10240 |
| blk.5.layer_output_scale.weight | 1 | F32 | 4 |
| blk.6.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.6.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.6.post_norm.weight | 2560 | F32 | 10240 |
| blk.6.layer_output_scale.weight | 1 | F32 | 4 |
| blk.7.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.7.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.7.post_norm.weight | 2560 | F32 | 10240 |
| blk.7.layer_output_scale.weight | 1 | F32 | 4 |
| blk.8.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.8.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.8.post_norm.weight | 2560 | F32 | 10240 |
| blk.8.layer_output_scale.weight | 1 | F32 | 4 |
| blk.9.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.9.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.9.post_norm.weight | 2560 | F32 | 10240 |
| blk.9.layer_output_scale.weight | 1 | F32 | 4 |
| blk.10.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.10.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.10.post_norm.weight | 2560 | F32 | 10240 |
| blk.10.layer_output_scale.weight | 1 | F32 | 4 |
| blk.11.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.11.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.11.post_norm.weight | 2560 | F32 | 10240 |
| blk.11.layer_output_scale.weight | 1 | F32 | 4 |
| blk.12.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.12.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.12.post_norm.weight | 2560 | F32 | 10240 |
| blk.12.layer_output_scale.weight | 1 | F32 | 4 |
| blk.13.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.13.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.13.post_norm.weight | 2560 | F32 | 10240 |
| blk.13.layer_output_scale.weight | 1 | F32 | 4 |
| blk.14.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.14.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.14.post_norm.weight | 2560 | F32 | 10240 |
| blk.14.layer_output_scale.weight | 1 | F32 | 4 |
| blk.15.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.15.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.15.post_norm.weight | 2560 | F32 | 10240 |
| blk.15.layer_output_scale.weight | 1 | F32 | 4 |
| blk.16.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.16.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.16.post_norm.weight | 2560 | F32 | 10240 |
| blk.16.layer_output_scale.weight | 1 | F32 | 4 |
| blk.17.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.17.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.17.post_norm.weight | 2560 | F32 | 10240 |
| blk.17.layer_output_scale.weight | 1 | F32 | 4 |
| blk.18.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.18.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.18.post_norm.weight | 2560 | F32 | 10240 |
| blk.18.layer_output_scale.weight | 1 | F32 | 4 |
| blk.19.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.19.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.19.post_norm.weight | 2560 | F32 | 10240 |
| blk.19.layer_output_scale.weight | 1 | F32 | 4 |
| blk.20.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.20.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.20.post_norm.weight | 2560 | F32 | 10240 |
| blk.20.layer_output_scale.weight | 1 | F32 | 4 |
| blk.21.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.21.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.21.post_norm.weight | 2560 | F32 | 10240 |
| blk.21.layer_output_scale.weight | 1 | F32 | 4 |
| blk.22.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.22.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.22.post_norm.weight | 2560 | F32 | 10240 |
| blk.22.layer_output_scale.weight | 1 | F32 | 4 |
| blk.23.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.23.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.23.post_norm.weight | 2560 | F32 | 10240 |
| blk.23.layer_output_scale.weight | 1 | F32 | 4 |
| blk.24.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.24.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.24.post_norm.weight | 2560 | F32 | 10240 |
| blk.24.layer_output_scale.weight | 1 | F32 | 4 |
| blk.25.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.25.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.25.post_norm.weight | 2560 | F32 | 10240 |
| blk.25.layer_output_scale.weight | 1 | F32 | 4 |
| blk.26.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.26.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.26.post_norm.weight | 2560 | F32 | 10240 |
| blk.26.layer_output_scale.weight | 1 | F32 | 4 |
| blk.27.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.27.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.27.post_norm.weight | 2560 | F32 | 10240 |
| blk.27.layer_output_scale.weight | 1 | F32 | 4 |
| blk.28.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.28.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.28.post_norm.weight | 2560 | F32 | 10240 |
| blk.28.layer_output_scale.weight | 1 | F32 | 4 |
| blk.29.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.29.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.29.post_norm.weight | 2560 | F32 | 10240 |
| blk.29.layer_output_scale.weight | 1 | F32 | 4 |
| blk.30.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.30.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.30.post_norm.weight | 2560 | F32 | 10240 |
| blk.30.layer_output_scale.weight | 1 | F32 | 4 |
| blk.31.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.31.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.31.post_norm.weight | 2560 | F32 | 10240 |
| blk.31.layer_output_scale.weight | 1 | F32 | 4 |
| blk.32.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.32.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.32.post_norm.weight | 2560 | F32 | 10240 |
| blk.32.layer_output_scale.weight | 1 | F32 | 4 |
| blk.33.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.33.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.33.post_norm.weight | 2560 | F32 | 10240 |
| blk.33.layer_output_scale.weight | 1 | F32 | 4 |
| blk.34.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.34.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.34.post_norm.weight | 2560 | F32 | 10240 |
| blk.34.layer_output_scale.weight | 1 | F32 | 4 |
| blk.35.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.35.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.35.post_norm.weight | 2560 | F32 | 10240 |
| blk.35.layer_output_scale.weight | 1 | F32 | 4 |
| blk.36.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.36.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.36.post_norm.weight | 2560 | F32 | 10240 |
| blk.36.layer_output_scale.weight | 1 | F32 | 4 |
| blk.37.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.37.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.37.post_norm.weight | 2560 | F32 | 10240 |
| blk.37.layer_output_scale.weight | 1 | F32 | 4 |
| blk.38.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.38.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.38.post_norm.weight | 2560 | F32 | 10240 |
| blk.38.layer_output_scale.weight | 1 | F32 | 4 |
| blk.39.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.39.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.39.post_norm.weight | 2560 | F32 | 10240 |
| blk.39.layer_output_scale.weight | 1 | F32 | 4 |
| blk.40.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.40.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.40.post_norm.weight | 2560 | F32 | 10240 |
| blk.40.layer_output_scale.weight | 1 | F32 | 4 |
| blk.41.inp_gate.weight | 2560x256 | Q4_K | 368640 |
| blk.41.proj.weight | 256x2560 | Q4_K | 368640 |
| blk.41.post_norm.weight | 2560 | F32 | 10240 |
| blk.41.layer_output_scale.weight | 1 | F32 | 4 |

