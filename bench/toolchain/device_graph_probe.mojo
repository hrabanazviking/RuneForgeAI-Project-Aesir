# T-1 DeviceGraph probe: capture a 2-kernel chain, replay, compare vs eager.
from max.gpu.host import DeviceContext, DeviceGraph, DeviceGraphBuilder
from max.gpu import global_idx
from std.memory import Pointer

comptime N = 128

def scale_kernel(x: Pointer[Float32, MutAnyOrigin], n: Int64):
    var i = Int(global_idx.x)
    if i < Int(n):
        x.unsafe_store(i, x.unsafe_load(i) * Float32(2))

def add_kernel(x: Pointer[Float32, MutAnyOrigin], n: Int64):
    var i = Int(global_idx.x)
    if i < Int(n):
        x.unsafe_store(i, x.unsafe_load(i) + Float32(1))

def main() raises:
    var ctx = DeviceContext(0, api="cuda")
    var host = ctx.enqueue_create_host_buffer[DType.float32](N)
    var dev = ctx.enqueue_create_buffer[DType.float32](N)
    for i in range(N):
        host.unsafe_ptr().unsafe_store(i, Float32(i))
    # EAGER chain
    ctx.enqueue_copy(dev, host)
    ctx.enqueue_function[scale_kernel](dev.unsafe_ptr(), Int64(N), grid_dim=1, block_dim=N)
    ctx.enqueue_function[add_kernel](dev.unsafe_ptr(), Int64(N), grid_dim=1, block_dim=N)
    var eager = ctx.enqueue_create_host_buffer[DType.float32](N)
    ctx.enqueue_copy(eager, dev)
    ctx.synchronize()
    var eager_ok = True
    for i in range(N):
        if eager.unsafe_ptr().unsafe_load(i) != Float32(i) * 2 + 1:
            eager_ok = False
    print("EAGER_OK", eager_ok)
    # GRAPH capture + replay
    ctx.enqueue_copy(dev, host)
    ctx.synchronize()
    var f_scale = ctx.compile_function[scale_kernel]()
    var f_add = ctx.compile_function[add_kernel]()
    def build(mut builder: DeviceGraphBuilder) raises {f_scale, f_add, dev}:
        var n1 = builder.add_function(f_scale, dev.unsafe_ptr(), Int64(N), grid_dim=1, block_dim=N, dependencies=[])
        _ = builder.add_function(f_add, dev.unsafe_ptr(), Int64(N), grid_dim=1, block_dim=N, dependencies=[n1])
    var graph = DeviceGraph.create(ctx, build)
    print("CAPTURE_OK")
    graph.replay()
    var gout = ctx.enqueue_create_host_buffer[DType.float32](N)
    ctx.enqueue_copy(gout, dev)
    ctx.synchronize()
    var matched = True
    for i in range(N):
        if gout.unsafe_ptr().unsafe_load(i) != eager.unsafe_ptr().unsafe_load(i):
            matched = False
    print("REPLAY1_MATCH_EAGER", matched)
    # replay again on fresh input: chain applies again to the ORIGINAL input only if we re-upload; replay on current dev content applies chain a 2nd time
    graph.replay()
    ctx.enqueue_copy(gout, dev)
    ctx.synchronize()
    var match2 = True
    for i in range(N):
        if gout.unsafe_ptr().unsafe_load(i) != (Float32(i) * 2 + 1) * 2 + 1:
            match2 = False
    print("REPLAY2_CHAIN_AGAIN", match2)
