# SAMPLER_PROFILE.md — F16-060 sampler-path profile

**Slice:** F16-060 (Phase 3). **Date:** 2026-12-02.
**Machine:** purpleraider (homelink-775910, ROG Flow Z13, gfx1151).
**Binary (profiled line):** the F16-058-line build
`~/src/gufo-f16-bench/gqa58/build-gpu/gufo`, sha256 addeb9d9…
(base a8562790). **Fixture:** E4B F16 rung, sha256
b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3
(re-verified on device). All GPU runs under the flock
~/src/.gufo-sr-gpu.lock. Evidence: ~/src/gufo-f16-bench/sampler60/
on purpleraider. Resident supervisor pid 3666125 alive before/
after, never touched.

## Method (stated plainly)

The sampler lives in three places, and each was measured where
it lives:

1. **Device leg (greedy):** the executor's `ReadArgmax` runs
   ggml `BatchedArgmaxKernel` on the device and reads back 4
   bytes/row. Measured by nix rocprofv3 kernel traces (the
   venv rocprofv3 1.3.0 emits empty traces; the nix one was
   used, per the campaign's standing lesson), bench
   `-p 128 -n 256 -r 1` at depths 0 and 2048, last-255-forwards
   segment aggregated by agg60.py (the F16-053 aggregator
   approach).
2. **Host legs (sampled modes):** core `SamplerState`
   (gufo-dev src/core/sampling.cpp) and the extension
   `Tokenizer` were compiled into a microbench (host_bench.cpp)
   and timed directly over a 262,144-float logit row — the
   E4B vocabulary — for every sampler configuration the engine
   offers, on two rows: a peaked Zipf-decayed row (next-token-
   like) and a flat broad-tail row (stress case for top-p).
3. **End-to-end:** the same binary's `bench` verb (greedy
   default; sampler flags) and a side-instance `serve llm`
   (port 18760, streamed /v1/completions, decode span timed
   client-side) run with each sampler configuration, so every
   host/device leg is also visible as a per-token delta against
   greedy on the real model with real logits. Bench depths
   0 / 2048 / 8192 (F16-004 protocol); serve at short prompt
   (the ~2048-token serve legs are a named fixture failure —
   the synthetic repeated-paragraph prompt drew an immediate
   EOS under both configurations alike; depth is covered by
   the bench legs, and sampler work is depth-independent by
   construction: it touches only the logit row).

## The denominator

Greedy decode, F16-058 binary, bench tg256 (median of reps):

| depth | tg (t/s) | wall ms/token | kernel ms/token (rocprof) | non-kernel gap |
|---|---|---|---|---|
| 0 | 21.71 | 46.06 | 44.64 | 1.42 |
| 2048 | 21.58 | 46.35 | 44.94 | 1.41 |
| 8192 | 21.29 | 46.97 | — | — |

The non-kernel gap (~1.4 ms/token) bounds ALL host work in
bench mode (493 dispatches/token of launch overhead, the
argmax readback sync, the host loop). Serve greedy streamed:
21.5 t/s (~46.4 ms/token).

## The sampler legs

### Greedy (temperature 0) — the default

- Device argmax kernels: **7.45 µs/token @d0, 7.41 @d2048**
  (rocprof; two BatchedArgmaxKernel instantiations, 1
  dispatch/token each) = **0.016%** of wall per-token time.
- Host side: the token index only. (The host greedy scan,
  used where a host row must be sampled, is 12.2–12.7 µs =
  0.03%, host_bench.)
- **Sampler share, greedy: ≈0.02%.**

### Sampled, bounded top-k — the model's own preset class

The E4B GGUF carries `general.sampling.temp = 1.0`,
`top_k = 64`, `top_p = 0.95` (read from the header). With
top_k in (0, 64] the engine takes the candidates path
(`CandidateSampling`, engine.cpp:909–914): a GPU candidates
kernel + `DistributionFromCandidates` on the host.

- Host leg: **0.94 µs/call** (64 candidates + draw).
- End-to-end delta vs greedy: bench **+0.07 ms/token
  (0.15%)** for temp 1.0 / top_k 64 / top_p 0.95; top_k 40
  +0.00 ms; serve **+0.26 ms (0.55%)**.
- Penalties on this path (penalizable tokens join the
  candidate extras): bench **+0.16 ms (0.35%)**.
- **Sampler share, preset sampled: ≈0.2–0.6%.**

### Sampled, full-row (top_k = 0) — no penalties

The request downloads the full 262,144-float row
(`ReadLogits`, 1 MiB/token) and builds the distribution on
the host.

- Linear distribution (top_p = 1): host Sample
  **0.55–0.65 ms**; e2e **+1.35 ms @d0 (2.9%),
  +1.71 ms @d2048 (3.7%)** bench; **+1.63 ms (3.5%)** serve.
- Top-p 0.95 (SelectTopP): host **0.117 ms** on the peaked
  row; e2e **+0.45 ms bench / +0.46 ms serve (1.0%)** on the
  real model. On the flat stress row the host leg alone is
  12.51 ms — the top-p keep set explodes when the
  distribution is genuinely flat; real-model rows in the
  e2e legs behaved peaked-like (the +0.45 ms above), but a
  flat enough real distribution would cost more. Filed as
  measured on both rows, not averaged away.
- **Sampler share, full-row unpenalized: 1.0–3.7%.**

### Sampled, full-row (top_k = 0) — penalties enabled

Any ONE of repeat / frequency / presence penalty triggers
the same cost class (each measured separately: 20.16 /
20.13 t/s vs 20.14 all three, bench d0).

- Host Sample+Accept, pre-trim code: **1.58 ms (peaked) /
  1.98 ms (flat)**.
- E2e delta vs greedy, pre-trim: bench **+3.57 ms @d0,
  +4.16 ms @d2048**; serve **+3.2 ms**. As a share of the
  penalized mode's own per-token time: **7.2% @d0 — over
  the 5% gate line.**
- Cause (from the code): with penalties on, the full-row
  scans called `AdjustedLogit` per token, and
  `AdjustedLogit` binary-searches the penalty table
  (`std::ranges::lower_bound` over penalty_counts_) for
  every one of the 262,144 vocabulary entries — although
  only the ≤ few-hundred history tokens are penalized.
  SampleGreedy already walks the sorted penalty list in
  lockstep ("walk them together instead of binary-searching
  the history for every vocabulary entry" — its own
  comment); the two linear-distribution scans were the
  remaining per-token searches. **This is the trim
  F16-060 banked** — see F16-060_RECORD.md.
- Post-trim: host Sample+Accept **1.07–1.09 ms** (−46%
  flat / −31% peaked); e2e **−0.56 ms/token @d0,
  −0.51 ms @d2048** vs the pre-trim binary (alternating
  A/B, medians). Residual share of the penalized mode:
  **≈6.1%** of its per-token time — still over 5%; the
  residual is the full-row machinery itself (the linear
  distribution's threaded exp pass, the 1 MiB ReadLogits
  transfer + sync, the serial penalized maximum pass,
  ~0.44–0.51 ms of penalty-attributable host work after
  the trim, and ~1.3 ms of the e2e delta not attributed
  between transfer/sync/cycle machinery). Cutting it
  further means changing how the distribution is
  constructed or routing penalized top_k=0 requests
  through the (tail-truncating) candidates path — both
  change sampling semantics, so neither was taken under
  this slice's fidelity rule. Named remainder in the
  record.

### Logprobs (only when a request asks)

Host `CollectLogprobs(top20)`: **0.90 ms (1.9%)**. Not a
default-path cost; filed for completeness.

### Detokenization

Extension `Tokenizer::TokenText`: **0.027 µs/token**;
`Decode` over spans: **0.015 µs/token** (host_bench, real
Tokenizer code, synthetic vocab of realistic piece lengths).
**Share ≈0.00006% — nothing.** The serve frame around it
(HTTP + streaming + detok together) is bounded by F16-008's
serve-vs-bench parity (≤~1% total on the control fixture)
and by this slice's serve greedy 21.5 t/s vs bench 21.71.

## A-037 comparison

A-037 (closed campaign, CPU-era census at Z13 scale) put
the sampler at **2.56%** and concluded it is NOT the
pocket. At F16 GPU on the E4B rung:

- For the configurations the serve path defaults to —
  greedy, and the model's own sampled preset (bounded
  top-k candidates path) — the combined sampling +
  detokenization share is **≤0.6%**, an order of
  magnitude under A-037's figure. **A-037's verdict
  holds, strengthened.**
- The exception A-037's census could not see: a request
  that disables top-k AND enables penalties pays the
  full-row penalty scan — **7.2%** pre-trim, **≈6.1%**
  after the trim this slice banked. That configuration
  class is the only sampler pocket found at F16 GPU
  scale, and it is a host-CPU pocket, invisible to
  kernel traces.

## Gate reading

Roadmap gate: "filed share; slices beyond measurement
only if the share exceeds 5%." The share is filed above.
It exceeds 5% in exactly one offered configuration class
(full-row + penalties), so the slice took the one trim
that was real there — the per-token penalty binary
search — with sampling semantics proven bit-identical
(F16-060_RECORD.md). Everything else is measurement.
