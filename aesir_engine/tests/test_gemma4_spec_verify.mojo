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
    var preds = sver.verify_tile(tile1, 8)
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
    var preds2 = sver.verify_tile(tile2, 4)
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
    _ = sver.verify_tile(tile3, 8)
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
    else:
        raise Error("mode must be serial or verify")
