# F16-052 RECORD — lm_head streaming

**Verdict: GATE PASS — BANKED as a measurement-only profile +
named-reason record, ZERO code changes** (worker crew,
2026-12-02 ~15:15 EST). This is the honest outcome the roadmap
anticipated: on the current base the lm_head already streams
inside the gate's 15% band, so no wide-load streaming change
is justified and early-exit top-k is not implemented, for the
named reason below.

**Branch/commit:** measurement-only, no branch pushed. The
profile worktree ~/src/gufo-f16-stream52 was created on
`yrsa/f16-052-lm-head-streaming` from the F16-051 base
`5172ff8cd1aa8c76d7f9561799ddc89a70a8f960` (fork ls-remote
verified before the work); `git status` in that worktree is
clean and `git diff HEAD` is empty — there is nothing to push,
and no commit was fabricated to hold a measurement. Evidence
~/src/gufo-f16-bench/stream52/ on purpleraider.

## The profile (deciding evidence, current base post-048…051)

Method: the F16-051 binary itself (fuse51 build-gpu `gufo`,
sha256 d873bb6c… — the exact binary the F16-051 record graded;
the stream52 worktree source is byte-identical to it), real
E4B F16 rung (sha256 b1945ca2…, re-verified in state.txt),
nix rocprofv3 `--kernel-trace` under the flock, decode segment
= last 255 single-row forwards segmented on PleGather markers
in Dispatch_Id order (agg52.py; traces non-empty: 138,992 /
140,234 dispatches). lm_head = the once-per-token
`HalfGemvKernel<1>` dispatch at grid 262144 (262144×2560 F16,
1,342.18 MB of weight stream per token).

| depth | lm_head avg | ms/token | share of decode kernel time | achieved GB/s | % of 242.2 GB/s roofline |
|---|---|---:|---:|---:|---:|
| d0 | 6,377.02 µs | 6.377 | **13.90%** (of 45.892 ms/token) | **210.47** | **86.9%** |
| d2048 | 6,356.37 µs | 6.356 | **13.55%** (of 46.922 ms/token) | **211.15** | **87.2%** |

Dispatches/token 534.99 and total kernel time 45.892 ms/token
@d0 reproduce the F16-051 profile (534.99 / 45.861) within
noise — the profile is of the current base, not a stale build.
Against F16-047's map on the pre-048 build (210.6 GB/s, 87.0%,
6.37 ms/token, 13.04%): **unchanged within noise.** The
048/049/050/051 slices neither regressed nor improved the
lm_head stream; it was already saturated-class and remains so.

## Gate (roadmap): lm_head achieved GB/s within 15% of the F16-001 streaming rate or a named reason. Fidelity: A-111 band

**PASS on the number, no named-reason substitute needed:**
210.47 GB/s @d0 is 86.9% of the 242.2 GB/s pure-READ roofline
— inside the 15% band (the band floor is 205.9 GB/s) at both
depths. The remaining ~13% gap to the pure-read ceiling is
the same class every large HalfGemv consumer on this path
shows (gate_up 86.4% in F16-047; the blended HalfGemv rate
was 87.1%) — it is the kernel's launch/occupancy overhead on
a 1.34 GB stream, not a streaming-width defect a wide-load
change can close: the kernel already issues the wide loads
of the F16-048/049 streaming line through LaunchHalfGemv, and
ffn_down — the same kernel family at a smaller shape — reaches
98.3%, showing the path's ceiling is shape-dependent, not
load-width-dependent. A speculative lm_head specialization
with no measured defect to close would be change for its own
sake; the slice banks the profile instead.

**Early-exit top-k — NOT implemented, named reason:** the
roadmap admits it only if the profile says the full read is
not the cost. The profile says the opposite: the full
262144×2560 read IS the cost — 1,342.18 MB streamed at
210.47 GB/s accounts for essentially the whole 6.377 ms/token
(the dispatch is bandwidth-bound at 86.9% of the pure-read
ceiling). An early-exit scheme cannot skip bytes it has not
read to know they are excludable, and any partial-read
heuristic would change the logits — a fidelity change, not a
streaming change — with no profile evidence behind it.

**Fidelity: A-111, trivially** — no code changed, so the
lm_head arithmetic is bit-for-bit the F16-051 base's; the
battery below re-proves the base on this slice's runs.

## End-to-end tg (run.sh, warm-up discarded, under the flock)

The measured binary IS the F16-051 base binary, so this leg is
the base re-measured, not an A/B against a changed build —
filed as such, not dressed as a delta:

| depth | this slice (×3 / ×2) | F16-051 NEW (record) | Δ |
|---|---|---|---|
| d0 tg256 | 21.10 / 21.10 / 21.08 (mean 21.09) | median 21.13, mean 21.18 | −0.4% by mean — noise, no change |
| d2048 tg256 | 20.63 / 20.63 (mean 20.63) | mean 20.64 | −0.05% — noise, no change |

**tg delta: zero, by construction and by measurement** — a
measurement-only bank claims no gain.

## Battery (failure set must not grow vs F16-039/041 baseline)

Re-run this slice on the fuse51 build trees (the build of the
identical source; stream52 worktree diff vs that source is
empty), logs in ~/src/gufo-f16-bench/stream52/:

- CPU `ctest -L gemma4` (build-cpu): **18/18**, exit 0
  (ctest_cpu.log).
- GPU `ctest -L gemma4` (build-gpu, under flock): **35/35**,
  exit 0 — gemma4.kernel_ops Passed (gpu_battery.log).
- GPU model-backed `ctest -L gemma4` (E4B F16 rung): **34/35**
  — sole failure gemma4.artifact, the documented pre-existing
  failure (gpu_model.log).

**Failure set: no growth.** Resident supervisor pid 3666125
verified alive before (state.txt) and after banking, never
touched; GPU flock free at close; MemAvailable ~115 GiB
throughout. F16-045 not approached.
