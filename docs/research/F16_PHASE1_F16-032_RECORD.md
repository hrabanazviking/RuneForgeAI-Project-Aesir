# F16-032_RECORD.md — E2B-class shape check

**Slice:** F16-032. **Date:** 2026-12-02. **Machine:** purpleraider (homelink-775910).
**Base:** `yrsa/f16-029-quant-ple` @ 84ddb8b6238829d033b0237b14403c3e644d9c46 (ls-remote verified).
**Resident:** supervisor pid 3666125 verified alive before work; never touched.

## Road chosen: REAL ARTIFACT (not synthetic)

Found: `/mnt/vault/models/gguf/gemma-4-E2B-it-ultra-uncensored-heretic.Q8_0.gguf` (4.7 GB).
Per brief, a real E2B PLE artifact is preferred over the synthetic road. Census + load/grade follow.

## E2B census (headers only, /tmp/f16032_out/Q8_0.json on purpleraider)

601 tensors, 56 KV. Geometry: **35 layers, hidden 1536, ple_dim 256, ple_total 8960**,
heads 8, **kv_heads 1 (MQA)**, key/value 512 global / 256 SWA, shared_kv_layers 20,
FFN per-layer array: **6144 on layers 0-14, 12288 on layers 15-34**; sliding pattern:
global at layers 4,9,14,19,24,29,34. PLE surface 143 tensors (3 global + 35×4):
per_layer_token_embd [8960, 262144] Q8_0; **per_layer_model_proj [1536, 8960] Q4_0_4_4
(not F16)**; per_layer_proj_norm [256] F32; per-block inp_gate/proj Q8_0, post_norm F32,
layer_output_scale F32. Artifact sha256 pending (background hash started; recorded below).

## Real-artifact gate probe (old F16-017 probe + patched copies in /tmp only; artifact untouched)

- Unmodified artifact: `CONFIG_REJECT: per-layer feed-forward widths are not supported`.
- Copy with FFN array patched uniform: `CONFIG_REJECT: gemma4 attention.shared_kv_layers=20
  disagrees with the attn_k tensors at layer 15`.
- Copy with FFN uniform + shared_kv patched to 0: `CONFIG_OK: layers=35 hidden=1536
  ple_dim=256 ple_total=8960`, then binding stops only at the patched-away FFN tensor
  mismatch (blk.15.ffn_gate [1536,12288] vs expected [1536,6144]) — i.e. PLE config
  admission itself is geometry-generic.

## Named remainders for the real artifact (exact locations)

- R1: `config.cpp` (PerLayer feed_forward_length uniformity loop, ~line 214-225):
  per-layer FFN widths rejected; downstream `weights.cpp`/`Config::ffn_size` assume one
  width. E2B needs per-layer FFN (6144/12288).
- R2: `config.cpp` shared-KV cross-check (F16-017): assumes shared layers are the tail
  with no attn_k tensors; E2B declares shared_kv_layers=20 yet carries attn_k on all
  35 layers (disagreement first at layer 15).
- R3: `weights.cpp:60` `kPleModelProj = {kF16}` and `hip/executor.cpp` PLE gate require
  per_layer_model_proj F16; the E2B artifact's is Q4_0_4_4. (PLE table types F16/Q8_0/Q6_K
  admitted; E2B's table is Q8_0, fine.)

## Hardcoded-constant hunt

grep for 2560 / 10752 / 42 over the non-test PLE path (config, weights, ple_*.hpp,
hip/ple_*, executor PLE sections, reference): **no code literals** — E4B numbers appear
only in comments. All PLE dims flow from Config (hidden_size, per_layer_input_dim,
num_layers, PerLayerInputTotal()).

## Synthetic E2B battery added (branch yrsa/f16-032-e2b-shape)

- `tests/config_test.cpp`: CheckPleE2bGeometry — full E2B config admission + weight
  binding (ple_bound=108/108, census 143/143) at 35/1536/256/MQA dims.
- `tests/ple_gather_test.cpp`: CheckE2bQ8_0 — Q8_0 gather, 35×256, exact vs dequant ref.
- `tests/ple_proj_test.cpp`: CheckE2bClass — projection+norm at {1536,256,35} vs
  double reference under the F16-007 filed bounds.
- Injection: PleGateActivate op is width-parameterized and already exercised at
  ple_dim 256; end-to-end injected-block coverage remains the F16-022 miniature
  (geometry from Config, no E4B literals in reference.cpp PLE path).

## Verdict + banking

Artifact sha256: `22f65f11cb93725a785a4999f329b51fe50850eaed60e3b6ae21e0709b8f2d4d`
(Q8_0 rung, 4.7 GB per ls -lh).

**GATE: PASS for the PLE path at E2B geometry (synthetic battery equivalent, per the
brief's gate wording), with the real artifact's three non-PLE-path gaps filed as named
remainders R1-R3 above — no silent partial pass.** PLE config admission on the real
artifact's geometry is additionally proven directly (CONFIG_OK 35/1536/256/8960 on the
patched-copy probe once the two non-PLE metadata blockers were patched away in the copy).

Battery (bench dir `~/src/gufo-f16-bench/e2b/` on purpleraider, GPU build, flock held):
`ctest -L gemma4` — **100% passed, 0 failed, 32 tests** (skips are the pre-existing
artifact/external set, incl. gemma4.artifact and gemma4.ple_continuation).
Direct reruns: config_test PASS, ple_gather_test PASS, ple_proj_test PASS with
`e2b-class: rows=2 max_abs=5.25e-06 max_rel=2.41e-06 rel_count=16339` (well inside the
F16-007 filed bounds 1.1e-3 / 1.2e-4).

Banked: branch `yrsa/f16-032-e2b-shape` @ `5952cc5d96881e8824bb4141cc66d5dfb969731b`,
push to `fork` verified by `git ls-remote`. Worktree `~/src/gufo-f16-ext-e2b`.
Resident supervisor pid 3666125 verified alive before and after; never touched.
No production code changed — the PLE path needed no fix; only tests were added
(+137 lines, 3 test files).
