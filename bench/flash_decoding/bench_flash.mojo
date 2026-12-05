"""F-1 micro-bench: current decode attention (serial + S8 split-K
sequences, exactly as integrated in gemma4_cuda.forward) vs the
flash-decoding kernels, on synthetic Q/K/V at the E2B's real shapes
(8 Q heads, 1 KV head, head_dim 256 local / 512 global).
M-0 method: K fresh buffer sets, back-to-back launches, one sync;
set 0 output dumped for cross-mode comparison.
Modes: serial | s8 | flash. splits arg used by s8 (fixed 32 in prod)
and flash (occupancy table candidate).
"""
from std.sys import argv
from std.time import perf_counter_ns
from std.memory import bitcast
from max.gpu.host import DeviceContext
from std.gpu import global_idx
from core.gemma4_kernels import scores_kernel, softmax_kernel, attention_kernel, attention_split_kernel, attention_merge_kernel
from core.flash_attention import flash_attention_kernel, flash_combine_kernel, FlashFloats
from core.gemma4_kernels import Floats

def fill_kernel(a: Floats, n_arg: Int64, seed_arg: Int64):
    var n = Int(n_arg); var seed = Int(seed_arg)
    var i = Int(global_idx.x)
    if i < n:
        var h = UInt32(i * 2654435761 + seed * 40503)
        h = h ^ (h >> 13); h = h * 1274126177; h = h ^ (h >> 16)
        a.unsafe_store(i, Float32(Int(h & 0xffff)) / Float32(32768.0) - Float32(1.0))

def main() raises:
    var args = argv()
    var mode = String(args[1]); var width = Int(args[2]); var count = Int(args[3])
    var capacity = Int(args[4]); var splits = Int(args[5]); var kmax = Int(args[6])
    var opath = String(args[7])
    var heads = 8
    var qsize = heads * width
    var ssize = heads * 8192
    var psize = heads * 128 * width
    var asize = qsize + ssize + psize + qsize + heads * 128 * 2
    var kvsize = capacity * width * 2
    var ctx = DeviceContext(0, api="cuda")
    var ahost = ctx.enqueue_create_host_buffer[DType.float32](asize)
    var st: UInt32 = 88172645
    for i in range(asize):
        st = st * 1103515245 + 12345
        ahost[i] = Float32(Int((st >> 16) & 0x7fff)) / Float32(16384.0) - Float32(1.0)
    var aaddrs = List[Int](); var kvaddrs = List[Int]()
    var abufs = List[type_of(ctx.enqueue_create_buffer[DType.float32](1))]()
    var kvbufs = List[type_of(ctx.enqueue_create_buffer[DType.float32](1))]()
    for _k in range(kmax):
        var ab = ctx.enqueue_create_buffer[DType.float32](asize)
        ctx.enqueue_copy(ab, ahost)
        var kb = ctx.enqueue_create_buffer[DType.float32](kvsize)
        ctx.enqueue_function[fill_kernel](Floats(unsafe_from_address=Int(kb.unsafe_ptr())), Int64(kvsize), Int64(7), grid_dim=(kvsize + 127) // 128, block_dim=128)
        aaddrs.append(Int(ab.unsafe_ptr())); kvaddrs.append(Int(kb.unsafe_ptr()))
        abufs.append(ab^); kvbufs.append(kb^)
    ctx.synchronize()
    var Q = 0; var SCORES = qsize; var PARTIALS = qsize + ssize; var OUT = PARTIALS + psize; var META = OUT + qsize
    for _round in range(4):
        var t0 = perf_counter_ns()
        for k in range(kmax):
            var a = Floats(unsafe_from_address=Int(abufs[k].unsafe_ptr()))
            var kv = Floats(unsafe_from_address=Int(kvbufs[k].unsafe_ptr()))
            var fa = FlashFloats(unsafe_from_address=Int(abufs[k].unsafe_ptr()))
            var fkv = FlashFloats(unsafe_from_address=Int(kvbufs[k].unsafe_ptr()))
            if mode == "serial" or mode == "s8":
                ctx.enqueue_function[scores_kernel](a, kv, Int64(Q), Int64(SCORES), Int64(0), Int64(capacity), Int64(width), Int64(heads), Int64(1), Int64(0), Int64(count), grid_dim=(heads * count * 32 + 127) // 128, block_dim=128)
                ctx.enqueue_function[softmax_kernel](a, Int64(SCORES), Int64(count), Int64(heads), grid_dim=(heads * 32 + 127) // 128, block_dim=128)
                if mode == "serial":
                    ctx.enqueue_function[attention_kernel](a, kv, Int64(SCORES), Int64(OUT), Int64(0), Int64(capacity), Int64(width), Int64(heads), Int64(1), Int64(0), Int64(count), grid_dim=(heads * width + 127) // 128, block_dim=128)
                else:
                    ctx.enqueue_function[attention_split_kernel](a, kv, Int64(SCORES), Int64(PARTIALS), Int64(0), Int64(capacity), Int64(width), Int64(heads), Int64(1), Int64(0), Int64(count), Int64(splits), grid_dim=(heads * splits * width + 127) // 128, block_dim=128)
                    ctx.enqueue_function[attention_merge_kernel](a, Int64(PARTIALS), Int64(OUT), Int64(width), Int64(heads), Int64(splits), grid_dim=(heads * width + 127) // 128, block_dim=128)
            elif mode == "flash":
                if width == 256:
                    ctx.enqueue_function[flash_attention_kernel[256]](fa, fkv, Int64(Q), Int64(META), Int64(PARTIALS), Int64(0), Int64(capacity), Int64(heads), Int64(1), Int64(0), Int64(count), Int64(splits), grid_dim=(heads * splits * 32 + 127) // 128, block_dim=128)
                else:
                    ctx.enqueue_function[flash_attention_kernel[512]](fa, fkv, Int64(Q), Int64(META), Int64(PARTIALS), Int64(0), Int64(capacity), Int64(heads), Int64(1), Int64(0), Int64(count), Int64(splits), grid_dim=(heads * splits * 32 + 127) // 128, block_dim=128)
                ctx.enqueue_function[flash_combine_kernel](fa, Int64(META), Int64(PARTIALS), Int64(OUT), Int64(width), Int64(heads), Int64(splits), grid_dim=(heads * width + 127) // 128, block_dim=128)
        ctx.synchronize()
        var dt = Float64(perf_counter_ns() - t0) / Float64(kmax) / 1000.0
        print("FLASHBENCH mode=" + mode + " width=" + String(width) + " count=" + String(count) + " cap=" + String(capacity) + " splits=" + String(splits) + " us_per_call=" + String(dt))
        if _round == 0:
            ctx.enqueue_copy(ahost, abufs[0]); ctx.synchronize()
            var of = open(opath, "w")
            var ob = List[UInt8]()
            for r in range(qsize):
                var u = bitcast[DType.uint32](ahost[OUT + r])
                ob.append(UInt8(u & 0xff)); ob.append(UInt8((u >> 8) & 0xff)); ob.append(UInt8((u >> 16) & 0xff)); ob.append(UInt8((u >> 24) & 0xff))
            of.write_bytes(Span(ob)); of.close()
