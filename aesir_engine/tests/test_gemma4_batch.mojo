"""B-1 batched-serving per-sequence identity gate (Aesir Speed Commission).

One batch-enabled session (size 2, flash default ON): two long
prompts (prefill > 700 tokens, so decode crosses the 512-slot
local ring wrap with shared-KV layers live -- the S-1 danger zone)
are generated GREEDY through the single-sequence path
(begin_turn/next_chunk) and through batch_generate, in both
sequence orders. Every answer must be BYTE-IDENTICAL across paths
and orders, with equal finish reasons: any cross-sequence KV
contamination, region aliasing, or row-mixing in the batched
projections shows up here as a text divergence.

usage: test_gemma4_batch MODEL
"""
from std.sys import argv
from core.gemma4_cuda import Gemma4CUDASession
from core.batch_config import BatchConfig


def long_prompt(tag: String) -> String:
    var sentence = "The " + tag + " ship crossed the cold fjord at dawn, carrying cedar, iron, dried fish, and a crew that sang low songs about the road home. "
    var out = String("Summarize the voyage log for the ") + tag + String(" ship in your own words, then keep describing the voyage in detail: ")
    for _ in range(48):
        out += sentence
    return out


def single(mut session: Gemma4CUDASession, prompt: String, max_tokens: Int) raises -> String:
    session.reset()
    session.begin_turn(prompt, "", max_tokens)
    var answer = String("")
    while session.status().generating:
        answer += session.next_chunk()
    var st = session.status()
    return answer + "|FIN=" + st.finish_reason + "|GEN=" + String(st.generated_tokens)


def main() raises:
    var args = argv()
    if len(args) != 2:
        raise Error("usage: test_gemma4_batch MODEL")
    var session = Gemma4CUDASession(args[1], 8192, batch=BatchConfig(True, 2))
    var pa = long_prompt("silver")
    var pb = long_prompt("iron")
    var ref_a = single(session, pa, 256)
    print("REF A done")
    var ref_b = single(session, pb, 256)
    print("REF B done")
    var prompts = List[String]()
    prompts.append(pa)
    prompts.append(pb)
    var systems = List[String]()
    systems.append(String(""))
    systems.append(String(""))
    var limits = List[Int]()
    limits.append(256)
    limits.append(256)
    var out = session.batch_generate(prompts, systems, limits, 600000)
    var got_a = out[0].answer + "|FIN=" + out[0].finish_reason + "|GEN=" + String(out[0].generated_tokens)
    var got_b = out[1].answer + "|FIN=" + out[1].finish_reason + "|GEN=" + String(out[1].generated_tokens)
    if got_a != ref_a:
        raise Error("BATCH A diverged from single-sequence A")
    print("BATCH AB: A identical")
    if got_b != ref_b:
        raise Error("BATCH B diverged from single-sequence B")
    print("BATCH AB: B identical")
    var prompts2 = List[String]()
    prompts2.append(pb)
    prompts2.append(pa)
    var out2 = session.batch_generate(prompts2, systems, limits, 600000)
    var got_b2 = out2[0].answer + "|FIN=" + out2[0].finish_reason + "|GEN=" + String(out2[0].generated_tokens)
    var got_a2 = out2[1].answer + "|FIN=" + out2[1].finish_reason + "|GEN=" + String(out2[1].generated_tokens)
    if got_a2 != ref_a or got_b2 != ref_b:
        raise Error("BATCH BA (swapped order) diverged")
    print("PASS batch identity: greedy A/B byte-identical single vs batch, both orders, deep (prefill>512, decode across ring wrap)")
