# T-1 tripwire: max.algorithm.parallelize vs QS-1.3 pool par_for vs serial.
# Shape = shim-port GEMV bench: K=2048 x N=6144, repeated dispatches.
from max.algorithm import parallelize
from std.memory import alloc
from core.parallel import par_for
from core.generation_control import monotonic_milliseconds

comptime K = 2048
comptime N = 6144
comptime REPS = 60

def gemv_range(inp: Pointer[Float32, MutUntrackedOrigin], mat: Pointer[Float32, MutUntrackedOrigin], outp: Pointer[Float32, MutUntrackedOrigin], start: Int, end: Int):
    for j in range(start, end):
        var acc = Float32(0)
        for kk in range(K):
            acc += inp.unsafe_load(kk) * mat.unsafe_load(kk * N + j)
        outp.unsafe_store(j, acc)

def _par_worker(ctx_addr: Int64, start: Int64, end: Int64):
    var ctx = Pointer[Int64, MutUntrackedOrigin](unsafe_from_address=Int(ctx_addr))
    var inp = Pointer[Float32, MutUntrackedOrigin](unsafe_from_address=Int(ctx.unsafe_load(0)))
    var mat = Pointer[Float32, MutUntrackedOrigin](unsafe_from_address=Int(ctx.unsafe_load(1)))
    var outp = Pointer[Float32, MutUntrackedOrigin](unsafe_from_address=Int(ctx.unsafe_load(2)))
    gemv_range(inp, mat, outp, Int(start), Int(end))

def main() raises:
    var inp = alloc[Float32](K)
    var mat = alloc[Float32](K * N)
    var out_s = alloc[Float32](N)
    var out_p = alloc[Float32](N)
    var out_m = alloc[Float32](N)
    for i in range(K):
        inp.unsafe_store(i, Float32(i % 7) * 0.01)
    for i in range(K * N):
        mat.unsafe_store(i, Float32(i % 13) * 0.001)
    var ctxbuf = alloc[Int64](3)
    ctxbuf.unsafe_store(0, Int64(Int(inp)))
    ctxbuf.unsafe_store(1, Int64(Int(mat)))
    ctxbuf.unsafe_store(2, Int64(Int(out_p)))
    var ctx_addr = Int64(Int(ctxbuf))
    # serial
    var t0 = monotonic_milliseconds()
    for _ in range(REPS):
        gemv_range(inp, mat, out_s, 0, N)
    var t1 = monotonic_milliseconds()
    print("SERIAL ms/dispatch", Float64(t1 - t0) / REPS)
    # pool par_for
    var t2 = monotonic_milliseconds()
    for _ in range(REPS):
        _ = par_for[_par_worker](ctx_addr, N, Int64(K * N))
    var t3 = monotonic_milliseconds()
    print("POOL_PAR_FOR ms/dispatch", Float64(t3 - t2) / REPS)
    # max.algorithm.parallelize
    @parameter
    def worker(i: Int):
        gemv_range(inp, mat, out_m, i, i + 1)
    var t4 = monotonic_milliseconds()
    for _ in range(REPS):
        parallelize[worker](N)
    var t5 = monotonic_milliseconds()
    print("MAX_PARALLELIZE ms/dispatch", Float64(t5 - t4) / REPS)
    var same_pm = True
    var same_sm = True
    for j in range(N):
        if out_p.unsafe_load(j) != out_s.unsafe_load(j):
            same_pm = False
        if out_m.unsafe_load(j) != out_s.unsafe_load(j):
            same_sm = False
    print("POOL_MATCHES_SERIAL", same_pm, "MAX_MATCHES_SERIAL", same_sm)
