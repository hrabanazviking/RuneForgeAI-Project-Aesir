"""Native CUDA kernels for dense Gemma 4. See THIRD_PARTY_NOTICES.md.

Pointers are borrowed only by launches on the owning session's ordered stream.
All offsets and extents must be validated by the loader/session before launch.
"""
from std.memory import Pointer, bitcast
from max.gpu import global_idx
from max.gpu.primitives import warp
from std.math import sqrt, exp, log, cos, sin, isfinite
from core.packed_quantization import Bytes, packed_value
@always_inline
def fast_fast_tanh(x: Float32) -> Float32:
    # Exp-based tanh: std tanh lowers to tanh.approx.f32 (PTX ISA 7.0+),
    # which the sm_75 target's PTX .version 6.3 header makes un-JIT-able
    # (CUDA_ERROR_INVALID_PTX). Clamp keeps exp() finite; tanh(15) is 1.0
    # to float32 precision, so saturation matches the hardware approx.
    var clamped = x
    if clamped > 15.0:
        clamped = 15.0
    elif clamped < -15.0:
        clamped = -15.0
    var e = exp(2.0 * clamped)
    return (e - 1.0) / (e + 1.0)


comptime Floats = Pointer[Float32, MutUntrackedOrigin]
comptime Integers = Pointer[Int32, MutUntrackedOrigin]


def embedding_kernel(w: Bytes, a: Floats, base_arg: Int64, kind_arg: Int64, width_arg: Int64, token_arg: Int64, dst_arg: Int64, scale: Float32):
    var base = Int(base_arg)
    var kind = Int(kind_arg)
    var width = Int(width_arg)
    var token = Int(token_arg)
    var dst = Int(dst_arg)
    var i = Int(global_idx.x)
    if i < width:
        a.unsafe_store(dst + i, packed_value(w, base, kind, token * width + i) * scale)


def matvec_kernel(w: Bytes, a: Floats, base_arg: Int64, kind_arg: Int64, columns_arg: Int64, rows_arg: Int64, src_arg: Int64, dst_arg: Int64):
    var base = Int(base_arg)
    var kind = Int(kind_arg)
    var columns = Int(columns_arg)
    var rows = Int(rows_arg)
    var src = Int(src_arg)
    var dst = Int(dst_arg)
    var row = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    if row < rows:
        var total: Float32 = 0
        for col in range(lane, columns, 32):
            total += packed_value(w, base, kind, row * columns + col) * a.unsafe_load(src + col)
        total = warp.sum(total)
        if lane == 0:
            a.unsafe_store(dst + row, total)


def packed_matvec_kernel[kind: Int](w: Bytes, a: Floats, base_arg: Int64,
        columns_arg: Int64, rows_arg: Int64, src_arg: Int64, dst_arg: Int64):
    """Specialize validated Q4_K/Q6_K reads, preserving the reduction order."""
    comptime assert kind == 12 or kind == 14
    var row = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    if row < Int(rows_arg):
        var total: Float32 = 0
        for col in range(lane, Int(columns_arg), 32):
            total += packed_value(w, Int(base_arg), kind,
                row * Int(columns_arg) + col) * a.unsafe_load(Int(src_arg) + col)
        total = warp.sum(total)
        if lane == 0:
            a.unsafe_store(Int(dst_arg) + row, total)


def norm_kernel(w: Bytes, a: Floats, weight_arg: Int64, src_arg: Int64, dst_arg: Int64, width_arg: Int64, groups_arg: Int64, epsilon: Float32, scale: Float32):
    var weight = Int(weight_arg)
    var src = Int(src_arg)
    var dst = Int(dst_arg)
    var width = Int(width_arg)
    var groups = Int(groups_arg)
    var group = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    if group < groups:
        var total: Float32 = 0
        for j in range(lane, width, 32):
            var value = a.unsafe_load(src + group * width + j) * scale
            total += value * value
        var inv = 1.0 / sqrt(warp.sum(total) / Float32(width) + epsilon)
        for j in range(lane, width, 32):
            var v = a.unsafe_load(src + group * width + j) * scale * inv
            if weight >= 0:
                v *= packed_value(w, weight, 0, j)
            a.unsafe_store(dst + group * width + j, v)


@always_inline
def fast_tanh(x: Float32) -> Float32:
    return fast_fast_tanh(x)

def element_kernel(w: Bytes, a: Floats, op_arg: Int64, src_arg: Int64, second_arg: Int64, dst_arg: Int64, count_arg: Int64, scale: Float32):
    var op = Int(op_arg)
    var src = Int(src_arg)
    var second = Int(second_arg)
    var dst = Int(dst_arg)
    var count = Int(count_arg)
    var i = Int(global_idx.x)
    if i < count:
        var value = a.unsafe_load(src + i)
        if op == 0:
            value *= scale
        elif op == 1:
            value = (value + a.unsafe_load(second + i)) * scale
        elif op == 2:
            value = 0.5 * value * (1.0 + fast_tanh(0.7978845608028654 * value * (1.0 + 0.044715 * value * value))) * a.unsafe_load(second + i)
        elif op == 3:
            value *= packed_value(w, second, 0, 0)
        elif op == 4:
            value = scale * fast_tanh(value / scale)
        else:
            # Hardening L2: unknown op poisons instead of identity-copy.
            value = bitcast[DType.float32](UInt32(0x7fc00000))
        a.unsafe_store(dst + i, value)


def rope_kernel(w: Bytes, a: Floats, src_arg: Int64, width_arg: Int64, heads_arg: Int64, position_arg: Int64, freq_base: Float32, factors_arg: Int64):
    var src = Int(src_arg)
    var width = Int(width_arg)
    var heads = Int(heads_arg)
    var position = Int(position_arg)
    var factors = Int(factors_arg)
    var i = Int(global_idx.x)
    if i < heads * width // 2:
        var head = i // (width // 2)
        var j = i % (width // 2)
        var theta = Float32(position) * exp(-log(freq_base) * Float32(2 * j) / Float32(width))
        if factors >= 0:
            theta /= packed_value(w, factors, 0, j)
        var first = src + head * width + j
        var second = first + width // 2
        var x = a.unsafe_load(first)
        var y = a.unsafe_load(second)
        a.unsafe_store(first, x * cos(theta) - y * sin(theta))
        a.unsafe_store(second, x * sin(theta) + y * cos(theta))


def cache_kernel(a: Floats, kv: Floats, key_arg: Int64, value_arg: Int64, offset_arg: Int64, capacity_arg: Int64, width_arg: Int64, position_arg: Int64):
    var key = Int(key_arg)
    var value = Int(value_arg)
    var offset = Int(offset_arg)
    var capacity = Int(capacity_arg)
    var width = Int(width_arg)
    var position = Int(position_arg)
    var i = Int(global_idx.x)
    if i < width:
        var slot = position % capacity
        kv.unsafe_store(offset + slot * width + i, a.unsafe_load(key + i))
        kv.unsafe_store(offset + capacity * width + slot * width + i, a.unsafe_load(value + i))


def dbg_copy_kernel(a: Floats, dst: Floats, src_off_arg: Int64, dst_off_arg: Int64, n_arg: Int64):
    var i = Int(global_idx.x)
    if i < Int(n_arg):
        dst.unsafe_store(Int(dst_off_arg) + i, a.unsafe_load(Int(src_off_arg) + i))


def kv_view_build_kernel(src: Floats, dst: Floats, src_base_arg: Int64, dst_base_arg: Int64, width_arg: Int64, origin_arg: Int64, slots_arg: Int64, capacity_arg: Int64):
    """Build the verify tile's private KV view from the live ring:
    view slot j takes ring slot (origin + j) % capacity, so the
    window of every tile position is one contiguous view range in
    serial position order, immune to the tile's own later writes."""
    var width = Int(width_arg)
    var capacity = Int(capacity_arg)
    var i = Int(global_idx.x)
    if i < width:
        for j in range(Int(slots_arg)):
            var slot = (Int(origin_arg) + j) % capacity
            dst.unsafe_store(Int(dst_base_arg) + j * width + i, src.unsafe_load(Int(src_base_arg) + slot * width + i))


def kv_scatter_commit_kernel(src: Floats, dst: Floats, src_base_arg: Int64, dst_base_arg: Int64, width_arg: Int64, start_arg: Int64, n_arg: Int64, capacity_arg: Int64):
    """Commit accepted tile appends into the ring: append slot s
    (linear) lands at ring slot (start + s) % capacity."""
    var width = Int(width_arg)
    var capacity = Int(capacity_arg)
    var i = Int(global_idx.x)
    if i < width:
        for s in range(Int(n_arg)):
            var slot = (Int(start_arg) + s) % capacity
            dst.unsafe_store(Int(dst_base_arg) + slot * width + i, src.unsafe_load(Int(src_base_arg) + s * width + i))


def kv_tile_slots_kernel(src: Floats, dst: Floats, src_base_arg: Int64, dst_base_arg: Int64, width_arg: Int64, capacity_arg: Int64, start_arg: Int64, dst_start_arg: Int64, n_arg: Int64, dst_stride_arg: Int64, swap_arg: Int64):
    """S-1 rollback support: copy the sliding-window KV slots a
    verify tile is about to overwrite (or, swap=1, restore them).
    The cache-style index is base + (pos % capacity) * width; the
    scratch-style index is base + (dst_start + s) * dst_stride.
    Only positions >= capacity hold live window data worth saving;
    shallower slots are rewritten before any read."""
    var width = Int(width_arg)
    var capacity = Int(capacity_arg)
    var i = Int(global_idx.x)
    if i < width:
        for s in range(Int(n_arg)):
            var pos = Int(start_arg) + s
            if pos >= capacity:
                var slot = pos % capacity
                var cache_idx = Int(src_base_arg) + slot * width + i if Int(swap_arg) == 0 else Int(dst_base_arg) + slot * width + i
                var scratch_idx = Int(dst_base_arg) + (Int(dst_start_arg) + s) * Int(dst_stride_arg) + i if Int(swap_arg) == 0 else Int(src_base_arg) + (Int(dst_start_arg) + s) * Int(dst_stride_arg) + i
                if Int(swap_arg) == 0:
                    dst.unsafe_store(scratch_idx, src.unsafe_load(cache_idx))
                else:
                    dst.unsafe_store(cache_idx, src.unsafe_load(scratch_idx))


def scores_kernel(a: Floats, kv: Floats, query_arg: Int64, scores_arg: Int64,
                  offset_arg: Int64, capacity_arg: Int64, width_arg: Int64,
                  query_heads_arg: Int64, kv_heads_arg: Int64,
                  start_arg: Int64, count_arg: Int64):
    var query = Int(query_arg)
    var scores = Int(scores_arg)
    var offset = Int(offset_arg)
    var capacity = Int(capacity_arg)
    var width = Int(width_arg)
    var query_heads = Int(query_heads_arg)
    var kv_heads = Int(kv_heads_arg)
    var start = Int(start_arg)
    var count = Int(count_arg)
    var item = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    if item < query_heads * count:
        var head = item // count
        var kv_head = head * kv_heads // query_heads
        var t = item % count
        var slot = (start + t) % capacity
        var total: Float32 = 0
        for j in range(lane, width, 32):
            total += a.unsafe_load(query + head * width + j) * kv.unsafe_load(offset + slot * kv_heads * width + kv_head * width + j)
        total = warp.sum(total)
        if lane == 0:
            a.unsafe_store(scores + item, total)


def softmax_kernel(a: Floats, scores_arg: Int64, count_arg: Int64,
                   query_heads_arg: Int64):
    var scores = Int(scores_arg)
    var count = Int(count_arg)
    var query_heads = Int(query_heads_arg)
    var head = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    if head < query_heads:
        var maximum: Float32 = -3.4028235e38
        for t in range(lane, count, 32):
            maximum = max(maximum, a.unsafe_load(scores + head * count + t))
        maximum = warp.max(maximum)
        var total: Float32 = 0
        for t in range(lane, count, 32):
            total += exp(a.unsafe_load(scores + head * count + t) - maximum)
        total = warp.sum(total)
        for t in range(lane, count, 32):
            var index = scores + head * count + t
            a.unsafe_store(index, exp(a.unsafe_load(index) - maximum) / total)


def attention_kernel(a: Floats, kv: Floats, scores_arg: Int64, dst_arg: Int64,
                     offset_arg: Int64, capacity_arg: Int64, width_arg: Int64,
                     query_heads_arg: Int64, kv_heads_arg: Int64,
                     start_arg: Int64, count_arg: Int64):
    var scores = Int(scores_arg)
    var dst = Int(dst_arg)
    var offset = Int(offset_arg)
    var capacity = Int(capacity_arg)
    var width = Int(width_arg)
    var query_heads = Int(query_heads_arg)
    var kv_heads = Int(kv_heads_arg)
    var start = Int(start_arg)
    var count = Int(count_arg)
    var i = Int(global_idx.x)
    if i < query_heads * width:
        var head = i // width
        var kv_head = head * kv_heads // query_heads
        var j = i % width
        var total: Float32 = 0
        var base = offset + capacity * kv_heads * width + kv_head * width + j
        for t in range(count):
            var slot = (start + t) % capacity
            total += a.unsafe_load(scores + head * count + t) * kv.unsafe_load(base + slot * kv_heads * width)
        a.unsafe_store(dst + i, total)


def argmax_kernel(a: Floats, output: Integers, logits_arg: Int64, count_arg: Int64):
    """Select lowest ID among equal finite maxima; any nonfinite logit rejects."""
    var logits = Int(logits_arg)
    var count = Int(count_arg)
    var lane = Int(global_idx.x)
    var best = -bitcast[DType.float32](UInt32(0x7f800000))
    var best_id = Int32(2147483647)
    var bad = Int32(0)
    for i in range(lane, count, 32):
        var value = a.unsafe_load(logits + i)
        if not isfinite(value):
            bad = 1
        if value > best:
            best = value
            best_id = Int32(i)
    var winner = warp.max(best)
    var selected = warp.min(best_id if best == winner else Int32(2147483647))
    bad = warp.max(bad)
    if lane == 0:
        output.unsafe_store(0, selected if bad == 0 else Int32(-1))


def attention_split_kernel(a: Floats, kv: Floats, scores_arg: Int64, partials_arg: Int64,
                     offset_arg: Int64, capacity_arg: Int64, width_arg: Int64,
                     query_heads_arg: Int64, kv_heads_arg: Int64,
                     start_arg: Int64, count_arg: Int64, splits_arg: Int64):
    # S8 split-K decode attention (flash-decoding partial stage): one thread
    # per (head, split, dim); each thread accumulates the softmax-weighted V
    # sum over only its split's slice of the depth range and writes a partial
    # to a.partials. The serial attention_kernel accumulates the same terms
    # in depth order in ONE thread per (head, dim); here the depth range is
    # partitioned so depth parallelism scales with the split count. The FP
    # summation order differs from serial (split-major in the merge), so
    # results agree to float tolerance, not bit-exactly.
    var scores = Int(scores_arg)
    var partials = Int(partials_arg)
    var offset = Int(offset_arg)
    var capacity = Int(capacity_arg)
    var width = Int(width_arg)
    var query_heads = Int(query_heads_arg)
    var kv_heads = Int(kv_heads_arg)
    var start = Int(start_arg)
    var count = Int(count_arg)
    var splits = Int(splits_arg)
    var i = Int(global_idx.x)
    if i < query_heads * splits * width:
        var j = i % width
        var item = i // width
        var split = item % splits
        var head = item // splits
        var kv_head = head * kv_heads // query_heads
        var chunk = (count + splits - 1) // splits
        var t_begin = split * chunk
        var t_end = min(count, t_begin + chunk)
        var total: Float32 = 0
        var base = offset + capacity * kv_heads * width + kv_head * width + j
        for t in range(t_begin, t_end):
            var slot = (start + t) % capacity
            total += a.unsafe_load(scores + head * count + t) * kv.unsafe_load(base + slot * kv_heads * width)
        a.unsafe_store(partials + item * width + j, total)


def attention_merge_kernel(a: Floats, partials_arg: Int64, dst_arg: Int64,
                     width_arg: Int64, query_heads_arg: Int64, splits_arg: Int64):
    # S8 split-K merge: one thread per (head, dim) sums the split partials
    # in split order (deterministic) into the attention output.
    var partials = Int(partials_arg)
    var dst = Int(dst_arg)
    var width = Int(width_arg)
    var query_heads = Int(query_heads_arg)
    var splits = Int(splits_arg)
    var i = Int(global_idx.x)
    if i < query_heads * width:
        var head = i // width
        var j = i % width
        var total: Float32 = 0
        for s in range(splits):
            total += a.unsafe_load(partials + (head * splits + s) * width + j)
        a.unsafe_store(dst + i, total)


def span_copy_kernel(a: Floats, span: Floats, row_arg: Int64, width_arg: Int64, dst_arg: Int64):
    # Convergence slice: write one armed soft-token row over the
    # activation arena at dst. forward() enqueues this immediately
    # after the token embedding when the position falls inside an
    # armed image span, so the encoder's projected row replaces the
    # marker token's embedding row; everything downstream is untouched.
    var row = Int(row_arg)
    var width = Int(width_arg)
    var dst = Int(dst_arg)
    var i = Int(global_idx.x)
    if i < width:
        a.unsafe_store(dst + i, span.unsafe_load(row * width + i))
