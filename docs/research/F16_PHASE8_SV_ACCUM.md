# F16-130 — Attention S·V (P·V) Accumulation at Depth

- Slice: F16-130 — Attention S·V accumulation (Gufo F16 Speed +
  Robustness campaign, Phase 8 — FP16 numerics & fidelity hardening)
- Date: 2026-12-07
- Base: Ugla main @ cf487c54d36ca48c65f393a95a739b6d59241dfc
  (ls-remote verified this tick; branch yrsa/f16-130-sv-accum)
- Machine: purpleraider (gfx1151, RDNA 3.5). Resident Gufo supervisor
  pid 3453405 verified alive before and after; never touched.
- Law: PRECISION_BOUNDS_GPU.md (F16-007) — attention output (P·V) is
  graded on ABS error, not rel; filed bound for P·V with FP32
  accumulation is abs <= 8e-8 (2x the max measured 3.97e-8 at
  K=16384, the deepest F16-007 row). Attention scores (Q·K/sqrt(D),
  D=128) filed abs bound is 1.1e-6 at K=16384 (2x measured 5.29e-7).
  Pure-FP16 accumulation is disqualifying.
- Fix owed: NONE. The F16-129 audit (ACCUM_AUDIT.md, rows B1-B9 core
  qwen/llama attention, E1-E4 gemma4 extension attention, incl.
  split-K and graph-captured variants) classified every S·V
  accumulation in core + extension as FP32-acc. No non-FP32 S·V
  accumulation was found, so this slice changes NO engine code; its
  work is the roadmap's re-measurement leg only. No output change
  exists to grade under A-111.

## Method

Kernel-level bench extending the F16-007 precision harness pattern
(`~/src/gufo-f16-bench/precision/precision_gpu.hip.cpp`): single
head, Q/K/V in F16 storage, scores accumulated in FP32, softmax in
F32 on the host from the GPU scores (engine policy), then the P·V
output measured twice — FP32 accumulate (engine policy) and pure
FP16 accumulate (contrast, proving the policy is load-bearing).
Reference: Float64 scalar loops over the EXACT stored F16 inputs
(F16-007 convention; input quantisation is an input property, not
compute error). Deterministic LCG seed 777+T (the F16-007 stream
family). Program + logs on purpleraider under
`~/src/gufo-f16-bench/sv130/` (`sv_accum.hip.cpp` sha256
71ee3cdc..., `run1.log` exit 0, DONE). Run under
`flock ~/src/.gufo-sr-gpu.lock`, MemAvailable ~115 GiB checked
before the run; resident pid recorded in resident_before.txt /
resident_after.txt in the same folder.

Shapes: sequence lengths T = 32768 and 65536 (65536 = max proven
depth, Phase 4) at head_dim D = 128 (primary — the F16-007 filing
shape) plus D = 64, 256, 512 (the other production head shapes in
the audit: Phase 4 hd64/hd512 kernels, qwen hd256 decode rows).

## Measured error vs the F64 reference (run1.log)

### P·V output, FP32 accumulate — GRADED on abs vs filed bound 8e-8

| T | D | max_abs | rms_abs | vs filed bound 8e-8 |
|---:|---:|---:|---:|:---|
| 32768 | 64 | 4.50525e-08 | 9.95394e-09 | inside |
| 32768 | 128 | 3.50860e-08 | 9.76745e-09 | inside |
| 32768 | 256 | 5.37402e-08 | 1.18011e-08 | inside |
| 32768 | 512 | 6.35044e-08 | 1.15424e-08 | inside |
| 65536 | 64 | 1.89538e-08 | 7.87384e-09 | inside |
| 65536 | 128 | 3.20434e-08 | 8.61265e-09 | inside |
| 65536 | 256 | 3.97927e-08 | 1.13935e-08 | inside |
| 65536 | 512 | 4.26670e-08 | 1.05621e-08 | inside |

No output element had |ref| >= 0.1 in any row (max_rel reported 0 by
the harness convention, same as most F16-007 P·V rows) — the abs
grade is the operative one, per the F16-007 law.

### Attention scores (Q·K/sqrt(D)), FP32 accumulate — context rows

Filed scores bound exists only for D=128: 1.1e-6 abs at K=16384.

| T | D | max_abs | note |
|---:|---:|---:|:---|
| 32768 | 64 | 3.67872e-07 | no D=64 band filed |
| 32768 | 128 | 7.36715e-07 | inside filed 1.1e-6 |
| 32768 | 256 | 7.47517e-07 | no D=256 band filed |
| 32768 | 512 | 1.10277e-06 | no D=512 band filed |
| 65536 | 64 | 4.29340e-07 | no D=64 band filed |
| 65536 | 128 | 5.65449e-07 | inside filed 1.1e-6 |
| 65536 | 256 | 8.86968e-07 | no D=256 band filed |
| 65536 | 512 | 1.35104e-06 | see observation below |

### Contrast: P·V output, pure FP16 accumulate

max_abs ranges 2.65007e-04 (T=32768, D=128) to 6.11047e-04
(T=32768, D=512) across the eight rows — roughly four orders of
magnitude above the FP32 rows. The FP32 accumulation policy remains
load-bearing at full depth, exactly as F16-007 found at K<=16384.

## Gate verdict: PASS

The graded quantity — P·V output abs error with FP32 accumulation —
is inside the F16-007 filed band (8e-8) at every measured shape and
at the max proven depth 65536 (primary shape D=128: 3.20e-08). The
error does NOT grow with sequence length across 32768 -> 65536 at
any head_dim (several rows shrink), consistent with the softmax
weights summing to 1: the P·V reduction's effective mass is bounded
independently of T when accumulation is FP32.

## Named observation (not a gate item)

Scores error grows with head_dim, as expected for a D-term dot: at
D=512 the scores max_abs reaches 1.35e-06 at T=65536, above the
1.1e-6 bound F16-007 filed — but that bound was measured and filed
at D=128 only, and F16-007 grades the attention OUTPUT on abs error,
not the scores intermediate. No D=512 scores band exists to violate.
If a future slice wants one, the 2x convention applied to this
measurement files it at 2.8e-6. The QK product path itself is
F16-133's territory (Gemma QK hardening); nothing here changes that
slice's scope.

## Scope notes

- This is a kernel-level bench of the accumulation pattern (the
  F16-007 harness method), not a full-model soak; Phase 9 owns the
  32768/65536 soaks (F16-145+).
- No engine code was changed by this slice; no ctest battery is
  owed (F16-125/126/129 doc/measurement-only pattern).
