"""Latent-hazard hardening firing tests (L1-L3).

Each guard is fired with a synthetic inadmissible call and must produce
the loud poison (NaN), not a silent wrong answer. Device-only; no model.
"""
from std.math import isfinite
from std.memory import Pointer
from max.gpu import global_idx
from max.gpu.host import DeviceContext
from core.packed_quantization import Bytes, packed_value
from core.gemma4_kernels import element_kernel
from core.packed_projection import block_matvec_kernel, four_matvec_kernel, ProjectionFloats

comptime F = Pointer[Float32, MutUntrackedOrigin]

def probe_kernel(w: Bytes, a: F, kind_arg: Int64, dst_arg: Int64):
    var i = Int(global_idx.x)
    if i == 0:
        a.unsafe_store(Int(dst_arg), packed_value(w, 0, Int(kind_arg), 0))

def main() raises:
    var ctx = DeviceContext(0, api="cuda")
    var size = 4096
    var wb = ctx.enqueue_create_buffer[DType.uint8](size)
    var wh = ctx.enqueue_create_host_buffer[DType.uint8](size)
    for i in range(size):
        wh[i] = UInt8((i * 37 + 11) % 256)
    wh[0] = 0; wh[1] = 44; wh[2] = 0; wh[3] = 40
    ctx.enqueue_copy(wb, wh)
    var ab = ctx.enqueue_create_buffer[DType.float32](1024)
    var ah = ctx.enqueue_create_host_buffer[DType.float32](1024)
    for i in range(1024):
        ah[i] = Float32(1.5)
    ctx.enqueue_copy(ab, ah)
    var wp = Bytes(unsafe_from_address=Int(wb.unsafe_ptr()))
    var ap = F(unsafe_from_address=Int(ab.unsafe_ptr()))
    # L1: unknown kind 99 must poison, kind 12 must stay finite.
    ctx.enqueue_function[probe_kernel](wp, ap, Int64(99), Int64(10), grid_dim=1, block_dim=32)
    ctx.enqueue_function[probe_kernel](wp, ap, Int64(12), Int64(11), grid_dim=1, block_dim=32)
    # L2: element op 99 must poison, op 0 must stay finite (1.5*2=3).
    ctx.enqueue_function[element_kernel](wp, ap, Int64(99), Int64(0), Int64(0), Int64(20), Int64(1), Float32(2), grid_dim=1, block_dim=32)
    ctx.enqueue_function[element_kernel](wp, ap, Int64(0), Int64(0), Int64(0), Int64(21), Int64(1), Float32(2), grid_dim=1, block_dim=32)
    # L3: block kernels with columns=384 (non-%256) must poison dst row 0.
    ctx.enqueue_function[block_matvec_kernel[12]](wp, ProjectionFloats(unsafe_from_address=Int(ab.unsafe_ptr())), Int64(0), Int64(384), Int64(1), Int64(0), Int64(30), grid_dim=1, block_dim=128)
    ctx.enqueue_function[four_matvec_kernel[12, 4]](wp, ProjectionFloats(unsafe_from_address=Int(ab.unsafe_ptr())), Int64(0), Int64(384), Int64(1), Int64(0), Int64(31), Int64(64), grid_dim=1, block_dim=128)
    ctx.enqueue_copy(ah, ab)
    ctx.synchronize()
    if isfinite(ah[10]):
        raise Error("L1 FAILED: unknown kind did not poison")
    if not isfinite(ah[11]):
        raise Error("L1 FAILED: kind 12 poisoned")
    if isfinite(ah[20]):
        raise Error("L2 FAILED: unknown op did not poison")
    if ah[21] != Float32(3.0):
        raise Error("L2 FAILED: op 0 changed")
    if isfinite(ah[30]):
        raise Error("L3 FAILED: block_matvec non-%256 did not poison")
    if isfinite(ah[31]):
        raise Error("L3 FAILED: four_matvec non-%256 did not poison")
    print("HARDENING L1 L2 L3 PASS")
