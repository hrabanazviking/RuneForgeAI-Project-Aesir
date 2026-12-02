# F16-023_RECORD.md — PLE table placement on UMA + HIP executor wiring

**Slice:** F16-023 (Phase 1). **Date:** 2026-12-02. **Machine:** purpleraider (homelink-775910).
**Branch:** `yrsa/f16-023-ple-placement` from `91808b41` (F16-022, ls-remote verified).
**Worktree:** `~/src/gufo-f16-ext-place` on purpleraider. **Logs + dumps:** `~/src/gufo-f16-bench/ext-place/`.
**Resident:** supervisor pid 3666125 verified alive before work; never touched.
**Rung:** E4B F16, sha256 prefix `b1945ca2bf4b1855…` re-verified at slice start.

## 0. What F16-022 left open (its §6), and what this slice does

- Device-model PLE binding: `hip/device_model` carried no PLE weights.
- Device-resident PLE table placement (this slice's title) + device gather.
- Per-forward device `ple_in` in the HIP executor (F16-021's device op exists, unused by the executor).
- Finish-kernel fusion: the dense finish (`PostFeedForwardNorm`) fuses
  post-FFN norm + residual + `* layer_output_scale`; the PLE branch must
  land between the residual add and the scale.
- Found while reading the executor (recorded, fixed in-slice under Law 5):
  the target `Forward` also had no shared-KV wiring — a shared tail block
  (attn_k empty) would project from an empty tensor and write its own
  cache. The reference loop's F16-022 fix has no HIP counterpart yet;
  E4B decode on device cannot run without it, so it is part of this slice.

## 1. Gather-traffic accounting (decode roofline addition)

E4B geometry (PLE_CENSUS / config): layers L=42, ple_dim P=256,
hidden H=2560, ple_total = L*P = 10752.

Per decode token, the gather touches exactly one table row:
- table row bytes (F16): 10752 × 2 B = **21,504 B/token** — the only
  table traffic per token; the table is NOT streamed per layer.
- ple_raw written: 10752 × 4 B (FP32) = 43,008 B; ple_in read per layer
  slice: 256 × 4 B × 42 = 43,008 B/token total.
- per-layer branch weights streamed (as every projection is):
  inp_gate 2560×256×2 B = 1,310,720 B and proj 256×2560×2 B =
  1,310,720 B per layer → 42 × 2,621,440 B = 110,100,480 B/token.
  (These are ordinary GEMV weight streams, counted in the model's
  per-token weight total, not gather traffic.)
- **Gather traffic filed for the roofline: 21,504 B/token**
  (0.02% of the ~15.9 GB/token F16 weight stream — placement cost is
  residency, not bandwidth).
- Table residency: vocab 262,144 × 10752 × 2 B = 5,637,144,576 B
  ≈ 5.25 GiB device-resident (measured at load, §4).


## 2. Implementation (this slice)

- **`hip/ple_gather.hpp` + `hip/ple_gather.hip.cpp` (new):** device gather
  from the resident table — one workgroup per token row, binary16→FP32
  conversion (exact for F16, so device rows are bit-identical to the CPU
  gather's F16 path). Non-F16 tables return false without launching; the
  executor then fails loudly (quantized rungs ride with F16-029).
- **`hip/device_model`:** `DeviceLayer` gains `ple_inp_gate / ple_proj /
  ple_post_norm` (uploaded + BF16→F16 conversion like the other
  projections); `DeviceModel` gains the resident globals
  `per_layer_token_embd / per_layer_model_proj / per_layer_proj_norm`
  and `ple_table_bytes()`. The PLE projections join the binary16-prefill
  admission loop so `half_prefill` cannot claim a path it cannot serve.
- **`hip/executor`:** scratch gains `ple_raw / ple_in / ple_scratch`
  ([max_rows][ple_total] FP32 each, PLE models only). The constructor
  refuses a PLE model whose table/projection are not F16-resident, or
  with any layer's PLE tensors missing — by name, never zero-filled.
  - Forward, before the block loop: gather from `tokens_` + chunked
    `PleProjectPerLayerInputs` (≤16-row op bound; rows are
    batch-invariant) builds `ple_in` from x0.
  - Shared-KV wiring (found-and-fixed, §0): a shared block projects Q
    only, `QueryPost` in place, and attends the source block's cache
    (`first_shared − (sliding ? 2 : 1)`), mirroring the draft path.
  - Finish fusion split (dense path): `PostFeedForwardNorm(o, post_norm,
    scale=1, next=null)` → `Project(ple_inp_gate, x)` →
    `PleGateActivate(gate, ple_in, layer)` → `Project(ple_proj)` →
    `PostFeedForwardNorm(branch, ple_post_norm, output_scale, next…)`
    with the original call's next-norm/Q8/binary16/pack arguments — the
    branch's norm+add lands inside the finish kernel before its
    `* scale`. MoE+PLE throws by name (no admitted model pairs them).
- **Tests:** `tests/ple_gather_ops_test.cpp` (new, `gemma4.ple_gather_ops`,
  hip;gpu;gfx1151): device gather bit-identical to the CPU gather at
  ple_total=10752, rows 3 and 1; non-F16 and zero-row rejection.
  Registered in `extension.cmake` + `extension.json`.


## 3. Found-and-fixed: split-attention grouping was hardcoded to the 31B shape

First device run: model loaded with the table resident
(`resident_bytes=15,775,736,576`), then prefill threw
`split attention head grouping unsupported`. Root cause:
`LaunchAttention` hardcoded `kGroup = D == 256 ? 2 : 8` (the 31B
geometry: 32 heads, kv 16/4). The E4B shape is heads=8, kv_heads=2 at
every layer — group 4 at both head dims (GGUF metadata read directly:
`attention.head_count=8`, `attention.head_count_kv=2`). The split
kernel itself (`RowSplitAttentionKernel<D, G, …>`) is fully generic
in G; only the dispatch was shape-locked. Fix: `LaunchAttention`
dispatches on the actual `heads / kv_heads` ∈ {2, 4, 8} into
`LaunchAttentionGrouped<D, G>` (the former body, unchanged for the
legacy groups); any other grouping stays a loud refusal. In the
f16-prefill WMMA-decline branch, a non-legacy grouping with an FP32
output takes the KV-11 blocked split road (batch-invariant, derived
keys included) instead of the single-pass kernel that cannot
reconstruct derived keys; legacy groupings keep their exact roads.
This is an admission/dispatch fix in the F16-072 family, landed here
because the gate cannot run without it (Law 5).


## 4. Found-and-fixed: F16 token embeddings silently decoded as zeros (pre-existing)

First full device run produced exact zeros at every layer and in the
logits (deterministically), while the 26B-A4B Q8_0 control on the same
build produced real logits (argmax 236789) — the break was
E4B-specific, and a bisect with the PLE branch disabled (V1) still
zeroed, exonerating the new PLE code. Root cause, in
`hip/ggml/prefill_embed.hip.cpp`: `BatchedEmbeddingLookupKernel` has
cases for BF16, F32 and Q8_0, and every other type falls into a
quant-block branch — but `QuantBlockQK(kF16) == 0`, so an F16 table's
rows decode as all-zero embeddings and the whole forward follows.
The quantized 31B/26B models never fired the hole; the F16 ladder's
`token_embd` is F16. This is the house's worst defect class (a kernel
silently doing nothing for an unlisted shape). Fix: an explicit
`kF16` case (`__half2float` of the row), mirroring the BF16/F32 cases.


## 5. Gate verdict — PASS

Harness: `~/src/gufo-f16-bench/ext-place/` on purpleraider —
`hip_probe.cpp` (engine load, tap-sink trace, F16-022's fixed ids:
prefill {2, 651, 6037, 235248, 108, 10747, 5646, 2134}, decode 791)
and `ref_logits.cpp` (the F16-022 CPU probe + logits). The CPU
reference traces reproduce F16-022's dumps **byte-identically**
(cmp-verified), so the comparison base is F16-022's own.

- **(a) Gather traffic filed:** §1 — 21,504 B/token touched;
  table residency 5,637,144,576 B.
- **(b) Decode runs with the table resident, inside budget:**
  `LOAD_OK resident_bytes=15,775,736,576`; MemAvailable
  120,599,360 kB → min-during 104,116,980 kB = **Δ 15.72 GiB** across
  load + prefill + decode, fully recovered after exit
  (120,452,144 kB). Same class as the F16-009 budget (a Zen-class
  load of a 1.56 GiB model dropped 10.8–13.7 GiB; this is a
  13.92 GiB F16 model whose delta is 15.72 GiB). Bench on the rung:
  pp512 **2169.98 t/s**, tg128 **19.97 t/s** (`bench_e4b.log`).
- **(c) Fidelity:** device per-layer cosine vs the F16-022 CPU
  reference — **prefill worst 0.99999987 (layer 24, inside the
  shared tail), decode worst 0.99999996 (layer 23); ≥ 0.999 at all
  42 layers both ways** (`compare1.log`). Logits: prefill argmax
  matches the reference on 8/8 rows (max_abs 0.0162); decode argmax
  **236793 == reference** (logit 23.676 vs 23.673, max_abs 0.0096).
  Two consecutive device runs are **byte-identical** (prefill trace,
  decode trace, decode logits — cmp-verified): the placement does
  not change results. On byte-identity vs the CPU dumps themselves:
  the HIP path is FP32-accumulated device arithmetic, graded by the
  campaign's standing device standard (F16-022's own cosine ≥ 0.999
  gate + the F16-007 bounds), not by CPU byte-identity, which no HIP
  path in this engine meets; determinism byte-identity run-to-run
  is proven above.
- Observation (not a gate item): `gufo prompt` on the tested prompts
  emits an immediate `<end_of_turn>` (id 107 — both the device and
  the CPU reference predict 107 as the next token after the fixed
  prefill sequence), so the driver prints no text; the token-level
  decode path is the verified surface, per the harness conventions.

## 6. Battery

- HIP build (`build-gpu`, host `~/src/gufo-speed-core`, HIP on):
  `ctest -L gemma4` — **100% passed, 0 failed out of 29** (1 skipped,
  `gemma4.artifact`), run twice (before and after the §3/§4 fixes),
  exit 0 both times (`gpu_ctest.log`). New test
  `gemma4.ple_gather_ops` passes (device gather bit-identical to CPU).
- CPU build (`build-cpu`, HIP off): `ctest -L gemma4` — **100%
  passed out of 15** (1 skipped) (`ctest_cpu.log`); the count matches
  F16-022's battery (the new ops test is HIP-labelled).
- Neighbour control: the 26B-A4B Q8_0 resident model on this build —
  real logits, decode argmax 236789 (`probe26/run.log`).

## 7. Banking + resident

- Commit `3b7daa7760240f6041a8d60427d2a3c380da8992` on
  `yrsa/f16-023-ple-placement`; pushed with explicit refspec to
  `fork`; `git ls-remote` verified the branch at that commit.
- Resident supervisor pid 3666125 verified alive with unchanged
  cmdline before, during and after every run; never touched.
- Rung sha256 prefix re-verified after all runs: `b1945ca2bf4b1855…`
  — untouched.
- Named remainders: prefill forwards wider than the session chunk
  on group-4 shapes ride the WMMA stage where it accepts them and
  the blocked split road where it declines with an FP32 output;
  binary16-output prefill at group 4 past 16 rows is F16-024's
  batched-prefill territory. Quantized PLE rungs (Q8_0/Q4_K_M)
  refuse loudly at Executor construction until F16-029.
