"""dp4a kernel vs FP block matvec on real tensors, synthetic input."""
from std.sys import argv
from core.gemma4_cuda import Gemma4CUDASession, LOGITS, SCORES
from core.dp4a_config import Dp4aConfig

def run(mut session: Gemma4CUDASession, name: String, cls: Int, cols: Int) raises:
    var staging = session.context.enqueue_create_host_buffer[DType.float32](session.partials_offset + session.profile.attention_heads * 32 * 512)
    for i in range(cols):
        staging[i] = Float32((i * 7) % 29 - 14) / 16.0
    session.context.enqueue_copy(session.activations, staging)
    session.context.synchronize()
    session.matvec(name, 0, LOGITS)
    session.context.enqueue_copy(staging, session.activations)
    session.context.synchronize()
    var rows = session.model.tensors[name].rows
    var expected = List[Float32]()
    for r in range(rows):
        expected.append(staging[LOGITS + r])
    for i in range(cols):
        staging[i] = Float32((i * 7) % 29 - 14) / 16.0
    session.context.enqueue_copy(session.activations, staging)
    session.context.synchronize()
    session.matvec_dp4a(name, 0, LOGITS, cls, 0)
    session.context.enqueue_copy(staging, session.activations)
    session.context.synchronize()
    var worst: Float32 = 0
    var worst_exp: Float32 = 0
    for r in range(rows):
        var d = staging[LOGITS + r] - expected[r]
        var ad = d if d >= 0 else -d
        if ad > worst:
            worst = ad
            worst_exp = expected[r]
    print(name, "kind", session.model.tensors[name].kind, "rows", rows, "max_abs_diff", worst, "at_exp", worst_exp)

def main() raises:
    var args = argv()
    var session = Gemma4CUDASession(args[1], 512, dp4a=Dp4aConfig(enabled=True))
    run(session, "blk.0.ffn_up.weight", 0, 1536)
    run(session, "blk.0.ffn_down.weight", 1, 6144)
    run(session, "blk.0.attn_output.weight", 2, 2048)
    run(session, "blk.5.ffn_down.weight", 1, 6144)
    run(session, "blk.5.ffn_gate.weight", 0, 1536)
    run(session, "blk.20.attn_output.weight", 2, 4096)
    print("UNIT DONE")
