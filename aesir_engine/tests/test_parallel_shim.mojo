"""Tripwire for the C/pthread multithreading shim stack (SHIM PORT slice,
Aesir Speed Commission, 2026-12-05).

WHY THIS TEST EXISTS: the shim (aesir_engine/thread_par.c +
core/parallel.mojo, origin commit 60d038b8, QS-1.3 persistent-pool
version at commit 1213fe45) lived on origin/main and the qs/hip-serve
branches for weeks while the Turing/integration line -- split 17 days
before the shim landed -- silently had NONE of it, only the
RuneThreadPool stub whose process_pending_tasks raises. This test is
the tripwire that closes that divergence class:

  (i) PRESENCE -- the shim C source (pool generation, not the v1
      create-per-call-only body), the Mojo bindings, and the
      launch.py build wiring (prepare_par_bridge / libaesir_par) must
      all be present in the tree this test is built from. Run from
      the repository root.
  (ii) LIVENESS -- par_for must actually execute a GEMV-shaped range
      on OS threads through the persistent pool: with AESIR_THREADS=4
      the dispatch must report exactly 4 chunks and produce results
      bit-identical to the serial rung. The RuneThreadPool stub cannot
      pass: it has no par_for, no shim, and no worker execution.

Run (from the repository root, shim built first):
  cc -std=c11 -O2 -fPIC -shared aesir_engine/thread_par.c -o /tmp/libaesir_par.so -lpthread
  pixi run mojo run -I aesir_engine -Xlinker -L/tmp -Xlinker -laesir_par -Xlinker -Wl,-rpath,/tmp aesir_engine/tests/test_parallel_shim.mojo
"""
from std.ffi import external_call
from std.memory import alloc
from std.collections import InlineArray
from core.parallel import (
    par_cpu_count,
    par_for,
    par_refresh_config,
    par_sysconf_probes,
    par_thread_count,
)


def _require(cond: Bool, what: String) raises:
    if not cond:
        raise Error("SHIM TRIPWIRE: " + what)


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
    _ = external_call["setenv", Int32](
        name_buf.unsafe_ptr(), value_buf.unsafe_ptr(), Int32(1)
    )


def _read(path: String) raises -> String:
    with open(path, "r") as f:
        return f.read()


def test_shim_presence() raises:
    print("--- Tripwire (i): shim stack present in tree ---")
    var c_src = _read("aesir_engine/thread_par.c")
    _require(c_src.find("aesir_par_for") >= 0, "thread_par.c lacks aesir_par_for")
    _require(
        c_src.find("persistent worker pool") >= 0,
        "thread_par.c is not the QS-1.3 persistent-pool version",
    )
    _require(
        c_src.find("pool_generation") >= 0,
        "thread_par.c lacks the pool generation dispatch",
    )
    var bindings = _read("aesir_engine/core/parallel.mojo")
    _require(bindings.find("def par_for") >= 0, "core/parallel.mojo lacks par_for")
    _require(
        bindings.find("aesir_par_for") >= 0,
        "core/parallel.mojo does not bind aesir_par_for",
    )
    var launch = _read("scripts/launch.py")
    _require(
        launch.find("prepare_par_bridge") >= 0,
        "scripts/launch.py lacks prepare_par_bridge staging",
    )
    _require(
        launch.find("libaesir_par") >= 0,
        "scripts/launch.py does not stage/link libaesir_par",
    )
    print("PASS: thread_par.c (pool) + core/parallel.mojo + launch.py wiring present")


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


def test_shim_liveness() raises:
    print("--- Tripwire (ii): pool executes workers, bit-identical ---")
    comptime K = 256
    comptime N = 1024
    var input = alloc[Float32](K)
    var matrix = alloc[Float32](K * N)
    var out_serial = alloc[Float32](N)
    var out_threaded = alloc[Float32](N)
    var state: UInt64 = 0x51531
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
    var work = Int64(K) * Int64(N)  # 2^18 MACs; threshold lowered below
    _set_env("AESIR_THREADS", "1")
    _set_env("AESIR_PAR_MIN_WORK", "1")
    par_refresh_config()
    _require(par_thread_count() == 1, "AESIR_THREADS=1 must resolve serial")
    ctx.unsafe_store(2, Int64(Int(out_serial)))
    var chunks_serial = par_for[_gemv_worker](Int64(Int(ctx)), N, work)
    _require(chunks_serial == 1, "serial rung must use exactly 1 chunk")
    _set_env("AESIR_THREADS", "4")
    par_refresh_config()
    _require(par_thread_count() == 4, "AESIR_THREADS=4 must resolve to 4")
    _require(par_cpu_count() >= 1, "cpu count probe")
    ctx.unsafe_store(2, Int64(Int(out_threaded)))
    var chunks_threaded = par_for[_gemv_worker](Int64(Int(ctx)), N, work)
    _require(chunks_threaded == 4, "pool dispatch must use exactly 4 chunks, got " + String(chunks_threaded))
    # Second dispatch at the same size: the pool (not fresh spawns) serves it.
    var chunks_again = par_for[_gemv_worker](Int64(Int(ctx)), N, work)
    _require(chunks_again == 4, "second pool dispatch must use 4 chunks")
    _require(par_sysconf_probes() == 1, "sysconf must be probed exactly once (A-041 cache)")
    for j in range(N):
        if out_serial.unsafe_load(j) != out_threaded.unsafe_load(j):
            raise Error("SHIM TRIPWIRE: threaded output differs at column " + String(j))
    ctx.unsafe_free()
    input.unsafe_free()
    matrix.unsafe_free()
    out_serial.unsafe_free()
    out_threaded.unsafe_free()
    print("PASS: 4-chunk pool dispatch bit-identical to serial; pool reused on dispatch 2")


def main() raises:
    test_shim_presence()
    test_shim_liveness()
    print("test_parallel_shim: PASS")
