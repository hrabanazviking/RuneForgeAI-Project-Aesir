"""H-1 unit: full rotated matvec chain on known vectors vs FP dot."""
from max.gpu.host import DeviceContext, HostBuffer
from core.dp4a_projection import rotate_activation_kernel, rotate_quantize_w_kernel, dp4a_rot_matvec_kernel, quantize_q8_kernel
from core.packed_quantization import Bytes
from std.memory import Pointer

comptime F32P = Pointer[Float32, MutUntrackedOrigin]

def main() raises:
    var ctx = DeviceContext(0, api="cuda")
    var n = 64
    var salt = Int64(12345)
    var xb = ctx.enqueue_create_buffer[DType.float32](n)
    var rb = ctx.enqueue_create_buffer[DType.float32](n)
    var wb = ctx.enqueue_create_buffer[DType.float32](n)
    var ob = ctx.enqueue_create_buffer[DType.float32](1)
    var aq = ctx.enqueue_create_buffer[DType.uint8](n)
    var asc = ctx.enqueue_create_buffer[DType.float32](n // 32)
    var wq = ctx.enqueue_create_buffer[DType.uint8](n)
    var wsc = ctx.enqueue_create_buffer[DType.float32](n // 32)
    var host = ctx.enqueue_create_host_buffer[DType.float32](n)
    var oh = ctx.enqueue_create_host_buffer[DType.float32](1)
    for i in range(n):
        host[i] = Float32(i + 1) / 10
    ctx.enqueue_copy(xb, host)
    for i in range(n):
        host[i] = Float32((i * 7) % 13 - 6) / 5
    ctx.enqueue_copy(wb, host)
    ctx.synchronize()
    var xp = F32P(unsafe_from_address=Int(xb.unsafe_ptr()))
    var rp = F32P(unsafe_from_address=Int(rb.unsafe_ptr()))
    var wp = F32P(unsafe_from_address=Int(wb.unsafe_ptr()))
    var op = F32P(unsafe_from_address=Int(ob.unsafe_ptr()))
    var aqp = Bytes(unsafe_from_address=Int(aq.unsafe_ptr()))
    var asp = F32P(unsafe_from_address=Int(asc.unsafe_ptr()))
    var wqp = Bytes(unsafe_from_address=Int(wq.unsafe_ptr()))
    var wsp = F32P(unsafe_from_address=Int(wsc.unsafe_ptr()))
    ctx.enqueue_function[rotate_activation_kernel](xp, rp, Int64(0), Int64(n), salt, grid_dim=1, block_dim=128)
    ctx.enqueue_function[quantize_q8_kernel](rp, aqp, asp, Int64(0), Int64(n), grid_dim=1, block_dim=128)
    ctx.enqueue_function[rotate_quantize_w_kernel](wp, wqp, wsp, Int64(n), Int64(1), Int64(0), Int64(0), salt, grid_dim=1, block_dim=128)
    ctx.enqueue_function[dp4a_rot_matvec_kernel](op, aqp, asp, wqp, wsp, Int64(n), Int64(1), Int64(0), Int64(0), Int64(0), Int64(0), grid_dim=1, block_dim=128)
    ctx.enqueue_copy(oh, ob)
    ctx.synchronize()
    print("rot_dot", oh[0])
