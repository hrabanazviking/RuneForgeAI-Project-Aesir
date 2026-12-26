# Task: Transferable Q8 KV cache, rotary and gfx1151 regression contract

**Date:** 2026-12-26 | **Author:** Véyrúnn Mímisdóttir | **Status:** proposed; no implementation or capability promotion  
**Owner:** Mimir Well storage, inference/attention, backend and evidence owners. Baseline main b5eb7d9b066667c8faf1383c490e45c4068bff09. This task document is admitted to the repository to specify the future work; code changes require separate authorization.

## Current truth and discovery

The Z13 report is [here](https://github.com/hrabanazviking/RuneForgeAI-ASUS-z13-Linux-Fixes/blob/885c880730ab1c386490286994230dc128605098/research/2026-12-26-local-ai-inference.md). Prior project conversations identify Q8 cache knowledge in Æsir. The current inspected sources establish useful transferable primitives, not an end-to-end Q8 KV path:

- [aesir_engine/core/compute.mojo](aesir_engine/core/compute.mojo) defines BlockQ8_0 and dequantize_q8_0 using explicit 34-byte stepping, binary16 scale, signed int8 values. These are quantized tensor primitives; do not infer attention capability from them.
- [aesir_engine/core/mimir_well.mojo](aesir_engine/core/mimir_well.mojo) KVCache owns two RuneTensor[f16] buffers with chronological layer/position rows; append and append_block store half; get_k_slice/get_v_slice return FP16 views. [Existing fixed-capacity task](TASK_kv_cache_fixed_capacity_contract.md) requires overflow fail-closed, no wrap or mutation on refusal.
- [armvegr/kv_cache.mojo](armvegr/kv_cache.mojo) is a different CPU FP16 cache and sliding-window/sink contract; [VulkanKvCache](aesir_engine/core/vulkan_kv_cache.mojo) uses explicit 4-byte device rows. They must not be reinterpreted as the same packed layout.
- Inspect current capability ledger and historical branches/evidence for any additional Q8 cache path before scheduling implementation. No direct Q8 KV implementation proven on any backend in this limited inspection; do not promote ledger status. Host test is separate from physical GPU evidence.

## Desired end state

One explicit storage contract per cache owner, packed binary16-scale/signed-int8 Q8_0 blocks with no implicit struct padding. Model/head widths, cache layout, dtype, rotary epoch, valid length, device and backend compatibility are checked and recorded. FP16 remains the default physical path until the relevant Q8 path is qualified. Transfer only independently specified layout and numerical contract to Ugla (no copied code across licensing boundaries without review).

For a divisible-by-32 head, Q8 payload is 34 bytes per 32 scalars vs 64 bytes FP16. The raw 46.875% reduction is not a measured whole-session result. Use checked integer multiply/add and aligned strides for capacity; K/V separately, per layer and head/row. Positive dimensions, block alignment, exact storage length, legal position and complete row pair must be validated before any writing. For current fixed layout, no wraparound or changed positions. Track valid chronological prefix, and commit only after all layers succeed. Preallocated arenas own memory; no dynamic allocation inside the inference hot path.

## Recommended code addition: independent executable packed-byte oracle

Add an independent Python stdlib test utility alongside existing test tooling, after implementation authorization. This code defines a *proposed* max-absolute symmetric quantization policy with nearest-even rounding and a rounded binary16 scale before integer division. Confirm the existing encoder policy against independent vectors; if different, specify a version or align rounding before compatibility is asserted. This is a test oracle, not a native inference implementation. Reject non-finite inputs and scale overflow; a nonzero scale too small to represent is rejected instead of silently representing a whole nonzero block as zero. Explicit little endian; no native ABI dependency.

~~~python
import math
import struct

BLOCK = struct.Struct("<e32b")

def encode_q8_0(values: list[float]) -> bytes:
    if not values or len(values) % 32:
        raise ValueError("nonempty block-aligned row required")
    out = bytearray()
    for offset in range(0, len(values), 32):
        x = values[offset:offset + 32]
        if not all(math.isfinite(v) for v in x):
            raise ValueError("nonfinite input")
        peak = max(abs(v) for v in x)
        if peak == 0:
            out.extend(BLOCK.pack(0.0, *([0] * 32)))
            continue
        try:
            d = struct.unpack("<e", struct.pack("<e", peak / 127))[0]
        except OverflowError as exc:
            raise ValueError("scale overflow") from exc
        if d == 0 or not math.isfinite(d):
            raise ValueError("unrepresentable scale")
        q = [max(-127, min(127, round(v / d))) for v in x]
        out.extend(BLOCK.pack(d, *q))
    return bytes(out)

def decode_q8_0(payload: bytes, width: int) -> list[float]:
    if width <= 0 or width % 32 or len(payload) != width // 32 * BLOCK.size:
        raise ValueError("wrong packed row extent")
    result: list[float] = []
    for d, *q in BLOCK.iter_unpack(payload):
        if not math.isfinite(d):
            raise ValueError("nonfinite scale")
        result.extend(d * n for n in q)
    return result

def rotate_pairs(row: list[float], delta: list[float]) -> list[float]:
    # Independent adjacent-pair oracle; adapt indexing to model's actual
    # interleaved or split-half layout before comparing native kernels.
    if len(row) != 2 * len(delta):
        raise ValueError("rotation shape")
    if not all(math.isfinite(x) for x in row + delta):
        raise ValueError("nonfinite rotation")
    result = []
    for i, angle in enumerate(delta):
        a, b = row[2 * i:2 * i + 2]
        c, s = math.cos(angle), math.sin(angle)
        result.extend((a*c-b*s, a*s+b*c))
    return result

if __name__ == "__main__":
    zero = encode_q8_0([0.0] * 32)
    assert len(zero) == 34 and decode_q8_0(zero, 32) == [0.0] * 32
    vec = [float(i - 16) for i in range(32)]
    packed = encode_q8_0(vec)
    restored = decode_q8_0(packed, 32)
    assert len(packed) == 34 and max(abs(a-b) for a, b in zip(vec, restored)) < 0.14
    assert len(encode_q8_0(vec * 2)) == 68
    assert rotate_pairs([1.0, 0.0], [0.0]) == [1.0, 0.0]
    for bad, width in [(packed[:-1], 32), (packed, 31), (packed, 64)]:
        try:
            decode_q8_0(bad, width)
        except ValueError:
            continue
        raise AssertionError("invalid packed payload accepted")
~~~

The decoder accepts signed int8 and signed finite scale because existing Q8 block decoding does; a stricter canonical encoder policy must be explicitly versioned, not imposed retrospectively. The oracle uses Python FP64 intermediates; compare against Mojo/GPU FP32/F16 with declared rounding tolerances. Test nonfinite/underflow and extreme FP16 reference values separately.

### Native Mojo additions to implement

- Add a distinct packed KV storage type inside Mimir Well; sized byte storage from an owning preallocated arena, not a RuneTensor[f16] alias. Introduce a checked packed row offset routine, typed dtype, row geometry, valid prefix and rotary epoch. Existing KVCache stays unchanged for FP16 until generalized ownership is proved. Use compute.mojo's byte-stride dequant path only after checking buffer lifetime, exact extent and shape; never assume SIMD struct layout.
- Add a native quantize-row routine using the chosen exact rounding rule and explicitly storing scale at byte 0 and signed bytes at 2..33. Encode validated K/V staged in bounded owned scratch, then copy both rows to checked destination; update committed length only after successful all-layer transaction. Add direct tile decode for CPU and separately HIP/Vulkan/CUDA attention; never allocate a full FP16 cache to disguise Q8. If a backend still uses get_k_slice/get_v_slice, keep Q8 unsupported on that path until replacement typed interface implemented.
- Add checked capacity and backend capability key: device target, backend build/hash, model architecture/head geometry, cache type and layout version, attention writer + scalar decode + causal prefill + rollback + rope epoch extension + persistence qualification. Missing evidence -> fail closed, or explicitly select FP16 before reservation. Never silently run CPU on a GPU label.
- Preserve legacy cache data, fixed capacity, ownership and existing error taxonomy. Keep CPU, HIP, Vulkan and CUDA results separate. On unsupported position extension, refuse before mutation; for YaRN rekey use a fresh packed region and bounded scratch, reserve peak old+new+scratch, dequant/rotate/requantize per block, verify and atomically publish new epoch; any failure leaves old region authoritative. If memory insufficient, refuse extension; no in-place rekey of shared K. Investigate storing immutable unrotated keys only if independently equivalent and justified under full attention cost.

## Regression and qualification matrix

- Numeric: zero, exact signed codes/scales, negative values, half rounding ties, tiny/nonfinite/overflow, multi-head adjacent block, negative scale decode, truncated/extra payload and corrupted nonfinite scale. Use independent bytes in fixture; native encode/decode tested independently (not a round trip alone).
- Cache: exact full capacity, out-of-range append/batch rejects before touching any byte, invalid layer/width and overflow, multi-layer chronology, K/V partial write failure, cancellation, repeated load/unload, cache clear and stale slot restore. Existing tests/test_kv_cache and test_mimir_well in aesir_engine/tests remain controls.
- Attention: reference causal mask, GQA, varying actual head count, logits/softmax finite, compare numerical quality against FP16. Prompt length just below/equal/above microbatch (older gfx1151 HIP precision issue is a regression lead, not proof Æsir has it). Match prompt and context, test 4K/16K/32K/64K under conservative budgets, then approved extended context. Multiple rotary scaling transitions, split-half and adjacent formula fixtures as appropriate; compare repeated conversion drift and refusal before mutation.
- Physical: separate CPU suite, native pinned Mojo build, real HIP/Vulkan/CUDA accepted only on relevant hardware; record exact hardware/kernel/runtime/compiler/model digest, quant format/context, prefill tok/s, decode tok/s, TTFT, peak allocated and measured system memory, error, cancellation and rollback. No live stress to driver cliff. Do not extrapolate to untested hardware. Preserve baseline logs; evidence owner must approve numerical thresholds before results.
- Repository consistency, fixture-policy, documentation checks, TODO reference census and exact commit CI. Use capability ledger only after actual owner evidence; a skipped/missing hardware run is not a pass.

## Delivery sequence

1. Contract-only review and source/provenance census for historical Q8 paths and independent quantizer.
2. Packed CPU owner and exact checked geometry; reference vectors; fixed chronological mutation contract.
3. CPU attention typed read; explicit backend refusal for unsupported mode. Then each device backend separately, direct tile qualification and microbatch regression.
4. Rotary transition/rollback + persistence identity and memory accounting, then evidence export (format, precision, layout, placement, versions) for Ugla and MimirAlloc.
5. Release gate: matched physical and quality evidence with rollback plan. Only now amend applicable capabilities, task/roadmap/docs/devlog in owner-approved scope.

This is the requested future-work data document. No repository source edits, native Mojo compilation, capability changes or hardware qualification were performed in this turn.

**Documentation-stage smoke test:** the fenced Python 3.12 oracle and its self-checks ran successfully (zero block, signed values, packed length, rotation identity and malformed payload). Native Mojo and real-device paths remain untested.
