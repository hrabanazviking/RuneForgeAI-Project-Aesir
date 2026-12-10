# 06 — Quantization Paths Across the Three Engines

*Cross-cutting volume. Sources: ninfer at `dc60e8e9…`, Strata at
`7db50583…`, vLLM at `974bded8…` (full hashes in volume 00).*

## 1. The bandwidth arithmetic that governs everything

Decode is bandwidth-bound: tokens per second ≈ memory bandwidth ÷ bytes
read per token, and weights dominate those bytes. Quantization is
therefore not primarily an accuracy technology in these engines — it is
the highest-leverage *speed* technology they have. A 4-bit weight format
moves a quarter of BF16's bytes over the bus; if dequantisation can be
hidden inside the GEMM, decode headroom scales almost proportionally.
Every design in this volume serves that arithmetic, and every difference
between the engines is a difference in *where the format decision is
made*: at conversion time into a bespoke artifact (ninfer), at pack
production time into community formats (Strata), or at checkpoint
declaration time into a layer-method registry (vLLM).

## 2. The format zoos, compared

**ninfer — fifteen encodings, two axes.** `QType` in `src/core/weight.h`
enumerates: groupwise integers `Q4_G64_FP16`, `Q5_G64_FP16`, `Q6_G64_FP16`,
`Q8_G32_FP16`; unquantised `BF16`/`FP32`/`INT32`; `NVFP4` (scale op
Divide) and `NVFP4_MUL` (scale op Multiply); `NF4_G16_E4M3FN`; FP8 in row
(`FP8_E4M3FN_ROW_BF16`), 128×128 block (`_BF16`/`_FP32` scales), 64×64
block variants; and `MXFP8`. The second axis, `QuantLayout`, separates
*what the numbers are* from *how they lie in memory*: `Contiguous`,
`RowSplit`, `RowScale`, `RowGroupScale`, `BlockScaleK16M128x4`,
`BatchedBlockScaleK16M128x4`, `BlockScaleM128K128`, `BlockScaleM64K64`,
`RowPagedG16_4K`, `Csf32`. A `Weight` carries payload + optional high
plane (split-bit formats), scale planes with their own strides, scalar
scales, group size, padded shape, and for CSF a compressed-scale view
with an exceptions list for outlier scales. The zoo is closed: exactly
the formats the supported models' artifacts use.

**Strata — whatever the community ships.** GGML K-quants (Q2_K…Q6_K,
Q4_0/Q5_0/Q5_1/Q8_0 super-block formats), I-quants (IQ1_M, IQ2_XS,
IQ3_XXS, IQ3_S, IQ4_XS, IQ4_NL — codebook formats), GSQ and Strata-native
S formats (S2/S4/S5/S6/S8, Q4S, Q4M), FP16/BF16, FP8 E4M3, MXFP8, NVFP4,
trellis/TQP formats, TurboQuant-style TQ, and INT8 experts. The zoo is
open by necessity: Strata's models arrive from many quantisers (ISTA
GSQ-RCO, Unsloth, Gyro, its own SQ packs), and the engine dispatches *per
tensor, per layer* — in Unsloth's UD-Q4_K_XL, routed experts are Q4_K
(gate/up) and Q5_1 (down) with Q8_0 islands in layers 2/4/30/46/47, while
attention/SSM/shared/PLE/embedding stay Q8_0 and the router stays F32.

**vLLM — schemes as layer methods.** FP8 (`fp8.py`, per-tensor or
block-wise scales, ModelOpt/FBGEMM variants), AWQ (`auto_awq.py`),
GPTQ (`auto_gptq.py`), Marlin/Machete execution for both, the
compressed-tensors framework path (a checkpoint *declares* its scheme —
W8A8, W4A16, W4A8, FP8, NVFP4, MX — and vLLM maps each layer to the
matching kernel), MXFP4, W4AFP8, INT8 experts, MoE weight-only N-bit,
TorchAO, Quark, INC, Humming, TurboQuant (KV), GGUF, and an `online/`
directory for runtime quantization of unquantized checkpoints. The zoo
is a *registry*: each scheme is a quant method object owning storage
format, scales, and kernel call for its layers.

Three zoos, three philosophies: a closed enumeration with a layout axis
(ninfer), an open dispatch over community formats (Strata), a method
registry keyed by checkpoint declaration (vLLM). All three agree on the
non-negotiable: **mixed precision is per-matrix/per-tensor, never merely
per-model.**

## 3. Fused dequantisation — the universal core trick

No engine in this set dequantises weights into a scratch buffer on the
decode path. The mechanisms:

- **ninfer:** each format's kernel dequantises weight tiles as they stream
  through shared memory/registers into the MMA — group scales per group
  (G64/G32/G16), block scales per block, row scales per row. Memory
  traffic is the quantised size; compute runs at tensor-core rate. The
  CPU expert path does the same in its shape-specialised CPU kernels, so
  an offloaded expert executes *in its stored format* on CPU cores too.
- **Strata:** grouped expert kernels and GEMV kernels are templated on
  the quant format so the inner loop is format-specific — nibble unpack +
  codebook LUT for i-quants, scale/min affine for K-quants, DP4A integer
  dot where the format allows. The deliberate exception proves the rule:
  on the *prompt* path, large token counts can make FP16-dequant+BLAS or
  fused-KQ MMQ-style kernels win, and `docs/QUANTS.md` tabulates per-format
  × per-backend which prompt path runs. Decode never takes the exception.
- **vLLM / Marlin:** the weight is *repacked at load* into the exact
  interleaved layout the kernel's tensor-core pipeline wants, so
  dequantisation (INT4→FP16 via fast integer-to-float tricks and LOP3 bit
  manipulation) hides inside the GEMM's inner loop with no separate pass
  and no extra traffic. CUTLASS W4A8, W8A8, GPTQ/AWQ native kernels and
  the FP4 tree follow the same principle with different layouts.

The shared invariant deserves emphasis because it is the single most
transferable idea in this volume: **the packed size must be the traffic
size.** Any design with an FP16 shadow copy of a 4-bit weight pays double
bandwidth and has silently given back the format's entire win.

## 4. Activation quantisation

Weight-only formats leave activations in BF16/FP16; W8A8/W4A4 formats
quantise activations too, and the quantise step must not become its own
pass. ninfer fuses it into the preceding epilogue or a small fused kernel
(commits: "vectorize FP8 A8 quantization", "fuse shared FP8
quantization") feeding W8A8/W4A4 MMA directly. Strata quantises the
activation side **once per row** to Q8_1 blocks (interleaved layout
`q8_1_il.cuh`) and reuses that single quantised copy across *all experts
of the layer* — the activation-quant cost is amortised over the whole
routing fan-out; on Metal the prepared-activation layout (4 planes +
per-16 sums) exists for the same reason. vLLM fuses activation+quant into
single kernels at the layer level (`fused_act_quant.py`,
`act_nvfp4_quant.py`, `relu2_fp8_quant.py`) and again at the graph level
via compilation passes that fuse norm+quant and activation+quant even
when model code did not write them fused (volume 09). The pattern is
identical in all three: quantisation of activations is an *epilogue*, not
a layer.

## 5. Codebooks: trading a lookup for bytes

Codebook (lookup-table) formats store small indices into a table of
representative values, spending register/shared-memory lookups to save
memory traffic — the right trade when bandwidth, not ALU, is the wall.
Strata is the codebook engine of the three: I-quants (IQ1_M through
IQ4_NL) decode nibbles through codebooks in `iq_kernels.hpp` /
`expert_nibble.hpp`, with CPU codebook implementations per ISA tier
(`iq_avx512.hpp`, `iq_avx2.hpp`, `iq_avx1.hpp`); TQ lookup-table i8
(`tq_lut_i8.cuh`) serves Pascal; trellis formats (TQP5/6/7) decode
pair-trellises on Metal. ninfer's codebook presence is narrower and
surgical: NF4 (a 16-entry NormalFloat codebook, `NF4_G16_E4M3FN`, used
e.g. for Qwen4 PLE tables) and the CSF32 compressed-scale representation
— codebooks applied not to weights but to *scales*, with an exceptions
list for outliers, because scale planes are pure overhead bytes. vLLM's
codebook exposure arrives through its schemes (GPTQ/AWQ are group-scale
formats rather than true codebooks; TurboQuant applies codebook thinking
to KV). The general lesson: codebooks pay wherever a value distribution
is *known and skewed* — weights, scales, or KV — and the lookup cost is
bounded and vectorisable.
## 6. FP8, NVFP4, NF4, and microscaling — the floating formats

The newer formats replace integer grids with small floating-point values
plus shared scales, matching Blackwell/Hopper tensor-core block-scaled
MMA. **FP8 (E4M3)** appears in all three engines at every level: ninfer's
row-scaled and block-scaled (128×128, 64×64) weight formats and FP8 KV;
Strata's FP8 PLE option, Hy4 FP8, and MXFP8 prompt GEMM; vLLM's FP8
weight/activation path (per-tensor or block-wise scales, CUTLASS/
DeepGEMM-class kernels) and FP8 KV. The scaling granularity *is* the
design space: per-tensor is cheapest and crudest; per-row costs a scale
per row; 128×128 block scales (the DeepSeek-style standard for FP8
experts) balance accuracy against scale-plane traffic; ninfer's 64×64
variant trades more scale bytes for finer adaptation. **NVFP4** (E2M1
values + UE4M3 scales per 16 elements) is the 4-bit floating point:
ninfer carries it in two scale-operation variants (Divide for NVFP4,
Multiply for NVFP4_MUL — Inkling-2's native format — folded into the
kernel's scale application so both share kernel bodies); Strata has a
native Blackwell decode path (`nvfp4_decode_sm120.cu`) plus CPU
AVX2/AVX-512 fallbacks; vLLM reaches NVFP4 through compressed-tensors and
ModelOpt. **MX formats** (MXFP8 in ninfer and Strata's prompt path,
MXFP4 in vLLM's `mxfp4.py`) use OCP microscaling: shared power-of-two
exponents per micro-block, the cheapest possible scale representation,
paid for with coarser dynamic range. **NF4** is the outlier: a
quantile-based codebook tuned to normally-distributed weights, optimal
for its assumption and used surgically (PLE tables, where the
distribution fits). The honest summary: integer group formats (Q4_K
family, AWQ/GPTQ) remain the workhorses for consumer GGUF-class models;
the floating formats win where the silicon's block-scaled MMA makes them
nearly free and where models are trained/calibrated for them.

## 7. KV quantisation as its own path

KV quantisation reuses the weight machinery's ideas but optimises a
different objective: KV is *written once per token at append* and *read
on every subsequent token*, so append cost is amortised and read cost
dominates — and KV distributions have notorious outlier channels. The
engines' answers (formats in volume 05 §6): group-scaled FP8/INT8
(ninfer INT8-G64, FP8-G128/UE8M0; vLLM FP8 per-layer scales); mixed
K/V precision (ninfer and Strata both offer K8V4 — keys, which set the
attention *pattern*, stay 8-bit; values, which are averaged, tolerate 4);
and **rotation** — the deepest trick in this volume. ninfer folds a
per-head rotation into the stored key (`R*K` stored, logits use `R*q`,
`R = H256/16`; NVFP4/K8V4 store `R*V` and apply `R^T` after the value
reduction), paying the rotation once at append so the quantised path
needs no per-read correction. Strata rotates with the orthonormal
256-point Walsh–Hadamard matrix before Q4_0 quantisation (spreading
outlier channels over all dims so 4 bits suffice; query rotated the same
way, `<Hq,Hk> = <q,k>`; output rotated back; project-measured ~4% faster
at 128K with perplexity +8–12% on long documents and needle tests
passing). vLLM carries Hadamard support on the weight side
(`input_hadamard.py`, for rotation-based activation schemes) — the same
mathematical tool applied to the activation-outlier problem. Rotation is
the clearest example in this set of a technique whose cost model inverts
intuition: an extra transform *saves* time because it makes a cheaper
format usable.

## 8. Per-matrix scheme selection and calibration

Who decides which matrix gets which format? **ninfer: the artifact
converter**, offline, per matrix — the published artifacts mix formats
freely ("Calibrated NVFP4/FP8/NF4 PLE", "row-scaled FP8 projections/head",
"W4A4 NVFP4 routed MoE experts"), calibration is a conversion-time
property, and the runtime never calibrates. **Strata: the pack producer**,
with routing-aware calibration in the GSQ-RCO style — experts are
quantised with error compensation informed by real routing/activation
data, per-layer mixed precision (Q8_0 islands) allocated where sensitivity
demands it, and expert *pruning* as a pack-level technique (the Coder
pack keeps 256 of 512 experts per layer chosen on domain data). AWQ and
GPTQ (vLLM's ecosystem) are the same idea from the research literature:
activation-aware scaling (AWQ scales salient channels up before rounding)
and Hessian-aware one-shot optimisation (GPTQ). **vLLM: the checkpoint**
declares, the engine executes faithfully — accuracy is a checkpoint
property the engine cannot verify at runtime. The convergence is total:
all three ecosystems decided that *quantisation quality is decided
offline with data, and the serving path's job is faithful, fast execution
of the declared scheme*. No engine in this set quantises weights at
serve time on its main path (vLLM's `online/` directory is the marked
exception, for unquantized checkpoints).

## 9. Layout, repacking, and the load-time transform

A format is only half the decision; the *layout* decides whether the
kernel's inner loop runs at full rate. ninfer makes layout a separate
enum axis (§2) chosen at conversion. vLLM/Marlin repacks at load into
the interleaved layout its tensor-core pipeline wants, reorders scales,
and shards *in packed format* for tensor parallelism where the scheme
allows — load time is the one-time transform stage. Strata's packs are
authored in kernel-ready layouts by its quant tooling, and its dequant
reference implementations (`dequant.hpp`, `dequant_bf16.hpp`,
`dequant_s2.hpp`) plus golden-vector parity tests (`quant_parity.cpp`,
`golden_x86.txt`) guarantee x86 and GPU dequant agree bit-for-bit, which
is what lets one pack serve six backends. The shared principle: **pay
layout costs once, at conversion or load; never per token.** An engine
that transposes, interleaves, or re-packs weights on the serving path has
misplaced an offline cost into the hot loop.

## 10. What quantization cannot do — stated plainly

Three limits recur. First, quantization shrinks *weight and KV traffic*;
it does nothing for launch overhead, scheduling cost, or activation
traffic at large batch — which is why all three engines pair it with
graphs, fusion, and batching rather than treating it as sufficient.
Second, every format below 8 bits is a bet on a value distribution;
engines mitigate (calibration, rotation, mixed-precision islands) but
cannot verify quality at runtime — a bad pack is faithfully, quickly
wrong. Third, format proliferation has a real cost measured in kernel
authorship: ninfer's closed zoo and Strata's measured note that an unused
format instance costs binary size (a Q6_K instance: +19 KB of sm_60 code)
but zero runtime, versus vLLM's registry absorbing the cost as config
surface — three different ways of paying for the same breadth.

## 11. Deepening: the prompt-path exception and scale compression

**Why prefill may dequantise when decode must not (Strata).** The fused-
dequant rule of §3 has one principled exception, and Strata documents it
most clearly: at prompt scale (thousands of rows), the arithmetic flips.
A dequantise-to-FP16 pass over an expert's weights costs bytes once, but
the FP16 result is then consumed by *thousands* of rows through a
vendor BLAS GEMM running at full tensor-core rate — the dequant cost is
amortised over the row count, while the fused-KQ alternative pays its
in-loop dequant on every row-block. Hence `docs/QUANTS.md`'s per-format ×
per-backend table of prompt paths (FP16-dequant+BLAS, fused-KQ MMQ-style
with `STRATA_MMQ_KQ` / `STRATA_PF_FUSED_KQ`, or TC-native FP8/FP4/i8),
and the few-rows rule that routes small chunks back to decode-style
kernels because a GEMM tile would be mostly padding. The general law:
**fused dequant wins when each weight byte is read ~once (decode);
materialised dequant can win when each weight byte is read ~thousands of
times (prefill) — the crossover is a row-count, and engines should
compute it, not assume it.** ninfer's shape-specialised tree encodes the
same law statically (decode shapes T=1..16 get GEMV schedules; prefill
shapes get GEMM schedules), and vLLM's Marlin (decode-optimised) versus
CUTLASS/DeepGEMM FP8 (prefill-capable) split reflects it too.

**Compressing the scales themselves (ninfer's CSF32).** Scale planes are
pure overhead: at group-16 granularity an FP8 scale per 16 values adds
~6% traffic before any payload. ninfer's CSF32 representation
(`Csf32ScaleView` in `src/core/weight.h`: bases, nibbles, offsets, page
bases, and an *exceptions* list) compresses the scale stream itself —
most scales are predictable from a base plus a small nibble; the few that
are not are carried as explicit exceptions. This is codebook thinking
(§5) applied one level up the metadata stack, and it generalises: any
engine whose formats carry large scale planes (block-FP8 at fine
granularity, per-row scales on huge matrices) has bytes on the table
here. The exceptions-list pattern is the honest way to do it — compress
the common case losslessly-ish, and never let the compression silently
clip an outlier scale.

**A note on format breadth as an operational cost.** Strata's measured
observation deserves preservation: adding a Q6_K gate/up kernel instance
cost +19 KB of sm_60 code and changed expert-cache slot counts by zero —
format breadth, in a well-factored tree, costs *binary size and test
surface*, not runtime. vLLM pays the same breadth as config surface
(every scheme is a registry entry a deployment can select wrongly), and
ninfer refuses the breadth outright (fifteen formats, closed). An engine
choosing its position should price all three currencies — binary, test
surface, and config surface — not just the first.
