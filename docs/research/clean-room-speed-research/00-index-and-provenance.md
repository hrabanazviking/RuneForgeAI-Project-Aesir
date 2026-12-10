# Clean-Room Speed Research — Index and Provenance

## Status of this set — read this first

Project Aesir is **paused** by the word of Volmarr Wyrd (2026-12-06). This
document set is **research documentation only**. It was produced under a
documents-only commission: no Aesir code was changed, no Aesir build was run,
no service was started, and no existing Aesir worktree, pocket, or build tree
was touched. The set exists so that, if and when Volmarr chooses to resume
Aesir, the speed techniques of three contemporary inference engines are
already studied, compared, and mapped onto Aesir's own subsystems in one
place — a menu prepared in advance, not work begun.

Every statement in the adoption ledger (volume 12) is a recommendation for a
future decision. Nothing in this set authorises, schedules, or starts any of
it.

## What was studied

Three inference engines were read, source file by source file, by three
research crews working read-only. Their verified notes form the source corpus
from which this set was written; where the corpus was thin, the writing crew
returned to the source trees directly. The engines:

| Engine | Upstream identity | Upstream URL | License | Commit studied (full hash) | Branch |
|---|---|---|---|---|---|
| ninfer | Standalone original project by Neroued; not a fork of vLLM, llama.cpp, TensorRT-LLM, or SGLang | https://github.com/Neroued/ninfer | Apache License 2.0 | `dc60e8e94c3562386389b3ded024223e7000ffd1` | master |
| Strata | Strata by Niko1221 and contributors; vendors parts of llama.cpp/ggml under their own notices | https://github.com/Niko1221/Strata | MIT License (© 2026 Niko1221 and the Strata contributors); vendored ggml parts MIT; further third-party notices in the tree (SIL OFL 1.1 font, Qwen Community License 1.0 vector, DFlash2 kernels MIT, Inkling-2-Mini-DFlash2 weights Apache-2.0) | `7db50583baa0cb355bcb156cd51651260c771546` | main |
| vLLM | vLLM, originally developed in the Sky Computing Lab at UC Berkeley | https://github.com/vllm-project/vllm | Apache License 2.0 | `974bded893a932e06b62e25f64b61b079d642c52` | main |

The study clones were held read-only at
`~/src/cleanroom-study/{ninfer,strata,vllm}` on purpleraider, and each crew
verified its HEAD with `git log -1 --format=%H` before reading. The hashes
above are the exact commits every citation in this set refers to. If a claim
here is checked against a different commit, small divergences are expected
and are not errors in this set.

## The clean-room method

1. **Read, never copy.** The crews read source files, headers, contracts,
   documentation, and commit subjects. This set is written in the writing
   crew's own words. No source code from ninfer, Strata, or vLLM is
   reproduced wholesale anywhere in these volumes; short symbol names, file
   paths, and parameter values are cited as evidence, which is the ordinary
   scholarly use of a source tree.
2. **Cite or qualify.** Every mechanism described is tied to a source file
   or symbol in the studied tree (for example ninfer's
   `src/core/context_pool.cpp`, Strata's
   `engine/include/strata/core/expert_cache.hpp`, vLLM's
   `vllm/v1/core/block_pool.py`). Where a category from the study brief was
   searched for and *not found*, the volumes say so explicitly and name what
   was checked — an honest absence is evidence too.
3. **No builds, no runs.** The study was grep/sed/git-log reading only. No
   engine was compiled or executed for this set, and no performance number
   in these volumes is a new measurement: numbers quoted are the studied
   projects' own published figures, attributed as such.
4. **Licence respect.** ninfer and vLLM are Apache-2.0; Strata is MIT with
   vendored components under their own notices. This set is documentation
   *about* those projects. It incorporates no code from them, and it does
   not relicense anything. Aesir's own licence position is unchanged by
   this set.

## The Aesir base this set was banked against

- Repository: `hrabanazviking/RuneForgeAI-Project-Aesir`
  (https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir)
- Base head of `main` at the start of this work:
  `d82114c8b9fc143c7fac263418c856b876f940c1`
  ("fix(admission): charge the device only for the weights that land on it")
- Aesir, in its own repository description, is a bare-metal **Mojo**
  inference engine with zero-copy GGUF parsing, PagedAttention KV caching,
  and a stateless sampler. The runnable architecture at the base head is
  documented in the repo at `docs/ARCHITECTURE.md` and governed by
  `CAPABILITY_LEDGER.md`; the adoption ledger in volume 12 names real files
  and modules from the tree at this head — principally under
  `aesir_engine/core/`, `aesir_engine/loader/`, `aesir_engine/server/`,
  `aesir_engine/cli/`, and the clean kernel library in `armvegr/` — and
  distinguishes what the ledger verified exists from what is scaffolded or
  aspirational, following the repo's own status boundary.
- This set was written in a fresh blobless clone used for nothing else,
  on the branch `yrsa/cleanroom-speed-research`, and banked as
  documents-only commits.

## Volume map

| Volume | File | Contents |
|---|---|---|
| 00 | `00-index-and-provenance.md` | This page: provenance, method, volume map, reading guidance, glossary of the set's own conventions. |
| 01 | `01-ninfer-deep-dive.md` | ninfer end to end: a native C++/CUDA engine for two Blackwell targets, its `.ninfer` artifact system, context pool, QSA/KPool-MLA attention, GDN/KDA hybrid state with replay, fitted-cost-model speculative decoding, patched CUDA graphs and PDL. |
| 02 | `02-strata-deep-dive.md` | Strata end to end: a memory-hierarchy engine for huge sparse MoE models on consumer desktops — tiered experts across VRAM/RAM/CPU/SSD, six backends from one host codebase (CUDA, HIP ×2, SYCL, Metal, CPU), quantised and streamed KV, verify-window decode, the Metal prompt workspace. |
| 03 | `03-vllm-deep-dive.md` | vLLM end to end: the V1 serving engine — three-process topology, token-budget scheduler, PagedAttention block pool, the attention-backend zoo, torch.compile and CUDA graphs, the quantisation method system, parallelism and fused MoE. |
| 04 | `04-attention-kernels.md` | Cross-cutting: attention compared mechanism by mechanism — fused append+attend, online softmax, split-and-merge, QSA sparse selection, MLA latent compression, paged and flash backends, sliding windows, gating, RoPE variants. |
| 05 | `05-kv-cache-and-memory-management.md` | Cross-cutting: paged KV, prefix caching in three different designs, quantised KV (including the Hadamard-rotated Q4 cache), context pools, hybrid and recurrent state, offload and streaming tiers, elastic growth. |
| 06 | `06-quantization-paths.md` | Cross-cutting: weight formats and layouts, codebooks, fused dequantisation, activation quantisation, KV quantisation, FP8/NVFP4/NF4 and microscaling, per-matrix and per-tensor scheme selection, calibration and pack production. |
| 07 | `07-scheduling-and-continuous-batching.md` | Cross-cutting: lane schedulers, token budgets, chunked prefill, continuous batching, preemption by restore-vs-replay vs recompute, async scheduling, verify windows, batch slots and groups, and the deliberate single-user alternative. |
| 08 | `08-speculative-decoding.md` | Cross-cutting: MTP, DFlash/DFlash2, DSpark, EAGLE/EAGLE-3, draft models, n-gram and suffix lookup — draft sources compared; verification and rejection sampling; cost-model-governed adaptive length; verify windows. |
| 09 | `09-graph-capture-and-operator-fusion.md` | Cross-cutting: CUDA graphs with node patching, PDL, torch.compile passes, fused epilogues everywhere, Metal command discipline, graph shape bucketing — and an honest section on what does and does not have an analogue in a bare-metal Mojo engine. |
| 10 | `10-weight-loading-and-io.md` | Cross-cutting: mmap vs pread vs io_uring, the `.ninfer`, `.strata`, safetensors and GGUF artifact designs, lazy readers, load-time materialisation and repacking, pinned transfer discipline, disaggregated KV transfer. |
| 11 | `11-allocator-design.md` | Cross-cutting: generational record-class allocators, bump arenas, block pools, elastic VMM growth, workspace policies, pinned-memory economy, fragmentation handling. |
| 12 | `12-adoption-ledger-aesir.md` | The adoption ledger: every significant technique mapped onto Aesir's real Mojo subsystems by file and module, with estimated gain, risk, effort, Mojo feasibility, and a recommended order — plus an explicit do-not-adopt section. A menu for a future resumption decision; not work started. |

## How to read this set

Volumes 01–03 are self-contained engine studies: each can be read alone and
each follows the same internal order (identity and architecture, request
lifecycle, attention, KV and memory, quantisation and GEMM, MoE where
present, speculation, graphs and fusion, loading and I/O, scheduling), so a
reader can compare engines section by section. Volumes 04–11 are the
comparative studies: each takes one technique family and walks all three
engines' mechanisms side by side, ending with the design tensions the
comparison exposes. Volume 12 is the only prescriptive volume, and its
prescriptions are addressed to a future, resumed Aesir — they are written
against Aesir's tree at the base head named above.

Three conventions hold throughout. **Estimates are marked as estimates.**
Any gain, cost, or effort figure that is the writing crew's reasoning rather
than a studied project's published measurement is labelled as an estimate
and given with its reasoning. **Absences are stated, not smoothed over.**
When an engine lacks a technique, the volume says which directories and
symbols were checked. **Names are exact.** File paths and symbol names are
copied from the studied trees; a reader with the clones at the pinned
commits can verify every citation.

## Why three engines, and why these three

The three engines were chosen because they disagree with each other in
instructive ways. ninfer is the maximal-specialisation pole: a closed model
list, two hardware targets, kernels specialised by dtype × target × exact
shape, and a bespoke binary artifact — speed by refusing generality. vLLM
is the maximal-generality pole: two hundred-plus architectures, a registry
for every subsystem, a Python-orchestrated serving stack that wins by
keeping a datacentre GPU fed under arbitrary request streams. Strata is the
maximal-leanness pole: one user, one desktop, models far larger than the
GPU, speed by treating the whole memory hierarchy — VRAM, pinned RAM, CPU
cores, NVMe — as one machine to be scheduled. Aesir, a bare-metal Mojo
engine aimed at the user's own hardware, sits closer to ninfer and Strata
in spirit than to vLLM, but vLLM's scheduler, block-pool, and
prefix-caching designs are the most battle-tested in the field and repay
study regardless of the language they are written in. The disagreements —
restore-vs-replay vs recompute for preemption, graphs patched vs graphs
laddered vs command buffers cached, artifacts bespoke vs formats standard —
are where the real design lessons live, and the cross-cutting volumes are
organised to surface them.

## A note on numbers quoted from the studied projects

Where a volume quotes a performance figure (ninfer's published Qwen4 Spark
acceptance rates, Strata's RTX 5070 prompt-processing table, vLLM's design
rationale), the figure is that project's own, measured on that project's
own hardware and models, and is cited to the document it came from. None of
those figures transfers automatically to Aesir's hardware, models, or Mojo
kernels; volume 12 treats them as evidence that a technique *can* pay, never
as a promise of what it *will* pay in Aesir.
