"""CPU-only par_for scaling check for the ported QS-1.3 pool shim
(SHIM PORT slice, Aesir Speed Commission, 2026-12-05).

GEMV-shaped workload (one E2B-class matrix-vector product per dispatch,
K=2048 x N=6144, repeated) timed at AESIR_THREADS=1 vs the A-041
choke-guard default thread count. This measures the CPU substrate
only: per the multithreading audit, host threading is worth ~0-1
ms/token on the GPU decode path; this bench makes no GPU claim.

Run like test_parallel_shim (shim built, -laesir_par linked), from
the repository root.
"""
from std.ffi import external_call
from std.memory import alloc
from std.collections import InlineArray
from core.parallel import par_cpu_count, par_for, par_refresh_config, par_thread_count
from core.generation_control import monotonic_milliseconds


def _set_env(name: String, value: String):
    var name_buf = InlineArray[Int8, 32](fill=0)
    var name_bytes = name.as_bytes()
    for i in range(len(name_bytes)):
        if i < 31:
            name_buf[i] = Int8(name_bytes[i])
    var value_buf = InlineArray[Int8, 32](fill=0)
    var value_bytes = value.as_bytes()
    for i in range(len(value_bytes)):
        if i < 31:
            value_buf[i] = Int8(value_bytes[i])
    _ = external_call["setenv", Int32](name_buf.unsafe_ptr(), value_buf.unsafe_ptr(), Int32(1))


def _gemv_worker(ctx_addr: Int64, start: Int64, end: Int64):
    var ctx = Pointer[Int64, MutUntrackedOrigin](unsafe_from_address=Int(ctx_addr))
    var input = Pointer[Float32, MutUntrackedOrigin](unsafe_from_address=Int(ctx.unsafe_load(0)))
    var matrix = Pointer[Float32, MutUntrackedOrigin](unsafe_from_address=Int(ctx.unsafe_load(1)))
    var output = Pointer[Float32, MutUntrackedOrigin](unsafe_from_address=Int(ctx.unsafe_load(2)))
    var k = Int(ctx.unsafe_load(3))
    var n = Int(ctx.unsafe_load(4))
    for j in range(Int(start), Int(end)):
        var acc = Float32(0)
        for kk in range(k):
            acc += input.unsafe_load(kk) * matrix.unsafe_load(kk * n + j)
        output.unsafe_store(j, acc)


def _run(ctx: Int64, n: Int, work: Int64, reps: Int, outbuf: Pointer[Float32, MutUntrackedOrigin]) raises -> Int:
    var started = monotonic_milliseconds()
    for _ in range(reps):
        _ = par_for[_gemv_worker](ctx, n, work)
    var elapsed = monotonic_milliseconds() - started
    var sink = Float32(0)
    for j in range(n):
        sink += outbuf.unsafe_load(j)
    if sink == Float32(12345.678):
        print("unreachable")
    return elapsed


def main() raises:
    comptime K = 2048
    comptime N = 6144
    comptime REPS = 60
    var input = alloc[Float32](K)
    var matrix = alloc[Float32](K * N)
    var out1 = alloc[Float32](N)
    var outn = alloc[Float32](N)
    var state: UInt64 = 0xBEEF
    for i in range(K * N):
        state = state * 6364136223846793005 + 1442695040888963407
        matrix.unsafe_store(i, Float32(Int(state >> 40) & 0xFF) / Float32(255.0) - Float32(0.5))
    for i in range(K):
        state = state * 6364136223846793005 + 1442695040888963407
        input.unsafe_store(i, Float32(Int(state >> 40) & 0xFF) / Float32(255.0) - Float32(0.5))
    var ctx = alloc[Int64](5)
    ctx.unsafe_store(0, Int64(Int(input)))
    ctx.unsafe_store(1, Int64(Int(matrix)))
    ctx.unsafe_store(3, Int64(K))
    ctx.unsafe_store(4, Int64(N))
    var work = Int64(K) * Int64(N)
    _set_env("AESIR_PAR_MIN_WORK", "1")
    _set_env("AESIR_THREADS", "1")
    par_refresh_config()
    ctx.unsafe_store(2, Int64(Int(out1)))
    var ms1 = _run(Int64(Int(ctx)), N, work, REPS, out1)
    _set_env("AESIR_THREADS", "0")
    par_refresh_config()
    var threads = par_thread_count()
    ctx.unsafe_store(2, Int64(Int(outn)))
    var msn = _run(Int64(Int(ctx)), N, work, REPS, outn)
    for j in range(N):
        if out1.unsafe_load(j) != outn.unsafe_load(j):
            raise Error("bench outputs differ at column " + String(j))
    print("cpus=", par_cpu_count(), " default_threads=", threads)
    print("GEMV K=2048 N=6144 reps=", REPS, " serial_ms=", ms1, " threaded_ms=", msn)
    print("per_dispatch serial_ms=", Float64(ms1) / Float64(REPS), " threaded_ms=", Float64(msn) / Float64(REPS))
    if msn > 0:
        print("speedup=", Float64(ms1) / Float64(msn))
    print("outputs bit-identical: PASS")
    ctx.unsafe_free()
    input.unsafe_free()
    matrix.unsafe_free()
    out1.unsafe_free()
    outn.unsafe_free()
