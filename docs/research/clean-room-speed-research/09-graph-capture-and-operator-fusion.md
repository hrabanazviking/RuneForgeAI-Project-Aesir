# 09 — Graph Capture and Operator Fusion Across the Three Engines

*Cross-cutting volume. Sources: ninfer at `dc60e8e9…`, Strata at
`7db50583…`, vLLM at `974bded8…` (full hashes in volume 00). Section 7 is
the Mojo-reality assessment the brief requires: it reasons about Aesir's
bare-metal Mojo world from Aesir's own tree at `d82114c8…` and from the
mechanisms documented here; it is analysis, not measurement.*

## 1. The launch-overhead problem

A decode step for a modern model is dozens to hundreds of kernel
launches. At small batch, each kernel may run for microseconds while a
CPU-driven launch costs microseconds too — Strata measured 10–22 µs of
host cost *per driver call*, ~0.1 ms per 8-submission layer, which at 48
layers is the difference between a launch-bound and a compute-bound
decode. Two cures dominate: **capture** (record the step once, replay it
with one launch) and **fusion** (make fewer, bigger kernels so there is
less to launch and less intermediate traffic). The engines combine them
differently, and the differences are the substance of this volume.

## 2. CUDA graphs: three capture philosophies

**ninfer — capture once, patch forever.** `DecodeGraph`
(`src/core/decode_graph.h/.cpp/.cu`) captures the decode step and then
*rewrites kernel parameters in the instantiated exec graph* per round
via `cudaGraphExecKernelNodeSetParams` instead of recapturing. Batch
width, record offsets, table rows, and bucket-dependent parameters are
parameters, not structure. Captured sub-graphs embed as child graph nodes
(`cudaGraphAddChildGraphNode`, `cudaGraphExecChildGraphNodeSetParams`),
and kernel *slices* — contiguous chains identified by `kernel_chain()`
walking dependent nodes — can be re-parameterised as units, which is how
one captured topology serves multiple context buckets: the QSA and
KPool-MLA op contracts promise "the same node count across buckets", a
constraint kernel authors maintain specifically so patching stays valid.
Sections toggle via `cudaGraphNodeSetEnabled` (speculative vs
non-speculative tails), with a hard-won platform note preserved in
source: switchable sections forbid memset nodes, because disabling a
captured memset node triggers Xid 31 faults on native-Linux Blackwell;
capture rejects non-kernel/non-memcpy nodes in switchable sections and
refuses cooperative kernels in patchable chains (detected via
`cudaKernelNodeAttributeCooperative`). `cudaGraphExecUpdate` is attempted
for structural refreshes, falling back to destroy-and-re-instantiate on
failure (OOM excepted — that is fatal). Upload is explicit
(`cudaGraphUpload`) before launch, keeping the launch itself minimal.

**vLLM — capture a ladder, pad to fit.** Worker-side capture at startup
(`vllm/v1/worker/gpu/cudagraph_utils.py`, `cudagraph_warmup.py`) records
graphs for a ladder of batch sizes; at runtime the runner pads a step to
the nearest captured size and replays. A memory pool is shared across
graphs (`compilation/cudagraph_pool.py`) because per-graph private pools
would make capturing many sizes unaffordable, and "breakable" graphs
(`breakable_cudagraph.py`) fall back to eager execution around
uncapturable regions. Modes: *full* (entire forward; best for uniform
decode steps) and *piecewise* (`piecewise_backend.py`,
`partition_rules.py` — the model captured in pieces split at attention
ops, because attention kernels with dynamic metadata historically resist
capture; the MLP/norm bulk gets graph benefits while attention runs
eagerly). Encoder graphs serve multimodal encoders. Capture requires
static input buffers — exactly what the persistent input batch provides:
fixed tensors whose contents change per step while addresses never do.
Speculative draft/verify passes reuse the same infrastructure with their
own shape ladders.

**Strata — capture layer bodies, obey three measured rules.**
`GraphRegistry` (`engine/include/strata/core/graph.hpp`, `graph.cpp`)
captures layer bodies keyed by `(LayerType, n_tokens)`, replayed via
`CapturedGraph::launch`. The header records three rules learned by
measurement: (1) the completion wait must **poll an event**, never spin
on memory — on Windows the display driver batches submissions and a pure
memory spin never flushes (5.9M spins in 500 ms measured; the event poll
costs 0.021 ms); (2) a graph re-reads its **input buffers** at replay but
**not its kernel arguments** — anything that changes per step (position,
page-table base, token id) must live in device buffers, never in
arguments; (3) all buffers a captured body touches must be allocated
before capture and never reallocated. MTP and DFlash2 keep their own
per-shape graph-exec arrays under the same discipline.

The three philosophies are points on one axis: patching minimises the
number of captured graphs (one topology, many parameterisations) at the
cost of constraining kernel authors (fixed node counts across buckets);
the ladder maximises robustness (each size gets its own graph) at the
cost of capture time and memory pool pressure; layer-body capture is the
middle point, reusing bodies across models' layer sequences. All three
share the preconditions: fixed addresses, device-resident variable data,
no allocation inside the captured region.

## 3. PDL: removing the bubbles graphs cannot

Graphs remove launch overhead; they do not remove the serialisation gap
between a producer kernel finishing and its consumer starting. NVIDIA's
Programmatic Dependent Launch lets a consumer begin (and prefetch its
inputs) while its producer is still finishing, synchronising only at the
first dependent access via `cudaGridDependencySynchronize()`. ninfer
wraps it in a strict discipline (`src/core/pdl.cuh`): producers call
`cudaTriggerProgrammaticLaunchCompletion()` ("at least once or exit"),
consumers call `wait_for_dependencies()` on *every* control path before
touching producer data, launches go through `launch_dependent()` setting
`cudaLaunchAttributeProgrammaticStreamSerialization`. The commit history
shows per-site empiricism: enabled for grouped_up at T=2..32, for
shared-expert decode, for HC combine — and *removed* for MoE
gate-to-down where it caused SM contention on Spark. Strata carries PDL
too (`pdl.hpp` with a parity test, `pdl_parity.cpp`) for supporting
hardware. vLLM's tree, in the corpus's reading, does not centre PDL; its
overlap strategy is async scheduling and microbatching at the engine
level rather than kernel-launch chaining. The lesson is ninfer's: PDL is
a measured, per-site tool — a launch-chain optimisation whose sign
depends on SM occupancy interactions, applied and removed by measurement.

## 4. torch.compile and fusion passes (vLLM's second cure)

vLLM is the only engine of the three with a compiler in the loop.
`vllm/compilation/` wraps the model so its forward is compiled with
Inductor under vLLM's control (`backends.py`, `compiler_interface.py`,
`wrapper.py`), then runs **custom post-grad fusion passes**
(`passes/pass_manager.py`, `inductor_pass.py`, `vllm_inductor_pass.py`,
`passes/fusion/`, with a small internal IR in `passes/ir/` and `vllm/ir/`):
RMSNorm+quantization, activation+quantization (matching the hand-written
fused layers), allreduce+RMSNorm for tensor-parallel models (the
communication result feeds the norm without a memory round trip),
attention-related fusions, and sequence-parallel-aware variants.
Compiled artifacts are cached on disk keyed by model/config
(`compilation/caching.py`), so restarts skip the minutes-long compile.
Python-visible custom ops (`vllm/_custom_ops.py`) give the compiler a
stable, opaque boundary: Inductor does not decompose a Marlin GEMM or a
paged-attention call, and the fusion passes pattern-match *around* them.
Checked and absent in the other two engines: no Triton, TorchInductor or
XLA anywhere in Strata's build; no JIT kernel compilation at serve time
in ninfer. Their fusion is all hand-authored (§5).
## 5. Hand-authored fusion: the op library *is* the fusion pass

ninfer and Strata fuse at authorship time: the operator library is
defined at fused granularity, so there is nothing left for a runtime
pass to find. The inventory, by what each fusion removes:

- **GEMM epilogues.** ninfer's `linear_swiglu` (gate/up combined as
  results are written), `linear_add` (residual/bias in the epilogue),
  `linear_split`/`linear_pair` (shared input reads), `linear_topk`
  (top-k reduction fused with the vocabulary projection — full logits
  never materialise). Strata's `s_gemv_pair` (gate+up share one
  activation read, both accumulations in registers), down-projection
  epilogue accumulation into the residual.
- **Norm fusions.** ninfer: `residual_add_rmsnorm`, `rmsnorm_rope`,
  `paired_rmsnorm_concat`, `rmsnorm_gathered_features`,
  `weighted_sum_rmsnorm`, `gated_rmsnorm_linear` — the normalised tensor
  produced once, in the form the next op wants. Strata:
  gated-residual + RMSNorm + hyper-connection mixing in one kernel
  (`fused_gr.cu` — what a naive graph does in 3–4 passes). vLLM reaches
  the same fusions by compiler pass (norm+quant) — three roads to the
  identical traffic saving: each fusion removes one full read+write round
  trip of an intermediate activation through HBM and one launch.
- **Whole-layer fusions.** ninfer's `topk_softmax_swiglu_moe` /
  `topk_sigmoid_swiglu_moe` (route → dispatch → both GEMMs → SwiGLU →
  combine as one operator) and MHC/gated-residual combine-norm-mix.
  Strata's GDN megakernel (a whole recurrent layer in one launch) and
  fused GDN, router+top-10+prior chain, QSA gate epilogue, RoPE fused
  into Q/K production. vLLM's fused MoE system is the modular version:
  routing/prepare/GEMM/finalise as composable stages with the permutation
  and weighted combine kept on-GPU.
- **Cache and sampling seams.** KV append fused into attention (volume
  04 §3); activation quantisation fused into epilogues (volume 06 §4);
  sampling penalties and masks fused into the candidate scan (ninfer) /
  the sampler chain pinned as one fused sequence (Strata) / the Triton
  top-k/top-p sampler over logits in place (vLLM).

Strata's bench `engine/bench/micro/fusions_parity.cu` exists specifically
to prove fused kernels stay bitwise-faithful to unfused references — the
safety harness that makes aggressive hand fusion landable. That harness
pattern is as transferable as any fusion in the list.

## 6. Metal command discipline: capture without CUDA graphs

Metal has no CUDA graphs; Strata's Metal backend achieves the same ends
with **cached dispatches pointing at fixed buffer objects**
(`engine/metal/src/engine/window.cpp`). Because dispatch encoders are
expensive to rebuild, the Window pre-builds them against buffers that
never move — which dictates the visible design rules: batch slots swap
buffer *contents* rather than buffers (`slot_copy`/`activate`); sampling
parameters are set into the window (`set_sampling`) rather than
rebuilding the graph; sampling can live *inside* the captured window with
greedy as "the in-graph argmax"; and the prompt workspace (PromptBufs,
`pc_setup`) grows monotonically and is never freed on regrow. MSL kernels
are compiled at runtime from source, buying per-generation kernel
selection (MPP matrix units on new silicon, simdgroup paths on old) —
the one runtime-compilation step in any of the three engines, used for
*selection among authored variants*, not synthesis. SYCL's session
windows (`bmg_window_session.hpp`) follow the same pattern. The general
principle survives the API difference: **pre-build the command stream,
keep every address it references fixed, and let per-step variation flow
through buffer contents.**

## 7. The honest Mojo-reality section

Aesir is a bare-metal Mojo engine: no Python runtime in the hot path, no
PyTorch, no Triton, kernels authored in Mojo (with Vulkan, HIP, and CUDA
paths visible in its tree — `aesir_engine/core/vulkan_*.mojo`,
`hip_*.mojo`, `cuda_*.mojo`, `gemma4_kernels.mojo`, `llama3_kernels.mojo` —
and the clean kernel library in `armvegr/`). Which techniques in this
volume have analogues there, and which do not?

**Has a direct analogue — hand-authored fusion.** Fusion is a property
of op authorship, not of any runtime. Aesir already works this way:
`aesir_engine/core/fused_causal_attention.mojo` and
`fused_small_attention.mojo` are fused attention ops; `armvegr/` pairs
`gemm.mojo`/`gemv.mojo` with fused elementwise/norm modules (`norm.mojo`,
`rmsnorm.mojo`, `rope.mojo`, `softmax.mojo`). Every fusion in §5 is
available to Aesir at exactly the cost ninfer and Strata pay: kernel
authorship plus a parity harness. Nothing about Mojo blocks it; the
language's compile-time parameterisation is arguably *better* suited to
shape-specialised fused ops than C++ templates.

**Has a partial analogue — command-stream pre-building.** The *idea* of
graph capture (fixed addresses, pre-built command stream, per-step
variation through buffer contents) transfers to any backend Aesir drives:
Vulkan command buffers can be recorded once and resubmitted; HIP/CUDA
graph APIs are reachable from native code in principle. But the
*mechanisms* in §2 are CUDA-runtime APIs (`cudaGraphExecKernelNodeSetParams`,
child graph nodes, node enable/disable) whose availability from Mojo
depends on the state of Aesir's own GPU bindings — Aesir's tree shows
device work driven through its own shims and gates (`cuda_gate.mojo`,
`vulkan_context.mojo`, `vulkan_buffers.mojo`), not a CUDA-graph layer.
The honest statement: the discipline (fixed buffers, no hot-loop
allocation, device-resident per-step data) is fully adoptable today and
is most of the win on a single-user engine; node-patching as a mechanism
is a future binding project, not a configuration change. Strata's Metal
discipline — cached dispatches, content-swapped slots — is the closest
model for what Aesir can do on Vulkan-class APIs without new bindings.

**Has no analogue — torch.compile passes.** There is no Inductor, no
FX graph, and no Python model definition in Aesir to run passes over.
The *savings* the passes produce (norm+quant, activation+quant,
allreduce+norm) are all available as hand-authored fusions (§5); the
*automation* is not, and pretending otherwise would be dishonest.
Aesir's substitute for a fusion pass is the one ninfer and Strata use:
authorship discipline plus parity tests (`aesir_engine/tests/` already
carries fused-attention tests, e.g. `test_fused_attention_a043.mojo`).

**Has no analogue — PDL as specified.** Programmatic Dependent Launch is
a CUDA launch attribute with a specific trigger/wait API
(`cudaTriggerProgrammaticLaunchCompletion`,
`cudaGridDependencySynchronize`). No equivalent exists in Vulkan or in
Mojo's GPU model as evidenced in Aesir's tree. The *effect* (overlap of
dependent kernels) can be partially recovered with streams/events and
kernel authoring (larger fused kernels have no inter-kernel gap to
shave), but PDL itself belongs in volume 12's do-not-adopt-for-now
category: not because it is unsound, but because the substrate it needs
does not exist in Aesir's world yet.

**Shape bucketing — fully transferable.** Bucketing is a policy, not an
API: ninfer's context buckets, vLLM's batch-size ladder, and Strata's
compiled window width are all the same move (quantise the variable axis
into a small set of pre-optimised shapes). Mojo's compile-time
specialisation makes bucketing natural: instantiate kernels per bucket
at build time, select at runtime. Aesir's existing profile system
(`gemma4_profile.mojo`, `dense_gqa_profile.mojo`, `flash_config.mojo`)
is already bucket-shaped.

## 8. Summary

Capture and fusion attack the same two costs — launch overhead and
intermediate traffic — from opposite ends, and the strongest engines use
both. The preconditions are shared and non-negotiable: fixed addresses,
device-resident variable data, zero allocation in the captured/fused
region, and a parity harness that makes aggressive fusion safe to land.
Where the engines differ — patching vs ladders vs layer bodies, compiler
passes vs authored ops, CUDA graphs vs cached dispatches — the
differences trace back to substrate (CUDA vs Metal vs PyTorch) and
binding time (compile vs startup vs runtime), not to any disagreement
about the costs themselves.

## 9. Deepening: capture failure modes and the drafter graphs

**What breaks capture — and what each engine does about it.** The
corpus preserves an unusually honest catalogue. ninfer: memset nodes in
switchable sections trigger Xid 31 faults on native-Linux Blackwell when
disabled, so capture *rejects* non-kernel/non-memcpy nodes there;
cooperative kernels are excluded from patchable chains (detected via
`cudaKernelNodeAttributeCooperative`); `cudaGraphExecUpdate` failures
(other than OOM) fall back to destroy-and-re-instantiate rather than
failing the round. vLLM: attention kernels with dynamic metadata
historically resist capture, hence piecewise graphs; uncapturable
regions fall back to eager inside "breakable" graphs; changing model,
parallelism or quantization invalidates the compile/graph cache key *by
design* rather than risking a stale graph. Strata: the event-poll rule
(graph completion waits poll a driver event, never spin on memory — the
Windows display-driver batching measurement, 5.9M spins in 500 ms vs a
0.021 ms poll, is the kind of platform fact that only survives if
someone writes it in a header, as Strata did). The meta-lesson: graph
systems fail at their *edges* (node kinds, metadata, invalidation), and
the engines that document their edges in source are the ones whose
graphs stay trustworthy.

**Drafters need graphs too.** A speculative system that captures the
target's decode but launches its drafter eagerly gives back part of its
win to launch overhead on the draft path — the draft path is *more*
launch-sensitive than the target, since its kernels are smaller.
Strata captures MTP forwards per step count (`prefill_exec_`,
`round_exec_`, `step_exec_`) and DFlash2 per block size (`exec_`,
`exec_tree_`); vLLM gives its speculators their own CUDA-graph utilities
(`dflash/cudagraph.py`, `autoregressive/cudagraph_utils.py`); ninfer
builds the speculative round's graphs and buffers once at startup
because K is startup-fixed. Three implementations, one rule: **capture
the whole round — draft, verify, accept — or the uncaptured seam becomes
the round's floor.**

**Fusion's second dividend: capture surface.** A fused op is not only
less traffic; it is *fewer nodes* in every captured graph, fewer
parameters to patch (ninfer), fewer ladder variants to warm up (vLLM),
and fewer dispatches to cache (Strata/Metal). Engines planning both
fusion and capture should sequence fusion first: the graph system
inherits whatever op granularity the library gives it, and re-capturing
around a later fusion is pure churn. This ordering — library granularity
→ capture → patching — is visible in ninfer's tree, where the op
contracts themselves promise graph properties ("same node count across
buckets") that only make sense if the library was designed for the graph
system from the start.
