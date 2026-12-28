# E03 — KV state capacity from 2K to 64K context

**Independent analytic study | 2026-12-28 | No hardware tests**

## A first-order per-session model

Language-model memory does not stay fixed when token history grows. For a homogeneous decoder with L attention layers, hkv key/value heads, head width d, e bytes per scalar, and C reserved token slots, the ideal K/V memory is

```
KV(C) = 2 * L * hkv * d * C * e
```

The factor two stores keys and values. Grouped-query architecture reduces cache width compared with storing expanded query heads if the backend preserves grouped storage. This equation does not include alignment, per-block quantization metadata, doubled staging, masks, sequence bookkeeping, cached positions, or an allocator's reserved unused slots. It is a conditional lower bound on conventional persistent state, not a specification of Hailo's internal cache formats.

A heterogeneous model must sum individual layer contributions, including their distinct dimensions and context policies. A verified sliding-window layer may store only its maximum window and maintain correct ring semantics. A global layer may need the complete declared history. Storing old keys while omitting them from attention computation is a different result from reclaiming those bytes. Mixed global/local architectures cannot be budgeted by applying a global window to every layer.

For an illustrative 24-layer GQA decoder with two KV heads, width 64 and 16-bit storage, every reserved token consumes 12,288 bytes. The following exact binary values follow solely from these assumptions:

| Reserved slots | KV alone |
|---:|---:|
| 2,048 | 24 MiB |
| 4,096 | 48 MiB |
| 8,192 | 96 MiB |
| 16,384 | 192 MiB |
| 32,768 | 384 MiB |
| 65,536 | 768 MiB |

For a much wider illustrative 32-layer decoder with eight KV heads and width 128 at 16 bits, each token would consume 131,072 bytes; corresponding reservations are 256 MiB, 512 MiB, 1 GiB, 2 GiB, 4 GiB and 8 GiB. The second example's 64K KV alone exceeds or fills typical Hailo module capacities before weights. Even the first leaves substantial memory pressure for weights, head and runtime. Neither table represents a benchmark or an assertion that any listed context is supported.

## Static capacity differs from current sequence length

The public HailoRT [LLM interface](https://github.com/hailo-ai/hailort/blob/master/hailort/libhailort/include/hailo/genai/llm/llm.hpp) exposes contextual capacity and model-generation controls; max context is determined by the compiled model. The [Hailo model zoo listing](https://github.com/hailo-ai/hailo_model_zoo_genai/blob/main/docs/MODELS.rst) commonly reports 2048-context prepared artifacts. Thus a dynamic host variable called max_tokens does not extend the physical graph's compiled capacity. Native source execution needs a real capability and plan for every larger context tier; the supported API is a comparator only.

A capacity request should be validated before admitting a session: requested max history, actual prompt after tokenization, minimum generation allowance, special tokens, model-specific truncation semantics, and reserved cache bytes. If the graph has fixed capacity, useful context may be less than the advertised number after fixed or reserved positions. A program must not silently drop prefix content or truncate system instructions to claim a larger context. Return a precise reason to the caller when the intended history will not fit.

Multiple sessions require explicit accounting. Multiplying the first table by N is conservative only if separate caches use the same capacity and no additional session metadata or temporary staging exists. A shared-prefix plan may reduce storage, but only when exact model identity, tokenizer, positions, RoPE behavior, and cache state are compatible, plus ownership is proved through reference counts or another persistent guarantee. Prefix caching is not automatically present in the public device interface.

## The experiment that motivated storage invariants

The independent project at [pinned KV cache finding](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/tbt-cache-read.md) found that short coherent base-path execution did not prove cached generation. On the tested TinyStories checkpoint, reads from a prefilled cache caused output cosine to degrade roughly to 0.84–0.86, whereas a token attending only to itself tracked the reference much more closely. The report attributed the difference to layout between prefill and token-by-token groups, corrected by using a consistent token-major representation. It records success on that checkpoint, not all layouts and context sizes.

A memory estimator therefore needs semantic axes, not only total byte counts. Equal-size allocations can have incompatible layouts. Define every tensor by dimensions, stride, logical token order, head order, K/V role, quantization and owner. A ring wrap changes logical chronological order without necessarily changing physical size; attention must apply positions and a valid mask accordingly. Cache version must be tied to a compiled plan and exact model identity.

Quantized KV may be a future direction, but no support can be inferred from weight quantization. A notional 8-bit storage would halve the scalar component in the ideal equation, but group scales and block padding lower the saving. Additional dequantization or specialized kernels change latency and could degrade attention quality. Do not grant admission based on this option until a supported native representation and equivalence tests exist. A change in cache dtype within a session requires an explicit conversion and atomic ownership transfer, or it is disallowed.

## Host-only capacity and semantics tests

Construct small arrays where each token and head has a unique synthetic integer signature; test prefill writes, subsequent reads, cache growth, wrap, and reset with a host reference, preserving expected chronology. A collision in dimensions should not fool this fixture: distinct axis permutations yield visibly different identities. Include contexts of capacity-1, capacity, capacity+1 and a prompt whose last token leaves no generation room. Reject requests exceeding physical capacity before any transport.

Build plans for 2048, 4096, 8192, 16384, 32768 and 65536 slots, each with the same declared model but different proven/unknown capability state. The host estimator should produce mathematical bytes in all cases; the admission result remains blocked for an unproved physical plan even when math fits. Test model replacement with incompatible cache geometry, and simulated asynchronous failure between prefill and decode: no subsequent consumer may access a partially initialized state.

[Aesir's historical supported artifact smoke result](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SLICE_140_SMOKE.md) provides a compiled 2048-capacity comparator. Treat it as the starting evidence tier rather than a proof of 64K. [Source execution progress](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) maintains separate native gates. Long-context experimentation must await a validated transport, approved device time and memory plan. Until then these algebraic bounds and pure-host tests let the project advance without device operations or Pi CPU inference.

## Explicit board and model separation

The [Aesir resource envelope](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_RESOURCE_ENVELOPE.md) distinguishes Raspberry Pi's published 8 GB accelerator-board specification from actual allocatable memory, and limits initial acceptance to one loaded model and one active generation. This is exactly the conservative starting rule for capacity planning. Do not compare that decimal board specification directly against binary GiB totals without conversion, nor account for host RAM as additional accelerator cache memory. Retain an explicit unknown overhead until the eventual supported runtime can report it.
