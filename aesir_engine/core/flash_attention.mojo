"""F-1 flash-decoding kernels (Aesir Speed Commission).

Additional kernels beside the S8 path (core/gemma4_kernels.mojo is
byte-untouched): the S8 sequence scores_kernel -> softmax_kernel ->
attention_split_kernel -> attention_merge_kernel materialises the
full scores row per head and makes three passes over it. Here each
warp owns one (query head, KV split) pair and runs the whole
attention for its split in one pass: per position it computes the
Q.K score with a warp reduction (warp.sum, the __shfl_xor_sync
butterfly in this stack's primitives), folds it into online-softmax
statistics (running max m, running sum l) and accumulates the
unnormalised V-weighted sum in registers (one lane-strided dim
slice per lane, comptime-unrolled so the accumulator stays in
registers at width 256 and 512). Partial (acc, m, l) triples are
merged by flash_combine_kernel with the exact rescaling algebra
out = sum_s acc_s * exp(m_s - m) / sum_s l_s * exp(m_s - m).

Numerics: online softmax is algebraically the same softmax as the
serial path, but summation ORDER differs (split-major, exp-rescaled)
-- results agree to float tolerance (the S8 precedent class), NOT
bit-exactly. The gate for this path is the fidelity gate, stated
honestly in the slice record.

GQA: the E2B has 1 KV head for 8 query heads; each (head, split)
warp reads its kv_head's K/V rows -- the shared rows are read by
the whole group from cache, the grouped-read structure the GQA
successor called for, expressed warp-per-head on this stack.
"""
from std.memory import Pointer
from std.gpu import global_idx
from std.gpu.primitives import warp
from std.math import exp

comptime FlashFloats = Pointer[Float32, MutUntrackedOrigin]


def flash_attention_kernel[width: Int](a: FlashFloats, kv: FlashFloats,
        query_arg: Int64, meta_arg: Int64, partials_arg: Int64,
        offset_arg: Int64, capacity_arg: Int64,
        query_heads_arg: Int64, kv_heads_arg: Int64,
        start_arg: Int64, count_arg: Int64, splits_arg: Int64):
    comptime assert width == 256 or width == 512
    var query = Int(query_arg); var meta = Int(meta_arg); var partials = Int(partials_arg)
    var offset = Int(offset_arg); var capacity = Int(capacity_arg)
    var query_heads = Int(query_heads_arg); var kv_heads = Int(kv_heads_arg)
    var start = Int(start_arg); var count = Int(count_arg); var splits = Int(splits_arg)
    var warp_id = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    if warp_id < query_heads * splits:
        var split = warp_id % splits
        var head = warp_id // splits
        var kv_head = head * kv_heads // query_heads
        var chunk = (count + splits - 1) // splits
        var t_begin = split * chunk
        var t_end = min(count, t_begin + chunk)
        var acc = InlineArray[Float32, width // 32](fill=Float32(0.0))
        var m: Float32 = -3.4028235e38
        var l: Float32 = 0.0
        var kbase = offset + kv_head * width
        var vbase = offset + capacity * kv_heads * width + kv_head * width
        for t in range(t_begin, t_end):
            var slot = (start + t) % capacity
            var s: Float32 = 0.0
            comptime for step in range(width // 32):
                var j = lane + 32 * step
                s += a.unsafe_load(query + head * width + j) * kv.unsafe_load(kbase + slot * kv_heads * width + j)
            var score = warp.sum(s)
            var m_new = max(m, score)
            var alpha = exp(m - m_new) if l > 0 else Float32(0.0)
            var wgt = exp(score - m_new)
            comptime for step in range(width // 32):
                var j = lane + 32 * step
                acc[step] = acc[step] * alpha + wgt * kv.unsafe_load(vbase + slot * kv_heads * width + j)
            l = l * alpha + wgt
            m = m_new
        comptime for step in range(width // 32):
            var j = lane + 32 * step
            a.unsafe_store(partials + (head * splits + split) * width + j, acc[step])
        if lane == 0:
            a.unsafe_store(meta + (head * splits + split) * 2, m if l > 0 else Float32(0.0))
            a.unsafe_store(meta + (head * splits + split) * 2 + 1, l)


def flash_combine_kernel(a: FlashFloats, meta_arg: Int64, partials_arg: Int64,
        dst_arg: Int64, width_arg: Int64, query_heads_arg: Int64, splits_arg: Int64):
    var meta = Int(meta_arg); var partials = Int(partials_arg); var dst = Int(dst_arg)
    var width = Int(width_arg); var query_heads = Int(query_heads_arg); var splits = Int(splits_arg)
    var i = Int(global_idx.x)
    if i < query_heads * width:
        var head = i // width
        var j = i % width
        var m: Float32 = -3.4028235e38
        for s in range(splits):
            m = max(m, a.unsafe_load(meta + (head * splits + s) * 2))
        var total: Float32 = 0.0
        var denom: Float32 = 0.0
        for s in range(splits):
            var ms = a.unsafe_load(meta + (head * splits + s) * 2)
            var ls = a.unsafe_load(meta + (head * splits + s) * 2 + 1)
            if ls > 0:
                var wgt = exp(ms - m)
                total += wgt * a.unsafe_load(partials + (head * splits + s) * width + j)
                denom += wgt * ls
        a.unsafe_store(dst + i, total / denom if denom > 0 else Float32(0.0))


def flash_split_count(width: Int, count: Int) -> Int:
    """Measured occupancy split table (bench/flash_decoding/RESULTS.md).
    Width 512: 64 splits win at count 512 and at 4096; 96/128 regress
    in the combine. Width 256: 32 wins at 4096, and the local route
    does not use this table (it takes the S8 sequence at 32 splits)."""
    if width == 512:
        if count <= 128:
            return 16
        if count <= 256:
            return 32
        return 64
    if count <= 128:
        return 8
    if count <= 256:
        return 16
    return 32
