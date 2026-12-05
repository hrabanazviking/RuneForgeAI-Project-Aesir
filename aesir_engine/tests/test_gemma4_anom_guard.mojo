"""CT-1: ANOM sliding-window prefix-reuse guard, boundary proof (Gemma 4).

The ANOM defect (fixed eaec87c4): Gemma 4 local layers store KV in a
512-slot ring (cache_kernel: slot = position % capacity), so a cached
turn longer than 512 positions has overwritten its own early local KV.
begin_turn must refuse prefix reuse whenever the cached turn exceeds
the window, and must keep admitting it at or below the window (the
short-turn cache win S4 bought). This test drives the real session on
a real model at both sides of the boundary:

  SHORT (cached <= 512): identical repeat reuses prompt_tokens - 1
    slots and its reply is byte-identical to the fresh reply.
  LONG (cached > 512): identical repeat reuses 0 slots and its reply
    is byte-identical to the fresh reply (full re-prefill, no
    corrupted ring reads).
  AFTER-LONG: a short prompt following a >512 cached turn also gets
    reuse 0 -- the guard keys on the cached turn's length, which is
    the quantity the ring overwrote.

Greedy sampling throughout, so byte-identity is the oracle.
"""
from std.sys import argv
from core.gemma4_cuda import Gemma4CUDASession
from core.sampling_config import NativeSamplingConfig


def run_turn(mut session: Gemma4CUDASession, prompt: String,
             system: String, max_tokens: Int) raises -> String:
    session.begin_turn(prompt, system, max_tokens)
    var text = String("")
    while session.generating:
        text += session.next_chunk()
    return text + "|" + session.finish_reason + "|" + String(session.generated_tokens)


def long_prompt() -> String:
    var s = String("")
    for _ in range(48):
        s += "The harbour bell rings over the cold northern water at dawn. "
    s += "In one word, what time of day is it?"
    return s


def main() raises:
    var args = argv()
    if len(args) != 2:
        raise Error("usage: test_gemma4_anom_guard <real-model.gguf>")
    var session = Gemma4CUDASession(args[1], 8192, prefix_cache=True)
    session.configure_control(300000)
    var system = "You are concise."
    var short = "What is two plus two? Answer with one word."

    # SHORT side: fresh, then identical repeat must reuse all but the
    # final prompt token (guard admits cached <= window).
    var short_fresh = run_turn(session, short, system, 16)
    var short_prompt_tokens = session.prompt_tokens
    session.reset()
    var short_cached = len(session.cached_tokens)
    print("short: prompt_tokens", short_prompt_tokens, "cached", short_cached)
    if short_cached > 512:
        raise Error("short case must sit at or below the 512 window")
    var short_repeat = run_turn(session, short, system, 16)
    print("short repeat: reused", session.reused_prompt_tokens)
    if session.reused_prompt_tokens != short_prompt_tokens - 1:
        raise Error("short repeat did not reuse the admitted prefix")
    if short_repeat != short_fresh:
        raise Error("short repeat reply differs from fresh reply")
    session.reset()

    # LONG side: fresh long turn (>512 committed positions), then the
    # identical repeat must reuse nothing and still answer identically.
    var prompt = long_prompt()
    var long_fresh = run_turn(session, prompt, system, 16)
    var long_prompt_tokens = session.prompt_tokens
    session.reset()
    var long_cached = len(session.cached_tokens)
    print("long: prompt_tokens", long_prompt_tokens, "cached", long_cached)
    if long_cached <= 512:
        raise Error("long case must exceed the 512 window")
    var long_repeat = run_turn(session, prompt, system, 16)
    print("long repeat: reused", session.reused_prompt_tokens)
    if session.reused_prompt_tokens != 0:
        raise Error("guard admitted reuse beyond the sliding window")
    if long_repeat != long_fresh:
        raise Error("long repeat reply differs from fresh reply")
    session.reset()

    # AFTER-LONG: the >512 turn is still the cached one; a short prompt
    # must also see reuse 0 (guard keys on cached length).
    if len(session.cached_tokens) <= 512:
        raise Error("after-long case lost the long cached turn")
    _ = run_turn(session, short, system, 16)
    print("after-long short: reused", session.reused_prompt_tokens)
    if session.reused_prompt_tokens != 0:
        raise Error("guard admitted reuse from an over-window cached turn")
    session.reset()
    print("PASS: ANOM guard boundary -- reuse admitted at cached <= 512, refused at cached > 512, replies byte-identical on both sides")
