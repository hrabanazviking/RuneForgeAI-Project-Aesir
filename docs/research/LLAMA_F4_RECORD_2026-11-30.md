# F4 record -- llama family GPU surface + tokenizer + serve path (2026-11-30)

Slice F4 of the Gufo forward-work campaign, on F3's banked tree
(branch `yrsa/llama-family-f3` @ ea8e2d17). Branch
`yrsa/llama-family-f4`. gufo-resident was never touched; the only
servers run were llama.cpp oracles and one gufo side instance on
spare ports 18099/18098, both torn down (ports verified clear).
GPU work was serialized: no heavy GPU run overlapped another, and
the bench that was mid-flight when its window closed was killed
and rerun rather than allowed to contend.

## Stage 1 -- HIP decode routes (DONE)

**Boundary-law determination, kernel layer (the F3 open question,
answered the same way F3 answered it for the forward layer).** The
isolation gates bar llama from including or linking qwen's
`hip_common`; the family therefore OWNS its instantiation:
`src/families/llama/hip_common/quant_ops.hpp` (Sub16 decoder math
transcribed under the llama namespace -- the math is dictated by
the GGUF block formats and the shared core CPU oracle in
`src/core/quant/`, which both families prove against) +
`src/families/llama/kernels/` (llama_ops.hip: decode GEMV,
dequantize, tiled dense GEMM, RMS norm, interleaved RoPE,
attention, SwiGLU pieces). The family graph gate passes with the
new libraries declared (11 libraries, 8 edges, acyclic). No qwen
header is included; no qwen symbol is referenced.

**Proof (llama_hip_quant_ops_test, T1a pattern, GPU preset):**
28/28 element-parity rows BIT-EXACT (max abs err 0) vs
`quant::DequantizeRow` -- real rows (0/3/17) from both pinned
files for every type each file carries + PRNG rows for all six
quant types + F32. Coverage by type: F32, Q5_K, IQ2_S, IQ3_S
(IQ2_M file); Q5_K, IQ1_S, IQ2_XXS, Q2_K (IQ1_S file); PRNG
completes the 7-type set on both surfaces. Decode GEMV parity vs
fp64 CPU dots: max rel err 9.4e-07 (tolerance 1e-4).
`LlamaHasGpuDecodeRoute` now admits exactly the 7 proven types;
Q4_0 and IQ4_NL (not pinned-file types) still refuse by name, and
the binding report's `types_without_llama_gpu_route` is EMPTY for
both pinned files (weights/routes tests updated to the new truth).
Prefill runs the dequant fallback (per-chunk dequantize to fp32 +
tiled dense GEMM); unadmitted types refuse by name in every
launcher.

Two defects found and fixed on the way (Law 5): (1) the first
pp2048 attempt exposed the naive GEMM's per-token weight re-read
(~137 TB of traffic at T=2048 on the FFN) -- replaced with a
16x16 tiled GEMM through shared memory, re-proven by the stage-2
bisect below; (2) the parity test's own row-byte helper recursed
into itself after a mechanical rename (stack overflow) -- the
compiler's -Winfinite-recursion warning named it; the underlying
F32 row sizing follows F3's finding (core's QuantizedRowBytes
returns 0 for dense types).

## Stage 2 -- head_dim-64 GPU attention + GPU forward (DONE)

`LlamaGpuForward` (src/models/llama/gpu_forward.cpp): two
distinct execution paths over one stack -- DECODE through the
packed-quant GEMV routes, PREFILL through the dequant fallback --
with a llama-owned attention kernel whose dispatch set is
{64, 128, 256} templates + a generic runtime-dim form. head_dim
64 is the pinned files' own shape and a real instantiation.

**Proof (llama_gpu_forward_test, IQ2_M file):**
- Per-layer bisect: prefill vs decode hidden-state cosine
  **1.000000 at all 24 layers** (printed 1.000000, worst > 0.9999
  asserted).
- Cross-check vs the proven CPU forward: hidden cosine
  1.000000; next-token 7042 on both surfaces (F3's oracle top-1);
  greedy continuation agreement 12/12.
- No-op audit at 64: a different prefix moves the hidden state by
  max-abs 19.85 (threshold 1e-3) -- the kernel computes.
- RoPE pairing stays INTERLEAVED (F3's proven file layout),
  now in the GPU kernel as well. Tied head runs through the Q5_K
  HIP GEMV (it is the embedding tensor).

## Stage 3 -- tokenizer + driver (DONE)

`src/families/llama/text/` (gufo_llama_text): GPT2 byte-level BPE
with the smollm pre-tokenizer, vocab/merges/types from the GGUF
file itself. The smollm pre-tokenizer is the ordered pair from
llama.cpp's LLAMA_VOCAB_PRE_TYPE_SMOLLM: `\p{N}` first (numbers
split one digit per fragment), then the GPT2-style alternation;
unicode classes via ICU (the tree's existing dependency).

**Parity corpus (llama_tokenizer_test): 21/21 rows byte-exact id
parity** vs llama.cpp /tokenize (build dd6b945, same pinned
IQ2_M file, add_special=false, parse_special=true), covering the
file's own chat-template text, code, punctuation runs, unicode
(Cyrillic/CJK/Korean/emoji/combining marks), byte-fallback bytes,
long words, digit runs, contractions, trailing-space/newline and
mixed-whitespace classes; decode roundtrip byte-exact on every
row; the ChatML render is byte-exact against the template's
semantics and its tokenization equals corpus row 2. Two early
divergences (rows 7 and 19) were filed and closed as class
FIXTURE-GENERATION: the generated corpus's C++ hex escapes merged
with following hex-digit characters (`\x9c` + `b`); the oracle
ids were never wrong and the tokenizer was never wrong on those
rows -- the regenerated fixture escapes every byte. That is the
corpus's only divergence class; the tokenizer itself has zero
open divergence rows.

**Drivers (extension.cpp):** prompt (RAW, rule L-7), chat (the
file's own template via RenderChat, which refuses by name when a
future file's template is not the pinned ChatML shape), and bench
drivers are real: weights bind, tokenizer loads, GPU forward
preferred with the choice printed, CPU forward as the named
fallback. Spot results in Stage 4.

## Stage 4 -- gate (d) + GPU baseline (PARTIAL: HTTP leg named)

**In-process bench (gufo bench, GPU, warm; BASELINE.md carries
the full table + physics line):** IQ2_M pp2048 149.24 / tg128
58.84 t/s at d0; IQ1_S pp2048 144.83 / tg128 61.30 t/s at d0;
d8192 spot (cache extended past the file's 8192 trained context,
RoPE extrapolation, named in BASELINE.md): IQ2_M pp2048 24.15 /
tg128 19.66 t/s. Short-prompt tg (5-token prompt) 124.47 t/s --
above the llama.cpp reference column's tg32 105.65 (Vulkan,
ngl 0, same machine/file); pp trails the reference pp128
2530.30 by an order of magnitude (dequant-fallback prefill +
naive tiled GEMM; pockets named in BASELINE.md). The d8192
bench's first attempt refused by name ("prefill beyond context":
8192 depth + 2048 prompt > 8192 file context) before the bench
sized its cache for depth+prompt+gen; the refusal and the fix are
both on this record.

**Serve-path generation spot-proof (through the prompt/chat
drivers, GPU):** P1 free-running greedy reproduces F3's filed
output exactly (" Paris.\nThe capital of France is Paris." loop,
20 tokens). P3 structured-JSON reproduces F3's token-exact row:
` {"city": "Paris", "country": "France"}` + EOS (12 generated +
EOS = the filed 13/13). Chat: the file's template renders, the
model answers as SmolLM coherently (tg 119.42 t/s). A raw
untemplated "Hello, who are you?" emits EOS immediately on both
Gufo and llama-cli -- the file's own raw behaviour, verified
against the oracle, not a driver defect.

**HTTP leg -- NOT LANDED, with the blocker named and evidenced.**
A side instance (`gufo serve llm` on spare port 18098) refuses
this model by name: "No text provider found for model
architecture". Source: src/cli/serve/inference_backend.cpp --
`InferenceBackend::load` returns that error when
`provider->create == nullptr`; the llama provider registers
prompt/chat/bench drivers but no runner factory. The missing
piece is a full TextModelRunner (Descriptor / ResourceClaim /
component-cache resources + state / Prefill / SelectNext /
Advance over the shared sampler) -- family precedent sizes:
src/models/qwen/runner.cpp 1542 lines, src/models/loom/
loom_runner.cpp 1678, src/models/inkling2/runner.cpp 2402. That
runner is the family's F5 slice, specified below; until it lands,
gate (d)'s HTTP column stays unclaimed and the in-process bench
above is the measured column. The side instance was torn down;
port 18098 verified clear. No HTTP number is stated anywhere in
this campaign for llama.

## Battery

gpu-test preset, ctest -R 'llama|qwen_probe|qwen_config': 9/9
passed (llama_probe_test, llama_weights_test, llama_routes_test,
llama_forward_test, llama_tokenizer_test, llama_hip_quant_ops_
test, llama_gpu_forward_test + neighbours qwen_probe_test,
qwen_config_test). Repository gates: generate-infrastructure
PASS (regenerated Checks.cmake + impact.json for the new tests),
check-extension-isolation --fail-on-family-graph PASS,
check-docs PASS. No qwen behaviour changed (its tests are the
regression cover above; no qwen file was edited).

## The family's standing after F4

SmolLM2 is a serving citizen on every surface except HTTP:
GPU decode/prefill/continuation proven against the CPU oracle
and the F3 gate; tokenizer at byte-exact parity; CLI prompt/chat/
bench drivers live on the GPU path. What a serving citizen still
lacks, in order:
1. **The TextModelRunner + `create` factory** (F5): the HTTP
   serve path and gate (d)'s HTTP column. Sized above; the
   runner wraps LlamaGpuForward + LlamaTokenizer, both proven.
2. **Batched serving / continuous batching** -- the drivers and
   the GPU forward are single-sequence today.
3. **Speculative decoding: NOT APPLICABLE, fixed verdict**
   (F3 gate part (e)): the 218-tensor census of both pinned
   files contains no MTP or draft tensors and no draft model
   exists for these artifacts; nothing to admit.
4. **Speed pockets** (BASELINE.md): prefill dequant redundancy
   (materialized-dequant cache -- the same item the CPU baseline
   names), one-warp-per-row decode GEMV, O(pos) attention,
   fp32 KV (no f16 KV yet).
5. **Mistral delta** (separate later slice, unchanged): mistral3
   config/rope/tokenizer deltas + the mandatory YaRN length leg
   (S-104).
