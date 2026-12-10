# 12 — Adoption Ledger for Aesir

## Status and framing — read this first

Project Aesir is **paused** by Volmarr Wyrd's word (2026-12-06). This
ledger is a **menu for whenever Volmarr chooses to resume Aesir** — it is
not work started, not a roadmap adopted, and not a commitment of any
kind. Every entry is a recommendation addressed to a future decision,
written against Aesir's tree at base head
`d82114c8b9fc143c7fac263418c856b876f940c1`.

**How to read an entry.** Each entry names: the technique; its source
evidence (engine, file/symbol, and the volume of this set where it is
analysed); the **target subsystem in Aesir**, named by real file/module
in the tree at the base head; the **expected gain**, reasoned and marked
as an *estimate* — no gain in this ledger is a measurement, and the
studied projects' published figures are cited only as evidence a
technique can pay on *their* hardware and models; the **risk**; the
**effort** (S = days, M = one to a few weeks of focused work, L = a
campaign, in the judgement of this writing crew — also estimates); a
**Mojo-feasibility note**; and a place in the **recommended order**
(§14), which sequences entries by (gain ÷ effort) and by dependency, not
by glamour.

**Aesir's real shape, as verified in the tree.** The ledger maps onto:
the main engine in `aesir_engine/` — `core/` (attention:
`flash_attention.mojo`, `fused_causal_attention.mojo`,
`fused_small_attention.mojo`, `dense_gqa_execution.mojo`; KV:
`mimir_well.mojo` — which holds `MimirWell`, `KVCache`, `MimirStore` —
plus `kv_int8.mojo`, `kv_mixed.mojo`, `kv_ladder.mojo`, `kv_window.mojo`,
`kv_unified.mojo`, `kv_persistence.mojo`, `kv_account.mojo`,
`kv_drafts.mojo`; memory: `arena_allocator.mojo`, `memory_budget.mojo`,
`inference_memory.mojo`, `buffer_ownership.mojo`, `zero_copy.mojo`;
speculation: `speculative.mojo`, `speculative_loop.mojo`,
`speculative_verify.mojo`, `speculative_acceptance.mojo`,
`speculative_adaptive.mojo`, `speculative_sampling.mojo`, `spec_config.mojo`,
`draft_config.mojo`, `mtp_head_support.mojo`, `mtp_census.mojo`; MoE:
`expert_cache.mojo`, `moe_session.mojo`, `moe_gpu_plan.mojo`,
`moe_gpu_prefill.mojo`; quantisation: `quantize.mojo`,
`packed_quantization.mojo`, `packed_matrix.mojo`, `packed_projection.mojo`,
`iq_codebooks.mojo`, `quantization_autotuner.mojo`,
`external_quantization.mojo`, `extreme_quantization.mojo`; scheduling and
sessions: `fair_scheduler.mojo`, `session.mojo`, `inference.mojo`,
`compute.mojo`, `prompt_prefix.mojo`, `prefill_batching.mojo`,
`gpu_block_prefill.mojo`, `split_prompt.mojo`; sampling: `sampler.mojo`,
`cuda_sampling.mojo`, `sampling_config.mojo`, `grammar.mojo`;
device paths: `gemma4_cuda.mojo`/`gemma4_kernels.mojo`,
`llama3_cuda.mojo`/`llama3_kernels.mojo`, `cuda_compute.mojo`,
`hip_gemv.mojo`, `vulkan_*.mojo` family) — `loader/` (`gguf.mojo`,
`packed_gguf.mojo`, `tokenizer.mojo`, `quantization.mojo`, `exl2.mojo`,
`huggingface.mojo`), `server/` (`api.mojo`, `ollama.mojo`, `openai.mojo`,
`local_protocol.mojo`, `local_transport.mojo`), and `cli/`
(`cuda_chat.mojo`, `native_serve.mojo`, `conversation.mojo`,
`conversation_autosave.mojo`); and the clean kernel library in `armvegr/`
(`attn.mojo`, `mha.mojo`, `kv_cache.mojo`, `gemm.mojo`, `gemv.mojo`,
`qgemm.mojo`, `quant.mojo`, `q4.mojo`, `sampler.mojo`, `session.mojo`,
`batch.mojo`, `gguf_loader.mojo`, `safetensors.mojo`). Where Aesir's own
docs mark a path as scaffolded or aspirational (`docs/ARCHITECTURE.md`
status boundary, `CAPABILITY_LEDGER.md`), the ledger says so and targets
the *verified* paths (the CPU GGUF slice and the native CUDA Gemma 4 E4B
and Llama 3 profiles) first.

A note on what Aesir already has: several techniques in this set are
**already present in some form** in Aesir's tree — zero-copy GGUF parsing
(`loader/gguf.mojo`, `loader/packed_gguf.mojo` with validated packed
tensor offsets and mmap lifetime), a stateless sampler (per the repo
description), INT8 and mixed KV (`kv_int8.mojo`, `kv_mixed.mojo`), a
speculative suite (`speculative_*.mojo`), an expert cache
(`expert_cache.mojo`), a prompt-prefix module (`prompt_prefix.mojo`), and
an arena allocator (`arena_allocator.mojo`). For those, the ledger entry
is not "adopt" but "deepen in the direction the studied engines prove" —
the entry says which.

---

## Ledger entries — attention and KV

### L-01. Fused append + attend as the single decode attention op
- **Source evidence:** ninfer `include/ninfer/ops/softmax_attention.h`
  (append-and-attend, codec inside the op); Strata `kv_append_q4_step`
  family. Analysis: volume 04 §3.
- **Target in Aesir:** `aesir_engine/core/fused_causal_attention.mojo` and
  `fused_small_attention.mojo`; armvegr `attn.mojo`/`mha.mojo` +
  `kv_cache.mojo`; CUDA paths in `gemma4_kernels.mojo`,
  `llama3_kernels.mojo`.
- **Expected gain (estimate):** one global-memory round trip for the
  newest K/V rows and one launch removed per layer per token; on
  decode-bound profiles this class of fusion is typically worth a
  single-digit-to-low-double-digit percentage of decode time. Estimate,
  not a measurement.
- **Risk:** low–medium. Kernel surgery on the most correctness-sensitive
  op; needs the parity discipline of L-17 first.
- **Effort:** M. **Mojo feasibility:** full — pure kernel authorship.
- **Order:** early (group A).

### L-02. Quantised KV deepening: K8V4-style mixed precision + rotation for 4-bit keys
- **Source evidence:** ninfer `KvCacheStorage` (INT8/FP8/NVFP4/K8V4,
  rotation folded into stored keys, `R*K`/`R^T`); Strata `kv_q4.hpp`
  (Hadamard-rotated Q4_0, 576 B/cell vs 1,056 B INT8, project-measured
  ~4% faster at 128K). Analysis: volumes 05 §6, 06 §7.
- **Target in Aesir:** `aesir_engine/core/kv_int8.mojo`, `kv_mixed.mojo`,
  `kv_ladder.mojo` (the ladder is the natural home for a per-precision
  rung policy); armvegr `kv_cache.mojo` + `quant.mojo`.
- **Expected gain (estimate):** KV bytes per token fall ~45% from INT8 to
  rotated Q4 (Strata's accounting); at long context, attention read time
  and KV capacity improve in near proportion. Estimate for Aesir.
- **Risk:** medium — quality risk is real (Strata reports perplexity
  +8–12% on long documents for Q4 KV; needle tests pass). Ship as an
  opt-in rung on the ladder, never as a silent default.
- **Effort:** M. **Mojo feasibility:** full — the FWHT is a small kernel;
  Mojo SIMD suits it.
- **Order:** group B (after L-01).

### L-03. Prefix caching with full continuation state, cost-modelled retention
- **Source evidence:** vLLM chained block hashes + refcount sharing
  (`kv_cache_utils.py`, `block_pool.py`); ninfer exact semantic prefixes
  with state images and recovery-cost graph (`context_cache/`); Strata
  conversation checkpoints incl. GDN/PLE/QSA state
  (`conversation_cache.hpp`). Analysis: volume 05 §5.
- **Target in Aesir:** `aesir_engine/core/prompt_prefix.mojo` (deepen),
  `kv_persistence.mojo`, `mimir_well.mojo` (`KVCache`), and the
  conversation layer that already does exact-token restore —
  `aesir_engine/cli/conversation.mojo` (the repo's own docs name it the
  native snapshot codec and exact-token restore owner) +
  `conversation_autosave.mojo`.
- **Expected gain (estimate):** for multi-turn and shared-system-prompt
  workloads, a hit removes *all* prefill for the shared prefix — the
  largest single TTFT lever in this set. Workload-dependent; estimate.
- **Risk:** medium — correctness rests on exact-match discipline;
  Aesir's existing exact-token restore is the right foundation.
- **Effort:** M–L. **Mojo feasibility:** full.
- **Order:** group A — Aesir already has the seeds (prompt_prefix,
  conversation restore); this is deepening, not greenfield.

### L-04. Paged KV with block tables as the general KV addressing mode
- **Source evidence:** vLLM PagedAttention (`block_pool.py`,
  `kv_cache_manager.py`); ninfer 64-token pages as pool records with an
  I64 offset table (`paged_kv_geometry.h`). Analysis: volume 05 §2.
  Aesir's repo description already claims PagedAttention KV caching;
  this entry is about making the paged mode the *general* addressing
  discipline across profiles, with the block table device-resident.
- **Target in Aesir:** `aesir_engine/core/mimir_well.mojo` (`KVCache`),
  `kv_unified.mojo`, armvegr `kv_cache.mojo`, `batch.mojo`.
- **Expected gain (estimate):** fragmentation waste → last-block slack
  only; enables L-03 sharing and L-05 offload. Mostly an *enabler* gain.
- **Risk:** medium — touches every attention consumer.
- **Effort:** L. **Mojo feasibility:** full.
- **Order:** group B, before L-05.

### L-05. KV offload/streaming tier (pinned host copy, resident window)
- **Source evidence:** Strata KV streaming (`KvHostPools`,
  `--kv-resident`); vLLM tiered offload (`vllm/v1/kv_offload/`, async
  lookup). Analysis: volume 05 §6.
- **Target in Aesir:** `kv_persistence.mojo`, `kv_unified.mojo`,
  `core/zero_copy.mojo`, `core/stream_reader.mojo`.
- **Expected gain (estimate):** long-context capacity on small VRAM —
  VRAM that held cold KV becomes available for weights/experts. A
  capacity gain, not a per-token speed gain; estimate.
- **Risk:** medium — pinned-memory budget must be explicit (L-13).
- **Effort:** M. **Mojo feasibility:** full.
- **Order:** group C (after L-04).

### L-06. Sliding-window layers on a ring (cyclic) cache
- **Source evidence:** ninfer `cyclic_kv_cache.h` (p % capacity, no page
  table); vLLM sliding-window manager (bounded rolling blocks).
  Analysis: volume 05 §3.
- **Target in Aesir:** `aesir_engine/core/kv_window.mojo` (exists — deepen
  to a true ring for window layers), armvegr `kv_cache.mojo`.
- **Expected gain (estimate):** removes paging cost and footprint growth
  for window layers; modest speed, real memory gain at long context.
- **Risk:** low. **Effort:** S–M. **Mojo feasibility:** full.
- **Order:** group A/B.

### L-07. Sparse attention (QSA-style indexer) — conditional, model-gated
- **Source evidence:** ninfer QSA (`qsa.h`, block-union sparse GQA);
  Strata QSA (`qsa.hpp`, top-k 2048 budget). Analysis: volume 04 §5.
- **Target in Aesir:** new op beside `flash_attention.mojo` /
  `dense_gqa_execution.mojo`; only for models trained with an indexer.
- **Expected gain (estimate):** per-token attention cost ~constant in
  context length beyond the selection budget — the strongest
  long-context lever in the set *where the model supports it*.
- **Risk:** high if misapplied — sparsity is a model architecture
  property, not an engine retrofit. **Effort:** L.
  **Mojo feasibility:** full as kernels; gated by model support.
- **Order:** group D (opportunistic, per-model).
---

## Ledger entries — quantisation, GEMM, MoE

### L-08. Per-matrix format+layout selection, decided offline
- **Source evidence:** ninfer `QType` × `QuantLayout` per-matrix choice
  at conversion (`src/core/weight.h`); Strata per-tensor/per-layer
  dispatch with Q8_0 islands; vLLM checkpoint-declared schemes.
  Analysis: volume 06 §§2, 8, 9.
- **Target in Aesir:** `aesir_engine/loader/quantization.mojo`,
  `core/quantize.mojo`, `core/packed_quantization.mojo`,
  `core/quantization_autotuner.mojo` (exists — the natural policy owner),
  `cli/quantize.mojo`.
- **Expected gain (estimate):** mixed precision where sensitivity demands
  it buys most of 4-bit's bandwidth win at a fraction of its quality
  cost. Estimate.
- **Risk:** low–medium (offline decision; runtime stays faithful).
- **Effort:** M. **Mojo feasibility:** full.
- **Order:** group A.

### L-09. Fused dequant-in-GEMM everywhere; packed size = traffic size
- **Source evidence:** all three engines (volume 06 §3); Marlin's
  load-time repacking as the layout exemplar (vLLM `csrc/quantization/marlin/`).
- **Target in Aesir:** `core/packed_matrix.mojo`, `packed_projection.mojo`,
  `packed_turing_*.mojo` family, `dp4a_projection.mojo`,
  `mmvq_projection.mojo`, `lut_projection.mojo`; armvegr `qgemm.mojo`,
  `q4.mojo`, `quant.mojo`, `gemm.mojo`/`gemv.mojo`.
- **Expected gain (estimate):** any Aesir path still dequantising to a
  scratch buffer pays double bandwidth on that matrix; closing such gaps
  is worth up to the format ratio on those layers. Audit first — the
  gain is exactly the size of the remaining gaps. Estimate.
- **Risk:** medium (kernel work). **Effort:** M–L.
  **Mojo feasibility:** full — this is Aesir's home ground (SIMD/DP4A).
- **Order:** group A (audit), then per-gap.

### L-10. Codebook formats via the existing IQ machinery
- **Source evidence:** Strata I-quants + CPU/GPU codebooks
  (`iq_kernels.hpp`, `iq_avx*.hpp`); ninfer NF4 + CSF32 compressed
  scales. Analysis: volume 06 §5.
- **Target in Aesir:** `core/iq_codebooks.mojo` (exists), `core/lut_config.mojo`,
  `core/lut_projection.mojo`, `loader/quantization.mojo`.
- **Expected gain (estimate):** sub-4-bit effective sizes for the
  matrices whose distributions fit codebooks; a bandwidth gain on
  consumer hardware. Estimate.
- **Risk:** medium (quality per model must be gated by Aesir's existing
  battery tests). **Effort:** M. **Mojo feasibility:** full.
- **Order:** group B/C.

### L-11. Tiered MoE: profile-filled expert cache + adaptive swaps + CPU pool
- **Source evidence:** Strata's three tiers + profile (hit rate 0.6447
  profile vs 0.4864 naive at 4,105 slots) + adaptive tier
  (`expert_cache.hpp`); ninfer's slotted expert cache with
  required/prefetch pipelining (`expert_cache.*`) and CPU execution
  in-format. Analysis: volumes 01 §10, 02 §7.
- **Target in Aesir:** `core/expert_cache.mojo` (exists — deepen with a
  routing-trace profile and decayed-heat swaps), `moe_session.mojo`,
  `moe_gpu_plan.mojo`, `moe_gpu_prefill.mojo`, `thread_pool.mojo` /
  `thread_placement.mojo` for the CPU pool.
- **Expected gain (estimate):** for MoE models larger than VRAM, the
  profile alone was worth ~4 ms/token of CPU drain in Strata's
  accounting; the tier structure converts expert misses from serial
  stalls into overlapped work. Large but workload-dependent; estimate.
- **Risk:** medium. **Effort:** L. **Mojo feasibility:** full.
- **Order:** group C — only when a resumed Aesir targets big-MoE models
  on consumer VRAM; low priority for the current verified profiles.

### L-12. Router lookahead + expert prefetch
- **Source evidence:** Strata `router_lookahead_v2.hpp`, `route_prior.cu`,
  I/O prefetch with usefulness judging. Analysis: volume 02 §7.
- **Target in Aesir:** `moe_gpu_plan.mojo`, `expert_cache.mojo`,
  `core/pipeline_overlap.mojo` (exists).
- **Expected gain (estimate):** hides file/RAM-tier latency behind the
  current layer's compute; matters only once L-11's tiers exist.
- **Risk:** low. **Effort:** S–M. **Mojo feasibility:** full.
- **Order:** group C, after L-11.

---

## Ledger entries — memory, allocation, loading

### L-13. One startup-planned memory budget with a named reserve
- **Source evidence:** ninfer startup planning + 512 MiB headroom
  (`startup_memory.*`); vLLM profiling + watermark + 
  `gpu_memory_utilization`; Strata rule budgets + pin reserves.
  Analysis: volumes 05 §9, 11 §§6–8.
- **Target in Aesir:** `core/memory_budget.mojo`, `memory_ceiling.mojo`,
  `inference_memory.mojo`, `kv_account.mojo`, `igpu_account.mojo`,
  `cold_start_account.mojo` (all exist — this entry unifies them under
  one pre-serving budget report in the style of ninfer's StartupReport).
- **Expected gain (estimate):** no direct speed gain; it converts OOM
  surprises into startup refusals and makes every other entry's memory
  cost auditable. Enabling gain.
- **Risk:** low. **Effort:** S–M. **Mojo feasibility:** full.
- **Order:** group A — do early; everything else budgets against it.

### L-14. Generational record-class allocation for continuation state
- **Source evidence:** ninfer context pool (`context_pool.*`:
  RecordClassGeometry, generational AllocationId, PoolAssessment,
  pending-retirement). Analysis: volumes 05 §4, 11 §2.
- **Target in Aesir:** `core/arena_allocator.mojo` (exists — the bump
  side), `core/mimir_well.mojo` (state side), `core/buffer_ownership.mojo`,
  `core/state_vault.mojo`.
- **Expected gain (estimate):** zero hot-loop allocation for state,
  bounded fragmentation, stale-handle safety, and relocation-safe
  state — the precondition for cheap pause/restore (L-16) and for any
  future command-stream patching (L-19). Enabling gain; estimate.
- **Risk:** medium — an allocator is foundational surgery; do it behind
  the existing tests. **Effort:** L. **Mojo feasibility:** full — Mojo's
  ownership model suits generational handles well.
- **Order:** group B.

### L-15. Bump-arena workspace with declared per-op capacities and peak telemetry
- **Source evidence:** ninfer `MemoryArena` + `*_workspace_capacity_bytes()`
  contracts + `peak_used()`; Strata grow-only workspaces. Analysis:
  volume 11 §§3, 5, 6.
- **Target in Aesir:** `core/arena_allocator.mojo`, `core/dense_buffers.mojo`,
  `core/phase_timing.mojo` / `scheduler_telemetry.mojo` for peaks.
- **Expected gain (estimate):** removes allocator calls and sizing
  guesswork from the step path; small direct gain, large debuggability
  gain. Estimate.
- **Risk:** low. **Effort:** S–M. **Mojo feasibility:** full.
- **Order:** group A.

### L-16. Pause / restore-or-replay preemption under a recovery-cost model
- **Source evidence:** ninfer reclaim → maintain → pause, restore vs
  replay by cost graph (`recovery_cost.h`); GDN-style replay folding has
  no Aesir analogue yet (Aesir's verified profiles are dense
  transformers — replay = re-prefill from retained tokens).
  Analysis: volumes 05 §5, 07 §3.
- **Target in Aesir:** `core/fair_scheduler.mojo`, `session.mojo`,
  `kv_persistence.mojo`, `core/failure_replan.mojo` (exists),
  `cli/conversation_autosave.mojo` machinery for checkpoint formats.
- **Expected gain (estimate):** graceful behaviour under memory pressure
  instead of failure; a robustness gain, priced in TTFT under pressure.
- **Risk:** medium. **Effort:** M (after L-03/L-14).
  **Mojo feasibility:** full.
- **Order:** group C.

### L-17. Parity-harness discipline for every fused/quantised kernel
- **Source evidence:** Strata's per-kernel `*_parity.cpp` + golden
  vectors (`quant_parity.cpp`); fusions parity bench
  (`fusions_parity.cu`). Analysis: volumes 02 §§2, 14; 09 §5.
- **Target in Aesir:** `aesir_engine/tests/` (already extensive —
  e.g. `test_fused_attention_a043.mojo`, `test_kv_int8.mojo`,
  `test_quantization.mojo`, parity batteries) — this entry is the
  *rule* that no L-01/L-02/L-09 kernel lands without a pinned reference.
- **Expected gain:** no direct gain; it is what makes the other entries
  landable at pace without silent numeric drift.
- **Risk:** none. **Effort:** S per kernel, ongoing.
  **Mojo feasibility:** full.
- **Order:** group A — adopt as a gate before all kernel entries.

### L-18. Reader discipline matched to residency: keep mmap for GGUF, add registered batched reads for the packed path
- **Source evidence:** ninfer pread + io_uring registered buffers, lazy
  directory, no mmap (`src/artifact/reader.h`, `src/core/io/read_queue.cpp`);
  Strata mmap + readahead + page-cache compute. Analysis: volume 10 §3.
- **Target in Aesir:** `loader/gguf.mojo` (mmap zero-copy — keep; it
  matches GGUF's tier role), `loader/packed_gguf.mojo` (validated packed
  offsets + mmap lifetime — the candidate for a batched-pread registered
  reader), `core/stream_reader.mojo`, `core/oversized_streaming.mojo`.
- **Expected gain (estimate):** cold-load time on large models; the
  io_uring road pays when loads are multi-GB and buffers must land
  pinned/registered anyway. Estimate; measure Aesir's current load path
  first.
- **Risk:** low–medium (io_uring from Mojo needs FFI care).
  **Effort:** M. **Mojo feasibility:** partial — pread is trivially
  available; io_uring needs a thin C shim of the kind Aesir already uses
  (`affinity_shim.c`, `zero_copy_shim.c` pattern in `aesir_engine/`).
- **Order:** group B/C.
---

## Ledger entries — scheduling, speculation, sampling, graphs

### L-19. Command-stream discipline now; graph node-patching only if bindings arrive
- **Source evidence:** ninfer patched CUDA graphs (`decode_graph.*`);
  vLLM graph ladders + pooled graph memory; Strata's three measured
  graph rules + Metal cached dispatches. Analysis: volume 09 §§2, 6, 7.
- **Target in Aesir:** the discipline — fixed buffers, device-resident
  per-step data, no hot-loop allocation — targets `core/session.mojo`,
  `core/inference.mojo`, `vulkan_context.mojo`/`vulkan_buffers.mojo`
  (record-once/resubmit command buffers is the Vulkan-shaped analogue),
  `cuda_resources.mojo`. The mechanism (CUDA graph node patching)
  targets nothing yet: it waits on CUDA-graph bindings in Aesir's GPU
  layer (`cuda_gate.mojo` is a gate, not a graph layer).
- **Expected gain (estimate):** launch overhead is the small-batch
  ceiling; Strata measured 10–22 µs per driver call. On Aesir's
  single-user profiles the *discipline* alone (fewer, larger
  submissions; Vulkan command-buffer reuse) is the realistic gain;
  full patching gains are speculative until bindings exist. Estimate.
- **Risk:** medium (discipline), high (bindings project).
  **Effort:** M (discipline) / L (bindings). **Mojo feasibility:**
  discipline full; patching partial (substrate-dependent).
- **Order:** discipline in group A/B; bindings in group D.

### L-20. Shape bucketing for context length and batch width
- **Source evidence:** ninfer context buckets (`context_bucket.h`);
  vLLM batch-size ladder; Strata compiled window width. Analysis:
  volumes 04 §8, 09 §7.
- **Target in Aesir:** `core/flash_config.mojo`, `gemma4_profile.mojo`,
  `dense_gqa_profile.mojo`, `bench_configurations.mojo` — Aesir's
  profile system is already bucket-shaped; this entry makes buckets an
  explicit, tested policy for kernel/graph selection.
- **Expected gain (estimate):** pre-tuned schedules per bucket instead
  of generic kernels; typically worth more than micro-tuning a generic
  path. Estimate.
- **Risk:** low. **Effort:** S–M. **Mojo feasibility:** full —
  compile-time specialisation is Mojo's strength.
- **Order:** group A.

### L-21. Speculative decoding: cost-model-governed adaptive length over the existing suite
- **Source evidence:** ninfer fitted cost model + online updates
  (`cost_model.*`, `growth.*`); vLLM dynamic schedule lookup +
  acceptance estimator; Strata per-source policy + admission.
  Analysis: volume 08 §4. Aesir already has `speculative_adaptive.mojo`
  and `speculative_acceptance.mojo` — this entry deepens adaptation
  from heuristics toward a measured cost model, and adds per-source
  statistics.
- **Target in Aesir:** `core/speculative_adaptive.mojo`,
  `speculative_acceptance.mojo`, `speculative_loop.mojo`,
  `speculative_verify.mojo`, `spec_config.mojo`, `draft_config.mojo`,
  `mtp_head_support.mojo`, `scheduler_telemetry.mojo` (the fit's data
  source).
- **Expected gain (estimate):** published analogues sustain 1.34–2.93×
  (ninfer, DFlash2) and 1.6–1.8× (Strata, MTP) decode on their
  workloads; for Aesir the honest estimate is "the difference between
  fixed-K and governed-K on its own acceptance curves" — measure with
  the existing census tooling (`mtp_census.mojo`) before promising.
- **Risk:** medium (governance bugs waste verify passes).
  **Effort:** M. **Mojo feasibility:** full.
- **Order:** group B — high value for the single-user latency profiles
  Aesir is verified on.

### L-22. Lookup drafting (suffix / n-gram) as a zero-cost draft source
- **Source evidence:** Strata suffix drafter, measurement-gated
  (`suffix_drafter.cpp`; code edits 6–11% faster in project docs);
  vLLM n-gram/suffix methods. Analysis: volume 08 §2.
- **Target in Aesir:** new small module beside `core/draft_config.mojo`
  + `speculative_loop.mojo`; token history already lives in
  `cli/chat_history.mojo` / session state.
- **Expected gain (estimate):** near-zero draft cost; pays on
  repetitive/code-editing traffic, neutral elsewhere *if* gated by
  measured acceptance as Strata gates it. Estimate.
- **Risk:** low (verification keeps output exact). **Effort:** S–M.
  **Mojo feasibility:** full.
- **Order:** group B/C.

### L-23. Chunked prefill with grants, interleaved with decode
- **Source evidence:** vLLM token-budget chunked prefill; ninfer
  prefill grants (1024/4096, ×128); Strata preemptible chunks +
  mid-prompt checkpoints. Analysis: volume 07 §5.
- **Target in Aesir:** `core/prefill_batching.mojo`, `gpu_block_prefill.mojo`,
  `split_prompt.mojo`, `prefill_overlap.mojo`, `fair_scheduler.mojo`
  (all exist — this entry wires them into one grant policy), armvegr
  `batch.mojo`.
- **Expected gain (estimate):** bounds the latency a long prompt can
  inflict on concurrent decode; TTFT/TPOT balance becomes tunable.
  Matters in proportion to serving concurrency. Estimate.
- **Risk:** low–medium. **Effort:** M. **Mojo feasibility:** full.
- **Order:** group B (serve path), group C for the single-user path
  where Strata's yield-only model may suffice.

### L-24. Sampling: candidate-reduction discipline + counter-based RNG
- **Source evidence:** ninfer Top-20 candidate reduction with sortable
  64-bit keys + LSE, penalties/masks inside the scan, counter-based RNG
  with purpose subkeys (`sampling.h`); Strata split top-k + warp tail;
  vLLM fused Triton sampler. Analysis: volumes 01 §14, 02 §11, 03 §12.
  Aesir's sampler is stateless by design (repo description) —
  counter-based RNG *fits that design exactly*: the counter is the
  state, reproducible regardless of batch composition, and nothing
  needs checkpointing.
- **Target in Aesir:** `core/sampler.mojo`, `cuda_sampling.mojo`,
  `sampling_config.mojo`, `sampling_options.mojo`, armvegr `sampler.mojo`;
  grammar masks from `core/grammar.mojo` consumed inside the scan.
- **Expected gain (estimate):** sampling cost becomes O(V) once +
  O(candidates) for everything else; removes any full-vocab second
  pass. Modest but certain. Estimate.
- **Risk:** low. **Effort:** S–M. **Mojo feasibility:** full.
- **Order:** group A/B.

### L-25. Fused norm/epilogue inventory (norm+rope, norm+quant, gate+up pairing)
- **Source evidence:** ninfer norm fusion family + `linear_*` epilogues;
  Strata `fused_gr` + `s_gemv_pair`; vLLM compile-pass fusions
  (norm+quant, act+quant) as the checklist of what to fuse. Analysis:
  volume 09 §5.
- **Target in Aesir:** armvegr `norm.mojo`, `rmsnorm.mojo`, `rope.mojo`,
  `elem.mojo`, `act.mojo`; `core/dense_normalization.mojo`,
  `packed_projection.mojo`; model kernels in `gemma4_kernels.mojo`,
  `llama3_kernels.mojo`.
- **Expected gain (estimate):** each fusion removes a full activation
  round trip + a launch; across 28–48 layers these are among the
  cheapest certain gains in the ledger. Estimate.
- **Risk:** low (with L-17 parity gates). **Effort:** S–M per fusion.
  **Mojo feasibility:** full.
- **Order:** group A — do alongside L-01.

---

## 13. Do not adopt / poor fit for a bare-metal Mojo engine

Honesty requires this section to be as specific as the ledger itself.

- **torch.compile / Inductor fusion passes (vLLM).** No analogue exists:
  Aesir has no Python model definition, no FX graph, no Inductor. The
  *savings* are adoptable as hand-authored fusions (L-25); the
  *automation* is not a thing Aesir can import. Any plan that budgets
  for "compile passes" in Mojo is budgeting for a fiction.
- **PDL (Programmatic Dependent Launch) as specified (ninfer/Strata).**
  A CUDA launch attribute with a trigger/wait API; no equivalent exists
  in Vulkan or in Aesir's GPU bindings as evidenced in the tree. The
  effect (overlap) is partially recoverable via streams/events and
  larger fused kernels. Revisit only if Aesir grows a CUDA-graph/PDL
  binding layer for its own reasons.
- **The vLLM three-process serving topology (frontend / EngineCore /
  workers over ZMQ).** It exists to hide Python and the GIL from the GPU
  loop. Aesir has no Python in the loop; its native service
  (`cli/native_serve.mojo`, `server/local_protocol.mojo`,
  `local_transport.mojo`) already owns the boundary in-process. Adopt
  the *lesson* (keep tokenisation/detokenisation cost off the token
  path — Aesir's CLI owns I/O only, per its own architecture docs), not
  the topology.
- **Async scheduling in vLLM's form.** Scheduling one step ahead of
  known results exists to hide a Python scheduler's milliseconds. A
  Mojo scheduler's cost is orders smaller; the complexity (speculative
  state assumptions, rollback of scheduling decisions) buys little.
  Adopt ninfer's answer instead: make scheduling cheap (preallocated
  membership, single-owner loop) — L-23's grant policy, not async
  speculation about results.
- **Full continuous batching with priority classes (vLLM's scheduler
  surface).** For Aesir's verified single-user and small-serve profiles,
  Strata's evidence says the machinery taxes the very stream it serves.
  Adopt budgets/grants (L-23); do not adopt SLA tiers, priority queues,
  or preempt-and-recompute as a *policy* (L-16's restore-or-replay is
  strictly better suited to Aesir's state design). Revisit only if a
  resumed Aesir explicitly targets multi-tenant serving.
- **Disaggregated prefill/decode with KV transfer (vLLM KV connector).**
  A datacentre pattern for fleets of prefill and decode pools. Aesir is
  a bare-metal engine for the user's own hardware; there is no fleet.
  The NIXL/Mooncake machinery has no home here.
- **Marlin-style load-time repacking as a *dependency*.** The *technique*
  (repack once at load into the kernel's layout — L-09) is sound and
  adoptable in Mojo. The Marlin kernels themselves are CUDA/C++
  artefacts of the PyTorch ecosystem; importing the dependency would
  break Aesir's bare-metal premise. Technique yes, dependency no.
- **Triton kernel authorship (vLLM's economic model).** Triton's value
  is "a fused kernel costs a Python file" inside a Python ecosystem.
  Aesir's kernels are Mojo; the transferable part is the *autotuning
  discipline* (per-shape config tables, cached winners — Aesir's
  `quantization_autotuner.mojo` and `bench/` autotune census already
  point this way), not Triton itself.
- **CUDA-graph node patching as a near-term item (ninfer).** Listed in
  L-19 as conditional for a reason: the API is CUDA-runtime-specific
  and Aesir's verified GPU paths run through its own CUDA/Vulkan/HIP
  layers. Treating patching as a configuration change rather than a
  bindings campaign would misprice it badly.
- **Strata's compat-shim multi-backend strategy, wholesale.** Strata
  runs one host codebase over CUDA-named shims for HIP/Metal/SYCL.
  Aesir already has its own per-backend module families
  (`hip_*.mojo`, `vulkan_*.mojo`, `cuda_*.mojo`, gate modules per
  realm). The shim strategy is a valid architecture, but adopting it
  would mean rewriting Aesir's backend layer, not improving it; the
  ledger instead targets gains inside Aesir's existing structure.
- **Expert *pruning* as an engine feature (Strata pack-level).** Keeping
  256 of 512 experts is a *model-pack* decision with quality
  consequences owned by whoever ships the pack; an engine should
  execute the pack it is given. Not an engine adoption item.
---

## 14. Recommended order (for a future resumption decision)

The order below sequences by gain-per-effort and dependency. It is a
recommendation to a future resumed campaign, in four groups; nothing in
it is scheduled.

**Group A — foundations and cheap certain gains (do first).**
L-17 (parity gates as a rule) → L-13 (one planned memory budget) →
L-15 (arena workspace contracts + peaks) → L-20 (explicit shape
buckets) → L-25 (norm/epilogue fusion inventory) → L-01 (fused
append+attend) → L-08 (per-matrix format policy) → L-09 audit (close
dequant-to-scratch gaps) → L-03 (prefix caching deepening on the
existing conversation-restore foundation) → L-24 (sampling candidate
discipline + counter RNG) → L-06 (ring cache for window layers) →
L-19 discipline half (fixed buffers, device-resident step data).
*Rationale:* every item is kernel- or policy-level work inside Aesir's
existing structure, each is independently bankable, and together they
establish the measurement and memory foundations the later groups spend.

**Group B — the state and speculation core.** L-14 (generational
record-class state allocation) → L-04 (paged KV as the general mode) →
L-02 (KV precision ladder incl. rotated Q4) → L-21 (cost-model-governed
speculation over the existing suite) → L-22 (lookup drafting) → L-23
(chunked-prefill grants on the serve path) → L-18 (batched registered
reads for the packed loader).
*Rationale:* L-14/L-04 are the foundational surgery; L-02 and L-21 are
the two largest workload-visible gains for Aesir's verified profiles
(long-context memory and single-user decode latency respectively) and
both depend on the state work beneath them.

**Group C — capacity and robustness.** L-05 (KV streaming tier) → L-16
(pause / restore-or-replay) → L-11 + L-12 (tiered MoE with profile and
lookahead, only if big-MoE-on-consumer-VRAM becomes a target) → L-10
(codebook deepening).
*Rationale:* these pay when models or contexts outgrow the machine;
valuable, but only after the common case is fast.

**Group D — conditional and substrate-dependent.** L-07 (sparse
attention, per-model only) → L-19 bindings half (CUDA-graph patching,
only if Aesir's GPU layer grows the bindings for its own reasons).
*Rationale:* both are real techniques whose preconditions live outside
this ledger's control — model architecture in one case, binding
substrate in the other.

## 15. What this ledger deliberately does not claim

No gain figure in this ledger is a measurement of Aesir; all are
reasoned estimates anchored to the studied projects' published figures
on their own hardware, and each entry marks itself as such. No entry
asserts that a technique's preconditions hold in Aesir beyond what the
tree at the base head shows; where Aesir's own docs mark a path
scaffolded or aspirational, entries target the verified paths first and
say so. And no entry is a decision: Aesir is paused, and the decision to
resume — and to pick from this menu — is Volmarr's alone.
