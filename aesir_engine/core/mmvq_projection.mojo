"""MMVQ-shape matvec for K-quant tensors (M-1 slice, Aesir Speed Commission).

A faithful port of the SHAPE and algebra of llama.cpp/ggml's CUDA
mul_mat_vec_q (ggml-cuda mmvq.cu + vecdotq.cuh, upstream b12973 line;
credit: the ggml authors — this kernel follows their structure):

- one warp owns one output row;
- weights are consumed as packed 32-bit words (one UInt32 load per
  4-element lane chunk; the Q4_K scale/min block is loaded as three
  packed UInt32 words per 256-element superblock, not byte loads);
- the activation is quantised ONCE per matvec to true Q8_1 blocks
  (36 bytes: f16 d @0, f16 s = d*sum(qs) @2, int8 qs @4..35 — the
  layout proven in M-0 and fixed in M-1 step 1), per 32-element
  sub-block, d = amax/127, qs = round(x/d) (round-half-away, as
  ggml's quantize_row_q8_1_ref);
- the dot product runs on DP4A (4 int8 MACs per instruction) against
  the Q8_1 payload; integer accumulation is confined to one
  32-element sub-block and rescaled to FP32 per sub-block;
- the Q4_K min term is applied EXACTLY via the stored Q8_1 sum:
  contribution = -dmin * min_g * s, with s = d_act * sum(qs) over the
  sub-block (the form ggml's MMQ vecdot uses; MMVQ's recomputed
  dp4a(0x01010101) sum is the same integer);
- Q6_K codes are centred with ggml's second-DP4A trick:
  dp4a(0xE0E0E0E0, u) adds -32*sum(u) per chunk, so the packed code
  word needs no per-element -32 arithmetic.

Kinds admitted: 12 (Q4_K) and 14 (Q6_K) — ggml's MMVQ covers both.
Kind 13 (Q5_K) is NOT admitted here (named row M1-Q5K-1: the E2B
Q4_K_M target carries no Q5_K tensors; routing never selects it).
The FP block_matvec_kernel is untouched; this is an additional
kernel beside it, selected only when the session's MmvqConfig
enables the tensor's class.
"""
from std.memory import Pointer, bitcast
from std.gpu import global_idx
from std.gpu.primitives import warp
from std.sys import inlined_assembly
from std.collections import InlineArray
from core.packed_quantization import Bytes

comptime MmvqFloats = Pointer[Float32, MutUntrackedOrigin]


@always_inline
def mmvq_dp4a(a: Int32, b: Int32, c: Int32) -> Int32:
    return inlined_assembly[
        "dp4a.s32.s32 $0, $1, $2, $3;", Int32,
        constraints="=r,r,r,r",
    ](a, b, c)


@always_inline
def mmvq_pack4(m0: Int32, m1: Int32, m2: Int32, m3: Int32) -> Int32:
    return (m0 & 255) | ((m1 & 255) << 8) | ((m2 & 255) << 16) | ((m3 & 255) << 24)


@always_inline
def mmvq_load32le(w: Bytes, addr: Int) -> Int32:
    return Int32(w.unsafe_load(addr)) | (Int32(w.unsafe_load(addr + 1)) << 8) | (Int32(w.unsafe_load(addr + 2)) << 16) | (Int32(w.unsafe_load(addr + 3)) << 24)


def quantize_q8_1_kernel(
    a: MmvqFloats, q: Bytes, src_arg: Int64, columns_arg: Int64
):
    """One thread per 32-element block: writes one true Q8_1 block
    (36 bytes) per block — f16 d @0, f16 s @2, int8 qs @4..35."""
    var blk = Int(global_idx.x)
    if Int(columns_arg) % 32 != 0:
        # Never leave stale bytes behind on a %32 tail: poison d.
        if blk == 0:
            var bad = (Int(src_arg) // 32) * 36
            q.unsafe_offset(bad).unsafe_bitcast[Float16]().unsafe_store(0, bitcast[DType.float16](UInt16(0x7e00)))
        return
    if blk < Int(columns_arg) // 32:
        var base = Int(src_arg) + blk * 32
        var mx: Float32 = 0
        for i in range(32):
            var v = a.unsafe_load(base + i)
            var av = v if v >= 0 else -v
            if av > mx:
                mx = av
        var d = Float32(1) if mx == 0 else mx / 127
        var qs = InlineArray[Int32, 32](fill=0)
        var sum: Int32 = 0
        for i in range(32):
            var r = a.unsafe_load(base + i) / d
            var qi = Int32(r + (Float32(0.5) if r >= 0 else Float32(-0.5)))
            if qi > 127:
                qi = 127
            if qi < -127:
                qi = -127
            qs[i] = qi
            sum += qi
        var outb = (Int(src_arg) // 32 + blk) * 36
        q.unsafe_offset(outb).unsafe_bitcast[Float16]().unsafe_store(0, d.cast[DType.float16]())
        q.unsafe_offset(outb + 2).unsafe_bitcast[Float16]().unsafe_store(0, (d * Float32(sum)).cast[DType.float16]())
        for w in range(8):
            var word = mmvq_pack4(qs[w * 4], qs[w * 4 + 1], qs[w * 4 + 2], qs[w * 4 + 3])
            q.unsafe_offset(outb + 4 + w * 4).unsafe_bitcast[UInt32]().unsafe_store(0, UInt32(word))


def mmvq_block_matvec_kernel[kind: Int](
    w: Bytes, a: MmvqFloats, q: Bytes,
    base_arg: Int64, columns_arg: Int64, rows_arg: Int64,
    src_arg: Int64, dst_arg: Int64
):
    comptime assert kind == 12 or kind == 14
    comptime block_bytes = 144 if kind == 12 else 210
    var row = Int(global_idx.x) // 32
    var lane = Int(global_idx.x) % 32
    var sub = lane // 8
    var e4 = lane % 8
    var columns = Int(columns_arg)
    if row < Int(rows_arg):
        var total: Float32 = 0
        var first = Int(base_arg) + row * (columns // 256) * block_bytes
        var abase = Int(src_arg) // 32
        for block in range(columns // 256):
            var p = first + block * block_bytes
            comptime if kind == 12:
                var d = w.unsafe_offset(p).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
                var dmin = w.unsafe_offset(p + 2).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
                comptime for half in range(2):
                    var g = half * 4 + sub
                    var eo = e4 * 4
                    var j0 = g * 32 + eo
                    var ab = (abase + block * 8 + g) * 36
                    var d_act = q.unsafe_offset(ab).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
                    var qa = Int32(q.unsafe_offset(ab + 4 + eo).unsafe_bitcast[UInt32]().unsafe_load())
                    var word = Int32(w.unsafe_offset(p + 16 + (j0 // 64) * 32 + eo).unsafe_bitcast[UInt32]().unsafe_load())
                    var shift = Int32(4 * (g % 2))
                    var nib = (word >> shift) & Int32(0x0F0F0F0F)
                    var idot = mmvq_dp4a(nib, qa, 0)
                    var sc: Int32 = 0
                    var mn: Int32 = 0
                    if g < 4:
                        sc = Int32(w.unsafe_load(p + 4 + g)) & 63
                        mn = Int32(w.unsafe_load(p + 8 + g)) & 63
                    else:
                        sc = (Int32(w.unsafe_load(p + 8 + g)) & 15) | ((Int32(w.unsafe_load(p + g)) >> 6) << 4)
                        mn = (Int32(w.unsafe_load(p + 8 + g)) >> 4) | ((Int32(w.unsafe_load(p + 4 + g)) >> 6) << 4)
                    total += d_act * (d * Float32(sc) * Float32(idot))
                    if e4 == 0:
                        var s_act = q.unsafe_offset(ab + 2).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
                        total += -dmin * Float32(mn) * s_act
            else:
                var d = w.unsafe_offset(p + 208).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
                comptime for half in range(2):
                    var g = half * 4 + sub
                    var eo = e4 * 4
                    var j0 = g * 32 + eo
                    var ab = (abase + block * 8 + g) * 36
                    var d_act = q.unsafe_offset(ab).unsafe_bitcast[Float16]().unsafe_load().cast[DType.float32]()
                    var qa = Int32(q.unsafe_offset(ab + 4 + eo).unsafe_bitcast[UInt32]().unsafe_load())
                    var lo = mmvq_load32le(w, p + (j0 // 128) * 64 + ((j0 % 128) // 32 % 2) * 32 + eo)
                    var hi = mmvq_load32le(w, p + 128 + (j0 // 128) * 32 + eo)
                    var shift = Int32(4 * (((j0 % 128) // 32) // 2))
                    var hshift = Int32(2 * ((j0 % 128) // 32))
                    var q0 = ((lo >> shift) & 15) | (((hi >> hshift) & 3) << 4)
                    var q1 = ((lo >> Int32(8 + shift)) & 15) | (((hi >> Int32(8 + hshift)) & 3) << 4)
                    var q2 = ((lo >> Int32(16 + shift)) & 15) | (((hi >> Int32(16 + hshift)) & 3) << 4)
                    var q3 = ((lo >> Int32(24 + shift)) & 15) | (((hi >> Int32(24 + hshift)) & 3) << 4)
                    var idot = mmvq_dp4a(mmvq_pack4(q0, q1, q2, q3), qa, 0)
                    idot = mmvq_dp4a(Int32(0xE0E0E0E0), qa, idot)
                    var sc = Int32(w.unsafe_offset(p + 192).unsafe_bitcast[Int8]().unsafe_load(g * 2 + eo // 16))
                    total += d_act * d * Float32(sc) * Float32(idot)
        total = warp.sum(total)
        if lane == 0:
            a.unsafe_store(Int(dst_arg) + row, total)
