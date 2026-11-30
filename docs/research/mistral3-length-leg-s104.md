# S-104 ANSWERED -- mistral3 YaRN-at-length is CORRECT (2026-11-30)

Banked from the Gufo forward-work campaign, slice M1 (the
Mistral delta). Full Gufo-side record:
repo hrabanazviking/gufo-RuneForgeAI-Hacks-and-Experiments,
branch `yrsa/mistral-delta` @ 14216f7f,
docs/internal/models/ministral3/ (CENSUS.md, QUALITY.md,
BENCHMARKS.md, BASELINE.md, M1_RECORD.md stages 1-3).

## The question S-104 left open

Aesir's mistral3 runs (Ministral-3-3B-Qwen3.8-Max-Reasoning-
Distilled-i1) graded Q6_K/Q5_K_M/Q4_K_M/Q3_K_M/Q2_K/IQ2_M
CORRECT and IQ1_S coherence-class, but every battery ran at
~230 tokens: the file's YaRN (factor 16, original context
16384) was never exercised at length.

## The gate that answered it

Artifact (mainstream shape gate, pin discipline):
mistralai/Ministral-3-3B-Instruct-2512-GGUF @
eb599d408350ea2bb60452cb86be7c7b2fc28227,
Ministral-3-3B-Instruct-2512-Q4_K_M.gguf, 2,147,023,008 B,
sha256 9ed150d4367e68df0ac8e1540f6ddc65b42d0ee26378329d1ecbca60f93fc5f8.
Census: arch mistral3, 26 layers, hidden 3072, 32/8 heads,
head_dim 128, YaRN factor 16 / orig ctx 16384 / beta_fast 32 /
beta_slow 1 / log_mul 1, attention.temperature_scale 0.1,
tekken tokenizer, tied head, Q6_K embedding. Admitted in Gufo
as a variant within the llama family (config delta on the
proven F1-F5 base; binder reconciles 236/236 tensors
unchanged).

Grading: teacher-forcing on the llama.cpp CPU oracle (build
dd6b945, raw prompt, greedy), 48 graded steps per depth, Gufo
GPU forward vs the oracle at the SAME depth:

| Depth | Rank-0 | Band <= 2 | Gap (mean/max) | Free-run vs oracle |
|---|---|---|---|---|
| 4096 | 48/48 | 48/48 | 0.0 / 0.0 | 48/48, text identical |
| 8192 | 48/48 | 48/48 | 0.0 / 0.0 | 48/48, text identical |
| 16336 (+48 -> pos 16383) | 48/48 | 48/48 | 0.0 / 0.0 | 48/48, text identical |

Short gate (for completeness): band 80/80 across two prompts x
CPU/GPU; the JSON prompt graded gap exactly 0.0 on both
backends. CPU frontier cross-check at 192 tokens: top-6 order
and argmax match the oracle.

**Verdict: YaRN-at-length CORRECT -- S-104 closes.** The
boundary leg reaches position 16383, the last position inside
the original context, with the oracle's greedy token equal to
Gufo's argmax at every one of the 144 length-leg steps.

## What the leg caught on the way (family-level, banks back)

The first 4096 run failed outright (band 0/48). Bisection
isolated a race in the llama family's GPU attention kernel:
the softmax pass rewrote the shared score row in place from
every thread while other threads still read raw scores for
the max/denominator. Exact to ~pos 63 by warp lockstep luck
(which is how shorter batteries passed), corrupt from ~pos
100, degenerate by 4096. Fixed in Gufo (single-writer serial
softmax + barrier; denominator re-summed read-only) with the
regression test llama_attention_kernel_test; post-fix unit
error <= 7e-8 at all swept positions and every length leg
exact. Any Aesir-side GPU attention sharing this two-pass
in-place pattern should be audited for the same race.

## Honest limits (carried in Gufo's QUALITY.md/BASELINE.md)

- Gufo GPU context caps at 16384 positions: the attention
  score row lives in dynamic shared memory and 16384 x 4 B =
  65,536 B is exactly the gfx1151 64 KiB LDS workgroup limit
  (ctx 16448 launch failure measured). Positions beyond the
  original context -- YaRN extrapolation proper and the
  attention-temperature active region (> 16384) -- remain
  unexercised on the GPU path until an online-softmax kernel
  lands. S-104's question (correctness AT length, up to the
  YaRN boundary) is answered; beyond-boundary grading is a
  named successor road, not a silent gap.
- The CPU forward was not run at 16384 (~3-4 s/token => ~15 h);
  its correctness chain is the short gate + the 192 frontier +
  the shared rope math with the GPU path graded here.
- Speed at depth is a named pocket: Gufo HTTP pp2048 103.35
  t/s / tg128 34.20 t/s vs llama.cpp CPU 986.44 / 28.43 t/s on
  the same machine; prefill pace falls with depth under the
  serial-softmax attention.
