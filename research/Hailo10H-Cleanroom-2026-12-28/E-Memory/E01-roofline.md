# E01 — A roofline for Hailo-10H language-model execution

**Research specification | 2026-12-28 | No device measurements performed**

## Physical budget versus application throughput

Hailo advertises the accelerator with 40 TOPS INT4 and 20 TOPS INT8. The [product brief](https://hailo.ai/hailo-files/hailo-10h-product-brief-en/) presents these as peak arithmetic capability, not a guarantee for transformer decode, and identifies its dedicated LPDDR memory. A Hailo employee's [bandwidth discussion](https://community.hailo.ai/t/what-is-the-bandwidth-between-hailo-10h-and-ddr4/18104) gives a 32-bit bus at 4266 MT/s. Multiplication gives a theoretical decimal throughput of 17.064 GB/s, not a sustained read benchmark. A separate [module discussion](https://community.hailo.ai/t/about-hailo-10h-module/18591) describes memory capacities of 4 and 8 GB and weights residing on the device under the supported stack. Treat module variation, firmware, and measurement conditions as variables, not as properties of every Hailo installation. Host RAM is not device-local RAM; neither PCIe speed nor host paging proves a supported weight-streaming path.

An optimistic upper bound on the rate of a single continuously resident decode lane is

```
time_token >= max(operations_token / compute_peak,
                  mandatory_bytes_token / bandwidth_peak)
rate_token <= 1 / time_token
```

A real lower bound on time will also include synchronization, launch, DMA, graph-context switching, and dependencies that prevent perfect overlap. These expressions are useful because they can disprove seductive unsupported targets before a long compilation campaign starts. They cannot prove a speed claim. Arithmetic operation counters must use the manufacturer's operation-count convention; here one multiply-accumulate counts as two operations only for illustration.

A dense 1-billion-parameter matrix path reading 500 MB of INT4 weights once per token has a bandwidth-only ceiling of 34 tokens/s, while 2 billion operations divided by 40e12 would be 20,000 tokens/s. The gap is enormous. Scales, zero points, padding, activation reads, cache reads, head weights and transport can reduce the bound dramatically. Conversely a batch of independent tokens processed together can increase weight reuse, so applying a batch-one bound to prefill is wrong. The numerical example does not assert that every INT4 layer achieves this rate, that all weights need exactly one fetch, or that the device exposes a native arbitrary INT4 operator surface.

## Separate traffic ledgers

Define one logical token path and account in a signed worksheet for the following:

- Resident parameters: body and vocabulary head separately, including shared matrices.
- Packed bytes actually traversed: weight bits rounded by group/block, scales, auxiliary tables, metadata, physical replication.
- Dynamic reads and writes: activations, normalization outputs, K and V, masks, logits.
- Context transition traffic: temporary spill buffers if documented by emitted artifacts.
- Host boundary traffic: input token representation, output logits or selected token, completion events.
- Unclassified traffic: measured difference not assigned to an invented hardware feature.

For attention with C visible tokens, K/V width hkv*d, and e bytes per element, a naive per-layer read is 2*C*hkv*d*e per generated token; caching or optimized reuse may lower observed traffic, but cannot remove the need to evaluate the attention function. A sliding window reduces C only if the architecture and issued schedule both implement the window. Dense masking of a full physical graph may still read the full tensor. Report logical and physical volumes distinctly.

A vocabulary projection 50,000 by 1,024 contains 51.2 million weights. Four-bit packed lower bound is 25.6 MB, or 1.5% of the illustrative total bandwidth per second for ten tokens/s. A 152k by 896 head is 136 million weights, about 68 MB packed before overhead. Head traffic is not a rounding error and placement may force duplication of activations or control structures. Increasing hidden dimension may also change tiling efficiency and graph placement nonlinearly, unlike this smooth algebra.

## Historical checkpoints

Hailo's published [model zoo table](https://github.com/hailo-ai/hailo_model_zoo_genai/blob/main/docs/MODELS.rst) is the right first sanity check. It labels performance for precompiled models, not a generic model format. Examples recorded in that table include Qwen2.5-1.5B, context 2048, 1.64 GB, 0.37 s first-token latency and 7.32 output tokens/s; Gemma E2B, A16W4, context 2048, 3.11 GB, 0.55 s and 5.47 tokens/s; and Qwen3-4B, context 2048, 4.2 GB, 1.53 s and 2.07 tokens/s. The context column and model-specific memory-optimization notes matter. These are upstream published numbers, neither independent replication nor a promise for a native Mojo path. Preserve the precise model version and quantization in any comparison. If vendor data change, archive the exact source revision for evaluation.

The separate experimental repository [status report at c870419f7d6315e1277e06a9fa5eadd955b8e1af](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/status.md) documents a successful TinyStories-25M generation path at context 128. Its larger Qwen2.5-0.5B checkpoint reached hardware execution but logits showed degraded agreement, including wrong argmax. An impressive rate of wrong tokens is not a language-model result. The same report distinguishes DFC emulation artifacts from hardware; no single simulation metric may substitute for device quality.

The [Aesir smoke note at 60c0f8a24fab9b19002f7d0edddc997ff3728229](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SLICE_140_SMOKE.md) records a prepared HailoRT artifact with context 2048. Regard it as a historical compatibility baseline only: no arbitrary weights, general compilation, or native Mojo acceleration follows from this fact.

## Proposed Aesir analysis boundary

Write a host-only analytic estimator first, not a device command. It produces a manifest keyed by model identity, quantization format, context capacity, prefill tile, batch size, and compiler artifact identity. Each ledger item records logical bytes, worst-case physical bytes where known, provenance, and whether the estimate excludes any opaque runtime resources. For static placement, require a proved device allocation envelope before reporting an admissible configuration. Compare against vendor table values for supported artifacts; do not infer a native instruction sequence or memory controller topology from timing.

A useful test case is equal parameters with different vocabulary sizes: two otherwise equivalent synthetic manifests should allocate different head bytes and predict a changed head bound. Another varies context from 2k to 16k and confirms KV reads scale with visible context when global attention is used. A sliding-window fixture must distinguish saved KV capacity from saved traffic; it may cap active reads while retaining storage for other layers. Reject integer overflow in large dimensions before multiplication. Make decimal GB and binary GiB explicit on every plot and worksheet.

A real experiment, only after an independent permitted execution path exists, should record both first-token latency and steady generation against a matched oracle. It should plot observed tokens/s versus predicted bandwidth ceiling across context lengths, not claim that a flat or steep curve uniquely exposes a physical bus or cache. Context-dependent latency might originate in synchronization, graph switching, KV access or host behavior. Collect confidence intervals and source-verified counters where supported, always distinguish directly observed counters from modeled ones.

The objective is a falsifiable engineering budget. It should identify impossible targets, isolate high-value investigations and maintain honest limitations while the native compiler evolves. It must never encourage fallback inference to masquerade as device acceleration, treat a proprietary compiler as the final architecture, or reinterpret a supported precompiled model result as a general loading capability.
