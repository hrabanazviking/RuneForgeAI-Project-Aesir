# F16-050 RECORD — Fused QKV + RoPE + QK-norm

**Verdict: GATE PASS — BANKED as an honest filed wash on tg**
(finisher crew, 2026-12-02 ~14:20 EST; the first crew landed all
gate legs by 13:44 and stalled at banking — keeper re-dispatch
14:12 EST; this crew inspected the diff, re-aggregated the final
profile from disk, and banked it).

**Branch/commit:** `yrsa/f16-050-fused-qkv` @
`083633592c54cb2e93788c0b705d3fc3ead5b9ce` on fork
hrabanazviking/gemma4-gufo-extension (fetch + remote-diff first —
local base == fork F16-049 tip 7af40c9, zero diff; explicit refspec
push `HEAD:refs/heads/yrsa/f16-050-fused-qkv`; ls-remote verified
08363359…). 4 files, +536/−2: `hip/qkv_post.hip.cpp`,
`hip/kernels.hpp`, `hip/executor.cpp`, `tests/kernel_ops_test.cpp`.

## The change (inspected from the diff before banking)

`FusedQkvKernel<256|512>` + `FusedQkvPost` in `qkv_post.hip.cpp`:
one block per section (Q heads, then K heads, then V heads)
computes that head's fused binary16 [q | k | v] GEMV row-block
from the FP32 activation row and applies QkvPost's own norm /
RoPE / cache-store arithmetic from registers/LDS, so the FP32
[q | k | v] intermediate is never materialized and the separate
QkvPost launch is gone. The executor takes the fused path only
when `fuse_qkv` admission holds — single row, single segment,
no siblings, fused F16 `attn_qkv`, head_dim 256 or 512,
cols % 256 == 0, cols ≤ 4096, rows == QDim + KvDim (+ KvDim when
the layer carries its own V rows) — and every other shape keeps
the existing Project + QkvPost two-kernel path. Admission inside
`FusedQkvPost` is loud: it throws `std::invalid_argument` naming
the failed condition rather than silently falling back.

Fidelity: the GEMV phase walks each output's 256-value units in
increasing order in one wave — the F16-049 LDS reassociation of
HalfGemvKernel's slice-interleaved order — so the slice is
graded in the **A-111 band with that reassociation named**, not
byte-identical. The post phase is QkvPost's own arithmetic in
QkvPost's own wave mapping. The slice's own test
(`CheckFusedQkv` in `tests/kernel_ops_test.cpp`) is a
silent-no-op audit: it compares fused vs LaunchHalfGemv +
QkvPost on the E4B section shapes (dim 256 sliding/half,
256 sliding/q8, 512 global/half, 512 global/q8, and the
derived-key rotated store at 64 pairs), requiring Q error
< 2e-3, half K/V error < 5e-3, dequantized q8 K/V error < 0.05
— a skipped norm, rope, or cache store would diverge by orders
of magnitude more — and requires rows == 2 to be refused by
name. An intermediate iteration failed that audit
(`kernel_ops_test4.log`, 13:25: fused sliding q8 K error 5.82);
the final source passes it (`kernel_ops_test5.log` PASS, and
gemma4.kernel_ops Passed in the GPU battery below).

## Gate (roadmap): kernel count per decode step drops by the fused amount (rocprofv3 launch census); end-to-end tg gain or an honest filed wash. Fidelity: byte-identical or A-111 with the reassociation named

Evidence ~/src/gufo-f16-bench/fuse50/ on purpleraider. Real E4B
F16 rung (sha256 b1945ca2…, re-verified in ab_state.txt).
Binaries: OLD = gemv49 binary 8c80ceff… (the F16-049 base);
NEW = fuse50 binary 0837fbd2… (ab_state.txt).

**Launch census (rocprofv3, agg50.py; before = prof_before_d0,
after = prof_after_d0, re-aggregated by this crew from the CSVs):**

| | before d0 | after d0 (final) |
|---|---|---|
| dispatches / token | 600.99 | **576.99 (−24.00)** |
| total kernel ms / token | 48.033 | 48.190 (+0.33%, noise) |
| QkvPostKernel / token | 24.00 (20×256 + 4×512) | **0** |
| FusedQkvKernel / token | 0 | 24.00 (20×256 @ 96.94 µs + 4×512 @ 187.88 µs) |
| QKV-grid HalfGemv / token | 42.00 @ 78.06 µs | 18.00 @ 61.59 µs |
| HalfGemv total / token | 212.00 | 188.00 |

The drop is exactly the fused amount: the 24 QkvPost launches
per token are gone, and the 24 QKV-projection GEMV launches for
the fused layers are absorbed into the 24 FusedQkv launches
(net −24/token). QueryPostWave (MTP draft layers) is untouched,
as designed. An earlier v1 profile (agg_after.txt, 13:17,
FusedQkv<512> @ 1425 µs, 64.86 ms/token) was a superseded
iteration — the final binary's profile (prof_v2_d0 13:26 and
prof_after_d0 13:32, agreeing within noise) is the one graded.

**End-to-end tg — HONEST WASH (run_ab.sh, alternating, warm-ups
discarded, under the flock):**

| depth | OLD (8c80ceff) | NEW (0837fbd2) | Δ |
|---|---|---|---|
| d0 tg256 (×3 each) | 20.07 / 20.06 / 20.06 (mean 20.063) | 20.07 / 20.06 / 20.07 (mean 20.067) | **+0.02% — wash** |
| d2048 tg256 (×2 each) | 19.58 / 19.57 (mean 19.575) | 19.58 / 19.58 (mean 19.580) | **+0.03% — wash** |

No tg gain is claimed. The fusion removes 24 launches/token
and the FP32 QKV intermediate's materialize-then-read traffic,
but the fused kernel's per-section cost (96.94 / 187.88 µs)
matches the separate GEMV + QkvPost cost it replaces, and total
kernel time per token is unchanged within noise (48.03 →
48.19 ms). The gate's wash clause is the verdict basis. (An
earlier quick A/B pair, q_*.log, scattered 20.06–21.13 t/s and
was superseded by the formal alternating run_ab.sh set above.)

**Fidelity (A-111):** FAITHFUL in the A-111 band with the
reassociation named above; the CheckFusedQkv audit passes on
all five section configurations in the final binary (see the
change section), and the model-backed battery below passes
with no failure-set growth.

## Battery (failure set must not grow vs F16-039/041 baseline)

Builds in ~/src/gufo-f16-bench/fuse50/ (build-gpu against the
final source; battery ran 13:33–13:44):

- CPU `ctest -L gemma4` (build-cpu): **18/18** (gemma4.artifact
  skipped, no model env), exit 0 (ctest_cpu.log).
- GPU `ctest -L gemma4` (build-gpu, under flock): **35/35**,
  exit 0 — gemma4.kernel_ops Passed (gpu_battery2.log).
- GPU model-backed `ctest -L gemma4` (E4B F16 rung): **34/35** —
  sole failure gemma4.artifact, the documented pre-existing
  failure (gpu_model2.log).

**Failure set: no growth.** Resident supervisor pid 3666125
verified alive before (ab_state.txt / battery logs), and by
this crew before and after banking, never touched; GPU flock
free at close; MemAvailable ~115 GiB throughout. F16-045 not
approached.
