# F5 record -- llama family TextModelRunner + HTTP serve path + gate (d) (2026-11-30)

Slice F5 of the Gufo forward-work campaign, on F4's banked tree
(branch `yrsa/llama-family-f4` @ 288a597d). Branch
`yrsa/llama-family-f5`. gufo-resident was never touched (its
supervisor pid 3666125 ran throughout); the only servers run were
side instances on spare port 18097, each torn down with the port
verified clear. GPU work was serialized; the Model Accuracy
Program's drill window was checked before every heavy run (GPU
busy 0%, no training process) and no run contended.

## The runner (DONE)

`src/models/llama/runner.cpp` (~690 lines) + `runner.hpp`,
registered as the llama provider's `create` factory -- the exact
piece F4 named as the HTTP blocker (`InferenceBackend::load`
refused with "No text provider found for model architecture";
that refusal is now unreachable for this family). Shape, mirroring
the qwen/deepseek runner contract over the family's own proven
pieces:

- **State/session lifecycle:** one state per component-cache slot;
  each slot owns a forward -- `LlamaGpuForward` preferred,
  `LlamaForward` (CPU) as the named fallback, the drivers' own
  pattern. Prefill appends chunk-wise at the frontier (the host
  splits at the adapter's PlanPrefill boundaries, 2048-token
  passes); SelectNext samples the frontier logits through the
  shared `sampling::SamplerState`; Advance feeds the token through
  DecodeStep. Continuation is the F3 forward's exact construction
  (prefill = the per-token path left-to-right).
- **KV handling:** the family's plain cache, exposed as ONE
  append-rows component (row = one token position; bytes = per
  layer K block then V block, fp32 -- a new transfer surface on
  both forwards, `CopyKvRowsOut/In` + `SetLength`, with the GPU
  form copying each (layer, kv_head) segment range in a single
  device transfer). Captures/restores are synchronous host copies
  through a hand-built `ComponentCacheResources` (the loom
  pattern, not the HIP backing pool). A restored frontier carries
  rows but NO logits: `HasDecodeFrontier` reports false, the host
  serves a prompt ending there from a shallower boundary, and a
  longer prompt's tail prefill recreates the frontier exactly --
  proven in the runner test (restore at prompt-1, continue, the
  identical token-exact row comes out).
- **Descriptor truthfulness:** `multi_token_decode` FALSE and
  `batched_multi_token_decode` FALSE (the F4 forward is per-token;
  DecodeStep is the shared one-token SelectNext/Advance path);
  `incremental_prefill` TRUE (chunked appends, exercised by the
  test's two-chunk prefill); `incremental_text_is_exact` TRUE
  (GPT2 byte-level BPE: a token's piece is its byte string);
  `prefix_reuse` TRUE (the component cache above, proven);
  `final_token_advance_required` TRUE (the default contract);
  scheduling profile pass_tokens 2048, one layer group, yield
  width 1 -- the host rejects a zero profile, and this one states
  exactly what the forward does. Sampling defaults: none claimed
  (the provider's sampling_defaults stays nullptr, as in F1-F4).
- **Speculative -- refused by name, never faked.** The artifacts
  carry no MTP/nextn or draft tensors (F3 census), so `create`
  rejects any non-disabled speculative backend at load with the
  backend named (verbatim serve evidence under gate (e) below).
  Prompt lookup is NOT wired: no draft/lookup counter can move
  (HTTP usage reported draft_tokens 0 throughout the gate runs,
  and the runner's DecodeStep has no lookup path by construction).
  The Wave-3 lesson is honoured by there being nothing to count.

## Serve wiring proof (DONE)

`gufo serve llm -m <file> -i 127.0.0.1 -p 18097 -j 2` loads both
pinned files through the new runner (load log: sessions=2,
context_tokens=8192, speculative=off). /v1/completions and
/v1/chat/completions answer; chat renders the file's own ChatML
template through the F4 tokenizer (grading stayed RAW, L-7 --
the completions proofs are untemplated). The serve instance's
own usage shows the component cache working: captures=1 with
copied_payload_bytes=15728640 on the chat request (= 320 KV rows
x 49152 B, this family's row size).

## Gate part (d) (DONE -- the family's gate closes)

Method (the dense gate's): pp from time-to-first-token on a
2040-token prompt, tg from the following 127 streamed tokens,
counts from response usage; greedy throughout. Full rows in
QUALITY.md + BENCHMARKS.md.

| File | HTTP pp2048 | HTTP tg128 | in-process (F4) pp/tg |
|---|---|---|---|
| IQ2_M | 148.29 | 58.85 | 149.24 / 58.84 |
| IQ1_S | 146.79 | 62.91 | 144.83 / 61.30 |

Reference columns (llama-bench dd6b945, same machine/files,
backend named per column, never blended): IQ2_M -- Vulkan ngl 0
pp128 2530.30 / tg32 105.65 (F3); CPU 16 threads pp128 1156.32 /
tg32 107.21 (F5, Vulkan hidden via VK_ICD_FILENAMES). IQ1_S --
Vulkan ngl 0 pp128 2547.69 / tg32 131.76 (F5); CPU 16 threads
pp128 1151.84 / tg32 127.60 (F5). The HTTP column matches the
in-process column within noise -- the serve path adds no
measurable overhead; the pp gap to the references remains the
named dequant-fallback prefill pocket (BASELINE.md).

**Fidelity spot-proofs through HTTP.** IQ2_M: P3 reproduces F3's
token-exact row ` {"city": "Paris", "country": "France"}` +
EOS (finish_reason stop, 12 completion tokens); P1 greedy twice
is byte-identical and equals F4's filed loop; chat answers "The
capital of France is Paris." (stop). IQ1_S (coherence class,
F3's grading): P1 reproduces F3's filed reference sample verbatim
(" theâteau, but the same as above." + EOS), byte-identical
across repeats; P3/chat on the 1-bit file are degenerate, as
that rung's own behaviour class predicts -- recorded verbatim in
QUALITY.md, not dressed as a pass.

**Gate part (e) -- closed, load-enforced.** `gufo serve llm
--speculative mtp` on IQ2_M fails the load verbatim: "llama
speculative backend 'mtp' is unavailable for this model: the
artifact carries no MTP/nextn or draft tensors (llama family
gate part (e) verdict) and no draft model exists for it". The
family's five-part gate is CLOSED: (a) census F3, (b) grading
F3, (c) QUALITY.md F3-F5, (d) HTTP F5, (e) fixed verdict F3 +
load enforcement F5.

## Battery

gpu-test preset, ctest -R 'llama|qwen_probe|qwen_config': 10/10
passed -- the F4 set of 9 plus the new llama_runner_test
(descriptor truthfulness, speculative refusal by name, two-chunk
prefill, P3 token-exact through the runner, KV capture/restore
roundtrip with identical continuation). Repository gates:
generate-infrastructure PASS (extension.json gained the
llama_runner_test entry; Checks.cmake regenerated),
check-extension-isolation --fail-on-family-graph PASS (11
libraries, 8 edges, acyclic -- the runner adds no family edge;
gufo_cache is a core library), check-docs PASS. No qwen
behaviour changed (no qwen file edited; its tests are in the
regression set above).
cpu-test preset, full ctest: 247 tests, 240 passed as run. The 7
failures, each with its verdict class: http_server_test +
qwen_chat_template_test (the campaign's known pair, expected);
extension_model_core_includes_gate -- F5-caused (runner.cpp
included src/cache/* directly) and FIXED the same session by
routing through the public gufo/ext/adapter.hpp +
component_cache_resources.hpp headers (the qwen pattern);
verified passing after the fix on both profiles;
check_extension_isolation_test + extension_target_ownership_gate
-- PRE-EXISTING on the pristine F4 tree (verified there on the
gpu profile: the llama family library names hip_common/kernels/
text collide with another family's manifests -- an F4-era
manifest naming matter, not an F5 change); extension_link_graph_
gate + check_target_graph_test -- PRE-EXISTING on the pristine
288a597d cpu-test profile (verified there: "protected target
gufo_llama_kernels cannot be absent in this configuration" --
the HIP-off profile has no kernels target; both pass on the gpu
profile with this tree). Post-fix standing: 241/247 with only
pre-existing/expected failures, none of them F5's.

## The family's standing after F5

SmolLM2 is a full serving citizen: GPU routes bit-exact, GPU
forward proven, tokenizer byte-exact, CLI drivers real, and now
the HTTP serve path through a registered TextModelRunner with an
honest descriptor, a working KV component cache (prefix reuse
proven end-to-end), and gate (d) measured beside named reference
columns. The five-part admission gate is CLOSED (a)-(e). What
remains for the family, in order:
1. **Batched serving / continuous batching** -- the runner is
   single-sequence per slot today (slots scale sessions, not
   batch width); the descriptor says so.
2. **Speed pockets** (BASELINE.md, unchanged): prefill dequant
   redundancy / materialized-dequant cache, one-warp-per-row
   decode GEMV, O(pos) attention, fp32 KV (no f16 KV yet).
3. **Speculative: closed by verdict** -- no tensors, no draft
   model, load-enforced refusal. Reopens only if a draft artifact
   for these files ever exists.
4. **Mistral delta** (the family's one remaining road, a separate
   slice): mistral3 arch facts + YaRN with its mandatory length
   leg (S-104).
