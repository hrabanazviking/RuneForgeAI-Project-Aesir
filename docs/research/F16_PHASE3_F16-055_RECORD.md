# F16-055 RECORD — Attention-epilogue fusion

**Verdict: GATE PASS — kernel count improves by exactly the
fused amount (−42 launches/token, one per layer) and tg
improves at both depths by a small, consistent margin at the
edge of noise (+0.14% @ d0, +0.07% @ d2048); total kernel time
is flat.** Filed honestly: this is a launch-count win, not a
bandwidth win — the epilogue's arithmetic was never the pocket,
and no larger gain is claimed. (Original crew built the slice
and landed the battery; keeper finisher crew inspected the
change, ran the missing A/B + profile legs, and banked it,
2026-12-02 ~18:10 EST.)

**Branch/commit:** `yrsa/f16-055-attn-epilogue` @ `28af0af4`
(full `28af0af429367191d107e2f9ac720a5dabdc20bc`; fork
ls-remote verified; base F16-054 `46d7c1bc`, zero remote-diff
at push; worktree ~/src/gufo-f16-epilogue55; 6 files
+352/−10: hip/attn_epilogue.hip.cpp + hip/attn_epilogue.hpp
new, hip/executor.{cpp,hpp}, extension.cmake,
tests/kernel_ops_test.cpp). Evidence:
~/src/gufo-f16-bench/epi55/ on purpleraider (ab_*.log +
ab_state.txt + ab.done, prof_d0/prof_d2048 traces + agg55.txt
+ prof_state.txt + prof.done, ctest_cpu.log, gpu_battery.log,
gpu_model.log). New binary sha256
`41a27713451e5f258e71dce31d16ac4352f9cc7b727888dba1b38bd9571b1558`;
OLD (F16-054 build) sha256
`99c5c39ac9d288a80731f8a87749643e068bfeb1902945d7004950699b1494ab`;
fixture E4B F16 rung sha256
`b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3`
(re-verified in ab_state.txt / prof_state.txt).

## Design

`LaunchAttnOutputEpilogue` fuses the attention-output
projection GEMV and the PostAttentionNorm residual finish into
ONE launch for a single dense decode row:

- o[i] = Σ_k W[i][k]·attn[k] (binary16 W, FP32 attn), computed
  one block per output row with HalfGemvKernel's own
  accumulation order (256-value units interleaved over the
  block's eight waves, fixed xor tree, partials in wave order);
- each block writes o[i], takes an atomic completion ticket on
  a caller-owned device counter (zero-initialized once at
  Executor construction, in its own scratch slot); the LAST
  block runs the epilogue over the finished o row, reproducing
  PostAttentionNormKernel<1024>'s reduction order exactly
  (1024 virtual lanes emulated on the 256 threads: per-lane
  register sums in j order, xor shuffle tree per wave, wave
  partials in wave order), then resets the counter to zero
  before retiring, so the same counter serves every later
  launch on the stream;
- x[i] += o[i]·rms(o)·post_norm[i]; h[i] = x[i]·rms(x)·
  next_norm[i] — the residual add and the FFN input norm are
  the epilogue, not a second launch.

**Admission is narrow, by name** (executor + op both check):
single row (n == 1), not prefill, not the half path, not MoE,
not dense-half-only, no WMMA pack owed on either side
(ffn_pack.hi == nullptr && attn_pack.hi == nullptr), attn_output
is F16 with rows == hidden dim; the op itself additionally
requires dim ∈ [1, 6144], k % 256 == 0, k ≤ 4096, counter !=
nullptr, and returns false WITHOUT launching otherwise. Every
refused shape keeps the Project + PostAttentionNorm pair,
unchanged. Graph decode stays OFF for this slice's A/B
(GUFO_GRAPH_DECODE unset; the path is opt-in `=1` only).

## Gate numbers

**Kernel count (the gate's first leg).** Nix rocprofv3 kernel
trace, agg55.py (the F16-053 aggregator, output repointed),
decode segment = last 255 forwards, E4B F16 rung: **492.99
dispatches/token at BOTH d0 and d2048, vs 534.99 on the
F16-051-line binary (F16-053 census, same method) — −42.00,
exactly one per layer.** PostAttentionNormKernel is absent
from the NEW trace; AttnOutputEpilogueKernel appears at
42.00/token. Total kernel time 45.879 ms/token @ d0 (vs
45.836 filed by F16-053 on the pre-fusion line, +0.09% —
flat) and 46.970 @ d2048; the epilogue kernel itself is
2.945 ms/token @ d0 (42 × 70.12 µs avg — the attn-output GEMV
read it absorbed, at the shape's streaming rate).

**tg A/B (the gate's second leg).** Alternating A/B under the
GPU flock, graph flag off, OLD = F16-054 build 99c5c39a…,
NEW = epi55 build 41a27713…, warm-up pair discarded:
d0 OLD 21.09 / 21.09 / 21.10 (median 21.09) → NEW 21.14 /
21.11 / 21.12 (median 21.12), **+0.14%**; d2048 OLD 20.63 /
20.63 → NEW 20.65 / 20.64, **+0.07%**. Every NEW rep ≥ every
OLD rep at both depths; the margin is at the edge of the
rig's noise and is filed as such — the gate's "kernel count
and tg both improve" is met literally, with the kernel count
carrying the verdict.

## Fidelity — A-111 FAITHFUL

New audit `CheckAttnEpilogue` in tests/kernel_ops_test.cpp
(inside gemma4.kernel_ops, Passed in the GPU battery): the
fused op vs LaunchHalfGemv + PostAttentionNorm across o, the
residual-updated x, and the normed h on the E4B
attention-output shape family (dim 2560 × k 2048, dim 2560 ×
k 4096, dim 512 × k 512) — worst error < 1e-4 band on all
three outputs (both paths share the GEMV accumulation order
and the norm reduction order, so agreement is near bit level;
the band only absorbs cross-TU rounding). The audit also
requires loud refusal without launch for k = 128 and
dim = 8192, and verifies the completion counter is back at
zero after the launch.

## Battery

CPU ctest 18/18; GPU no-model ctest 36/36 exit 0
(gemma4.kernel_ops Passed, incl. the new audit); GPU
model-backed 35/36 — sole failure gemma4.artifact, the
documented pre-existing failure — no growth. Resident Gufo
supervisor pid 3666125 alive before/after every leg, never
touched; flock free at close; MemAvailable ~115 GiB.

**Phase 3: 047–055 banked; next F16-056.** F16-045 still open
on Volmarr's word.
