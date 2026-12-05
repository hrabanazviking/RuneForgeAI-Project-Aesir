# T-1 tanh PTX probe: does std.math.tanh JIT-run on sm_75 on this toolchain?
from max.gpu.host import DeviceContext
from std.gpu import global_idx
from std.math import tanh
from std.memory import Pointer

comptime N = 128

def tanh_kernel(x: Pointer[Float32, MutAnyOrigin], n: Int64):
    var i = Int(global_idx.x)
    if i < Int(n):
        x.unsafe_store(i, tanh(x.unsafe_load(i)))

def main() raises:
    var ctx = DeviceContext(0, api="cuda")
    var host = ctx.enqueue_create_host_buffer[DType.float32](N)
    var dev = ctx.enqueue_create_buffer[DType.float32](N)
    for i in range(N):
        host.unsafe_ptr().unsafe_store(i, Float32(i) / 16 - 4)
    ctx.enqueue_copy(dev, host)
    ctx.synchronize()
    try:
        ctx.enqueue_function[tanh_kernel](dev.unsafe_ptr(), Int64(N), grid_dim=1, block_dim=N)
        ctx.synchronize()
        ctx.enqueue_copy(host, dev)
        ctx.synchronize()
        print("TANH_RUN_OK sample0=", host.unsafe_ptr().unsafe_load(0), "sample64=", host.unsafe_ptr().unsafe_load(64))
    except e:
        print("TANH_RUN_FAIL", e)
