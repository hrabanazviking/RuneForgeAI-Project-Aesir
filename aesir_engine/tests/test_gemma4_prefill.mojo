"""Real-model tiled-prefill equivalence + timing for Gemma 4 CUDA (S3).

Fidelity mode (default): full-logit exact equality between the serial
path (prefill_batch 1) and tiled admission (4 and 8) on fixed prompts,
greedy + seeded completions, restore continuation, and a mutation-free
invalid tile. Same owning CUDA context; the sequential native path is
the regression reference, exactly as in test_cuda_prefill (Llama).

Timing mode: `test_gemma4_prefill MODEL time BATCH TOKENS` restores a
fixed token stream of TOKENS ids through the admitted path and prints
the elapsed prefill milliseconds (restore needs no logits, so this is
pure prefill work, the TTFT proxy used for tuning).
"""
from std.sys import argv
from std.math import isfinite
from core.gemma4_cuda import Gemma4CUDASession
from core.flash_config import FlashConfig
from core.sampling_config import NativeSamplingConfig
from core.generation_control import monotonic_milliseconds


def run_fidelity(path: String) raises:
    var session = Gemma4CUDASession(path, 8192, prefill_batch=16, flash=FlashConfig(False))  # F-1: this test grades prefill tiles vs serial on the FP path bit-exactly; flash (default ON) is tolerance-graded and pinned OFF here, per the DP4A gate design rule for this test
    var staging = session.context.enqueue_create_host_buffer[DType.float32](session.scores_offset + session.profile.attention_heads * session.context_length)
    var reference = List[Float32]()
    var replies = List[String]()
    var saved = List[Int]()
    var prompts: List[String] = [
        "What is two plus two? Answer with one word.",
        "Write one sentence about a silver ship beneath Bifrost.",
        "Memory must preserve source evidence. " * 16 + "Explain the principle briefly.",
    ]
    for batch in [1, 4, 8, 16]:
        session.prefill_batch = batch
        for index in range(5):
            session.reset()
            var config = NativeSamplingConfig()
            if index >= 3:
                config.temperature = 0.8
                config.top_k = 20
                config.repetition_penalty = 1.2
                config.seed = 123
            session.configure_sampling(config)
            session.configure_control(300000)
            session.begin_turn(prompts[index % 3], "You are concise.", 12)
            session.context.enqueue_copy(staging, session.activations)
            session.context.synchronize()
            for token in range(session.profile.vocabulary_size):
                var value = staging[session.logits_offset + token]
                if not isfinite(value):
                    raise Error("Prefill logits are non-finite")
                if batch == 1:
                    reference.append(value)
                elif value != reference[index * session.profile.vocabulary_size + token]:
                    raise Error("Tiled prefill changed a full-model logit at batch " + String(batch))
            var text = String("")
            while session.generating:
                text += session.next_chunk()
            var result = text + "|" + session.finish_reason + "|" + String(session.generated_tokens) + "|" + String(session.position)
            if batch == 1:
                replies.append(result)
                if index == 0:
                    saved = session.conversation_tokens()
            elif result != replies[index]:
                raise Error("Tiled prefill changed seeded or greedy completion at batch " + String(batch))
    var restored_reply = String("")
    for batch in [1, 4, 8, 16]:
        session.reset()
        session.prefill_batch = batch
        session.configure_sampling(NativeSamplingConfig())
        session.restore_conversation(saved, 0)
        session.configure_control(300000)
        session.begin_turn("Repeat your previous answer in one word.", "", 8)
        var text = String("")
        while session.generating:
            text += session.next_chunk()
        if batch == 1:
            restored_reply = text
        elif text != restored_reply:
            raise Error("Tiled exact-token restore changed continuation")
    session.reset()
    session.prefill_batch = 4
    var invalid = List[Int]()
    for token in [1, 2, 3, -1]:
        invalid.append(token)
    var rejected = False
    try:
        session.prefill_tile(invalid, 0)
    except:
        rejected = True
    if not rejected or not session.healthy or session.position != 0 or session.sampler.position != 0:
        raise Error("Invalid prefill mutated healthy session state")
    print("PASS: 262144 exact serial/tiled logits x5 prompts at batches 4, 8 and 16, greedy/seeded completions, restore continuation, mutation-free invalid tile")


def run_timing(path: String, batch: Int, count: Int) raises:
    var session = Gemma4CUDASession(path, 8192, prefill_batch=batch, flash=FlashConfig(False))
    var tokens = List[Int]()
    for _ in range(count):
        tokens.append(1000)
    var started = monotonic_milliseconds()
    session.restore_conversation(tokens, 0)
    var elapsed = monotonic_milliseconds() - started
    print("TIMING batch=" + String(batch) + " tokens=" + String(count) + " prefill_ms=" + String(elapsed) + " position=" + String(session.position))


def main() raises:
    var args = argv()
    if len(args) == 2:
        run_fidelity(args[1])
    elif len(args) == 5 and args[2] == "time":
        run_timing(args[1], Int(atol(args[3])), Int(atol(args[4])))
    else:
        raise Error("usage: test_gemma4_prefill MODEL.gguf [time BATCH TOKENS]")
