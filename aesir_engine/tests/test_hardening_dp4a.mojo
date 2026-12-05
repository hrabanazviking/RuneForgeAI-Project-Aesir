"""Latent-hazard hardening firing tests (L4 + dp4a minor)."""
from std.math import isfinite
from std.memory import Pointer
from max.gpu.host import DeviceContext
from core.packed_quantization import Bytes
from core.dp4a_projection import quantize_q8_kernel, Q8Floats
from core.dp4a_config import Dp4aConfig

comptime F = Pointer[Float32, MutUntrackedOrigin]

def main() raises:
    # Minor: cls out of range must raise; cls 0..2 must work.
    var cfg = Dp4aConfig(enabled=True)
    var fired = False
    try:
        _ = cfg.class_enabled(3)
    except:
        fired = True
    if not fired:
        raise Error("MINOR FAILED: cls=3 did not raise")
    fired = False
    try:
        _ = cfg.class_enabled(-1)
    except:
        fired = True
    if not fired:
        raise Error("MINOR FAILED: cls=-1 did not raise")
    if not cfg.class_enabled(2):
        raise Error("MINOR FAILED: cls=2 changed")
    # L4: quantize with columns=48 (%32 tail) must poison the scale.
    var ctx = DeviceContext(0, api="cuda")
    var ab = ctx.enqueue_create_buffer[DType.float32](256)
    var ah = ctx.enqueue_create_host_buffer[DType.float32](256)
    for i in range(256):
        ah[i] = Float32(0.5)
    ctx.enqueue_copy(ab, ah)
    var qb = ctx.enqueue_create_buffer[DType.uint8](65536)
    var ap = F(unsafe_from_address=Int(ab.unsafe_ptr()))
    var qp = Bytes(unsafe_from_address=Int(qb.unsafe_ptr()))
    ctx.enqueue_function[quantize_q8_kernel](ap, qp, ap, Int64(0), Int64(48), grid_dim=1, block_dim=128)
    ctx.enqueue_function[quantize_q8_kernel](ap, qp, ap, Int64(64), Int64(32), grid_dim=1, block_dim=128)
    ctx.enqueue_copy(ah, ab)
    ctx.synchronize()
    if isfinite(ah[0]):
        raise Error("L4 FAILED: %32 tail did not poison scale")
    if not isfinite(ah[2]):
        raise Error("L4 FAILED: admitted %32 quantize poisoned")
    print("HARDENING L4 MINOR PASS")
