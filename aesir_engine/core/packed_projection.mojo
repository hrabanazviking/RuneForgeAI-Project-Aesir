"""Row-aligned native K-quant projections; formats belong to packed_quantization.

The caller admits byte spans and requires columns divisible by 256. Each warp
owns one output row. Lane/group accumulation follows the scalar reference, with
the same final warp reduction and no additional device workspace.
"""
from std.memory import Pointer, bitcast
from std.gpu import global_idx
from std.gpu.primitives import warp
from core.packed_quantization import Bytes, packed_block_group
from std.collections import InlineArray

comptime ProjectionFloats = Pointer[Float32, MutUntrackedOrigin]


def block_matvec_kernel[kind: Int](
    w: Bytes, a: ProjectionFloats, base_arg: Int64, columns_arg: Int64,
    rows_arg: Int64, src_arg: Int64, dst_arg: Int64
):
    comptime assert kind == 12 or kind == 13 or kind == 14
    comptime block_bytes = 144 if kind == 12 else (176 if kind == 13 else 210)
    var row = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    var columns = Int(columns_arg)
    if columns % 256 != 0:
        # Hardening L3: never silently truncate a non-%256 tail.
        if row < Int(rows_arg) and lane == 0:
            a.unsafe_store(Int(dst_arg) + row, bitcast[DType.float32](UInt32(0x7fc00000)))
        return
    if row < Int(rows_arg):
        var total: Float32 = 0
        var first = Int(base_arg) + row * (columns // 256) * block_bytes
        for block in range(columns // 256):
            var p = first + block * block_bytes
            var d = w.unsafe_offset(p + (208 if kind == 14 else 0)).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
            var dmin: Float32 = 0
            comptime if kind != 14:
                dmin = w.unsafe_offset(p + 2).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
            comptime for group in range(8):
                total += packed_block_group[kind, group](w, p, lane, d, dmin) * a.unsafe_load(
                    Int(src_arg) + block * 256 + group * 32 + lane)
        total = warp.sum(total)
        if lane == 0:
            a.unsafe_store(Int(dst_arg) + row, total)


def four_matvec_kernel[kind: Int, nt: Int = 4](
    w: Bytes, a: ProjectionFloats, base_arg: Int64, columns_arg: Int64,
    rows_arg: Int64, src_arg: Int64, dst_arg: Int64, stride_arg: Int64
):
    """Decode once for nt independent original-order row dot products."""
    comptime assert kind == 12 or kind == 13 or kind == 14
    comptime assert nt == 4 or nt == 8 or nt == 16
    comptime block_bytes = 144 if kind == 12 else (176 if kind == 13 else 210)
    var row = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    var columns = Int(columns_arg)
    if columns % 256 != 0:
        if row < Int(rows_arg) and lane == 0:
            comptime for token in range(nt):
                a.unsafe_store(Int(dst_arg) + token * Int(stride_arg) + row, bitcast[DType.float32](UInt32(0x7fc00000)))
        return
    if row < Int(rows_arg):
        var totals = InlineArray[Float32, nt](fill=0)
        var first = Int(base_arg) + row * (columns // 256) * block_bytes
        for block in range(columns // 256):
            var p = first + block * block_bytes
            var d = w.unsafe_offset(p + (208 if kind == 14 else 0)).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
            var dmin: Float32 = 0
            comptime if kind != 14:
                dmin = w.unsafe_offset(p + 2).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
            comptime for group in range(8):
                var value = packed_block_group[kind, group](w, p, lane, d, dmin)
                comptime for token in range(nt):
                    totals[token] += value * a.unsafe_load(Int(src_arg) + token * Int(stride_arg) + block * 256 + group * 32 + lane)
        comptime for token in range(nt):
            var total = warp.sum(totals[token])
            if lane == 0:
                a.unsafe_store(Int(dst_arg) + token * Int(stride_arg) + row, total)


def batch_head_kernel[kind: Int, nt: Int = 8](
    w: Bytes, srcp: ProjectionFloats, dstp: ProjectionFloats,
    base_arg: Int64, columns_arg: Int64, rows_arg: Int64,
    src_arg: Int64, dst_arg: Int64, src_stride_arg: Int64,
    dst_stride_arg: Int64
):
    """Tile lm_head: one dequant pass over the embedding weight,
    applied to nt hidden vectors whose slot stride differs from the
    logits-row stride. Per-token accumulation follows
    block_matvec_kernel exactly (blocks ascending, groups ascending,
    lane strides of 32, one warp.sum at the end), so each row is
    bit-identical to the serial lm_head matvec for that position."""
    comptime assert kind == 12 or kind == 13 or kind == 14
    comptime assert nt == 4 or nt == 8 or nt == 16
    comptime block_bytes = 144 if kind == 12 else (176 if kind == 13 else 210)
    var row = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    var columns = Int(columns_arg)
    if columns % 256 != 0:
        if row < Int(rows_arg) and lane == 0:
            comptime for token in range(nt):
                dstp.unsafe_store(Int(dst_arg) + token * Int(dst_stride_arg) + row, bitcast[DType.float32](UInt32(0x7fc00000)))
        return
    if row < Int(rows_arg):
        var totals = InlineArray[Float32, nt](fill=0)
        var first = Int(base_arg) + row * (columns // 256) * block_bytes
        for block in range(columns // 256):
            var p = first + block * block_bytes
            var d = w.unsafe_offset(p + (208 if kind == 14 else 0)).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
            var dmin: Float32 = 0
            comptime if kind != 14:
                dmin = w.unsafe_offset(p + 2).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
            comptime for group in range(8):
                var value = packed_block_group[kind, group](w, p, lane, d, dmin)
                comptime for token in range(nt):
                    totals[token] += value * srcp.unsafe_load(Int(src_arg) + token * Int(src_stride_arg) + block * 256 + group * 32 + lane)
        comptime for token in range(nt):
            var total = warp.sum(totals[token])
            if lane == 0:
                dstp.unsafe_store(Int(dst_arg) + token * Int(dst_stride_arg) + row, total)


def _sched_accum_block[kind: Int](
    w: Bytes, a: ProjectionFloats, first: Int, block: Int, lane: Int,
    src: Int, total: Float32
) -> Float32:
    """One 256-element block's contribution, accumulated into `total` in
    exactly block_matvec_kernel's order (groups comptime-ascending, one
    chain). A function boundary does not reassociate FP adds; the C-1
    census verifies bitwise identity per configuration regardless."""
    comptime block_bytes = 144 if kind == 12 else (176 if kind == 13 else 210)
    var p = first + block * block_bytes
    var d = w.unsafe_offset(p + (208 if kind == 14 else 0)).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
    var dmin: Float32 = 0
    comptime if kind != 14:
        dmin = w.unsafe_offset(p + 2).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
    var t = total
    comptime for group in range(8):
        t += packed_block_group[kind, group](w, p, lane, d, dmin) * a.unsafe_load(
            src + block * 256 + group * 32 + lane)
    return t


def block_matvec_kernel_sched[kind: Int, rpw: Int, unroll: Int](
    w: Bytes, a: ProjectionFloats, base_arg: Int64, columns_arg: Int64,
    rows_arg: Int64, src_arg: Int64, dst_arg: Int64
):
    """C-1 census schedule variant of block_matvec_kernel: one warp owns
    `rpw` consecutive rows and computes them sequentially; the block
    loop optionally unrolls by `unroll` while accumulating strictly in
    ascending block order into the same single chain, followed by the
    same warp.sum. Launch geometry (block_dim / grid) is the caller's.
    Schedule only: per-row arithmetic and its order are the shipped
    kernel's, so rpw=1/unroll=1 is bit-identical to block_matvec_kernel
    by construction, and every other (rpw, unroll) is held to the same
    bitwise test by the census before it may be dispatched."""
    comptime assert kind == 12 or kind == 13 or kind == 14
    comptime assert rpw == 1 or rpw == 2 or rpw == 4
    comptime assert unroll == 1 or unroll == 2
    comptime block_bytes = 144 if kind == 12 else (176 if kind == 13 else 210)
    var warp_id = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    var columns = Int(columns_arg)
    var rows = Int(rows_arg)
    var nblocks = columns // 256
    comptime for r in range(rpw):
        var row = warp_id * rpw + r
        if row < rows:
            var total: Float32 = 0
            var first = Int(base_arg) + row * nblocks * block_bytes
            comptime if unroll == 2:
                var block = 0
                while block + 2 <= nblocks:
                    total = _sched_accum_block[kind](w, a, first, block, lane, Int(src_arg), total)
                    total = _sched_accum_block[kind](w, a, first, block + 1, lane, Int(src_arg), total)
                    block += 2
                while block < nblocks:
                    total = _sched_accum_block[kind](w, a, first, block, lane, Int(src_arg), total)
                    block += 1
            else:
                for block in range(nblocks):
                    total = _sched_accum_block[kind](w, a, first, block, lane, Int(src_arg), total)
            total = warp.sum(total)
            if lane == 0:
                a.unsafe_store(Int(dst_arg) + row, total)
