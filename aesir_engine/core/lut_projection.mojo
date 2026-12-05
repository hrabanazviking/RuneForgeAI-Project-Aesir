"""LUT dequantisation matvec for K-quant tensors (L-1 slice, Aesir
Speed Commission).

Design (from FAST_RUNNERS_TRANSFER candidate 1, FLUTE/Marlin line):
replace the per-element affine reconstruction of a K-quant sub-block
with a table lookup. A Q4_K sub-block (32 elements, one (scale, min)
pair) has only 16 possible dequantised values,
    v(q) = d * (scale * q) - dmin * min,   q in 0..15,
fully determined by the sub-block header. This kernel materialises
those 16 values once per sub-block across the warp (lanes 0..15 each
compute exactly one entry, using the IDENTICAL FP32 expression, in
the identical order, as core.packed_quantization.packed_block_group)
and every lane then fetches its entry with a warp shuffle indexed by
its own nibble. No table is stored in a stack/InlineArray (the IQ
InlineArray liveness hazard): the table lives in warp registers for
the duration of one sub-block, and the persistent load-time form
(the heap-allocated global LUT, lut_block_matvec_kernel_heap) is
benched beside it in bench/lut_dequant.

Bit-exactness: the entry expression is textually and operationally
the packed_block_group Q4_K expression with q replaced by the lane
index; the shuffle is a pure data movement; the accumulation order
(blocks ascending, groups comptime-ascending, warp.sum last) is the
FP kernel's order. The standalone bench must show max err 0.0
against the FP kernel before any routing admits this kernel.

Q6_K: the FP expression is (d * scale) * (code - 32) -- the first
product does not involve the code, so the bit-exact load-time form
is a per-segment coefficient A = d * scale (16 FP32 values per
256-block, heap-allocated at load by lut_build_q6k_coef_kernel);
the decode kernel then computes A * (code - 32), the identical
second product. A 64-entry-per-segment LUT would stream 16x the
tensor's bytes for the same values; the coefficient is the LUT's
degenerate exact form for this kind (named row L1-Q6K-COEF).
"""
from std.memory import Pointer, bitcast
from std.gpu import global_idx
from std.gpu.primitives import warp
from std.sys import inlined_assembly
from core.packed_quantization import Bytes, packed_block_group

comptime LutFloats = Pointer[Float32, MutUntrackedOrigin]


@always_inline
def lut_shfl_f32(value: Float32, idx: Int32) -> Float32:
    var bits = bitcast[DType.int32](value)
    var out = inlined_assembly[
        "shfl.sync.idx.b32 $0, $1, $2, 31, 0xffffffff;", Int32,
        constraints="=r,r,r",
    ](bits, idx)
    return bitcast[DType.float32](out)


@always_inline
@always_inline
def q4k_scale_min(w: Bytes, p: Int, group: Int) -> Tuple[Int32, Int32]:
    # Identical unpack to packed_block_group kind 12 (group is a
    # runtime value here; the caller passes comptime groups via the
    # unrolled loop in the kernels below, this helper is only used
    # with literal group indices in the heap-LUT builder).
    var scale: Int32
    var minimum: Int32
    if group < 4:
        scale = Int32(w.unsafe_load(p + 4 + group)) & 63
        minimum = Int32(w.unsafe_load(p + 8 + group)) & 63
    else:
        scale = (Int32(w.unsafe_load(p + 8 + group)) & 15) | ((Int32(w.unsafe_load(p + group)) >> 6) << 4)
        minimum = (Int32(w.unsafe_load(p + 8 + group)) >> 4) | ((Int32(w.unsafe_load(p + 4 + group)) >> 6) << 4)
    return (scale, minimum)


def lut_block_matvec_kernel(
    w: Bytes, a: LutFloats, base_arg: Int64, columns_arg: Int64,
    rows_arg: Int64, src_arg: Int64, dst_arg: Int64
):
    """Q4_K decode matvec, warp-shuffle LUT dequant. Bit-exact vs
    block_matvec_kernel[12] by construction (see module doc)."""
    var row = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    var columns = Int(columns_arg)
    if columns % 256 != 0:
        if row < Int(rows_arg) and lane == 0:
            a.unsafe_store(Int(dst_arg) + row, bitcast[DType.float32](UInt32(0x7fc00000)))
        return
    if row < Int(rows_arg):
        var total: Float32 = 0
        var first = Int(base_arg) + row * (columns // 256) * 144
        for block in range(columns // 256):
            var p = first + block * 144
            var d = w.unsafe_offset(p).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
            var dmin = w.unsafe_offset(p + 2).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
            comptime for group in range(8):
                var scale: Int32
                var minimum: Int32
                comptime if group < 4:
                    scale = Int32(w.unsafe_load(p + 4 + group)) & 63
                    minimum = Int32(w.unsafe_load(p + 8 + group)) & 63
                else:
                    scale = (Int32(w.unsafe_load(p + 8 + group)) & 15) | ((Int32(w.unsafe_load(p + group)) >> 6) << 4)
                    minimum = (Int32(w.unsafe_load(p + 8 + group)) >> 4) | ((Int32(w.unsafe_load(p + 4 + group)) >> 6) << 4)
                var q = (Int32(w.unsafe_load(p + 16 + group // 2 * 32 + lane)) >> Int32(4 * (group % 2))) & 15
                var entry: Float32 = 0
                if lane < 16:
                    entry = d * Float32(scale * Int32(lane)) - dmin * Float32(minimum)
                var value = lut_shfl_f32(entry, q)
                total += value * a.unsafe_load(Int(src_arg) + block * 256 + group * 32 + lane)
        total = warp.sum(total)
        if lane == 0:
            a.unsafe_store(Int(dst_arg) + row, total)


def lut_block_matvec_kernel_heap(
    w: Bytes, a: LutFloats, lut: LutFloats, base_arg: Int64,
    columns_arg: Int64, rows_arg: Int64, src_arg: Int64, dst_arg: Int64
):
    """Q4_K decode matvec reading a heap-allocated global LUT built
    once at load (lut_build_q4k_kernel): lut index =
    ((row * nblocks + block) * 8 + group) * 16 + q, FP32 entries.
    Benched beside the shuffle form; the traffic cost is measured,
    not assumed."""
    var row = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    var columns = Int(columns_arg)
    if columns % 256 != 0:
        if row < Int(rows_arg) and lane == 0:
            a.unsafe_store(Int(dst_arg) + row, bitcast[DType.float32](UInt32(0x7fc00000)))
        return
    if row < Int(rows_arg):
        var total: Float32 = 0
        var nblocks = columns // 256
        var first = Int(base_arg) + row * nblocks * 144
        for block in range(nblocks):
            var p = first + block * 144
            var lbase = ((row * nblocks + block) * 8) * 16
            comptime for group in range(8):
                var q = (Int32(w.unsafe_load(p + 16 + group // 2 * 32 + lane)) >> Int32(4 * (group % 2))) & 15
                var value = lut.unsafe_load(lbase + group * 16 + Int(q))
                total += value * a.unsafe_load(Int(src_arg) + block * 256 + group * 32 + lane)
        total = warp.sum(total)
        if lane == 0:
            a.unsafe_store(Int(dst_arg) + row, total)


def lut_build_q4k_kernel(
    w: Bytes, lut: LutFloats, base_arg: Int64, columns_arg: Int64,
    rows_arg: Int64
):
    """Load-time repack: one thread per (row, block) writes the
    8 x 16 FP32 LUT entries for that block's sub-blocks into the
    heap LUT buffer, using the identical FP32 expression as
    packed_block_group. (One thread per (row, block, group)
    faulted on this stack at >= 49k threads; this form mirrors the
    proven Q6_K coefficient builder's launch shape.)"""
    var idx = Int(global_idx.x)
    var nblocks = Int(columns_arg) // 256
    if idx < Int(rows_arg) * nblocks:
        var block = idx % nblocks
        var row = idx // nblocks
        var p = Int(base_arg) + (row * nblocks + block) * 144
        var d = w.unsafe_offset(p).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
        var dmin = w.unsafe_offset(p + 2).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
        var out = idx * 128
        for group in range(8):
            var scale: Int32
            var minimum: Int32
            if group < 4:
                scale = Int32(w.unsafe_load(p + 4 + group)) & 63
                minimum = Int32(w.unsafe_load(p + 8 + group)) & 63
            else:
                scale = (Int32(w.unsafe_load(p + 8 + group)) & 15) | ((Int32(w.unsafe_load(p + group)) >> 6) << 4)
                minimum = (Int32(w.unsafe_load(p + 8 + group)) >> 4) | ((Int32(w.unsafe_load(p + 4 + group)) >> 6) << 4)
            for q in range(16):
                lut.unsafe_store(out + group * 16 + q, d * Float32(scale * Int32(q)) - dmin * Float32(minimum))


def lut_build_q6k_coef_kernel(
    w: Bytes, coef: LutFloats, base_arg: Int64, columns_arg: Int64,
    rows_arg: Int64
):
    """Load-time repack for Q6_K: one thread per (row, block) writes
    the 16 FP32 segment coefficients A = d * scale into the heap
    coefficient buffer (index ((row*nblocks+block)*16 + segment)).
    A is the FP kernel's own first product, computed once."""
    var idx = Int(global_idx.x)
    var nblocks = Int(columns_arg) // 256
    if idx < Int(rows_arg) * nblocks:
        var block = idx % nblocks
        var row = idx // nblocks
        var p = Int(base_arg) + (row * nblocks + block) * 210
        var d = w.unsafe_offset(p + 208).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
        var out = idx * 16
        for s in range(16):
            var scale = w.unsafe_offset(p + 192).unsafe_bitcast[Int8]().unsafe_load(s)
            coef.unsafe_store(out + s, d * Float32(scale))


def lut_q6k_block_matvec_kernel(
    w: Bytes, a: LutFloats, coef: LutFloats, base_arg: Int64,
    columns_arg: Int64, rows_arg: Int64, src_arg: Int64, dst_arg: Int64
):
    """Q6_K decode matvec via load-time segment coefficients:
    value = A[segment] * (code - 32) -- the FP kernel's second
    product, bit-exact. Code extraction identical to
    packed_block_group kind 14."""
    var row = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    var columns = Int(columns_arg)
    if columns % 256 != 0:
        if row < Int(rows_arg) and lane == 0:
            a.unsafe_store(Int(dst_arg) + row, bitcast[DType.float32](UInt32(0x7fc00000)))
        return
    if row < Int(rows_arg):
        var total: Float32 = 0
        var nblocks = columns // 256
        var first = Int(base_arg) + row * nblocks * 210
        for block in range(nblocks):
            var p = first + block * 210
            var cbase = (row * nblocks + block) * 16
            comptime for group in range(8):
                comptime half = group // 4
                comptime within = group % 4
                var low = Int32(w.unsafe_load(p + half * 64 + within % 2 * 32 + lane))
                low = (low >> Int32(4 * (within // 2))) & 15
                var high = (Int32(w.unsafe_load(p + 128 + half * 32 + lane)) >> Int32(2 * within)) & 3
                var seg = half * 8 + within * 2 + lane // 16
                var value = coef.unsafe_load(cbase + seg) * Float32((low | (high << 4)) - 32)
                total += value * a.unsafe_load(Int(src_arg) + block * 256 + group * 32 + lane)
        total = warp.sum(total)
        if lane == 0:
            a.unsafe_store(Int(dst_arg) + row, total)
