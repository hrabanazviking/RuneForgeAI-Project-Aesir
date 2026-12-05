"""S-1 verify-GEMM bit-exactness gate (Aesir Speed Commission).

The speculative verify tile must reproduce the single-token forward's
logits EXACTLY, row for row, or losslessness is fake. Two processes
(two resident sessions do not fit the 6 GB card, and a second
DeviceContext in one process deadlocks on this stack):

  serial MODEL FLASH OUT   -- forward() serially over a fixed prompt,
                              dump generated ids + the full 262144-
                              float logits row after each token, plus
                              the committed stream, as little-endian
                              binary: [n_gen, n_committed] header,
                              ids, committed ids, then rows.
  verify MODEL FLASH IN    -- fresh session, same prompt, replay the
                              recorded stream through verify_tile
                              (widths 8 and 4), compare every logits
                              row bit-for-bit and every prediction
                              against the serial continuation; then a
                              rollback check (commit a tile, roll back
                              its tail the way spec_step does, compare
                              position + committed stream).
"""
from std.sys import argv
from std.ffi import external_call
from std.math import isfinite
from core.gemma4_cuda import Gemma4CUDASession
from core.flash_config import FlashConfig
from core.spec_config import SpecConfig
from std.memory import bitcast


def prompt_tokens(session: Gemma4CUDASession) raises -> List[Int]:
    var tokens = List[Int]()
    tokens.append(session.tokenizer.vocabulary.bos_token_id)
    session.tokenizer.append_message(tokens, "user", "Write one sentence about a silver ship beneath Bifrost, then list three colours.")
    session.tokenizer.append_generation_prompt(tokens)
    return tokens^


def write_all(path: String, data: List[UInt8]) raises:
    var f = open(path, "w")
    f.write_bytes(Span(data))
    f.close()


def read_all(path: String) raises -> List[UInt8]:
    var f = open(path, "r")
    var head = f.read_bytes(8)
    var n_gen = get_i32(head, 0)
    var n_committed = get_i32(head, 4)
    var rest = f.read_bytes(4 * n_gen + 4 * n_committed + 4 * 20 * 262144)
    f.close()
    var out = List[UInt8]()
    for b in head:
        out.append(b)
    for b in rest:
        out.append(b)
    return out^


def push_i32(mut data: List[UInt8], v: Int):
    var u = UInt32(v)
    for i in range(4):
        data.append(UInt8((u >> UInt32(8 * i)) & 0xFF))


def get_i32(data: List[UInt8], off: Int) -> Int:
    var u: UInt32 = 0
    for i in range(4):
        u |= UInt32(data[off + i]) << UInt32(8 * i)
    return Int(u.cast[DType.int32]())


def push_f32(mut data: List[UInt8], v: Float32):
    var u = bitcast[DType.uint32](v)
    for i in range(4):
        data.append(UInt8((u >> UInt32(8 * i)) & 0xFF))


def get_f32(data: List[UInt8], off: Int) -> Float32:
    var u: UInt32 = 0
    for i in range(4):
        u |= UInt32(data[off + i]) << UInt32(8 * i)
    return bitcast[DType.float32](u)


def run_serial(path: String, flash_on: Bool, out_path: String) raises:
    var vocab = 262144
    var sref = Gemma4CUDASession(path, 8192, flash=FlashConfig(flash_on), spec=SpecConfig(True))
    var toks = prompt_tokens(sref)
    var staging = sref.context.enqueue_create_host_buffer[DType.float32](sref.scores_offset + sref.profile.attention_heads * sref.context_length)
    for i in range(len(toks) - 1):
        _ = sref.forward(toks[i], False)
    var pending = sref.forward(toks[len(toks) - 1], True)
    var data = List[UInt8]()
    push_i32(data, 20)
    push_i32(data, 0)  # committed count patched below via second header slot
    var ids = List[Int]()
    for step in range(20):
        ids.append(pending)
        sref.context.enqueue_copy(staging, sref.activations)
        sref.context.synchronize()
        for v in range(vocab):
            push_f32(data, staging[sref.logits_offset + v])
        if step < 19:
            pending = sref.forward(pending, True)
    var committed = sref.committed_tokens.copy()
    # header: [20, len(committed)], then ids, then committed, then rows;
    # rows were appended before committed was known, so rebuild in order:
    var out = List[UInt8]()
    push_i32(out, 20)
    push_i32(out, len(committed))
    for t in ids:
        push_i32(out, t)
    for t in committed:
        push_i32(out, t)
    for b in data[8:]:
        out.append(b)
    write_all(out_path, out)
    print("SERIAL DONE gen=", len(ids), "committed=", len(committed))


def run_verify(path: String, flash_on: Bool, in_path: String) raises:
    var vocab = 262144
    var data = read_all(in_path)
    var n_gen = get_i32(data, 0)
    var n_committed = get_i32(data, 4)
    var gen = List[Int]()
    for i in range(n_gen):
        gen.append(get_i32(data, 8 + 4 * i))
    var ref_committed = List[Int]()
    for i in range(n_committed):
        ref_committed.append(get_i32(data, 8 + 4 * n_gen + 4 * i))
    var rows_off = 8 + 4 * n_gen + 4 * n_committed
    var sver = Gemma4CUDASession(path, 8192, flash=FlashConfig(flash_on), spec=SpecConfig(True))
    var toks = prompt_tokens(sver)
    for i in range(len(toks) - 1):
        _ = sver.forward(toks[i], False)
    var pending = sver.forward(toks[len(toks) - 1], True)
    if pending != gen[0]:
        raise Error("prompt-tail prediction diverged between sessions")
    var spec_stage = sver.context.enqueue_create_host_buffer[DType.float32](16 * vocab)
    var tile1 = List[Int]()
    for j in range(8):
        tile1.append(gen[j])
    var start1 = sver.position
    var preds = sver.verify_tile(tile1, 8)
    sver.spec_kv_commit(start1, 8, 8)
    sver.context.enqueue_copy(spec_stage, sver.spec_logits)
    sver.context.synchronize()
    for j in range(8):
        for v in range(vocab):
            if spec_stage[j * vocab + v] != get_f32(data, rows_off + 4 * ((j + 1) * vocab + v)):
                raise Error("verify row " + String(j) + " logit " + String(v) + " differs from serial (flash_on=" + String(flash_on) + ")")
        if preds[j] != gen[j + 1]:
            raise Error("verify prediction " + String(j) + " != serial next token")
    print("TILE8 EXACT")
    var tile2 = List[Int]()
    for j in range(4):
        tile2.append(gen[8 + j])
    var start2 = sver.position
    var preds2 = sver.verify_tile(tile2, 4)
    sver.spec_kv_commit(start2, 4, 4)
    sver.context.enqueue_copy(spec_stage, sver.spec_logits)
    sver.context.synchronize()
    for j in range(4):
        for v in range(vocab):
            if spec_stage[j * vocab + v] != get_f32(data, rows_off + 4 * ((9 + j) * vocab + v)):
                raise Error("verify-4 row " + String(j) + " logit " + String(v) + " differs from serial")
        if preds2[j] != gen[9 + j]:
            raise Error("verify-4 prediction " + String(j) + " != serial next token")
    print("TILE4 EXACT")
    var ref_position = (n_committed + 1)  # serial committed includes gen0..gen18; position == len(committed)
    if sver.position != n_committed - 7:
        raise Error("position bookkeeping mismatch after tiles: " + String(sver.position) + " vs " + String(n_committed - 7))
    var tile3 = List[Int]()
    for j in range(8):
        tile3.append(gen[12 + j])
    var start3 = sver.position
    _ = sver.verify_tile(tile3, 8)
    sver.spec_kv_commit(start3, 7, 8)
    sver.position -= 1
    _ = sver.committed_tokens.pop()
    if sver.position != n_committed or len(sver.committed_tokens) != n_committed:
        raise Error("rollback state mismatch")
    for i in range(n_committed):
        if sver.committed_tokens[i] != ref_committed[i]:
            raise Error("rollback committed stream mismatch at " + String(i))
    print("PASS spec verify bit-exact: flash_on=" + String(flash_on) + " rows 12 x 262144 exact, preds exact, rollback exact")


def main() raises:
    var args = argv()
    if len(args) != 5:
        raise Error("usage: test_gemma4_spec_verify MODEL serial|verify FLASH(0|1) FILE")
    var flash_on = args[3] == "1"
    if args[2] == "serial":
        run_serial(args[1], flash_on, args[4])
    elif args[2] == "verify":
        run_verify(args[1], flash_on, args[4])
    elif args[2] == "specgen_on":
        run_specgen(args[1], True, args[4])
    elif args[2] == "specgen_on_k3":
        run_specgen(args[1], True, args[4], 3)
    elif args[2] == "specgen_off":
        run_specgen(args[1], False, args[4])
    elif args[2] == "deep_serial":
        run_deep_serial(args[1], args[4], 520)
    elif args[2] == "deep_verify":
        run_deep_verify(args[1], args[4], 520)
    elif args[2] == "deep4_serial":
        run_deep_serial(args[1], args[4], 400)
    elif args[2] == "deep4_verify":
        run_deep_verify(args[1], args[4], 400)
    else:
        raise Error("mode must be serial or verify")


def deep_tokens(count: Int) -> List[Int]:
    var toks = List[Int]()
    var pat = [236764, 669, 3823, 8864, 37423, 1024, 506, 31770]
    for i in range(count):
        toks.append(pat[i % 8])
    return toks^


def run_deep_serial(path: String, out_path: String, depth: Int) raises:
    var vocab = 262144
    var s = Gemma4CUDASession(path, 8192, flash=FlashConfig(False), spec=SpecConfig(True))
    s.restore_conversation(deep_tokens(depth), 0)
    var staging = s.context.enqueue_create_host_buffer[DType.float32](s.scores_offset + s.profile.attention_heads * s.context_length)
    var data = List[UInt8]()
    push_i32(data, 24)
    push_i32(data, 0)
    var pending = s.forward(1234, True)
    var ids = List[Int]()
    for step in range(24):
        ids.append(pending)
        s.context.enqueue_copy(staging, s.activations)
        s.context.synchronize()
        for v in range(vocab):
            push_f32(data, staging[s.logits_offset + v])
        if step < 23:
            pending = s.forward(pending, True)
    var out = List[UInt8]()
    push_i32(out, 24)
    push_i32(out, len(s.committed_tokens))
    for t in ids:
        push_i32(out, t)
    for b in data[8:]:
        out.append(b)
    write_all(out_path, out)
    print("DEEP SERIAL DONE depth", depth)


def run_deep_verify(path: String, in_path: String, depth: Int) raises:
    var vocab = 262144
    var data = read_all(in_path)
    var n_gen = get_i32(data, 0)
    var gen = List[Int]()
    for i in range(n_gen):
        gen.append(get_i32(data, 8 + 4 * i))
    var rows_off = 8 + 4 * n_gen
    var s = Gemma4CUDASession(path, 8192, flash=FlashConfig(False), spec=SpecConfig(True))
    s.restore_conversation(deep_tokens(depth), 0)
    var pending = s.forward(1234, True)
    if pending != gen[0]:
        raise Error("deep anchor diverged")
    var anchor_stage = s.context.enqueue_create_host_buffer[DType.float32](s.scores_offset + s.profile.attention_heads * s.context_length)
    s.context.enqueue_copy(anchor_stage, s.activations)
    s.context.synchronize()
    for v in range(vocab):
        if anchor_stage[s.logits_offset + v] != get_f32(data, rows_off + 4 * v):
            raise Error("anchor row differs (state after restore diverges, tile innocent)")
    print("ANCHOR ROW EXACT depth", depth)
    var spec_stage = s.context.enqueue_create_host_buffer[DType.float32](16 * vocab)
    var tile = List[Int]()
    for j in range(8):
        tile.append(gen[j])
    var tstart = s.position
    var preds = s.verify_tile(tile, 8)
    s.spec_kv_commit(tstart, 8, 8)
    s.context.enqueue_copy(spec_stage, s.spec_logits)
    s.context.synchronize()
    for j in range(8):
        for v in range(vocab):
            if spec_stage[j * vocab + v] != get_f32(data, rows_off + 4 * ((j + 1) * vocab + v)):
                raise Error("deep tile row " + String(j) + " logit " + String(v) + " differs at depth " + String(depth))
        if preds[j] != gen[j + 1]:
            raise Error("deep tile pred " + String(j) + " differs")
    print("DEEP TILE EXACT depth", depth)
    var tile2 = List[Int]()
    for j in range(8):
        tile2.append(gen[8 + j])
    var start_pos = s.position
    _ = s.verify_tile(tile2, 8)
    s.spec_kv_commit(start_pos, 3, 8)
    s.position = start_pos + 3
    for _ in range(5):
        _ = s.committed_tokens.pop()
    var after = s.forward(gen[8 + 3], True)
    s.context.enqueue_copy(anchor_stage, s.activations)
    s.context.synchronize()
    for v in range(vocab):
        if anchor_stage[s.logits_offset + v] != get_f32(data, rows_off + 4 * ((8 + 3 + 1) * vocab + v)):
            raise Error("post-rollback row logit " + String(v) + " differs (restore unsound at depth)")
    if after != gen[8 + 3 + 1]:
        raise Error("post-rollback prediction differs")
    print("PASS deep: tile exact at depth", depth, ", rollback restore sound")


def read_text(path: String) raises -> String:
    var data = read_all(path)
    var out = String("")
    for b in data:
        out += chr(Int(b))
    return out^


def run_specgen(path: String, spec_on: Bool, prefix: String, kmax: Int = 7) raises:
    var system = read_text(prefix + ".system")
    var user = read_text(prefix + ".user")
    var s = Gemma4CUDASession(path, 8192, flash=FlashConfig(True), spec=SpecConfig(spec_on, kmax))
    var t0 = monotonic_ns()
    s.begin_turn(user, system, 4096)
    var chunks = 0
    while s.generating and chunks < 20000:
        _ = s.next_chunk()
        chunks += 1
    var dt = Float64(monotonic_ns() - t0) / 1e9
    print("SPECGEN spec_on=", spec_on, "generated", s.generated_tokens, "wall_s", dt, "rounds", s.spec_rounds, "accepted", s.spec_accepted, "proposed", s.spec_proposed, "muted", s.spec_muted)



def monotonic_ns() raises -> Int:
    var ts = InlineArray[Int64, 2](fill=0)
    if external_call["clock_gettime", Int32](Int32(1), ts.unsafe_ptr()) != 0:
        raise Error("clock")
    return Int(ts[0]) * 1000000000 + Int(ts[1])
