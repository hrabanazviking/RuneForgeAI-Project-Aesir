"""FLASH fidelity-gate probe (F-1; DP4A design legs 1/2/4) (design sections 2 and 4).

Modes (args: MODEL MODE PROMPTFILE SYSTEMFILE):
  probe -- 65 scored positions (prompt-final + 64 greedy decode steps),
      FP path vs flash path on one session (config flipped between
      passes, the prefill-test pattern). Prints one PROBE line plus one
      UNEXPLAINED line per decided-position flip.
  long  -- 512-token greedy generations on both paths. Prints one
      LONG line with first-divergence data.
Prompts go through the production chat-template path (begin_turn);
steps are then driven via forward() so the full 262,144 post-softcap
logits can be read after every step.
"""
from std.sys import argv
from max.gpu.host import HostBuffer
from std.math import exp, log
from core.gemma4_cuda import Gemma4CUDASession
from core.flash_config import FlashConfig, flash_config_from_spec
from core.sampling_config import NativeSamplingConfig

comptime VOCAB = 262144

def read_file(path: String) raises -> String:
    with open(path, "r") as f:
        return f.read()

def top2(staging: HostBuffer[DType.float32], base: Int, mut top1: Int, mut top1v: Float32, mut top2v: Float32):
    top1 = -1
    top1v = Float32(-1e30)
    top2v = Float32(-1e30)
    for t in range(VOCAB):
        var v = staging[base + t]
        if v > top1v:
            top2v = top1v
            top1v = v
            top1 = t
        elif v > top2v:
            top2v = v

def main() raises:
    var args = argv()
    if len(args) != 5 and len(args) != 6 and len(args) != 7:
        raise Error("usage: probe MODEL probe|long PROMPTFILE SYSTEMFILE [SPEC] [STEPS]")
    var spec = String("on") if len(args) == 5 else args[5]
    var mode = args[2]
    var prompt = read_file(args[3])
    var system = read_file(args[4])
    var session = Gemma4CUDASession(args[1], 8192, prefill_batch=8, prefix_cache=False, flash=FlashConfig(enabled=True))
    session.configure_sampling(NativeSamplingConfig())
    session.configure_control(1200000)
    var staging = session.context.enqueue_create_host_buffer[DType.float32](session.logits_offset + VOCAB)
    var base = session.logits_offset
    if mode == "probe" or mode == "probetf":
        var teacher_forced = mode == "probetf"
        var fp_logits = List[Float32]()
        var fp_tokens = List[Int]()
        var fp_gaps = List[Float32]()
        for path in range(2):
            if path == 0:
                session.flash = FlashConfig(enabled=False)
            if path == 1:
                session.flash = flash_config_from_spec(spec)
            session.begin_turn(prompt, system, 80)
            var positions = 65
            var agree = 0
            var rank_le2 = 0
            var rank_le5 = 0
            var kl_sum: Float64 = 0
            var kls = List[Float64]()
            var max_delta: Float32 = 0
            var flips = 0
            var unexplained = 0
            for pos in range(positions):
                session.context.enqueue_copy(staging, session.activations)
                session.context.synchronize()
                var top1 = 0
                var top1v = Float32(0)
                var top2v = Float32(0)
                top2(staging, base, top1, top1v, top2v)
                if path == 0:
                    for t in range(VOCAB):
                        fp_logits.append(staging[base + t])
                    fp_tokens.append(top1)
                    fp_gaps.append(top1v - top2v)
                else:
                    var fb = pos * VOCAB
                    if top1 == fp_tokens[pos]:
                        agree += 1
                    else:
                        flips += 1
                        if fp_gaps[pos] >= Float32(0.10):
                            unexplained += 1
                            print("UNEXPLAINED pos", pos, "gap", fp_gaps[pos], "fp_token", fp_tokens[pos], "flash_token", top1)
                    var target = fp_logits[fb + top1]
                    var rank = 1
                    var mx_fp = fp_logits[fb]
                    var mx_dp = staging[base]
                    for t in range(VOCAB):
                        if fp_logits[fb + t] > mx_fp:
                            mx_fp = fp_logits[fb + t]
                        if staging[base + t] > mx_dp:
                            mx_dp = staging[base + t]
                    var sum_fp: Float64 = 0
                    var sum_dp: Float64 = 0
                    for t in range(VOCAB):
                        sum_fp += exp(Float64(fp_logits[fb + t] - mx_fp))
                        sum_dp += exp(Float64(staging[base + t] - mx_dp))
                    var lse_fp = Float64(mx_fp) + log(sum_fp)
                    var lse_dp = Float64(mx_dp) + log(sum_dp)
                    var kl: Float64 = 0
                    for t in range(VOCAB):
                        var fv = Float64(fp_logits[fb + t])
                        var dv = Float64(staging[base + t])
                        if fp_logits[fb + t] > target:
                            rank += 1
                        var dd = fv - dv
                        var ad = dd if dd >= 0 else -dd
                        if ad > Float64(max_delta):
                            max_delta = Float32(ad)
                        kl += exp(fv - lse_fp) * ((fv - lse_fp) - (dv - lse_dp))
                    if rank <= 2:
                        rank_le2 += 1
                    if rank <= 5:
                        rank_le5 += 1
                    kl_sum += kl
                    kls.append(kl)
                if pos < 8:
                    print("TOK path", path, "pos", pos, "token", top1)
                if pos + 1 < positions:
                    if teacher_forced and path == 1:
                        session.pending_token = session.forward(fp_tokens[pos], True)
                    else:
                        session.pending_token = session.forward(session.pending_token, True)
            session.generating = False
            session.reset()
            if path == 1:
                for i in range(len(kls)):
                    for j in range(i + 1, len(kls)):
                        if kls[j] < kls[i]:
                            var tmp = kls[i]
                            kls[i] = kls[j]
                            kls[j] = tmp
                var p95 = kls[(95 * len(kls)) // 100]
                print("PROBE positions", positions, "agree", agree, "rank_le2", rank_le2, "rank_le5", rank_le5, "kl_mean", kl_sum / Float64(positions), "kl_p95", p95, "max_delta", max_delta, "flips", flips, "unexplained_flips", unexplained)
    elif mode == "long":
        var steps = 512 if len(args) != 7 else Int(atol(args[6]))
        var fp_tokens = List[Int]()
        var fp_gaps = List[Float32]()
        for path in range(2):
            if path == 0:
                session.flash = FlashConfig(enabled=False)
            if path == 1:
                session.flash = flash_config_from_spec(spec)
            session.begin_turn(prompt, system, steps + 16)
            var tokens = List[Int]()
            var gaps = List[Float32]()
            for pos in range(steps):
                session.context.enqueue_copy(staging, session.activations)
                session.context.synchronize()
                var top1 = 0
                var top1v = Float32(0)
                var top2v = Float32(0)
                top2(staging, base, top1, top1v, top2v)
                tokens.append(top1)
                gaps.append(top1v - top2v)
                if pos + 1 < steps:
                    session.pending_token = session.forward(session.pending_token, True)
            session.generating = False
            session.reset()
            if path == 0:
                fp_tokens = tokens.copy()
                fp_gaps = gaps.copy()
            else:
                var first_div = -1
                var agree_count = 0
                for i in range(steps):
                    if tokens[i] == fp_tokens[i]:
                        agree_count += 1
                    elif first_div < 0:
                        first_div = i
                var gap = Float32(-1) if first_div < 0 else fp_gaps[first_div]
                var ftok = -1 if first_div < 0 else fp_tokens[first_div]
                var dtok = -1 if first_div < 0 else tokens[first_div]
                print("LONG first_div", first_div, "gap_at_div", gap, "fp_token", ftok, "flash_token", dtok, "total_agree", agree_count, "of", steps)
    else:
        raise Error("unknown mode: " + mode)
