# F16-022_RECORD.md — gated PLE residual injection in gemma4-gufo-extension

**Slice:** F16-022 (Phase 1). **Date:** 2026-12-02. **Machine:** purpleraider (homelink-775910).
**Branch:** `yrsa/f16-022-ple-injection` @ `91808b41eb7a3d7b99012f3b1ba44a04b2860241`
(ls-remote verified against fork `hrabanazviking/gemma4-gufo-extension`).
**Worktree:** `~/src/gufo-f16-ext-inject` on purpleraider. **Logs + dumps:** `~/src/gufo-f16-bench/ext-inject/` on purpleraider.
**Resident:** supervisor pid 3666125 verified alive with unchanged cmdline before, during and after every run; never touched.

## 1. Gate verdict

**GATE PASS.** Per-layer hidden-state comparison against the llama.cpp oracle on the real E4B F16 rung (`gemma4-e4b-heretic-housetuned.F16.gguf`, sha256 prefix `b1945ca2bf4b1855…` re-verified after the runs — rung untouched), fixed token ids fed directly to both sides (no tokenizer): prefill ids {2, 651, 6037, 235248, 108, 10747, 5646, 2134}, decode step id 791.

- **Prefill (8 rows): cosine ≥ 0.999 at every one of the 42 layers. Worst: layer 28, cos = 0.99999983.**
- **Decode (1 step): cosine ≥ 0.999 at every one of the 42 layers. Worst: layer 18, cos = 0.99999990.**
- Full per-layer table: `~/src/gufo-f16-bench/ext-inject/cosine_table.txt` on purpleraider; raw dumps `ext_prefill.bin` / `ext_decode.bin` / `oracle_prefill.bin` / `oracle_decode.bin` beside it ([layer][row][2560] FP32).
- Oracle extraction: a libllama harness (`oracle_dump.cpp` in the log dir) capturing the gemma4 graph's `l_out-<layer>` tensors through the context eval callback (`cb_eval`), CPU execution, logits requested at every position so llama.cpp does not prune hidden rows at the shared-KV boundary. Extension side: `Reference::Forward` with the layer trace (`ext_probe.cpp`).

## 2. Integration (step 1)

Branch created from `yrsa/f16-021-ple-proj` @ 3d90a5e2; `yrsa/f16-020-ple-gather` @ 646a8101 merged (merge commit 7a2fe00). The file sets were disjoint except the two test-registration files: `extension.cmake` and `extension.json` conflicted on adjacent registration lines and were resolved by keeping **both** siblings' registrations (ple_proj + ple_proj_ops + ple_gather). Battery on the merged tree before any new code: `ctest -L gemma4` **14/14 passed** (1 skipped, `gemma4.artifact`).

## 3. What changed (commit 91808b4)

- **`ple_inject.hpp` (new):** the named op core `PleGateActivate` — `out = gelu_tanh(gate) * ple_slice` in P-space — with the §5 contract in its header (injection point, order, same-h residual rule).
- **`reference.cpp` / `reference.hpp`:**
  - `ple_in` is built once per forward, before the block loop, from x0 and the gathered rows via F16-021's `ProjectPerLayerInputs` (HF arrangement), exposed via `PerLayerInputs()`.
  - The injection sits at F16-019's comment-marked slot in the block loop, per row: `MatMul(ple_inp_gate, x) → PleGateActivate(× ple_in slice of this block) → MatMul(ple_proj) → RmsNorm_H(ple_post_norm) → x += branch`, then `ApplyLayerOutputScale` as the block's last operation. Exactly one injection per block; no second injection anywhere.
  - Shared-KV source wiring — see §5.
- **`hip/ple_inject.hpp` + `hip/ple_inject.hip.cpp` (new):** device form of `PleGateActivate` (one workgroup per row), registered in the strict-FP HIP source group in `extension.cmake`.
- **`tests/ple_inject_test.cpp` (new, `gemma4.ple_inject`, cpu):** op vs independent double reference; a zero-attention/zero-FFN GGUF miniature whose blocks reduce to exactly `(x + PLE branch(x)) * layer_output_scale` (scales 0.5 / 2.0), traced outputs matched against the in-test double computation at both layers — this pins injection point, branch order and scale-last together; a 3-block shared-KV miniature (shared sliding tail, kv_source = block 0) completing prefill + decode with finite traces.
- **`tests/ple_inject_ops_test.cpp` (new, `gemma4.ple_inject_ops`, hip;gpu;gfx1151):** device op vs CPU op at P=256, rows 1 and 8: **max_abs 1.49e-8** (log `ple_inject_ops_test.log`, run under the GPU flock after a MemAvailable check, 120.7 GB).

## 4. OQ-2 resolved — the gelu flavour

PLE_SPEC.md OQ-2 is closed: llama.cpp's `ggml_gelu` **is** the tanh approximation. `ggml_gelu_f32` (ggml/src/ggml-cpu/vec.h:1003–1005, constant at vec.h:998) computes `0.5f*x*(1+tanhf(sqrt(2/pi)*x*(1+0.044715*x*x)))` — the same formula and constants as HF's `gelu_pytorch_tanh` and as the extension's existing `GeluTanh`. The branch uses the tanh form; the oracle gate (§1, agreement to ~1e-7 in cosine at every layer) confirms the choice end-to-end. The per-layer bisect the brief held in reserve was not needed: no layer failed.

## 5. Found-and-fixed: shared-KV wiring in the reference loop (F16-018's flagged blocker)

As F16-018 warned, binding was binding-only: shared tail blocks (24–41) bind no `attn_k`/`attn_v`/`attn_k_norm`, and the reference loop unconditionally projected K/V from them — a full 42-layer forward on the extension side could not run. Fixed in-slice under house law 5: `Reference::Attention` now takes a `kv_layer`; a block with no K projections reads the KV cache of its kv_source — `first_shared − (is_swa ? 2 : 1)` (llama.cpp gemma4.cpp:16–18; PLE_SPEC.md §7) — and writes no cache of its own. Proven by the gate: shared layers 24–41 all pass at cos ≥ 0.9999998, and by the shared-KV miniature in the battery.

## 6. Named boundary (not hidden)

The HIP **executor** does not yet call the branch: `hip/device_model` carries no PLE weights, and the dense finish path fuses post-FFN norm + residual + scale in `PostFeedForwardNorm`. What F16-022 lands on the HIP side is the branch's device core op, graded against the CPU op (§3). The remaining executor wiring — device-model PLE binding, per-forward device `ple_in` (F16-021's device op exists), gate/proj projections, and the residual add inside the finish kernels **before** the `* scale` factor at the insertion point F16-019 §4 named — is the next slice's work, as is any HIP-side E4B run. The roadmap gate itself (per-layer parity vs the oracle) runs on the CPU reference path, the fidelity oracle the HIP paths are checked against (F16-019 §4).

## 7. Battery

Host: `~/src/gufo-speed-core` (Extension API 0.2.14), build dir `~/src/gufo-f16-bench/ext-inject/build`, Ninja, CPU (HIP off), `GUFO_EXTENSIONS=*`, `GUFO_EXTENSION_DIRS=~/src/gufo-f16-ext-inject`, `BUILD_TESTING=ON`, via `nix develop` (`build.sh` in the log dir).

- `gemma4_ple_inject_test`: **PASS** (`ctest.log`).
- Neighbour suites: `ctest -L gemma4` — **15/15 passed**, 1 skipped (`gemma4.artifact`). The battery grew from 14 to 15 with `gemma4.ple_inject`.
- GPU gate binary: `ple_inject_ops_test` in the log dir; log `ple_inject_ops_test.log`: **PASS**.
- Gate harnesses + runs: `ext_probe.cpp` / `oracle_dump.cpp`, logs `ext_run.log` / `oracle_run.log`, comparison `compare.py` → `cosine_table.txt`, all in the log dir.
