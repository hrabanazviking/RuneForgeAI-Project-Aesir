# F16-053 RECORD — Decode kernel-launch census + graph eligibility

**Verdict: GATE PASS — BANKED as a census-only record, ZERO
code changes** (finisher crew, 2026-12-02 ~15:35 EST). The
original F16-053 crew's profile driver finished clean but the
crew timed out before analysis; this finisher banked the
slice from the traces already on disk — no GPU profile was
re-run.

**Branch/commit:** none — measurement-only, exactly as
F16-052 banked. The source checkout
~/src/gufo-f16-stream52 @ 5172ff8c was read, not modified.
Gate document: LAUNCH_CENSUS.md in this folder. Evidence:
~/src/gufo-f16-bench/launch53/ on purpleraider (run.sh,
state.txt, run.done, prof_d0/ + prof_d2048/ traces,
agg53.py + agg53.txt + agg53_result.json added by this
finisher).

## Provenance of the evidence (verified from disk)

- launch53/run.done present; run_driver.log: warm=0,
  prof_d0=0, prof_d2048=0 (all legs exit 0, 2026-12-02
  15:12–15:13 EST, under the GPU flock per run.sh).
- state.txt pins: binary sha256
  `d873bb6cf93ad8bdf69edee17c5112bca45da91e…` (the F16-051
  build, branch yrsa/f16-051-fused-swiglu @ 5172ff8c) and
  the E4B F16 rung sha256 `b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3`
  — both match the tasking pins exactly.
- Traces: prof_d0/prof_kernel_trace.csv 138,993 lines
  (138,992 KERNEL_DISPATCH rows); prof_d2048 140,235 lines
  (140,234 rows). Non-empty, well-formed, nix rocprofv3.

## Headline results (full tables in LAUNCH_CENSUS.md)

- **534.99 dispatches per decode token at d0 AND at d2048**;
  kernel time 45.836 ms/token @d0, 46.945 ms/token @d2048;
  22 distinct kernel names.
- **≈12.48 launches per layer per step** (42 layers; ~524
  per-layer + ~11 once-per-token launches). The roadmap's
  "36 × ~10" premise is stale on both factors.
- **Cross-check vs F16-051: exact.** F16-051 filed 534.99
  dispatches/token on this binary (F16-052 re-measured
  534.99); this census reproduces 534.99 at both depths and
  kernel time within 0.06% of F16-051's 45.861 ms/token.
  There is no discrepancy to explain — the launch count is
  depth-invariant; depth moves durations and one grid
  dimension only.

## Eligibility breaks named (each with cost, in LAUNCH_CENSUS.md)

- **B1 — Split-K variable grid (the hard break):**
  RowSplitAttentionKernel's grid Z (chunk_blocks) is
  computed host-side from depth (hip/kernels.hip.cpp
  :1563–1593); the trace shows it stepping 1→2 inside the
  d0 run and 2→3 inside the d2048 run. A captured graph
  freezes grids, so plain replay goes stale at every
  split-count threshold. Cost: 84 launches/token (split +
  merge), 2.32 ms/token @d0 / 3.38 ms/token @d2048.
  F16-054 fix: bucketed depth / fixed split count per
  capture + re-capture on bucket change; the merge kernel's
  `splits` *argument* is exec-node updatable — only the
  grid is frozen.
- **B2 — Per-token host synchronization:** every step ends
  in ReadArgmax's D2H + hipStreamSynchronize
  (hip/executor.cpp:2061–2073; called per step from
  engine.cpp:1256, :1961). Capture cannot span the sync;
  the recoverable prize is bounded by the non-kernel gap,
  ≈1.58 ms/token @d0 / ≈1.53 ms/token @d2048 (wall period
  from F16-052's tg minus this census's kernel time).
  F16-054 fix: the roadmap's K8 device-resident state.
- **B3 — Per-token H2D token upload + runtime copies:**
  Forward opens with a hipMemcpyAsync from a host vector
  (hip/executor.cpp:893–894); 4 __amd_rocclr_copyBuffer
  dispatches/token (≈10.7 µs/token) ride inside the decode
  segment. Fix: device-resident token buffer (K8 again).
- **B4 — Latent capture hazard (no measured cost):** the
  copy-runs realloc path (hip/executor.cpp:1796–1804) syncs
  + frees mid-stream if capacity grows; it did not fire
  per-token here, but would abort a capture if it fired
  inside one. Fix: pre-size before capturing.

**Examined and cleared, with evidence, in the census:** all
other kernels' grids are depth-invariant; scratch is 0
except RowSplit<512>'s constant 324 B; no device-side
launches; the attention launcher's multi-row template
branches are prefill/speculative, not decode; **a
mid-forward host sync was looked for and is not evidenced**
— no sync fires between the forward's first and last launch
on the greedy decode path. No graph-capture code exists in
the executor today (zero hipGraph/BeginCapture hits @
5172ff8c) — F16-054 starts from zero, as its roadmap text
assumes.

## Gate (roadmap): LAUNCH_CENSUS.md; every eligibility break named with its cost. Fidelity: census only

**PASS.** LAUNCH_CENSUS.md names every break found (B1–B4)
with its cost in launches/token and µs-or-ms/token, names
the slice that must fix each (F16-054, via its K8
device-resident work + depth bucketing), and plainly files
the claims that could not be evidenced (mid-forward sync —
absent; multi-row branches — not a decode break). Fidelity
is census-only by construction: no code changed, no branch,
no push.

**Battery:** none — a census slice changes no code, so
there is no failure set to re-run (F16-052's battery on this
identical binary stands: CPU 18/18, GPU 35/35, model-backed
34/35 with the sole documented pre-existing gemma4.artifact
failure).

Resident supervisor pid 3666125 verified alive before the
work (launch53/state.txt + live ps at finisher start) and
after banking (live ps), never touched; GPU flock free at
close (the analysis is CPU-side CSV work and took no flock);
MemAvailable ~115 GiB. F16-045 not approached.
