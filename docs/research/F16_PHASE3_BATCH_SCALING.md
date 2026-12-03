# BATCH SCALING — F16-061 batched-decode F16 efficiency

Measured 2026-12-02 (worker crew) on purpleraider with the new
end-to-end batched-decode bench `gemma4_batch_decode_bench`
(tools/batch_decode_bench.cpp, branch yrsa/f16-061-batched-decode)
driving `Session::DecodeBatch` — B independent sessions of one
model, one shared verification forward per step, greedy, no MTP
drafter loaded, one token per session per step. This closes the
gap F16-049 named: no end-to-end batched-decode tg bench existed
in the tree; its batched leg was graded at kernel level only.

Fixture: E4B F16 rung, sha256
b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3
(re-verified on device this slice). Base: extension
a8562790 (F16-058 line). Roofline denominator 242.2 GB/s
(F16-001). Protocol: F16-004 depth stated with every number;
median of 3 reps, 8 warm-up steps discarded per run, distinct
deterministic prompt per session, gen 128 tokens.

## Depth: prompt 128, decode positions 128–256

| batch | step ms | agg tok/s | per-token ms | per-token cost vs batch 1 |
|---|---|---|---|---|
| 1 | 46.45 | 21.53 | 46.45 | 100% |
| 2 | 46.96 | 42.59 | 23.48 | 50.5% |
| 4 | 51.60 | 77.53 | 12.90 | **27.8%** |
| 8 | 96.11 | 83.24 | 12.01 | 25.9% |

## Depth: prompt 2048, decode positions 2048–2176

| batch | step ms | agg tok/s | per-token ms | per-token cost vs batch 1 |
|---|---|---|---|---|
| 1 | 46.59 | 21.46 | 46.59 | 100% |
| 2 | 47.47 | 42.12 | 23.74 | 50.9% |
| 4 | 52.40 | 76.34 | 13.10 | **28.1%** |
| 8 | 99.29 | 80.57 | 12.41 | 26.6% |

**Gate: PASS** — per-token cost at batch 4 is 27.8% (d128) /
28.1% (d2048) of batch-1 cost, well under the 60% bar, at both
depths. Step time is flat 1→2, +11% at 4: weight reads are
genuinely shared (one LaunchHalfGemv call at rows=B serves all
sessions' projections per layer).

## The batch-8 limiter (first superlinear term, profile-named)

Step time nearly doubles 4→8 (+86% d128, +90% d2048) while
per-token cost barely improves. rocprofv3 kernel traces
(prof_b4 / prof_b8, 264 steps each, plen 128) show identical
GEMV dispatch counts per step at rows 4 and 8 (FusedSwiGlu
42/step, generic HalfGemv 168/step, LDS 2/step, ShortK 42/step)
but per-launch durations roughly double:

| kernel | rows 4 µs/launch | rows 8 µs/launch | Δ | VGPR 4→8 |
|---|---|---|---|---|
| HalfGemvKernel (generic) | 94.50 | 199.11 | +111% | 48→88 |
| FusedSwiGluKernel | 457.25 | 844.59 | +85% | 64→88 |
| HalfGemvLdsKernel | 2955.30 | 4143.39 | +40% | 56→96 |
| HalfGemvShortKKernel | 11.15 | 13.55 | +22% | 32→40 |

Total kernel time per step: 50.6 ms (batch 4) → 94.5 ms
(batch 8), matching the wall step times — the effect is
GPU-side, not host overhead. The generic and fused GEMV
kernels carry one accumulator + one activation vector per
activation row in registers with no cross-row activation
staging; at rows=8 their VGPR footprint (88/lane) halves wave
occupancy on gfx1151, and per-launch time doubles at constant
weight bytes. The LDS-staged kernel — which stages each
256-value activation unit once per 8-output-row block —
degrades least (+40%), consistent with that diagnosis.
**Named limiter for batch 8: register/occupancy growth in
the non-staged GEMV kernels (HalfGemvKernel +
FusedSwiGluKernel at kRows=8).** A fix is a kernel restructure
in the F16-049 family (activation staging / row-chunked
accumulation for the generic + fused kernels); it is NOT
taken in this slice — the gate passes on the batch-4 clause,
and F16-049's microbench already showed naive LDS staging
loses on the small-m shapes the generic kernel serves
(attn_out −27…−34%), so the restructure needs its own slice
and its own A/B. Filed as the Phase 3 remainder for batch ≥ 8.

## LDS batched path reachability (F16-049 inheritance check)

F16-049's LDS dispatch (rows ≥ 2, k % 256 == 0, k ≤ 4096,
m ≥ 8192) IS reached in end-to-end batched decode:
HalfGemvLdsKernel<4> and HalfGemvLdsKernel<8> appear in the
traces at exactly 2 launches/step (528 dispatches / 264
steps) — the lm_head plus the one other admitted m ≥ 8192
shape. Rows=2 takes the same dispatch branch by code
inspection (not separately traced).

## Fidelity (A-111)

Per-sequence greedy outputs at batch 2/4/8 are **byte-identical
(token-for-token equal)** to the same sessions' solo batch-1
runs, at both depths, all sessions, gen 128 — stronger than
the A-111 band requires. (Harness note: an early version of
this bench compared warm-up-offset sequences and reported
spurious DIFFs; the filed runs use a separate no-warm-up
fidelity pass aligned from token 0. Zero DIFF lines in the
final logs.)

Evidence on purpleraider: ~/src/gufo-f16-bench/batch61/
(bench2_d128.log, bench2_d2048.log, prof_b4/, prof_b8/,
agg61.txt, state2.txt; first-run logs bench_d128.log /
bench_d2048.log carry the same timing with the superseded
fidelity comparison).
