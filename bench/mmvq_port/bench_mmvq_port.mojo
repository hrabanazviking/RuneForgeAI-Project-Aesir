"""M-1: MMVQ-port standalone bench on real E2B-heretic tensors (M-0 method).
Per buffer set: quantize_q8_1_kernel + mmvq_block_matvec_kernel enqueued
back-to-back over K fresh sets, one sync; set 0 output dumped for the
FP32-reference error comparison (gguf-py dequantized weights)."""
from std.sys import argv
from std.time import perf_counter_ns
from std.memory import bitcast
from max.gpu.host import DeviceContext
from core.mmvq_projection import quantize_q8_1_kernel, mmvq_block_matvec_kernel, MmvqFloats
from core.packed_quantization import Bytes

def run[kind: Int](ctx: DeviceContext, wpath: String, cols: Int, rows: Int, kmax: Int, opath: String) raises:
    comptime block_bytes = 144 if kind == 12 else 210
    var wsize = rows * cols // 256 * block_bytes
    var wf = open(wpath, "r")
    var wbytes = wf.read_bytes(wsize)
    wf.close()
    var whost = ctx.enqueue_create_host_buffer[DType.uint8](wsize)
    for i in range(wsize): whost[i] = wbytes[i]
    var ahost = ctx.enqueue_create_host_buffer[DType.float32](cols + rows + 64)
    var st: UInt32 = 88172645
    for i in range(cols):
        st = st * 1103515245 + 12345
        ahost[i] = Float32(Int((st >> 16) & 0x7fff)) / Float32(16384.0) - Float32(1.0)
    var wbufs = List[type_of(ctx.enqueue_create_buffer[DType.uint8](1))]()
    var abufs = List[type_of(ctx.enqueue_create_buffer[DType.float32](1))]()
    var qbufs = List[type_of(ctx.enqueue_create_buffer[DType.uint8](1))]()
    for _k in range(kmax):
        var wb = ctx.enqueue_create_buffer[DType.uint8](wsize)
        ctx.enqueue_copy(wb, whost)
        var ab = ctx.enqueue_create_buffer[DType.float32](cols + rows + 64)
        ctx.enqueue_copy(ab, ahost)
        var qb = ctx.enqueue_create_buffer[DType.uint8](cols // 32 * 36)
        wbufs.append(wb^); abufs.append(ab^); qbufs.append(qb^)
    ctx.synchronize()
    var qgrid = (cols // 32 + 127) // 128
    var grid = (rows + 3) // 4
    ctx.enqueue_function[quantize_q8_1_kernel](MmvqFloats(unsafe_from_address=Int(abufs[0].unsafe_ptr())), Bytes(unsafe_from_address=Int(qbufs[0].unsafe_ptr())), Int64(0), Int64(cols), grid_dim=qgrid, block_dim=128)
    ctx.enqueue_function[mmvq_block_matvec_kernel[kind]](Bytes(unsafe_from_address=Int(wbufs[0].unsafe_ptr())), MmvqFloats(unsafe_from_address=Int(abufs[0].unsafe_ptr())), Bytes(unsafe_from_address=Int(qbufs[0].unsafe_ptr())), Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid, block_dim=128)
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
            ctx.enqueue_function[quantize_q8_1_kernel](MmvqFloats(unsafe_from_address=Int(abufs[k].unsafe_ptr())), Bytes(unsafe_from_address=Int(qbufs[k].unsafe_ptr())), Int64(0), Int64(cols), grid_dim=qgrid, block_dim=128)
            ctx.enqueue_function[mmvq_block_matvec_kernel[kind]](Bytes(unsafe_from_address=Int(wbufs[k].unsafe_ptr())), MmvqFloats(unsafe_from_address=Int(abufs[k].unsafe_ptr())), Bytes(unsafe_from_address=Int(qbufs[k].unsafe_ptr())), Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid, block_dim=128)
        ctx.synchronize()
        var dt = Float64(perf_counter_ns() - t0) / Float64(kmax) / 1000.0
        if dt < best: best = dt
    print("MMVQPORT kind=" + String(kind) + " cols=" + String(cols) + " rows=" + String(rows) + " bytes=" + String(wsize) + " us_per_matvec=" + String(best) + " GBps=" + String(Float64(wsize) / best / 1000.0))

def main() raises:
    var args = argv()
    var wpath = String(args[1]); var cols = Int(args[2]); var rows = Int(args[3])
    var kind = Int(args[4]); var kmax = Int(args[5]); var opath = String(args[6])
    var ctx = DeviceContext(0, api="cuda")
    if kind == 12:
        run[12](ctx, wpath, cols, rows, kmax, opath)
    else:
        run[14](ctx, wpath, cols, rows, kmax, opath)
