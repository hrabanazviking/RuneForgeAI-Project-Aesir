# F16-061 RECORD — Batched-decode F16 efficiency

**Verdict: GATE PASS — BANKED** (worker crew, 2026-12-02
~23:5x EST, verified from disk + ls-remote).

**Branch/commit:** `yrsa/f16-061-batched-decode` @
`f860b8c152fd56bf459a13e60659207f570a01d9` on fork
hrabanazviking/gemma4-gufo-extension (fetch + remote-diff
first — remote branch did not exist, base a8562790 ==
F16-058 tip; explicit refspec push; ls-remote verified
f860b8c1 == HEAD). 3 files, +186/−1: `tools/batch_decode_bench.cpp`
(new), `extension.cmake` (tool registration), `extension.json`
(target declaration). Worktree ~/src/gufo-f16-batch61;
evidence ~/src/gufo-f16-bench/batch61/ on purpleraider.
Scaling table: BATCH_SCALING.md in this folder.

## What was built

The gap F16-049 named — no end-to-end batched-decode tg bench
in the tree (the `bench` verb is single-stream; F16-049's
batched leg was kernel-level only) — is closed.
`gemma4_batch_decode_bench` drives the engine's own
`Session::DecodeBatch`: B independent sessions of one model,
one shared verification forward per step (executor projections
run at rows=B in a single LaunchHalfGemv call per layer, so
weight reads are shared by construction), greedy, no MTP
drafter, exactly one token per session per step
(max_tokens=2 per call — the graph_decode_test shape; a
1-token call can complete from cached logits with no forward,
and a large budget enables prompt-lookup drafting whose
verification rows round differently). Distinct deterministic
prompt per session; median of 3 reps; 8 warm-up steps
discarded in timed runs; fidelity graded in a separate
no-warm-up pass aligned from token 0.

Fixture: E4B F16 rung, sha256 b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3
(re-verified on device). Roofline 242.2 GB/s (F16-001).
Depths per F16-004, stated with every number.

## Gate (roadmap): scaling table filed; per-token cost at
## batch 4 ≤ 60% of batch-1 cost or the limiter is named

**PASS on the first clause, at both depths** (full table in
BATCH_SCALING.md):

| depth | b1 ms/tok | b2 | b4 | b8 | b4 cost vs b1 |
|---|---|---|---|---|---|
| prompt 128 (pos 128–256) | 46.45 | 23.48 | 12.90 | 12.01 | **27.8%** |
| prompt 2048 (pos 2048–2176) | 46.59 | 23.74 | 13.10 | 12.41 | **28.1%** |

Aggregate throughput: 21.5 → 42.6 → 77.5 → 83.2 tok/s (d128).
Step time flat 1→2 (+1%), +11% at 4 — the shared weight read
works as the roadmap's purpose states.

## First superlinear term — named precisely (fix not taken,
## gate-accepted naming route)

Step time nearly doubles 4→8 (+86%/+90%) at both depths.
rocprofv3 traces (prof_b4/prof_b8, 264 steps, plen 128;
agg61.txt) show identical GEMV dispatch counts per step at
rows 4 and 8 but per-launch durations ~2×: HalfGemvKernel
94.50→199.11 µs (+111%, VGPR 48→88), FusedSwiGluKernel
457.25→844.59 µs (+85%, VGPR 64→88), HalfGemvLdsKernel
2955.30→4143.39 µs (+40%), HalfGemvShortKKernel +22%. Total
kernel/step 50.6→94.5 ms, matching wall — GPU-side, not host.
**Limiter: register/occupancy growth in the non-staged GEMV
kernels at kRows=8** — one accumulator + activation vector
per row in registers, no cross-row activation staging; at 88
VGPR/lane wave occupancy on gfx1151 halves and per-launch
time doubles at constant weight bytes. The LDS-staged kernel
(stages each activation unit once per 8-output-row block)
degrades least, consistent with the diagnosis. A fix is a
kernel restructure in the F16-049 family and is NOT taken
here: F16-049's own microbench showed naive LDS staging
loses on the small-m shapes the generic kernel serves
(attn_out −27…−34%), so the restructure needs its own slice
with its own A/B. Filed as the Phase 3 remainder for
batch ≥ 8; per-token cost still improves at batch 8
(25.9%/26.6% of batch-1), it just stops scaling.

**LDS reachability (inherited check):** F16-049's batched
HalfGemvLds dispatch (rows ≥ 2, k % 256 == 0, k ≤ 4096,
m ≥ 8192) IS reached end-to-end at batch 4 and 8 —
HalfGemvLdsKernel<4>/<8> in traces at exactly 2 launches/step
(lm_head + the one other admitted m ≥ 8192 shape). Rows=2
takes the same branch by code inspection (not separately
traced).

## Fidelity (A-111)

Per-sequence greedy outputs at batch 2/4/8 **byte-identical
(token-for-token)** to the same sessions' solo batch-1 runs —
both depths, all sessions, gen 128, zero DIFF lines in the
final logs (bench2_d128.log / bench2_d2048.log). Stronger
than the A-111 band requires. Harness honesty note: the
bench's first version compared warm-up-offset batched
sequences against solo token 0 and reported spurious DIFFs
at every batch including 1; the engine was innocent — the
filed runs use the aligned no-warm-up fidelity pass. The
superseded logs (bench_d128.log / bench_d2048.log) are kept
on device with the same timing and the invalid comparison,
named as such in BATCH_SCALING.md.

## Battery (on the f860b8c1 tree; failure set must not grow)

- CPU `ctest -L gemma4` (build-cpu): **18/18**.
- GPU `ctest -L gemma4` no-model (build-gpu, under flock):
  **36/36**, exit 0.
- GPU model-backed `ctest -L gemma4` (E4B F16 rung):
  **35/36** — sole failure gemma4.artifact, the documented
  pre-existing failure. **No growth.**
- Full GPU build: green except the two documented
  pre-existing unbuildable mainline targets
  (qwen_image_21_weight_upload_test, qwen27b
  inference_backend_gpu_test) — same set as the
  VERIFY_1266de51 record.

Resident supervisor pid 3666125 verified alive before,
during and after every GPU leg, never touched; side work
only in the bench process (no server was started); flock
free at close; MemAvailable ~115 GiB throughout. F16-045
not approached. No execution-risk flag fired during this
slice. **Phase 3: 047–061 banked; next F16-062.**
