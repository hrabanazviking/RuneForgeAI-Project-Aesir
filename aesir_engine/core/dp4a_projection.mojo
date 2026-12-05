"""Q8-activation dp4a matvec for K-quant tensors (DP4A slice, 2026-12-04).

Design: DP4A_FIDELITY_GATE_DESIGN.md sections 5-6. The activation vector
is quantised once per matvec to int8 with a per-32-element scale (aligned
to the Q4_K/Q5_K sub-block grid; Q6_K scales are per-16 in the weights,
and the activation scale grid of 32 still divides it). Each lane owns 4
consecutive elements of one 32-element sub-block and dots the integer
weight codes against the int8 activations with the PTX dp4a instruction
(signed x signed, verified on sm_75). The affine part of Q4_K/Q5_K
(d * scale * q - dmin * min) is applied per sub-block in FP using an
integer activation sum from a second dp4a against 0x01010101.
Q6_K codes are centred (q - 32) before packing, so no affine term.
Accumulation across sub-blocks is FP32, warp-summed as in the FP kernel.
"""
from std.memory import Pointer, bitcast
from std.gpu import global_idx
from std.gpu.primitives import warp
from std.sys import inlined_assembly
from core.packed_quantization import Bytes

comptime Q8Floats = Pointer[Float32, MutUntrackedOrigin]


@always_inline
def dp4a_s32(a: Int32, b: Int32, c: Int32) -> Int32:
    return inlined_assembly[
        "dp4a.s32.s32 $0, $1, $2, $3;", Int32,
        constraints="=r,r,r,r",
    ](a, b, c)


def quantize_q8_kernel(
    a: Q8Floats, q: Bytes, s: Q8Floats, src_arg: Int64, columns_arg: Int64
):
    """One thread per 32-element block: scale = max|x| / 127.

    Per-8 granularity was tried as the gate-failure fix and changed no
    end-to-end number (error is accumulation-dominated, not outlier-
    dominated), so the design's per-32 form stands."""
    var blk = Int(global_idx.x)
    if Int(columns_arg) % 32 != 0:
        # Hardening L4: a %32 tail must never leave stale q8 bytes; poison scale.
        if blk == 0:
            s.unsafe_store(Int(src_arg) // 32, bitcast[DType.float32](UInt32(0x7fc00000)))
        return
    if blk < Int(columns_arg) // 32:
        var base = Int(src_arg) + blk * 32
        var mx: Float32 = 0
        for i in range(32):
            var v = a.unsafe_load(base + i)
            var av = v if v >= 0 else -v
            if av > mx:
                mx = av
        var scale = Float32(1) if mx == 0 else mx / 127
        s.unsafe_store(Int(src_arg) // 32 + blk, scale)
        for i in range(32):
            var r = a.unsafe_load(base + i) / scale
            var qi = Int32(r + (Float32(0.5) if r >= 0 else Float32(-0.5)))
            if qi > 127:
                qi = 127
            if qi < -127:
                qi = -127
            var u = qi if qi >= 0 else qi + 256
            q.unsafe_store(base + i, UInt8(u))


@always_inline
def pack4(m0: Int32, m1: Int32, m2: Int32, m3: Int32) -> Int32:
    return (m0 & 255) | ((m1 & 255) << 8) | ((m2 & 255) << 16) | ((m3 & 255) << 24)

@always_inline
def load32le(w: Bytes, addr: Int) -> Int32:
    return Int32(w.unsafe_load(addr)) | (Int32(w.unsafe_load(addr + 1)) << 8) | (Int32(w.unsafe_load(addr + 2)) << 16) | (Int32(w.unsafe_load(addr + 3)) << 24)

def dp4a_block_matvec_kernel[kind: Int](
    w: Bytes, a: Q8Floats, q: Bytes, s: Q8Floats,
    base_arg: Int64, columns_arg: Int64, rows_arg: Int64,
    src_arg: Int64, dst_arg: Int64
):
    comptime assert kind == 12 or kind == 13 or kind == 14
    comptime block_bytes = 144 if kind == 12 else (176 if kind == 13 else 210)
    var row = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    var sub = lane // 8
    var e4 = lane % 8
    var columns = Int(columns_arg)
    if row < Int(rows_arg):
        var total: Float32 = 0
        var first = Int(base_arg) + row * (columns // 256) * block_bytes
        var src = Int(src_arg)
        for block in range(columns // 256):
            var p = first + block * block_bytes
            var d = w.unsafe_offset(p + (208 if kind == 14 else 0)).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
            var dmin: Float32 = 0
            comptime if kind != 14:
                dmin = w.unsafe_offset(p + 2).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
            comptime for half in range(2):
                var g = half * 4 + sub
                var eo = e4 * 4
                var j0 = g * 32 + eo
                var sa = s.unsafe_load(src // 32 + block * 8 + g)
                var qa = Int32(q.unsafe_offset(src + block * 256 + j0).unsafe_bitcast[UInt32]().unsafe_load())
                var idot: Int32 = 0
                var wscale: Int32 = 0
                var wmin: Int32 = 0
                comptime if kind == 14:
                    var lo = load32le(w, p + (j0 // 128) * 64 + ((j0 % 128) // 32 % 2) * 32 + eo)
                    var hi = load32le(w, p + 128 + (j0 // 128) * 32 + eo)
                    var shift = Int32(4 * (((j0 % 128) // 32) // 2))
                    var hshift = Int32(2 * ((j0 % 128) // 32))
                    var q0 = ((lo >> shift) & 15) | (((hi >> hshift) & 3) << 4)
                    var q1 = ((lo >> Int32(8 + shift)) & 15) | (((hi >> Int32(8 + hshift)) & 3) << 4)
                    var q2 = ((lo >> Int32(16 + shift)) & 15) | (((hi >> Int32(16 + hshift)) & 3) << 4)
                    var q3 = ((lo >> Int32(24 + shift)) & 15) | (((hi >> Int32(24 + hshift)) & 3) << 4)
                    idot = dp4a_s32(pack4(q0 - 32, q1 - 32, q2 - 32, q3 - 32), qa, 0)
                    wscale = Int32(w.unsafe_offset(p + 192).unsafe_bitcast[Int8]().unsafe_load(g * 2 + eo // 16))
                    total += sa * d * Float32(wscale) * Float32(idot)
                else:
                    var qs = p + (16 if kind == 12 else 48)
                    var word = Int32(w.unsafe_offset(qs + (j0 // 64) * 32 + eo).unsafe_bitcast[UInt32]().unsafe_load())
                    var shift = Int32(4 * ((j0 // 32) % 2))
                    var q0 = (word >> shift) & 15
                    var q1 = (word >> Int32(8 + shift)) & 15
                    var q2 = (word >> Int32(16 + shift)) & 15
                    var q3 = (word >> Int32(24 + shift)) & 15
                    comptime if kind == 13:
                        var hb = (Int32(w.unsafe_load(p + 16 + eo)) >> Int32(g)) & 1
                        q0 += hb * 16
                        q1 += ((Int32(w.unsafe_load(p + 16 + eo + 1)) >> Int32(g)) & 1) * 16
                        q2 += ((Int32(w.unsafe_load(p + 16 + eo + 2)) >> Int32(g)) & 1) * 16
                        q3 += ((Int32(w.unsafe_load(p + 16 + eo + 3)) >> Int32(g)) & 1) * 16
                    if g < 4:
                        wscale = Int32(w.unsafe_load(p + 4 + g)) & 63
                        wmin = Int32(w.unsafe_load(p + 8 + g)) & 63
                    else:
                        wscale = (Int32(w.unsafe_load(p + 8 + g)) & 15) | ((Int32(w.unsafe_load(p + g)) >> 6) << 4)
                        wmin = (Int32(w.unsafe_load(p + 8 + g)) >> 4) | ((Int32(w.unsafe_load(p + 4 + g)) >> 6) << 4)
                    idot = dp4a_s32(pack4(q0, q1, q2, q3), qa, 0)
                    var asum = dp4a_s32(Int32(0x01010101), qa, 0)
                    total += sa * (d * Float32(wscale) * Float32(idot) - dmin * Float32(wmin) * Float32(asum))
        total = warp.sum(total)
        if lane == 0:
            a.unsafe_store(Int(dst_arg) + row, total)
