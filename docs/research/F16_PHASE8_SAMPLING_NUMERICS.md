# F16-137 — Sampling numerics: distribution tests vs an F64 reference

Phase 8. Gate: distributions match within the filed tolerance;
greedy path untouched. Fidelity: statistical band, PRE-REGISTERED
below — written before any test in this slice was run.

## Census: where the sampling math actually lives

Core host sampler (`src/core/sampling.cpp`, `SamplerState` /
`SamplingDistribution` / `BuildDistribution`):

- Temperature division: `(logit - maximum) / temperature` computed
  in **double** everywhere (`SoftmaxWeights`, `ApplyTopP`,
  `TopPKeep`, `SampleLinearRow`, `LogitRow::ExactSoftmaxSum`).
  Logits arrive as float and are widened before any arithmetic.
- Top-p cumulative sums: double accumulators (`ApplyTopP`,
  `SelectTopP`). `SelectTopP` first tries `LogitRow::
  ApproxSoftmaxSum` — the one float path: float exp polynomial
  (`sampling_logit_row.cpp`, AccurateExp/CoarseExp) producing a
  *bracket* [low, high]; if the bracket cannot decide the keep
  count it falls back to the exact double sum (F16-134 proved the
  bracket contains the exact sum).
- Top-k: integer partial_sort on (logit, token) — no rounding.
- Min-p: double threshold `temperature * log(min_p)` vs double
  logit differences.
- Draw: double cumulative walk over double weights
  (`SamplingDistribution::Sample`, `SampleLinearRow`).

Other samplers censused (grep for half/float-exp over their
sources): gemma4 extension `proposal_sampler.hpp` /
`mtp_sampling.hpp`, minimax_h3 `sampling.cpp`, deepseek_v4_flash
`runtime/sampling.cpp`, qwen3_tts `sampling.cpp`, qwen
`kernels/sample.hip` — no FP16 arithmetic in any of them; they
share or mirror the core double/float-widened pattern. The only
place F16 precision can enter the distribution is the *logits
themselves* (an F16 model's lm_head output widened to float),
which is input quantization, measured as an annex below.

## Production settings (from code, not assumption)

- `SamplingConfig` defaults: temperature 0 (greedy), top_k 0,
  top_p 1.0, min_p 0 (`src/core/sampling.hpp`).
- In-tree provider presets (`src/core/text_sampling_defaults.hpp`,
  Qwen38 + DeepSeekV4Flash): thinking-on temperature 1.0,
  top_p 0.95 (Qwen38 adds top_k 20); thinking-off (Qwen38)
  temperature 0.7, top_p 0.8, top_k 20.
- Serve validation caps temperature at 2.0, top_p in [0,1]
  (`src/cli/serve/sampling_request.hpp`).

Tested production configurations:
P1 = T 1.0, top_p 0.95, top_k 0; P2 = T 0.7, top_p 0.8,
top_k 20; P3 = T 1.0, top_p 1.0, top_k 0 (full-row linear path);
plus greedy T=0.

## Pre-registered bands (filed BEFORE running)

1. Distribution exactness: for every (row, config) case, the
   production distribution's kept-token SET equals the F64
   reference set exactly, and every kept probability matches the
   F64 reference to absolute 1e-9 (double arithmetic; two orders
   above the F16-007 GEMV filed bound, far below any F16 effect).
2. Empirical chi-square: N = 120,000 draws per case from the
   production `SamplerState` (fixed seed per case). Bins = kept
   tokens with expected count >= 10; all rarer kept tokens pooled
   into one tail bin (standard chi-square practice, decided
   here, not after seeing counts). PASS per case iff the
   chi-square upper-tail p-value >= 1e-3 (df = bins - 1). Nine
   cases => family-wise false-reject risk ~0.9% at this alpha.
3. Tail check (inside band 2's pooling, reported separately):
   the pooled tail bin's observed count must lie within
   +/- 4 sigma (binomial sigma on the pooled expected mass) of
   expected — the direct probe for tail skew.
4. Greedy untouched: T=0 draws equal the row argmax on every
   row, and this slice changes no engine source file (diffstat
   is the proof: test + doc + CMake registration only).
5. Annex (measurement, not gate): F16-rounding the input logits
   shifts per-token probabilities; reported as max abs shift and
   max relative shift for tokens with p >= 1e-3. Pre-registered
   expectation from F16 ulp (2^-11 relative on logits): relative
   shift <= 1% at T >= 0.7 for p >= 1e-3. Exceeding it files a
   named finding, it does not silently pass.

## Results

Run 2026-12-07 (purpleraider, gfx1151 host CPU paths; evidence
~/src/gufo-f16-bench/sampler137/: run.log, ctest.log, direct.log).

- Distribution exactness: kept-set exact in all 9 cases;
  per-token max abs diff vs the F64 reference = 0 (bit-equal at
  double precision as printed by the test) — inside the 1e-9
  band with full margin.
- Chi-square (N=120,000/case): p-values A8: P1 0.136, P2 0.262,
  P3 0.777; B64tail: P1 0.731, P2 0.398, P3 0.908; C32uni:
  P1 0.083, P2 0.406, P3 0.642. Minimum p = 0.083 >> the
  pre-registered 1e-3 floor. PASS all 9.
- Tail: the only pooled tail bin (B64tail/P3, full row) expected
  77.47 draws, observed 70, z = 0.85 (band 4 sigma). PASS.
  At P1/P2 the top-p filter itself trims the tail (kept 9 and 2
  of 64 on B64tail) — the full-row P3 case is the tail probe.
- Greedy: T=0 draws = argmax, 300/300 across the three rows;
  this slice changes no engine source (test + doc + CMake only).
- Annex F16-logit rounding (B64tail): max relative probability
  shift for p >= 1e-3 = 9.4e-4 at T=1.0 and 6.7e-4 at T=0.7;
  max abs shift 3.2e-6 / 8.4e-7 — an order under the
  pre-registered 1% expectation. The F16 skew premise resolves
  to: sampler math is double end-to-end; F16 enters only via
  the logits and moves probabilities by < 0.1% relative.
- Battery: ctest 3/3 (sampling_numerics_test + neighbours
  sampling_test, minimax_h3_sampling_test), rc=0; direct run
  rc=0. Resident supervisor pid 3453405 alive before/after,
  never touched; MemAvailable ~115 GiB; GPU flock held only
  by the build/test run, free at the end.

**Gate verdict: PASS.** No skew found, no engine fix needed,
no named findings.
