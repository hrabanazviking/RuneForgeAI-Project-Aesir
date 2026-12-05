"""L-1 micro-bench: FP block_matvec vs LUT variants on real E2B tensors
(M-0 method: K fresh buffer sets, back-to-back launches, one sync;
set 0 output dumped for bitwise comparison vs the FP kernel output).
Launches are inlined in main (M-0 style): a helper function taking
DeviceContext by value poisoned the second launch in this harness."""
from std.sys import argv
from std.time import perf_counter_ns
from std.memory import bitcast
from max.gpu.host import DeviceContext
from core.packed_projection import block_matvec_kernel, ProjectionFloats
from core.lut_projection import lut_block_matvec_kernel, lut_block_matvec_kernel_heap, lut_build_q4k_kernel, lut_q6k_block_matvec_kernel, lut_build_q6k_coef_kernel, LutFloats
from core.packed_quantization import Bytes

def main() raises:
    var args = argv()
    var mode = String(args[1]); var wpath = String(args[2])
    var cols = Int(args[3]); var rows = Int(args[4]); var kind = Int(args[5])
    var kmax = Int(args[6]); var opath = String(args[7])
    var bb = 144 if kind == 12 else 210
    var wsize = rows * cols // 256 * bb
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
    var waddrs = List[Int]()
    var aaddrs = List[Int]()
    var wbufs = List[type_of(ctx.enqueue_create_buffer[DType.uint8](1))]()
    var abufs = List[type_of(ctx.enqueue_create_buffer[DType.float32](1))]()
    for _k in range(kmax):
        var wb = ctx.enqueue_create_buffer[DType.uint8](wsize)
        ctx.enqueue_copy(wb, whost)
        var ab = ctx.enqueue_create_buffer[DType.float32](cols + rows + 64)
        ctx.enqueue_copy(ab, ahost)
        waddrs.append(Int(wb.unsafe_ptr())); aaddrs.append(Int(ab.unsafe_ptr()))
        wbufs.append(wb^); abufs.append(ab^)
    ctx.synchronize()
    var auxaddr = 0
    var auxf = ctx.enqueue_create_buffer[DType.float32](1)
    if mode == "heap":
        auxf = ctx.enqueue_create_buffer[DType.float32](rows * (cols // 256) * 128)
        auxaddr = Int(auxf.unsafe_ptr())
        var t0 = perf_counter_ns()
        ctx.enqueue_function[lut_build_q4k_kernel](Bytes(unsafe_from_address=waddrs[0]), LutFloats(unsafe_from_address=auxaddr), Int64(0), Int64(cols), Int64(rows), grid_dim=(rows * (cols // 256) + 127) // 128, block_dim=128)
        ctx.synchronize()
        print("BUILD heap-lut us=" + String(Float64(perf_counter_ns() - t0) / 1000.0) + " bytes=" + String(rows * (cols // 256) * 128 * 4))
    if mode == "coef6":
        auxf = ctx.enqueue_create_buffer[DType.float32](rows * (cols // 256) * 16)
        auxaddr = Int(auxf.unsafe_ptr())
        var t0 = perf_counter_ns()
        ctx.enqueue_function[lut_build_q6k_coef_kernel](Bytes(unsafe_from_address=waddrs[0]), LutFloats(unsafe_from_address=auxaddr), Int64(0), Int64(cols), Int64(rows), grid_dim=(rows * (cols // 256) + 127) // 128, block_dim=128)
        ctx.synchronize()
        print("BUILD q6k-coef us=" + String(Float64(perf_counter_ns() - t0) / 1000.0) + " bytes=" + String(rows * (cols // 256) * 16 * 4))
    var wb0 = Bytes(unsafe_from_address=waddrs[0])
    var ab0 = ProjectionFloats(unsafe_from_address=aaddrs[0])
    var lf0 = LutFloats(unsafe_from_address=aaddrs[0])
    var grid0 = (rows + 3) // 4
    if mode == "fp":
        if kind == 12:
            ctx.enqueue_function[block_matvec_kernel[12]](wb0, ab0, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid0, block_dim=128)
        else:
            ctx.enqueue_function[block_matvec_kernel[14]](wb0, ab0, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid0, block_dim=128)
    elif mode == "shfl":
        ctx.enqueue_function[lut_block_matvec_kernel](wb0, lf0, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid0, block_dim=128)
    elif mode == "heap":
        ctx.enqueue_function[lut_block_matvec_kernel_heap](wb0, lf0, LutFloats(unsafe_from_address=auxaddr), Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid0, block_dim=128)
    elif mode == "coef6":
        ctx.enqueue_function[lut_q6k_block_matvec_kernel](wb0, lf0, LutFloats(unsafe_from_address=auxaddr), Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid0, block_dim=128)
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
            var wb1 = Bytes(unsafe_from_address=Int(wbufs[k].unsafe_ptr()))
            var ab1 = ProjectionFloats(unsafe_from_address=Int(abufs[k].unsafe_ptr()))
            var lf1 = LutFloats(unsafe_from_address=Int(abufs[k].unsafe_ptr()))
            var grid1 = (rows + 3) // 4
            if mode == "fp":
                if kind == 12:
                    ctx.enqueue_function[block_matvec_kernel[12]](wb1, ab1, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid1, block_dim=128)
                else:
                    ctx.enqueue_function[block_matvec_kernel[14]](wb1, ab1, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid1, block_dim=128)
            elif mode == "shfl":
                ctx.enqueue_function[lut_block_matvec_kernel](wb1, lf1, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid1, block_dim=128)
            elif mode == "heap":
                ctx.enqueue_function[lut_block_matvec_kernel_heap](wb1, lf1, LutFloats(unsafe_from_address=auxaddr), Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid1, block_dim=128)
            elif mode == "coef6":
                ctx.enqueue_function[lut_q6k_block_matvec_kernel](wb1, lf1, LutFloats(unsafe_from_address=auxaddr), Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid1, block_dim=128)
        ctx.synchronize()
        var dt = Float64(perf_counter_ns() - t0) / Float64(kmax) / 1000.0
        if dt < best: best = dt
    print("LUTBENCH mode=" + mode + " kind=" + String(kind) + " cols=" + String(cols) + " rows=" + String(rows) + " bytes=" + String(wsize) + " us_per_matvec=" + String(best) + " GBps=" + String(Float64(wsize) / best / 1000.0))
