# F16-029_RECORD.md — PLE for the Q8_0 and Q4_K_M rungs

**Slice:** F16-029 (Phase 1). **Date:** 2026-12-02. **Machine:** purpleraider (homelink-775910).
**Base:** `yrsa/f16-027-first-light` @ bd6a8245b2a45572bbe15e2d9687d584faf38120.
**Branch:** `yrsa/f16-029-quant-ple`. **Worktree (device):** `~/src/gufo-f16-ext-quantple`.
**Evidence dir (device):** `~/src/gufo-f16-bench/quantple/`.
**Resident:** supervisor pid 3666125 — verified alive at start; never touched.
**Rungs:** /mnt/vault/finetune-master/gguf-ladder/ — F16 b1945ca2…, Q8_0 dad677cd…, Q4_K_M 1851c855… (census pins).

## Status: COMPLETE — GATE PASSED (see bottom).

## Blocker being removed (from F16-028)

- `hip/executor.cpp` throw (~line 301): device PLE path requires `per_layer_token_embd` +
  `per_layer_model_proj` bound as F16. Q8_0 rung's table is Q8_0; Q4_K_M rung's table is Q6_K;
  `per_layer_model_proj` is F16 in ALL rungs (census). F16-020's CPU gather already covers
  F16/Q8_0/Q6_K rows via host DequantizeRow.

## Implementation (this slice)

- **`hip/ple_gather.hip.cpp`:** two new device kernels beside the untouched F16 kernel.
  Q8_0: block_q8_0 (34 B / 32 values), `d * qs[i]`. Q6_K: block_q6_K (210 B / 256 values),
  element unpacking mirroring `Q6Value` in the core's ggml_dequant.cpp exactly (segment/lane
  split, scale_index = half*8 + lane/16 + segment*2, quant = ((high<<4)|low) − 32,
  value = d * scales[idx] * quant, same multiplication order as the CPU oracle).
  Dispatch admits F16/Q8_0/Q6_K; row-width divisibility checked; any other format returns
  false without launching (loud failure preserved).
- **`hip/executor.cpp`:** the F16-023 admission gate now accepts table types
  F16/Q8_0/Q6_K; `per_layer_model_proj` stays F16-only (it is F16 in all rungs and the
  device projection op is binary16). Error string updated to name the admitted set.
- **`hip/ple_gather.hpp`:** doc updated to the admitted-format set.
- **`tests/ple_gather_ops_test.cpp`:** extended — synthetic Q8_0 and Q6_K tables
  (deterministic payloads, block scale pinned to fp16 1.0) must gather bit-identically
  to the CPU gather, rows {0,517,1023} and {791}; rejection now pins kQ4_K as the
  unadmitted format + zero rows.
- No change to binding/upload: `device_model` already copies the table exactly as
  encoded with its native type; the per-layer `ple_inp_gate`/`ple_proj` ride the generic
  `Project` path (Q4_K/Q6_K/Q8_0 GEMV formats already supported engine-wide).
- F16 path behaviourally unchanged: same kernel, same admission for F16 tables.

## Build + battery

- Worktree `~/src/gufo-f16-ext-quantple` from bd6a8245 (ls-remote verified); GPU build
  (core `~/src/gufo-speed-core`, GUFO_EXTENSION_DIRS=worktree) exit 0; binary sha256
  `06eb246e91e6df83…`. Evidence: `~/src/gufo-f16-bench/quantple/` (`logs/`, `raw/`, `gate_*`).
- GPU `ctest -L gemma4`: **100% passed, 0 failed out of 32** — including the extended
  `gemma4.ple_gather_ops` (F16/Q8_0/Q6_K device gather bit-identical to the CPU gather).
- F16 regression proof on this build: bench tg128 d0 **20.14** (F16-028: 20.11) and the
  512-token probe body **byte-identical** to F16-028's (only the [Model Load] timing line
  differs) — the F16 rung's path is behaviourally unchanged.

## Gate — Q8_0 rung (table Q8_0): PASS

- Bench (tg128, warm, raw, `-r 3`): d0 **32.25 ± 0.07**, d512 30.69, d2048 30.47,
  d8192 30.09, d24576 **27.82 ± 0.02** t/s. Prefill: pp512 @ d0 2847.14, pp2048 @ d0 2502.91 t/s.
- Serve harness (F16-002 prompts, port 18730): prose decode 31.39 t/s, TTFT 44.29 ms;
  code 31.13, TTFT 41.10 ms; long (6,323 tok) decode 30.36, prefill 2216.86 t/s, TTFT 2864.31 ms.
  All three replies coherent and on-task (same planning-preamble template behaviour as F16).
- Footprint (serve): MemAvailable 119,935,724 → min 110,034,248 kB = **≈9.44 GiB** peak;
  `gpu_device_used_mib=9921`; VmHWM 546,964 kB.
- Probe (512 greedy): **CLEAN** — 318 words, garbage_ratio 0.0, distinct_4gram 1.000, loop 0.0.
  Excerpt: “…One stormy night, a young sailor named Thomas came to the lighthouse seeking
  shelter. He was shivering and his clothes were torn. The keeper, whose name was Silas,
  offered him a warm meal and a dry bed…”
- A-111 grade vs llama.cpp CPU oracle: **FAITHFUL.** Exact word-prefix of 44 words, then a
  single-token near-tie flip (oracle “soaked,” / Gufo “his clothes were torn”) after which
  both streams continue the same story coherently (4-gram overlap 0.1543 — expected
  post-flip decorrelation, not degeneration: probe CLEAN). Decisive cross-check, the
  F16-023 device standard vs Gufo's own CPU reference (fixed ids, `gate_Q8_0/`):
  per-layer cosine prefill worst **0.99999993**, decode worst **0.99999997** (≥0.999 at
  all 42 layers), prefill argmax 8/8, decode argmax 1/1 — rank-0 agreement at every
  probed position, inside the A-111 FAITHFUL band.

## Gate — Q4_K_M rung (table Q6_K): PASS

- Bench (tg128, warm, raw, `-r 3`): d0 **44.00 ± 0.37**, d512 40.90, d2048 40.63,
  d8192 39.93, d24576 **35.26 ± 0.11** t/s. Prefill: pp512 @ d0 2575.21, pp2048 @ d0 2841.48 t/s.
- Serve harness: prose decode 42.69 t/s, TTFT 37.98 ms; code 41.89, TTFT 39.21 ms;
  long decode 39.89, prefill 2615.60 t/s, TTFT 2429.27 ms. Coherent, on-task throughout.
- Footprint (serve): MemAvailable 120,698,996 → min 112,665,592 kB = **≈7.66 GiB** peak;
  `gpu_device_used_mib=7453`; VmHWM 548,144 kB.
- Probe (512 greedy): **CLEAN** — 201 words, garbage_ratio 0.0, distinct_4gram 1.000, loop 0.0.
  Excerpt: “…One day, a young sailor came to stay with the keeper. He laughed at the old
  man's routine. "Why do you polish it so much? It's just a lamp, not a treasure chest."…”
- A-111 grade vs llama.cpp CPU oracle: **FAITHFUL.** Exact word-prefix of 37 words, then
  near-tie divergence (its wording differs from F16's as F16-028 already noted for this
  rung's oracle itself; 4-gram overlap 0.1753). Device-standard cross-check (`gate_Q4_K_M/`):
  per-layer cosine prefill worst **0.99999990**, decode worst **0.99999996**, prefill
  argmax 8/8, decode argmax 1/1 — rank-0 at every probed position.

## Banking + resident

- Commit `84ddb8b6238829d033b0237b14403c3e644d9c46` on `yrsa/f16-029-quant-ple`
  (4 files: hip/ple_gather.hip.cpp, hip/ple_gather.hpp, hip/executor.cpp,
  tests/ple_gather_ops_test.cpp); pushed with explicit refspec to `fork`;
  `git ls-remote` verified at that commit.
- Resident supervisor pid 3666125 alive with unchanged cmdline before, between, and
  after every run; never touched. Side port 18730 free at end; no stray serve processes.
- Rung sha256s re-verified at end = census pins (F16 b1945ca2…, Q8_0 dad677cd…,
  Q4_K_M 1851c855…) — untouched.
- For the coordinator's ITEM11 completion: Q8_0 tg128 **32.25 @ d0 → 27.82 @ d24576**;
  Q4_K_M tg128 **44.00 @ d0 → 35.26 @ d24576**; both FAITHFUL, both CLEAN, full
  depth/prefill/TTFT/footprint rows above and in `~/src/gufo-f16-bench/quantple/logs/`.

## Status: COMPLETE — GATE PASSED (both quant rungs serve coherently + FAITHFUL grades filed).
