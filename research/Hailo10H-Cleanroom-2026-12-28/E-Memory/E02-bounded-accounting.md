# E02 — Bounded memory accounting across the model and execution plan

**Original design study | Research only | 2026-12-28**

## Capacity is a property of a plan

A parameter count is not an admission decision. Neither is compressed artifact size, resident model size, nor the remaining memory reported by a host. A stable Aesir path would have to describe the maximum simultaneous live set of a specific accelerator execution plan, and leave headroom for components whose ownership is outside the program. A model with fewer weights can fail placement because of its activation geometry; a large vocabulary may be difficult to place despite modest body dimensions.

The [vendor memory discussion](https://community.hailo.ai/t/about-hailo-10h-module/18591) distinguishes Hailo-10H configurations with local memory from host memory. The supported Hailo genAI model zoo [compatibility table](https://github.com/hailo-ai/hailo_model_zoo_genai/blob/main/docs/MODELS.rst) explicitly lists model/device memory constraints. For example, the published Gemma E2B entry is 3.11 GB and notes memory optimization for the smaller-capacity variant; that fact does not define the overhead of any native plan. A file on disk is an input to an allocator, not an assertion of free capacity.

The independent compiler experiment's [SDK behavior note](https://github.com/l-nmch/hailo-10h-llm-compiler/blob/c870419f7d6315e1277e06a9fa5eadd955b8e1af/docs/findings/sdk-behavior-notes.md) reports a placement error involving 128 memory units when compiling a larger GQA graph. This is evidence of the observed placement limit in the cited tool path, not a complete architectural specification. Avoid converting that number into a guessed physical byte capacity or issuing unverified device operations.

## Two memory ledgers, not one

Define logical bytes, physical bound, lifetime class, placement domain, evidence and aliasing group for every item. At minimum classify:

1. Packed parameters and quantization scales, including tied tensor relationships.
2. Constant tables and masks, rotary tables, metadata, runtime graph interfaces.
3. Per-token or per-tile activations with scratch intermediates and reduction workspaces.
4. Persistent KV state for all active sessions and their alignment or staging.
5. Vocabulary logits or partitioned output and sampling buffers.
6. In-flight transport descriptors and host staging, which need a separate host ledger.
7. Runtime, firmware and implementation overhead, reserved capacity with documented provenance or explicit unknown.

For a tensor of N elements packed q bits each with quantization group G and overhead S bytes per group, the lower estimate is ceil(N*q/8)+ceil(N/G)*S. This intentionally excludes row padding, blocked layout, replicated coefficients and separately allocated staging. An example uses 120 million parameters arranged in groups of 64 with four bits per element and two bytes of scale overhead. Packed weights are 60 million bytes; scales contribute 3.75 million bytes. If rows need alignment, or scale fields grow to four bytes, recalculate per row rather than applying a global average to an irregular shape.

A compiler may transform, fold or duplicate a logical tensor for each consumer. Aliasing may only be credited if the memory interface proves both consumers reference the same allocation and their lifetime constraints permit it. Tied embeddings and output head require particular care. A logical sharing relationship does not guarantee physical sharing if the chosen graph uses dissimilar layouts or quantization schemes. The honest initial estimator charges both until a layout-specific contract proves reuse.

## Live intervals and workspace peaks

A global sum of every activation gives an overly conservative estimate; summing only the final outputs is far worse. Annotate production and last consumption on a topological schedule. A buffer dies only when the last eligible asynchronous consumer has completed, not when a host function returns. Keep repeated static graph scopes in the conservative sum if they inhabit different resident memory areas. For a planned activation arena, a linear scan allocator can reuse a completed interval subject to alignment and placement-domain compatibility. Report maximum allocated extent as well as live bytes; fragmentation and alignment may leave gaps.

Consider three independent workspaces with lifetimes [0,4), [2,7), [7,9) and aligned sizes 48, 64, and 80 MiB. At time 2 the first and second overlap for 112 MiB, while the third can reuse space after 7 if completion is proved. Allocator extent need not equal 112 MiB because block ordering and alignment can create unusable holes. Explicitly simulate placement; never assume peak live bytes equal capacity required.

Weights generally persist through execution. Cache persists across decode tokens until session removal or model replacement. Prefill can use much larger temporary activation buffers than one-token decode. A conservative plan begins with persistent bytes + maximum simultaneous prefill/decode staged bytes + approved headroom. For unknown coexistence, charge both; do not speculate that the device runs them exclusively.

## A native compiler artifact contract

Each plan should carry a machine-readable resource envelope that is independently checkable from its source metadata. Define exact nonnegative integer byte fields with checked arithmetic; capacities must specify domain and units. Require the compiler to emit every allocation's intended lifetime, size and alignment. Missing values force an unknown result instead of a deceptively precise bound. A manifest can mark estimates as assumed, derived, vendor published, or measured. It should not classify a raw guess as a verified device requirement.

For per-layer weights, verify group boundaries, row stride and accumulation widths against the numerical plan before computing bytes. For KV, use the actual configured number of K/V heads, head dimension, dtype and full reserved logical context; compressed representations or sliding windows cannot receive credit unless supported and proved. For transport ownership, identify an explicit fence after which reuse is valid. A compile-only manifest is valuable even if there is no documented source-execution transport yet.

The [Aesir source execution progress record](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/HAILO10H_SOURCE_EXECUTION_PROGRESS.md) tracks staged progression of native source execution. Its host-only gates are not device memory probes. The [PHASE_D gate](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/blob/60c0f8a24fab9b19002f7d0edddc997ff3728229/docs/smidr/PHASE_D_GATE.md) leaves transport unavailable; resource accounting can progress independently without attempting it.

## Acceptance fixtures

A test suite should include deliberately enormous dimensions to demonstrate overflow detection, negative and missing dimensions to demonstrate input rejection, shared versus unshared matrices, differing tensor strides, empty and fully populated sequence state, and a pair of live schedules whose logical tensor sums match but whose peaks differ. Include failure injection in the compiler-side allocator model, verify that no allocation survives its failed transaction, and compare byte totals with manually calculated small fixtures.

Run all tests against pure host data structures; no NPU inference or PCIe diagnostics are required. If a plan exceeds a documented available range, reject it before device submission. If it fits only after unverifiable aliasing or an unspecified runtime reserve, classify the result as unproven. Later hardware validation needs a separately authorized stable execution route with real memory data. Until then the envelope is a mathematical contract, not a claim of physical allocation.

Aesir's goal is an ordinary-model native Mojo path. This work complements that goal by making memory uncertainty visible and preventing expensive futile compilations. It does not make DFC a permanent dependency, rely on CPU inference as a hidden fallback, or claim that a model is supported merely because its packed weights appear to fit.
