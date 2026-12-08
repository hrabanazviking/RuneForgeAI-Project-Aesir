# QK PRODUCT HARDENING — F16-133 (Phase 8)

- Date: 2026-12-07. Base: Ugla main @ cf487c54d36ca48c65f393a95a739b6d59241dfc.
- Branch: yrsa/f16-133-qk-hardening. Worktree ~/src/gufo-f16-qk133 on purpleraider.
- Question (roadmap F16-133): Gemma's QK-norm carries attention scale
  1.0, so QK products run large; FP16 serving reportedly degenerates
  after ~50 tokens. Is Gemma-shape QK accumulation + softmax input
  FP32 end-to-end in the extension, and does the F16-011
  long-generation probe stay CLEAN on the E4B F16 rung?
- Method: source audit of every Gemma-shape QK path in
  extensions/gemma4 (QK-norm, score dot, softmax, merge), a
  kernel-level measurement at Gemma shapes (scale 1.0, D=256/512),
  and the frozen F16-011 probe re-run on the current tree's binary.
  Resident supervisor pid 3453405 verified alive before/after every
  run, never touched; all GPU work under the flock, serialized.

## A. The scale fact

There is no attention scale anywhere in the extension's attention:
the CPU reference states it outright — reference.cpp:182
`scores[p - lo] = s;  // attention scale is 1` (double scores,
double accumulation) — and no GPU path applies a 1/sqrt(D) factor
either (grep over hip/*.hip.cpp: the only scales are RoPE theta,
RMS scales, and q8_0 block scales). QK-norm is the only control on
score magnitude: Q and K are RMS-normalized per head before the dot
(F16-132 closed the norm-variance side: all FP32).

## B. Audit — QK-norm and Q production (all FP32)

| Path | Evidence (file:line) | Class |
|------|----------------------|-------|
| QkvPostKernel norm_rope (Q and K) | float ss sum-of-squares qkv_post.hip.cpp:189-192, float total :186, RmsScale(total, D, eps) :196; weight multiply in float | FP32 |
| QkvPost Q write | `q[d] = v[w][k]` into float* q, qkv_post.hip.cpp:259 (K is then rounded to __half / q8_0 CACHE STORAGE — storage, not accumulation; widened back before every dot, §C) | FP32 out |
| FusedQkvKernel norm_rope (F16-050 fused road) | float ss qkv_post.hip.cpp:466-469, RmsScale :473, Q write float* :529 | FP32 |
| QueryPostWaveKernel (MTP / query-only) | float ss/total kernels.hip.cpp:502-514 (mirror of the same arithmetic), Q in/out float* | FP32 |

## C. Audit — score dot + softmax, by attention path

| Path | Score dot | Softmax input / state | Class |
|------|-----------|-----------------------|-------|
| Decode single-pass (AttendKeys, kernels.hip.cpp) | float dot :738 over q_lane float and K widened __half->float (wide-load :705-735; q8 lanes dequantized to float :617-655); `const float s = WaveSum(dot)` :743 | float m_new :744, expf correction/p :745-746, WaveState{float m; float l; float acc[]} :594-598; merge in float (MergeWaves :782-792) | FP32 end-to-end |
| Decode/prefill split-K (RowSplitAttentionKernel, kernels.hip.cpp) | float dot :1291 (tile) and fmaf dot :1532 (own-key step); scores kept in float s[r] | float p[r] = expf(sr - mn) :1387-1388, float l/acc :1389-1393, own-key step float :1539-1545; partials written as float (m, l, acc) and merged by AttentionMergeKernel float acc :1614-1617 | FP32 end-to-end |
| Prefill WMMA (attention_wmma.hip.cpp) | WMMA f32-accumulate builtin :45; partial scores v8f s_acc :1218 staged to float s_lds :301, :1226 and summed across waves in float (softmax lambda :1240-1246) | running_max / running_sum float :380-381; tile softmax in float, expf / ExpNoDenorm :1253-1263 | FP32 accumulation + FP32 softmax input; two FP16 stagings named in §D |

Dispatch (kernels.hip.cpp LaunchAttentionGrouped, :1764/:1820/:1872):
prefill rows take the WMMA road first, falling back to the split
road (q8 caches) or the single-pass road; decode rows take the
split road. Every road above was audited; there is no fourth
Gemma-shape attention in the extension. (The vision encoder's
attention is a separate CLIP-shape path, head_dim 72, whose
reference computes scores in double — vision/reference.cpp:176-198;
outside this slice's Gemma-shape scope.)

## D. The two FP16 stagings on the WMMA prefill road (named, graded, not fixed)

1. **Q-fragment rounding.** The WMMA road loads Q from the FP32
   buffer and rounds each element to _Float16 fragments
   (attention_wmma.hip.cpp:365-368) because the matrix-core
   instruction consumes F16 operands; its accumulation is the f32
   WMMA builtin. K operands are the F16 cache values themselves.
   Measured cost (§E, mode 1): score max_abs 4.33e-03 (D=256) /
   5.89e-03 (D=512), probability max_abs 1.29e-04 / 4.99e-04 —
   ~350x the decode road's score error, ~2 orders above its
   probability error, and ~2 orders BELOW the FP16-accumulation
   contrast. This is an operand-rounding property of the WMMA
   instruction, not an accumulation or softmax-input defect.
2. **Probability LDS staging.** The tile softmax's probabilities
   are rounded to __half in p_lds (attention_wmma.hip.cpp:302,
   :1263) to feed the P*V WMMA; the softmax INPUT (the summed
   FP32 scores) and its running max/sum are never rounded. The
   kernel's own header states the design ("writes the binary16
   probabilities"). This is the same Mixed class as F16-129 row
   D14 (FP32 accumulation, FP16 staging between stages), which
   F16-129 already named for the F16-136 format-swap census; the
   p_lds staging joins that census here. No fix is made in this
   slice: removing either staging means abandoning the WMMA
   prefill road, a Phase 5 performance decision the probe (§F)
   gives no correctness reason to take.

## E. Measurement — Gemma-shape QK bench

Program: ~/src/gufo-f16-bench/qk133/qk133.hip.cpp (sha256
085a730a8e57d7f194f6b4e603cdbd3c65687482a6588cb63fdbf0f0050af116);
log run1.log (compile_exit=0, run_exit=0, DONE). T=16384 keys,
D in {256, 512}, scale 1.0, Q a true FP32 vector, K F16 storage,
Float64 reference over the exact stored inputs, LCG seed 777+D,
uniform [-1,1] (F16-007 convention). Modes: 0 = engine decode
policy (Q FP32 x K widened, FP32 acc); 1 = WMMA input policy
(Q rounded to F16, FP32 acc); 2 = pure FP16 accumulate (contrast).

Score ranges at scale 1.0 confirm the landmine's premise — the
products do run large: D=256 scores in [-22.73, +21.36], D=512 in
[-34.20, +28.40] over 16384 keys (a 1/sqrt(D)-scaled shape would
compress these by 16x / 22.6x).

| D | Mode | Score max_abs | Score max_rel | Prob max_abs (softmax from these scores) |
|---|------|--------------:|--------------:|------------------------------------------:|
| 256 | 0 FP32 acc | 1.21477e-05 | 4.32705e-06 | 7.57779e-07 |
| 256 | 1 Q16-in FP32 acc | 4.33172e-03 | 3.30714e-03 | 1.29301e-04 |
| 256 | 2 FP16 acc | 8.19616e-02 | 2.55594e-02 | — |
| 512 | 0 FP32 acc | 2.89473e-05 | 8.18679e-06 | 1.51899e-06 |
| 512 | 1 Q16-in FP32 acc | 5.89370e-03 | 4.05344e-03 | 4.99414e-04 |
| 512 | 2 FP16 acc | 2.02522e-01 | 7.13937e-02 | — |
| 256 | FP16-rounded scores into softmax (contrast) | — | — | 5.86302e-04 |
| 512 | FP16-rounded scores into softmax (contrast) | — | — | 1.75152e-03 |

Grading of mode 0 against F16-007's filed bounds: max_abs sits
inside the filed GEMV abs bounds at both shapes (2e-5 @K=256 is
met at 1.21e-05; 2.89e-05 @D=512 is inside the 3e-5 @K=1024 abs
bound), and max_rel sits inside the 1e-5 rel bound F16-007 filed
for K>=1024. The one exceedance is against the K=256 GEMV rel
bound (4e-6, filed at N=32 outputs): 4.33e-06 over T=16384 score
outputs — the same max-statistic N-scope caveat F16-131 filed as
F16-131-BAND-N-SCOPE; rms_abs is 1.49e-06 / 3.07e-06, so the
per-output error distribution is the filed one. The contrasts
show what the FP32 policy is holding back: FP16 accumulation
would put 0.08-0.20 absolute error into scores of magnitude ~30
(probability damage follows), and merely rounding the scores to
FP16 before the softmax — the "softmax input in FP16" failure
shape — costs 770x / 1150x the probability error of the shipped
FP32-input path. No shipped path does either.

## F. Gate — F16-011 long-generation probe on the E4B F16 rung

Identical probe (raw prompt `The old lighthouse keeper climbed
the stairs each evening and`, greedy flags exactly as F16-011,
-n 512, fresh process, THIS tree's build-gpu/gufo @ cf487c54-line;
rung sha256 b1945ca2bf4b1855... re-verified in probe.log) scored
by the frozen v2 scorer (~/src/gufo-f16-bench/longgen/
probe_longgen.py), evidence ~/src/gufo-f16-bench/qk133/probe.log
+ e4b_f16_score.json:

**Verdict: CLEAN** — 246 words, garbage_ratio 0.0041,
distinct_4gram_ratio 1.000, loop_coverage 0.0,
late_repeat_ratio 0.0, lexical_ratio 1.000, whitespace_ratio
0.1839. The stream ends at EOS on a complete essay. Every metric
is identical to the F16-027 first-light run, and the generation
body is byte-identical to F16-027's archived output (diff of the
framing-stripped files: no differences) — the QK path has not
drifted across Phases 3-7.

Fidelity (probe + A-111): against the archived llama.cpp CPU
oracle continuation (F16-027 §4), the framing-stripped Gufo
stream (242 words) is an exact word-for-word prefix of the
oracle's — first divergence at word 242, which is Gufo's own
EOS; oracle_4gram_overlap 1.000 on the stripped comparison
(e4b_f16_score_stripped.json). Rank-0 agreement at every compared
position: A-111 FAITHFUL. (The unstripped scorer reports
divergence word 0 because the gufo binary's `[Model Load]`
framing line is not part of the oracle file; F16-027 recorded
the same framing-strip convention.)

## G. Fix owed: NONE

Every Gemma-shape QK accumulation and every softmax input in the
extension is already FP32 end-to-end (§B, §C); the only FP16
touches are operand/storage stagings inherent to the WMMA and KV
cache designs (§D), graded in §E and named for F16-136. The
reported ~50-token FP16 degeneration does not reproduce on the
E4B F16 rung: the gate probe is CLEAN at the 512-token horizon
(§F). No engine code changed in this slice, so no fixture output
can move; the battery is the gemma4 ctest label on the built
tree (recorded in F16-133_RECORD.md).
