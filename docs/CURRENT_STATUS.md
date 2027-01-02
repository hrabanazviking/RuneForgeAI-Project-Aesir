## Hailo continuation reconciliation — 2027-01-02

The outdated local parallel aligned-storage experiment is preserved as
unqualified;current integrated work and historical physical receipts are
retained. [Resumption record](HAILO10H_RESUMPTION_2027-01-02.md) identifies the
remaining host-release lifetime defect and its new host-only contract. No new
Hailo execution,driver change or source-model inference occurred. Broad ordinary
UNMODIFIED source-model support100% remains the target;Mojo numerical device
configuration and original program/result proof remain required work.

## Raspberry Pi / Hailo-10H source compiler — 2026-10-20

The owner-fixed target is broad LLM support from ordinary source-model files,
with Aesir owning internal compilation/execution in Mojo. Source loading, tagged
storage, owned ordinary config/layer/parameter intent, projection bindings and
explicit NoPE graph/cache policy have targeted evidence. Latest projection
slice38 methods/1168 calls, defaults44/1285, parameter31/1053 and graph99/2711
pass. Explicit rotary mathematical recipes additionally pass104 methods/2864
calls across30 rebuilt entrypoints. Exact source scalar propagation passes108
methods/2996 calls across32 rebuilt entrypoints. Complete
source rotary/modifier adaptation and numerical Hailo program generation/execution
remain open; metadata/graphs are not model execution or physical fit. No DFC,
external compiler, vendor artifact or user conversion prerequisite. All LLM
execution for this work stays on Hailo-10H. Current roadmap:
[Hailo source progress](HAILO10H_SOURCE_EXECUTION_PROGRESS.md).

## Native performance update — 2026-10-01

Dense GQA now uses prepared descriptors, block K-quant projections and bounded
exact-prefix reuse. Physical 3B/RTX2060 measurements improve fresh prefill about
3x and cached repeats 5.6–21.1x over the archived binary, preserving complete
responses. See [manual](NATIVE_PERFORMANCE.md) and
[evidence](evidence/native-performance-2026-10-01.md) for actual counts and limits.
The supervised native backend runs with compatible APIs; Bifröst keeps Ollama
as default because its 32-token comparison remains faster. Gemma dispatch,
embeddings and corpus are unchanged. Broader model/device speed and in-process
CUDA context recreation remain unverified.

# Current project status

**Current as of 2026-10-01.** This document is the concise operational entry
point for Project A.E.S.I.R. It complements the detailed
[capability ledger](../CAPABILITY_LEDGER.md), which is authoritative for every
capability ID. Dated audits, roadmaps, vision documents, and external reference
guides describe their stated point in time; they do not override this status.

## What works now

Native hardware reporting and model memory planning are connected to both
CUDA sessions, including device selection and automatic profile detection for
CUDA `run`. See [runtime controls and limits](NATIVE_RUNTIME.md).

Project A.E.S.I.R. has a real CPU path and the native CUDA profiles documented below:

| Capability | Status and evidence |
|---|---|
| CPU inference | A pinned GGUF v3 Llama F16 fixture runs through the native Mojo CPU path. The integration check verifies metadata, tokenizer IDs, 32 greedy tokens, decoded text, stop behavior, a context boundary, and pool restoration. |
| Native CUDA Gemma chat | The dense, text-only `unsloth/gemma-4-E4B-it-GGUF` **Q4_K_M** profile runs through native Mojo CUDA kernels on the observed RTX 4070 Laptop GPU. All 42 layers, packed weights, activations, KV cache, and native token selection remain on the GPU; host code only handles scheduling, tokenization, and I/O. |
| Native CUDA Stheno chat | `bartowski/L3-8B-Stheno-v3.2-GGUF` **Q4_K_S** runs through a separate native 32-layer Llama 3 session, with F16 KV and an 8,192-position context. All 20 roleplay exchanges completed with natural EOS, 5,152 generated tokens and 6,514 context positions used. The [unedited conversation](evidence/stheno-roleplay-20.md) preserves both its connected story and model continuity imperfections. |
| Native CUDA Llama 3.2 3B / Bifröst | The installed Q4_K_M GGUF runs on sm_75 RTX 2060 Max-Q with tied weights and scaled RoPE. Authenticated service, real HTTP faults, Bifröst HyDE/fallback/circuit recovery and supervised restart pass. Embeddings remain Ollama. Native is still slower than Ollama; [setup and limits](SECOND_BRAIN.md). |
| Built-in Hugging Face download | `aesir pull` downloads public, pinned GGUF artifacts with HTTPS-only redirects, immutable revision, byte-count and SHA-256 validation, safe single-connection restart continuation, and exclusive atomic publication of the exact verified inode. Both the 4,977,171,584-byte Gemma artifact and 4,692,668,960-byte Stheno artifact were downloaded and verified natively; exact pins are in their guides below. |
| Offline preparation | `scripts/offline.py prepare` records the exact build/runtime/Pixi/model identities and disk reserve for selected installed models; `check` aggregates missing artifacts by name and can prove an offline rebuild plus bounded inference. A network-isolated WSL check rebuilt, rehashed the installed Gemma 4 E2B pin, and generated one native CUDA token. |
| Named conversation library | Explicit save/list/open/rename/export commands organize validated exact-token snapshots under bounded Unicode names. Restart discovery, corruption and compatibility refusal, and destination non-overwrite have separate-process evidence. |
| Conversation crash recovery | Optional `--autosave-dir` chat generations commit exact-token state through synced immutable snapshots and a checksummed atomic manifest. SIGKILL recovery restores the prior committed turn, reports interrupted generation/turn identity, enforces caller retention, preserves unrelated files, and rejects corruption. Healthy idle turn rejection discards only uncommitted intent; interrupted prefill requires `/clear`; unsafe or post-close failures require restart without guessing commit state. |
| Model-switch failure recovery | Targets fail before unload when validation rejects them, preserving the current session. Same-PID target startup carries the previous reference; allocation/load/startup failure after unload gives an exact previous-model restart instruction and never claims automatic rollback. Autosave-bound sessions still reject model switching. |
| Persistent chat and logs | `aesir chat ... --accel cuda` keeps one native CUDA session loaded across prompts and writes a durable transcript. A checked run completed 20 exchanges with a 16,384-token completion ceiling on each turn, 20 natural EOS stops, 693 generated tokens, and 1,535 context positions. |
| Cooperative cancellation | Both native CUDA sessions support deadlines and Ctrl+C. Generation interruption closes the turn; interrupted prefill requires explicit `/clear`. Both real-model recovery probes pass; no in-flight kernel preemption. |
| Native local HTTP service | Authenticated loopback `serve` executes stateless requests on either loaded CUDA model, with strict HTTP/JSON bounds, I/O/generation deadlines and cooperative shutdown. Both real-model socket tests pass; see [service contract](NATIVE_SERVICE.md). |
| Native content-addressed store | `create --model` imports measured immutable SHA-256 blobs, pinned `pull --name` registers verified Hub bytes, `verify` rehashes stored content, and locked `gc` validates the complete namespace before reclaiming unreachable blobs and stale stages. One-way legacy migration, immutable catalog backup, and validate-before-replace restore share the same lock and atomic publication path. Built-binary tests cover six concurrent writers, corruption, missing blobs, rollback, backup non-overwrite, and invalid-restore refusal. A Linux process harness kills catalog commits after write, file sync, rename and directory sync; every restart exposes exactly the old or complete new record and remains writable. This is not sudden-power-loss proof; see the [model-store contract](MODEL_STORE.md). |
| Automated checks | The counted suite reports 185 passed, 0 failed, and 1 explicit external-fixture skip (186 total). Physical CUDA/model checks remain opt-in; hosted CI does not claim GPU execution. |
| CPU K-quant decoding | Q2_K, Q3_K, Q4_K, Q5_K, and Q6_K use canonical GGML packed-byte layouts with complete-block validation and raw known-value regressions. Independent real-row parity covers Q4_K and Q6_K; general full-model compatibility is not claimed. |
| Metadata-bearing host quantization | AutoGPTQ 4/8-bit, AutoAWQ GEMM 4-bit, EXL2 mixed 2/3/4/5/6/8-bit, static SmoothQuant W8A8, and HQQ 4-bit axis=1 have checked host dequantization/GEMM primitives over their real packing metadata. These are bounded primitives, not model-loader or CUDA integration claims. |
| Extreme host quantization | Canonical GGML IQ2_XXS 66-byte, IQ1_S 50-byte, and TQ1_0 54-byte blocks decode and multiply on the host. Raw regressions use independent oracle values and cover exact storage rejection; real-model and CUDA integration remain open. The legacy `TERNARY_155BIT` descriptor aliases TQ1_0. |
| Measured host quantization tuning | A caller-invoked Linux host tuner measures fused packed GEMM against dequantize-then-F16 GEMM, rejects numerically divergent candidates, publishes output only after success, and caches the winner by caller device key plus exact format/shape. A checksummed v1 codec and locked private-stage/fsync/rename/fsync storage gateway support transactional restart restore. Model dispatch and accelerator candidates remain open. |
| Host paged K/V pool | `PagedKVCache` maps multiple logical sequences onto a bounded preallocated physical page pool with owner maps, per-layer initialized lengths, checked exhaustion, tail/sequence release, and reuse. Current CPU/CUDA model attention still uses contiguous caches; scheduling, eviction, prefix sharing, copy-on-write, GPU pages, and real-model integration remain open. |

The reproducible commands, exact model pin, evidence boundaries, and hardware
observations are in [GEMMA4_CUDA.md](GEMMA4_CUDA.md) and
[STHENO_CUDA.md](STHENO_CUDA.md).

## Current limits

- CUDA support covers **dense, text-only Gemma 4 E4B Q4_K_M and Llama 3 8B
  Stheno Q4_K_S profiles**, plus the independently exercised **Llama 3.2 3B
  Q4_K_M on Turing/Linux**. Each hardware/model combination has its own evidence. It is not general GGUF, multimodal, MoE,
  multi-GPU, NPU, AMD, Intel, Metal, or cross-platform accelerator support.
- CUDA errors fail the session. There is no CPU model fallback and no external
  inference backend. GPU utilization was observed as high as 100%; utilization
  is variable and is not a constant-use guarantee.
- Native CUDA chat supports seeded temperature/top-k/top-p/min-p sampling,
  repetition penalties and explicit reset/settings controls. The GPU sampler
  matches 896 independent reference decisions; see [runtime controls](NATIVE_RUNTIME.md).
  Grammar-constrained generation, speculative decoding, batching and production
  serving remain unverified for these CUDA profiles.
- The 16,384 setting is a maximum number of new tokens, not evidence that a
  16,384-token response has been generated and independently validated. The
  accepted conversation used a 32,768-token context configuration.
- Stheno's 8,192-position context includes the whole conversation and replies.
  Its 8,192-new-token ceiling is bounded by remaining context, with an explicit
  `context_exhausted` stop and no silent history truncation.
- There is no independent full-model logit-parity proof, hardware CI runner,
  authenticated Hub transfer, resumable parallel transfer, or production-service
  readiness claim. The narrow same-weight second-brain HTTP benchmark is recorded
  in [its evidence report](evidence/second-brain-2026-10-01.md); it demonstrates
  a remaining native speed disadvantage rather than general performance superiority.
  Explicit `create --model` ingestion does copy and measure source bytes into
  immutable SHA-256-addressed storage; recipe-only creation remains available.
- Host quantization tuning is an explicit API, not automatic inference dispatch.
  Its timings describe only the current process and exact shape. A versioned
  codec and atomic Linux storage gateway exist, but trustworthy automatic
  build/device fingerprinting, statistical benchmarking, metadata-bearing
  formats, CUDA candidates, and other physical backends remain unfinished.
- GPTQ 4-bit/8-bit, AWQ GEMM 4-bit, EXL2 mixed-bit, static SmoothQuant W8A8,
  and HQQ 4-bit axis=1 now have checked format-compatible host
  dequantization/GEMM primitives with explicit packed weights, scales,
  grouping, padding, and permutation metadata. Model-file loading, tensor
  attachment, CUDA dispatch, and full-model execution remain unfinished. Other HQQ
  variants, dynamic SmoothQuant variants, extreme-quantized model loading/CUDA,
  OpenAI, Ollama, llama.cpp, ONNX, RAG execution, Swarm, and NPU paths remain partial or fail
  closed as specified by the ledger.

## Practical use

Use Linux or WSL2 with the locked Pixi environment, an NVIDIA driver, and
enough free VRAM. Build, download, and chat using the commands in
[GEMMA4_CUDA.md](GEMMA4_CUDA.md) or [STHENO_CUDA.md](STHENO_CUDA.md).
The downloader requires `curl` and `sha256sum`; model-store collection also
requires GNU `find`. Weights, binaries and raw runtime logs intentionally remain outside
Git. The readable Stheno conversation is published unchanged as Markdown evidence.

## Reading the rest of the repository

- [Capability ledger](../CAPABILITY_LEDGER.md): canonical maturity and evidence
  boundaries for individual capabilities.
- [TODO](../TODO.md): active work, ordered by evidence needs.
- [Gemma CUDA guide](GEMMA4_CUDA.md): supported native CUDA workflow.
- [Stheno CUDA guide](STHENO_CUDA.md): Llama 3 download, roleplay and 8K limits.
- [Model-store guide](MODEL_STORE.md): durable recipe operations and limits.
- [Configuration guide](CONFIGURATION.md): strict JSON schema and runtime ownership.
- [DEVLOG](DEVLOG.md): chronological implementation record.
- `docs/historical/` and dated audits: preserved context, not current runtime
  assertions. Older architecture, hardware, performance, protocol, and vision
  documents may describe desired systems that are still unimplemented.

## Next work that would materially broaden support

1. Independently verify full-model logits and longer generation/context runs.
2. Add performance measurements and a hardware CI strategy for the native CUDA
   profile.
3. Generalize model admission only with per-architecture loader, tokenizer,
   kernel, and parity evidence.
4. Add injected model-store I/O and collection-crash recovery tests, then an
   explicit offline preparation/check workflow.
