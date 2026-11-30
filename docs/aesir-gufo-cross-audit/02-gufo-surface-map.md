# Gufo Surface Map — Aesir × Gufo Cross-Audit, Piece 02

**Scope.** Gufo (upstream MIT C++20/HIP inference engine for AMD Strix Halo /
`gfx1151` only) as forked by Volmarr Wyrd
(`hrabanazviking/gufo-RuneForgeAI-Hacks-and-Experiments`). This map states
what Gufo *is* at file level — models, quant coverage, dequant strategy,
grading machinery, cache bounds — so the cross-audit can judge what an
outside engine (Aesir) could supply. No code was changed, nothing was built.

**Evidence base.** (1) House dossiers `~/workspace/.verify-tmp/gufo-study/
dossiers/00–05` (upstream `800ce328`, v0.34.0, 2026-11-15). (2) The upstream
tree on this VM at `~/workspace/.verify-tmp/gufo-study/upstream/` — every
load-bearing dossier claim below was spot-verified there; paths are relative
to that tree unless stated. (3) Fork state read by git plumbing only
(`git show` / `git log` / `git ls-tree` / `git diff --name-status` against
refs, no checkout) on purpleraider `~/src/gufo-dev`. (4) The Gemma 4
extension read the same way in `~/src/gemma4-gufo-extension` on purpleraider.

**Summary.** Gufo is a single native binary, compiled-in extensions only,
with a deliberately tiny curated model set (8 extensions, 9 model rows at
v0.34.0) and per-model hand-tuned HIP kernels. Its CPU-side GGUF layer is
broad — it can *read and CPU-dequantize every IQ format including IQ1_S and
IQ1_M* — but its *GPU* quant surface is narrow and per-model: the Qwen
family GEMM route accepts only nine quant types direct on GPU, and of the
IQ family only IQ4_NL, IQ4_XS and IQ3_S have a Qwen GPU path. The low-bit
IQ formats (IQ1_S, IQ2_*, IQ3_XXS) reach the GPU only inside two vendored
ggml MMQ codebases — genuinely exercised only by DeepSeek V4 Flash, whose
pinned artifact is itself an IQ2_XXS model — and are rejected outright by
the Qwen route table. That asymmetry (complete CPU IQ fidelity knowledge,
thin GPU IQ execution) is the single largest surface an outside engine
could fill.

---

## 1. Fork state vs the dossier snapshot (verified 2026-11-29)

- `fork/main` = `1b7b823a` — exactly **one** house commit past the dossier
  HEAD `800ce328` ("chore: add user-data guard patterns to .gitignore").
  `git show fork/main:version.txt` = **0.34.0**; CHANGELOG head is still the
  0.34.0 entry. So the dossier snapshot *is* fork main, for practical
  purposes. (This corrects the brief's expectation that fork main had moved
  materially past the snapshot — it has not.)
- The movement is on `fork/yrsa/our-gufo` = `47b74d22`:
  `git show …:version.txt` = **0.37.0**, reached by repeated merges of a
  newer upstream line (PR numbers up to #1480 in the log) plus house work.
  Its `extensions.lock` lists **10** extensions — the v0.34.0 eight plus
  upstream's newer `inkling2` and `loom`. House additions verified by
  `git diff --name-status fork/main...fork/yrsa/our-gufo` and the branch's
  own records: `RUNEFORGEAI_MAD_DATA_SCIENTIST_GUFO.md` (house charter),
  `campaign/STATE.md` (governance/phases record), Phase 1 default-model
  env setting (`GUFO_MODELS_DIR` / `GUFO_DEFAULT_MODEL`, header
  `src/cli/model_env.hpp` per `campaign/STATE.md`), Phase 2 resident
  Ollama-mannered supervisor (`tools/gufo-resident/`, commit `f1c2e6b5`),
  plus house `CODE_OF_CONDUCT.md` / `CONTRIBUTING.md` / `SECURITY.md` /
  issue templates that upstream lacks. The bulk of the diff is upstream
  sync, not house code — the two must not be conflated.
- `fork/yrsa/gufo-deep-study` = `ef66df69`: the dossier branch (six dossiers
  under `research/`, plus a C++20 mastery corpus commit). Base = `800ce328`.

## 2. Model roster and extension states

### 2.1 Core (in-tree, in `extensions.lock` at v0.34.0 — file opened)

`extensions.lock` = `deepseek_v4_flash, embedding_gemma2, minimax_h3, qwen,
qwen3_asr, qwen3_tts, qwen38_flash_next, qwen_image_21`. Each has
`src/models/<name>/extension.json` + `extension.cmake` (all eight opened).
Nine model rows (Qwen-Image counts twice):

| Extension / provider | Model(s) | Capability | Pinned artifact (from `extension.json`) |
| --- | --- | --- | --- |
| `qwen` / `qwen27-q4` | `qwen27-q4`, `qwen27-q8` | text + images | Unsloth `Qwen3.8-27B-UD-Q4_K_XL.gguf` / `UD-Q8_K_XL.gguf`, rev `ce331ef…`; DFlash2 draft `Qwen3.8-27B-DFlash2-Q4_K_M.gguf`; `mmproj-BF16.gguf` |
| `qwen38_flash_next` / `flash-next-q4` | `flash-next-q4` | text + images (flagship hybrid) | Unsloth Flash-Next `UD-Q4_K_XL/*` sharded (4 shards), rev `d962011…`; MTP sidecar `mtp-…-shared-Q8_0.gguf` |
| `deepseek_v4_flash` / `deepseek4` | `deepseek4` | text (MoE) | `antirez/deepseek-v4-gguf` `DeepSeek-V4-Flash-IQ2XXS-w2Q2K-AProjQ8-SExpQ8-OutQ8-…-imatrix-0731.gguf`; DSpark support file |
| `embedding_gemma2` | `embeddinggemma-2` | multimodal embeddings, GPU + NPU | BF16 safetensors, `google/embeddinggemma-2` |
| `qwen3_asr` | `qwen3-asr` | speech→text, GPU + NPU | BF16 safetensors, `Qwen/Qwen3-ASR-1.7B` |
| `qwen3_tts` | `qwen3-tts` | TTS + voice cloning, GPU + NPU | BF16 safetensors (12 Hz 1.7B) |
| `qwen_image_21` | `qwen-image-2.1`, `…-turbo` | image gen/edit | diffusers safetensors, Qwen Research License |
| `minimax_h3` | `minimax-h3` | video with sound | pinned safetensors (FL2VA BF16 manifest) |

Only three of the eight are GGUF text models; the rest are safetensors
media/embedding models. There is **no general "load any GGUF" model** —
each GGUF provider probes for one architecture (e.g. Flash-Next probe
requires `general.architecture == "qwen4exp"`, `src/models/
qwen38_flash_next/probe.cpp`).

### 2.2 Support states (dossier 01 §6 / 03 §6, spot-verified)

Four states, defined in `docs/internal/extension-distribution.md`:
**Core** (above), **Reviewed community** (out-of-tree, registry-listed
after a maintainer's whole-diff source review at an exact commit — registry
held four entries at study time: `deepseek41flash`, `flint`, `lfm3`,
`strycast_qwen35moe`), **Community** (author's own repo, catalogue string
`gufo-extension`, conformance + documented limits, never a release gate —
the Gemma 4 extension in §7 lives here), **Abandoned** (last passing
revision kept visible). "A registry entry promises reviewed source, not
quality."

### 2.3 What adding a model mechanically takes (extension law)

Verified against `examples/extension_template/` (contains `extension.json`,
`extension.cmake`, `flake.nix`, `src/`) and `docs/writing-extensions.md`
via the dossiers:

1. One directory: sources, kernels, tests, `models.lock.json` (every weight
   file pinned by HF revision + size + SHA-256; weights are never bundled).
2. `extension.json` — facts only: providers (id, capability, artifact keys
   such as `gguf:qwen27`, model_ids, speculative modes), options, targets,
   licenses, tests. Readable by CMake/Nix/CI/Python without compiling.
3. `extension.cmake` — build logic; the build generates a registry source
   file + constants header so manifest and code cannot drift.
4. A **provider**: a cheap metadata-only **probe** (no GPU, no weight load;
   first "yes" in registry order wins; no yes = hard error) + a factory.
5. **Compiled in, statically linked** — no dlopen in the normal path.
   (Loadable modules exist but are experimental and bound to one exact
   build identity.) Public boundary only: headers under
   `include/gufo/ext/` (listing verified: `text.hpp`, `cache.hpp`,
   `continuation.hpp`, `gguf_reader.hpp`, `registry.hpp`,
   `speculative_verifier.hpp`, …) backed by the single library
   `gufo_ext_runtime`; shared GPU blocks live in
   `include/gufo/ext/experimental/` with no compatibility promise. CI
   enforces the boundary mechanically (link-graph + isolation gates).
6. To ship as Core: be listed in `extensions.lock` + named maintainer +
   all repo gates + per-model `BENCHMARKS.md` / `QUALITY.md` /
   `EXPERIMENTS.md` (§5). API series at v0.34.0 is **0.3**
   (`api-series.json`; change records under `include/gufo/ext/changes/`).

## 3. Quant coverage

Three different layers must not be conflated: **(A)** what the GGUF reader
can size/identify, **(B)** what the CPU dequant layer can expand to F32,
**(C)** what any GPU kernel path will actually execute, per model family.

### 3.1 Layer A+B — reader and CPU dequant: complete, including all IQ

`src/core/gguf_reader.hpp` (opened): `enum class GgmlType` enumerates F32,
F16, BF16, I32, Q4_0, Q4_1, Q5_0, Q5_1, Q8_0, Q8_1, Q2_K, Q3_K, Q4_K, Q5_K,
Q6_K, Q8_K, **IQ2_XXS, IQ2_XS, IQ3_XXS, IQ1_S, IQ4_NL, IQ3_S, IQ2_S, IQ4_XS,
IQ1_M**. (Absent vs full ggml: Q1_0, MXFP4/NVFP4, TQ types — they appear
only inside vendored MMQ headers, §3.3, not in core's enum. Search:
`grep -n GgmlType src/core/gguf_reader.hpp`.)

`src/core/quant/ggml_dequant.hpp` + `ggml_dequant.cpp` (1,138 lines, opened):
`QuantizedBlockElements()` and `QuantizedRowBytes()` size **every** type
above except Q8_1-as-dequant-target (Q8_1 is sized at 36 B/block in
`QuantizedRowBytes` but has **no** case in `DequantizeRow()` — it is an
activation format, quantized *to* on GPU, not a weight format dequantized
from; verified by reading the full `DequantizeRow` switch).
`DequantizeRow()` dispatches to a real `Dequantize*` implementation for
every other quant type, and `DotProduct*` CPU dot helpers exist for the
K-quants, Q8_0, IQ4_NL, IQ4_XS, IQ3_S. Block layouts are `static_assert`ed
in the header (e.g. `block_iq4_xs` = 136 B, `block_iq3_s` = 110 B) and the
header states they are the single source of truth matched by the HIP path.

**Grid data — present.** `src/core/quant/ggml_iq_grids.inc` (769 lines,
"verbatim from ggml-common.h", included by `ggml_dequant.cpp`) contains:
`kIq2xxsGrid[256]`, `kIq2xsGrid`, `kIq2sGrid`, `kIq3xxsGrid`,
`kIq1sGridGpu` (GPU packing of the IQ1_S grid), `kKsignsIq2xs[128]`.
`ggml_dequant.cpp` additionally defines `kIq3sGrid[512]` inline and the
shared IQ4 codebook `kValuesIq4Nl[16]`. Every IQ dequant function body was
located: `DequantizeIQ1_S` (line 978), `DequantizeIQ1_M` (1002),
`DequantizeIQ2_XXS` (867), `DequantizeIQ2_XS` (891), `DequantizeIQ2_S`
(916), `DequantizeIQ3_XXS` (948), `DequantizeIQ3_S` (701),
`DequantizeIQ4_NL` (674), `DequantizeIQ4_XS` (691).

### 3.2 Layer C1 — Qwen family GPU route: nine types direct, IQ low-bit rejected

The authoritative table is `DescribeQwenGemmFormat()` in
`src/families/qwen/hip_common/gemm_route.hpp` (opened in full). It governs
both in-tree Qwen text models (27B; the family library is shared):

- **Direct on CPU + HIP decode + HIP prefill** (`cpu_direct`,
  `hip_decode_direct`, `hip_prefill_direct` all true): **Q8_0, Q3_K, Q4_K,
  Q5_K, Q6_K, Q8_K, IQ4_NL, IQ4_XS, IQ3_S** — exactly the set decoded by
  `DecodeQuantSub16` / the block structs in
  `src/families/qwen/hip_common/quant_ops.hpp` (`QuantBlockBytes()` switch
  lists the same nine). F32/BF16 are dense-direct; F16 is CPU-direct only.
- **Recognized but routeless** (`quantized = true`, all direct flags
  false → `ResolveQwenGemmRoute()` returns `kRejected /
  kUnsupportedFormat` on every mode): **Q4_0, Q4_1, Q5_0, Q5_1, Q8_1,
  Q2_K, IQ2_XXS, IQ2_XS, IQ2_S, IQ3_XXS, IQ1_S, IQ1_M**. For these, a Qwen
  model can size and CPU-dequantize the tensor (Layer B) but has **no**
  GEMM/GEMV route — in practice the model's weight binder/probe rejects
  such artifacts rather than falling back (see Flash-Next, §3.4).

### 3.3 Layer C2 — vendored ggml MMQ (Flash-Next and DeepSeek): full IQ on paper

Both MoE models vendor an adapted ggml MMQ/MMVQ codebase whose
`vecdotq` + tile-layout switches cover essentially all of ggml:
`src/models/qwen38_flash_next/kernels/rocm/mmq/vecdotq.hpp` defines
`vec_dot_*_q8_1` for Q2_K, Q4_0, **IQ2_XXS, IQ2_XS, IQ2_S, IQ3_XXS, IQ3_S,
IQ1_S, IQ1_M, IQ4_NL, IQ4_XS** (VDR constants located by grep), and
`mmq.hpp` gives every one a DP4A/MMA tile layout. The DeepSeek copy
(`src/models/deepseek_v4_flash/kernels/rocm/mmq/vecdotq.hip.hpp`,
`mmq.hip.hpp`) is the same lineage. **Presence in these files is vendored
capability, not exercised surface** — what matters is which types each
model's binder admits and its pinned artifact actually contains (§3.4).

### 3.4 Per-model exercised quant surface

- **Qwen3.8 27B** (`src/models/qwen/`): the UD-Q4_K_XL shard mixes Q5_K,
  IQ4_XS, Q4_K, Q6_K, IQ4_NL, Q3_K, IQ3_S, Q8_0 — the comment in
  `quant_ops.hpp` states this mix explicitly and is the reason all nine
  route types are decoded in-kernel. The UD-Q8_K_XL variant is the Q8_K
  path. CPU reference path in `src/models/qwen/state.hpp` dequantizes
  per-block via the canonical CPU helpers.
- **Flash-Next**: binder is far narrower than its vendored MMQ.
  `src/models/qwen38_flash_next/weights.cpp` `FormatOf()` admits only
  F32/F16/BF16, **Q8_0, Q5_1, IQ4_NL, Q4_K, Q5_K, Q6_K** (anything else →
  zero block → rejected); `probe.cpp` requires routed-expert tensors to be
  one of Q4_K/Q5_K/Q6_K/Q5_1/Q8_0; the public MMQ entry points
  (`kernels/rocm/mmq/qfn_mmq.h`) are `qfn_mmq_q8_0_*`, `qfn_mmq_q4_K_*`,
  `qfn_mmq_q5_K_*`, `qfn_mmq_q5_1_*`, `qfn_mmq_moe_vec` (Q4_K/Q5_K/Q5_1/
  Q8_0). Its pinned artifact is UD-Q4_K_XL + Q8_0 MTP. **No IQ type other
  than IQ4_NL is admitted anywhere in the Flash-Next runtime**, despite
  the vendored vecdot code.
- **DeepSeek V4 Flash — the one real low-bit IQ consumer.** Its pinned
  GGUF is a mixed IQ2 artifact by construction (filename in §2.1).
  `src/models/deepseek_v4_flash/runtime/model_data.cpp` (grep-verified):
  routed **gate/up experts = IQ2_XXS**, routed **down experts = Q2_K**,
  attention/shared-expert/output = **Q8_0**; `tensor_types.h` defines
  exactly `DS4_TENSOR_Q8_0 / Q2_K / IQ2_XXS` (+ dense types). Dedicated
  (non-vendored) IQ2 execution lives in
  `kernels/rocm/detail/ds4_rocm_iq2_gate.hip.hpp` — DP4A IQ2_XXS×Q8_K dot
  products (`dev_dot_iq2_xxs_q8_K_block`, an 8-row dequant-LUT variant)
  driven by its own tables in `kernels/rocm/iq2_tables.hip.hpp`
  (`__device__ __constant__ hip_iq2xxs_grid[256]`,
  `hip_ksigns_iq2xs[128]`). The vendored MMQ copy additionally carries
  IQ2_XS/IQ2_S/IQ3_*/IQ1_* vecdot code, but the model's tensor contract
  admits only IQ2_XXS — the rest is inherited ggml surface, unexercised
  by the shipped artifact. **Answer to the brief's question: DeepSeek V4
  Flash is the model that uses the `iq2_tables` / `ds4_rocm_iq2_gate`
  path, and only for IQ2_XXS.**

### 3.5 IQ verdict per format (the audit's key table)

| Format | Reader sizes it | CPU dequant + grid | Qwen GPU route | Flash-Next runtime | DeepSeek runtime |
| --- | --- | --- | --- | --- | --- |
| IQ1_S | yes | yes (`kIq1sGridGpu`) | **rejected** | vendored MMQ only, binder rejects | vendored MMQ only, contract rejects |
| IQ1_M | yes | yes (via IQ1_S grid) | **rejected** | vendored only | vendored only |
| IQ2_XXS | yes | yes (`kIq2xxsGrid`) | **rejected** | vendored only | **YES — primary expert format** (dedicated gate kernel + own tables) |
| IQ2_XS | yes | yes (`kIq2xsGrid`) | **rejected** | vendored only | vendored only |
| IQ2_S | yes | yes (`kIq2sGrid`) | **rejected** | vendored only | vendored only |
| IQ3_XXS | yes | yes (`kIq3xxsGrid`) | **rejected** | vendored only | vendored only |
| IQ3_S | yes | yes (`kIq3sGrid[512]` in .cpp) | **YES — direct** | no (binder rejects) | vendored only |
| IQ4_XS | yes | yes (IQ4_NL codebook) | **YES — direct** | no (binder rejects) | vendored only |
| IQ4_NL | yes | yes + CPU dot | **YES — direct** | **YES** (binder admits; n-gram path) | vendored only |

Searches behind the absence claims: `grep -rl <TYPE> src/` per type
(IQ1_S hits only core quant, `gemm_route.hpp`'s rejection list, and the
two vendored MMQ trees — never `src/families/qwen/kernels/` or a model
runtime); the `gemm_route.hpp` switch read in full.

## 4. Dequant strategy in the HIP kernels

**Fused, not pre-dequantized — for the models that matter.** The Qwen
family decodes weights from packed form inside the GEMV/GEMM
(`quant_ops.hpp` header comment, verbatim in substance: pre-dequantizing
the UD-Q4_K_XL K-quants to BF16 "would turn a 17.5 GB shard back into
54 GB and throw away the whole reason for using Q4, so every one of these
types is decoded in-kernel from its packed form"). Key files, all in
`src/families/qwen/kernels/` unless noted:

- **Decode GEMV** — `gemv_quant.hip`: warp-per-row kernels
  (`Q8KBlockGEMVKernel`, 32-lane wave32) calling `QuantWarpBlockDot` /
  `QuantWarpSub16Dot` in `hip_common/quant_ops.hpp`. The Sub16 scheme:
  each lane owns whole 16-element sub-blocks (`DecodeQuantSub16` handles
  Q4_K, Q3_K, IQ4_NL, IQ4_XS, IQ3_S; K-quants get template-specialized
  copies with no per-block type switch). The file documents *why 16 and
  not 32*: wider decode raised VGPRs 88 → 120–136, cut occupancy, and
  measured 13 % slower — DRAM-bound. Q8_K is the exception: its dot runs
  *at* Q8 (activation quantized in-register to int8, int32 MAC, one FP
  scale at block end) rather than dequantizing weights to FP.
- **Prefill GEMM** — `prefill_quant_gemm.hip` / `.hpp`: activations are
  quantized once to Q8_1 (`QuantizeActivationToQ8_1Kernel`; a fused
  RMSNorm+quantize variant exists), then tiled integer-dot GEMM against
  packed weights. `prefill_quant_wave64.hip`: the wave64 WMMA route
  (`WKQuantA8BlockedWmmaGEMMKernel<128,128,…,Type,64>`, 256 threads) —
  gated to batch ≥ 96, M,K ≥ 1024, and only **Q4_K, Q5_K, Q6_K, Q8_0,
  IQ4_XS** (IQ4_XS only when M ≤ K); other types fall through to the
  wave32 path. `prefill_quant_gemm.hpp` carries the wave64 weight-stage
  machinery (`kAffineWave64`).
- **Small-batch / verification** — `small_batch_gemm.hpp` +
  `small_batch_quant16_wave64.hip` + `small_batch_wave64.hip`: batch 2–8
  GEMMs for speculative verification, LDS-only exchange, reductions that
  preserve scalar decoding's exact butterfly order (bit-exactness with
  the decode path is a stated design constraint). `verify_gemm_27b.hip`
  is the 27B-specific verification GEMM.
- **Routing** — `hip_common/gemm_route.hpp` (§3.2) selects CPU rows /
  CPU quant-dot / HIP quant-direct / hipBLAS dense routes per
  (type, mode, shape); dense F32/BF16 prefill goes to hipBLAS/hipBLASLt
  (`hipblas_gemm.hip`, `hipblaslt_gemm.hip`).
- **Flash-Next / DeepSeek** use their own vendored MMQ strategy instead:
  quantize activations to Q8_1, then DP4A (and MMA tile) integer dots
  against packed weights via `vecdotq` — the ggml MMQ design, adapted.
  DeepSeek's production expert path additionally uses the dedicated
  IQ2 gate kernel of §3.4 (DP4A with a dequant LUT for 8-row batches).
- **Where pre-dequant *does* occur**: CPU/reference paths only —
  `src/models/qwen/state.hpp` (per-block CPU dequant for reference
  indexing), Flash-Next `cpu_ops.cpp` (CPU dequant for Q8_0/Q5_1/IQ4_NL/
  Q4_K/Q5_K/Q6_K), and the Gemma 4 extension's optional `--prefill-weights
  decoded` mode (§7). No in-tree model's production GPU path pre-expands
  its pinned artifact.

## 5. Grading machinery

All locations verified in-tree; method detail from dossiers 01–03.

- **Per-model evidence files** — every model directory under
  `docs/internal/models/<model>/` (listing verified for all eight) holds
  `BENCHMARKS.md`, `QUALITY.md`, `EXPERIMENTS.md`, `README.md`, `ROCM.md`
  (+ model extras: 27B/Flash-Next `CONTINUATION-ADAPTER.md`, Flash-Next
  `PROMPT-CHECKPOINTS.md`, Qwen-Image `LORA.md`). Public model pages live
  in `docs/models/*.md` (≤120 lines). Failed and *inconclusive* results
  stay in the files (27B QUALITY.md keeps one explicitly inconclusive
  entry, cause "not established" — dossier 01 §3).
- **Matched-token grading** — `docs/internal/testing.md`: teacher and
  candidate get the same predetermined history; full next-token
  distributions compared per position (non-finite counts, normalized-logit
  error, KL, teacher-token NLL/perplexity, top-1 agreement, top-k
  overlap). On discrepancy: capture the *earliest changed boundary*
  (embedding → normalization → attention → recurrent state → routed
  expert → layer → LM head), preserve the input, add a reproducer before
  fixing. Tolerances may not be loosened and goldens may not be silently
  replaced; goldens record model/oracle revisions, file hashes,
  tokenizer/template identity, prompt/token-stream hashes, dtypes.
- **The speculative == AR contract** — README principle + per-model
  QUALITY.md: speculative output must equal plain autoregressive output;
  27B greedy DFlash2 is checked token-for-token vs isolated AR across
  depths 0–128K and concurrency 1–8; acceptance, correctness and speed
  are reported as three separate numbers.
- **Benchmark law** — `docs/benchmarks.md` + `docs/internal/benchmarks.md`:
  pp2048/tg128 through the HTTP server, release build, Strix Halo 128 GB,
  dated, with the reference implementation (llama.cpp / ds4) run on the
  same machine in the same table; un-runnable comparisons are `N/A`,
  unfinished are `TODO` — numbers are never published without the
  reference column.
- **Timing law** — root `AGENTS.md`: timings mandatory per request and per
  phase at 5 % / 10 ms, **never averaged across requests**; noisy evidence
  stays visibly inconclusive; margins are never widened to rescue a result;
  "a missing-model skip is not a quality pass."
- **Devlab gates** — hosted CI (`nix flake check`, Ubuntu) never builds
  ROCm or runs model oracles; the project's self-hosted Strix Halo
  **Devlab** runs the functional tiers. `devlab/functional` (a required
  status on main, `docs/internal/ci.md`) fails on correctness failures
  and on checked phases consistently slower than main; missing or
  incomparable evidence is an **error**, not a pass. Boundary gates
  (extension isolation, target/link graph, ext-runtime neutral contracts)
  run in the hosted CPU selection.
- **Functional contracts** — `tests/functional/`: isolated loopback
  production servers, real HTTP (e.g. ASR English WER ≤ 0.15 with exact
  greedy replay; image SDK output must equal sdapi output pixel-for-pixel;
  coding-agent session replays via `pi_agent.py`).

## 6. Cache design (one paragraph, as commissioned)

Gufo's continuation cache (`docs/cache.md`, `docs/internal/cache.md`,
RFC at `docs/internal/design/cache-redesign/RFC.md`) is a **checkpoint
cache built for hybrid models**: because Gated DeltaNet recurrent state
describes one exact position and cannot be rewound, Gufo freezes
checkpoints (recurrent state + references to shared 256-row KV chunks)
and resumes a new request from the deepest checkpoint whose tokens are an
*exact* prefix, prefilling only the remainder — a mid-conversation edit
falls back to the last checkpoint before the edit. Chunks are shared **by
computation provenance, never by content** (different prefill shapes yield
last-bit-different bytes, and mixing them would continue from a state no
execution produced), the cache *learns* divergence boundaries (a shared
prefix extending ≥512 tokens past the restore point earns a learned
checkpoint at the divergence — the subagent shared-system-prompt pattern),
and it tiers RAM (default half of free RAM at load, capped 32 GiB, 4 GiB
always left) over an optional restart-surviving disk tier (off by default,
8 GiB cap, single-owner directory). Published effect: 27B 101,545-token
prompt 280.4 s → 2.4 s reused; disk restore of 24,866 tokens 1.8 s vs
~50 s. **Bound on kernel work:** kernels may assume restored state is
bit-exact bytes from one real prior execution with a known provenance —
they may never assume two computations of the same tokens are
interchangeable, and speculative/verification arithmetic must reproduce
scalar decode's reduction order exactly (§4).

## 7. The Gemma 4 extension (community state, read 2026-11-29)

Repo: `~/src/gemma4-gufo-extension` on purpleraider, fork of
`franzmoca/gemma4-gufo-extension` (maintainer Francesco Moca), MIT.
**Not** in upstream `extensions.lock` — a Community extension (§2.2),
targeting extension API `>= 0.2.14` (`extension.json` opened via
`git show`). It is another campaign's live tree; read-only here.

- **Models** (one provider `gemma4`, key `gguf:gemma4`, MTP speculative):
  Gemma 4 31B (`UD-Q4_K_XL`, `UD-Q8_K_XL`), 31B QAT (`Q4_0`), 26B-A4B MoE
  (`UD-Q4_K_XL`, `UD-Q6_K_XL`, `UD-Q8_K_XL`); `gemma4-assistant` MTP
  drafter (Q8_0), prompt lookup, native tool calls, batched sessions,
  RAM+disk prompt caching, f16 KV by default with a proven q8_0 KV opt-in
  (its KV campaign closed 15/16 on 2026-11-18 per `git log`). Per-model
  cards with BENCHMARKS/QUALITY/EXPERIMENTS under `docs/models/`.
  Note its quant surface (K-quants + Q4_0 + Q8_0) again contains **no IQ**.
- **Vision state as of tonight**: the extension has implemented Gemma 4
  vision end-to-end since 2026-09 (BF16 `mmproj` sidecar, HIP BF16
  encoder, `--image-tokens` 70/140/280/560/1120, default 280). The house
  vision campaign banked **Phase 0** (design note + sidecar pin,
  `2758199`) and **Phase 1 — first light** (`592ff86`, 2026-11-29 19:49
  EST): the house heretic 26B-A4B Q8_0 file paired with the *base* model's
  Unsloth `mmproj-BF16.gguf` (SHA-256 pinned in the campaign note) served
  on a side instance and answered a real image request correctly in every
  checked detail (HTTP 200, 5.82 s, decode 40.6 tok/s;
  `docs/models/gemma-4-26b-a4b/artifacts/vision-first-light.json`).
  Phases 2+ (robustness pass, measured optimization) are planned in
  `VISION-CAMPAIGN.md`, not yet banked. The resident production serve
  still runs text-only (no `--mmproj`) per the Phase 0 note.
- The house default model on purpleraider is this extension's heretic
  26B file (`campaign/STATE.md` §Phase 1: `GUFO_DEFAULT_MODEL=
  gemma-4-26B-A4B-it-heretic.Q8_0.gguf`) — i.e. the house's daily Gufo
  surface already includes a model upstream Gufo does not ship at all.

## 8. Thin places / unknowns

Evidence-backed gaps an outside engine might supply:

1. **GPU IQ below 4 bits is essentially absent from production paths.**
   IQ1_S, IQ1_M, IQ2_XS, IQ2_S, IQ3_XXS: complete CPU dequant + grids in
   core, vendored MMQ vecdot code in two model trees, but **no model
   binder admits them and the Qwen route rejects them** (§3.5). IQ2_XXS
   is the sole exception, hard-wired to one model's expert layout.
   A general fused IQ1/IQ2/IQ3_XXS GEMM/GEMV path is the clearest open
   surface in the engine.
2. **Reader-only / routeless legacy quants.** Q4_0, Q4_1, Q5_0, Q5_1,
   Q2_K (outside DeepSeek), Q8_1-as-weights: sized and CPU-dequantizable
   (Q2_K, Q4_0/1, Q5_0/1) or sized-only (Q8_1), but rejected by the Qwen
   GEMM route. GGUFs quantized in these types cannot run on the flagship
   Qwen models at all.
3. **Model-family breadth is intentionally thin.** At v0.34.0: two Qwen
   text architectures, one DeepSeek MoE, and safetensors media models.
   No Llama/Mistral/Phi/Gemma in core (Gemma exists only as the community
   extension of §7); no CPU-only or non-gfx1151 fallback target (the
   build accepts only `gfx1151`); the 40B class is absent by curation
   (dossier 05 §5). Any GGUF whose architecture no provider probes for is
   a hard error, not a degraded run.
4. **Vendored-code divergence risk.** The full-IQ MMQ surface exists
   twice (Flash-Next and DeepSeek copies, both adapted ggml) plus a third
   partial copy of IQ2 tables for DeepSeek's dedicated path — capability
   that looks broad in grep is mostly unexercised and could drift from
   core's parity-tested CPU dequant. Whether the vendored vecdot IQ
   paths are covered by any in-tree quality gate: **UNKNOWN** (not
   established in this pass; no QUALITY.md entry for an IQ-quantized
   Qwen/Flash-Next artifact was found, and none can exist for artifacts
   the binders reject).
5. **CPU-side execution is a reference, not a product path.** CPU dequant
   + dot helpers cover everything, and `gemm_route` has CPU routes, but
   every shipped model's evidence is GPU-first; no per-model CPU
   benchmark/quality row was found in the internal model docs.
   **UNKNOWN:** whether any provider can complete a full serve on CPU
   alone (the `cpu-test` preset proves contracts, not serving).
6. **Dossier-vs-tree conflicts:** none material. Two corrections to
   expectations set before this pass: (a) fork main has *not* moved past
   v0.34.0 (§1) — the v0.37.0 surface lives only on `yrsa/our-gufo`;
   (b) the dossiers describe the registry as holding four reviewed
   extensions — the names in §2.2 are as of the 2026-11-15 study and were
   not re-verified against the live registry in this pass (**UNKNOWN**
   as of tonight).
7. **Serving limits worth noting for the audit:** no authentication in
   the server (reverse proxy required for any remote exposure, per
   `docs/server.md` / dossier 01 §7), and heavy GPU+NPU concurrency can
   hang some Strix Halo hosts (driver issue noted in `docs/install.md`)
   — both bound what a transferred kernel/serving design may assume.
