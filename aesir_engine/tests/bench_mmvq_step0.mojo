"""M-0 (MMVQ Step 0): Aesir block_matvec_kernel[12] (Q4_K) standalone bench on
real E2B-heretic tensors. Timing: one weights buffer holding K copies of the
tensor at K base offsets + one activation buffer with K segments; K launches
enqueued back-to-back, one sync (the engine's own launch pattern: same
buffers, different base offsets). Set 0's output is dumped for the
FP32-reference error comparison."""
from std.sys import argv
from std.time import perf_counter_ns
from std.memory import bitcast
from max.gpu.host import DeviceContext
from core.packed_projection import block_matvec_kernel, ProjectionFloats
from core.packed_quantization import Bytes

def main() raises:
    var args = argv()
    var wpath = String(args[1]); var cols = Int(args[2]); var rows = Int(args[3])
    var kmax = Int(args[4]); var opath = String(args[5])
    var wsize = rows * cols // 256 * 144
    var wf = open(wpath, "r")
    var wbytes = wf.read_bytes(wsize)
    wf.close()
    var ctx = DeviceContext(0, api="cuda")
    var whost = ctx.enqueue_create_host_buffer[DType.uint8](wsize)
    for i in range(wsize): whost[i] = wbytes[i]
    var ahost = ctx.enqueue_create_host_buffer[DType.float32](cols + rows + 64)
    var st: UInt32 = 88172645
    for i in range(cols):
        st = st * 1103515245 + 12345
        ahost[i] = Float32(Int((st >> 16) & 0x7fff)) / Float32(16384.0) - Float32(1.0)
    var wbufs = List[type_of(ctx.enqueue_create_buffer[DType.uint8](1))]()
    var abufs = List[type_of(ctx.enqueue_create_buffer[DType.float32](1))]()
    for _k in range(kmax):
        var wb = ctx.enqueue_create_buffer[DType.uint8](wsize)
        ctx.enqueue_copy(wb, whost)
        var ab = ctx.enqueue_create_buffer[DType.float32](cols + rows + 64)
        ctx.enqueue_copy(ab, ahost)
        wbufs.append(wb^); abufs.append(ab^)
    ctx.synchronize()
    ctx.enqueue_function[block_matvec_kernel[12]](Bytes(unsafe_from_address=Int(wbufs[0].unsafe_ptr())), ProjectionFloats(unsafe_from_address=Int(abufs[0].unsafe_ptr())), Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=(rows + 3) // 4, block_dim=128)
    ctx.synchronize()
    ctx.enqueue_copy(ahost, abufs[0]); ctx.synchronize()
    var of = open(opath, "w")
    var ob = List[UInt8]()
    for r in range(rows):
        var u = bitcast[DType.uint32](ahost[cols + 32 + r])
        ob.append(UInt8(u & 0xff)); ob.append(UInt8((u >> 8) & 0xff)); ob.append(UInt8((u >> 16) & 0xff)); ob.append(UInt8((u >> 24) & 0xff))
    of.write_bytes(Span(ob)); of.close()
    var best: Float64 = 1e30
    for _round in range(3):
        var t0 = perf_counter_ns()
        for k in range(kmax):
            ctx.enqueue_function[block_matvec_kernel[12]](Bytes(unsafe_from_address=Int(wbufs[k].unsafe_ptr())), ProjectionFloats(unsafe_from_address=Int(abufs[k].unsafe_ptr())), Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=(rows + 3) // 4, block_dim=128)
        ctx.synchronize()
        var dt = Float64(perf_counter_ns() - t0) / Float64(kmax) / 1000.0
        if dt < best: best = dt
    print("AESIR cols=" + String(cols) + " rows=" + String(rows) + " bytes=" + String(wsize) + " us_per_matvec=" + String(best) + " GBps=" + String(Float64(wsize) / best / 1000.0))
