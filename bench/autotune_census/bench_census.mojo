"""C-1 autotuning census bench: FP block_matvec schedule configurations on
real E2B tensors (M-0 method: K fresh buffer sets, back-to-back launches,
one sync per round; 5 rounds, median reported). Set 0's output is dumped
for the bitwise divergence check against the shipped configuration.
Args: wpath cols rows kind kernel(ship|sched) rpw unroll block_dim kmax opath
"""
from std.sys import argv
from std.time import perf_counter_ns
from std.memory import bitcast
from max.gpu.host import DeviceContext
from core.packed_projection import block_matvec_kernel, block_matvec_kernel_sched, ProjectionFloats
from core.packed_quantization import Bytes

def launch[kind: Int](ctx: DeviceContext, kernel: String, rpw: Int, unroll: Int, bd: Int, wb: Int, ab: Int, cols: Int, rows: Int) raises:
    var w = Bytes(unsafe_from_address=wb)
    var a = ProjectionFloats(unsafe_from_address=ab)
    var warps = (rows + rpw - 1) // rpw
    var grid = (warps * 32 + bd - 1) // bd
    if kernel == "ship":
        grid = (rows * 32 + bd - 1) // bd
        ctx.enqueue_function[block_matvec_kernel[kind]](w, a, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid, block_dim=bd)
    elif rpw == 1 and unroll == 1:
        ctx.enqueue_function[block_matvec_kernel_sched[kind, 1, 1]](w, a, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid, block_dim=bd)
    elif rpw == 1 and unroll == 2:
        ctx.enqueue_function[block_matvec_kernel_sched[kind, 1, 2]](w, a, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid, block_dim=bd)
    elif rpw == 2 and unroll == 1:
        ctx.enqueue_function[block_matvec_kernel_sched[kind, 2, 1]](w, a, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid, block_dim=bd)
    elif rpw == 2 and unroll == 2:
        ctx.enqueue_function[block_matvec_kernel_sched[kind, 2, 2]](w, a, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid, block_dim=bd)
    elif rpw == 4 and unroll == 1:
        ctx.enqueue_function[block_matvec_kernel_sched[kind, 4, 1]](w, a, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid, block_dim=bd)
    else:
        ctx.enqueue_function[block_matvec_kernel_sched[kind, 4, 2]](w, a, Int64(0), Int64(cols), Int64(rows), Int64(0), Int64(cols + 32), grid_dim=grid, block_dim=bd)

def run[kind: Int](ctx: DeviceContext, kernel: String, rpw: Int, unroll: Int, bd: Int, wpath: String, cols: Int, rows: Int, kmax: Int, opath: String) raises:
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
    for _k in range(kmax):
        var wb = ctx.enqueue_create_buffer[DType.uint8](wsize)
        ctx.enqueue_copy(wb, whost)
        var ab = ctx.enqueue_create_buffer[DType.float32](cols + rows + 64)
        ctx.enqueue_copy(ab, ahost)
        wbufs.append(wb^); abufs.append(ab^)
    ctx.synchronize()
    # Fresh unsafe_ptr() at every launch (F1-HARNESS-1: Int addresses cached
    # from the creation loop poison later launches on this stack).
    launch[kind](ctx, kernel, rpw, unroll, bd, Int(wbufs[0].unsafe_ptr()), Int(abufs[0].unsafe_ptr()), cols, rows)
    ctx.synchronize()
    ctx.enqueue_copy(ahost, abufs[0]); ctx.synchronize()
    var of = open(opath, "w")
    var ob = List[UInt8]()
    for r in range(rows):
        var u = bitcast[DType.uint32](ahost[cols + 32 + r])
        ob.append(UInt8(u & 0xff)); ob.append(UInt8((u >> 8) & 0xff)); ob.append(UInt8((u >> 16) & 0xff)); ob.append(UInt8((u >> 24) & 0xff))
    of.write_bytes(Span(ob)); of.close()
    var times = List[Float64]()
    for _round in range(5):
        var t0 = perf_counter_ns()
        for k in range(kmax):
            launch[kind](ctx, kernel, rpw, unroll, bd, Int(wbufs[k].unsafe_ptr()), Int(abufs[k].unsafe_ptr()), cols, rows)
        ctx.synchronize()
        times.append(Float64(perf_counter_ns() - t0) / Float64(kmax) / 1000.0)
    # median of 5 (simple sort)
    for i in range(5):
        for j in range(i + 1, 5):
            if times[j] < times[i]:
                var tmp = times[i]; times[i] = times[j]; times[j] = tmp
    print("CENSUS kind=" + String(kind) + " kernel=" + kernel + " rpw=" + String(rpw) + " unroll=" + String(unroll) + " bd=" + String(bd) + " cols=" + String(cols) + " rows=" + String(rows) + " us_median=" + String(times[2]) + " us_rounds=" + String(times[0]) + "," + String(times[1]) + "," + String(times[2]) + "," + String(times[3]) + "," + String(times[4]))

def main() raises:
    var args = argv()
    var wpath = String(args[1]); var cols = Int(args[2]); var rows = Int(args[3])
    var kind = Int(args[4]); var kernel = String(args[5]); var rpw = Int(args[6])
    var unroll = Int(args[7]); var bd = Int(args[8]); var kmax = Int(args[9])
    var opath = String(args[10])
    var ctx = DeviceContext(0, api="cuda")
    if kind == 12:
        run[12](ctx, kernel, rpw, unroll, bd, wpath, cols, rows, kmax, opath)
    else:
        run[14](ctx, kernel, rpw, unroll, bd, wpath, cols, rows, kmax, opath)
