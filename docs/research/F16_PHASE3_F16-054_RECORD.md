# F16-054 RECORD — Graph-captured F16 decode step

**Verdict: GATE PASS on fidelity (byte-identical), with the tg
result filed honestly as a LOSS in the autoregressive pattern**
(worker crew, re-dispatch, 2026-12-02 ~16:20 EST). The whole
single-token decode Forward is captured as a HIP graph and
replayed byte-identically; capture+instantiate per new position
costs more than the launch overhead it removes, so the graph
path is opt-in (GUFO_GRAPH_DECODE=1, default OFF) and the
autoregressive gain the roadmap hoped for is NOT claimed. The
named remainder (device-resident position, below) is the real
unlock and is filed with its evidence.

**Branch/commit:** `yrsa/f16-054-graph-decode` @ `46d7c1bc`
(fork ls-remote verified; base F16-051 `5172ff8c`; worktree
~/src/gufo-f16-graph54; 8 files, +463: graph_telemetry.hpp new,
hip/executor.{cpp,hpp}, engine.{cpp,hpp} stats plumbing,
extension.{cmake,json} test registration,
tests/graph_decode_test.cpp new). Evidence:
~/src/gufo-f16-bench/graph54/ on purpleraider (graph_test.log,
ab_*.log + ab_state.txt, rep_*.log, ctest_cpu.log,
gpu_battery.log, gpu_model.log). New binary sha256
`99c5c39ac9d288a80731f8a87749643e068bfeb1902945d7004950699b1494ab`;
fixture E4B F16 rung sha256
`b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3`
(re-verified in ab_state.txt / test_state.txt).

## Design (what is captured, and how the census breaks are answered)

Captured region: the WHOLE interior of a single-token,
single-session decode `Executor::Forward` — the token H2D,
embedding lookup, PLE gather + projection, all 42 layer blocks
(incl. split attention at the captured position's grid) and the
lm_head logits projection (~535 launches per the F16-053
census). `ForwardEager` is the pre-slice body, renamed;
`Forward` dispatches to `TryGraphForward` only when the path is
enabled and the forward is decode-shaped (1 segment, 1 token
row, no siblings/images/hooks/fences/tap, non-MoE model).

- **B1 (split-K variable grid) — answered by position keying.**
  Captures live in a bounded cache (128 entries, LRU) keyed by
  (cache, exact first_position, logit-row shape); positions are
  accounted in depth buckets of 256 (kGraphBucketDepth). A graph
  is replayed only on an exact key hit, so the frozen
  RowSplitAttention grid (chunk_blocks from the captured
  position's splits) is always the grid that position computes
  eagerly. The merge kernel's `splits` argument is frozen with
  everything else — correct because the key fixes the position
  it was computed from.
- **B2 (per-token host sync) — boundary stated plainly, as the
  census directed.** ReadArgmax's D2H + hipStreamSynchronize
  stays OUTSIDE the graph: the host loop's EOS/next-token
  decision needs it, so capture is per-step and the sync
  remains the step boundary. K8 device-resident *position* was
  NOT built: position enters ~150 kernel arguments per step
  (RoPE, KV scatter, attention args), and making it
  device-resident means rewriting those kernels' argument
  contracts — that is the named remainder, not a silent cut.
  What K8 covers here is the token slot and the staging state
  (B3); position stays a capture key.
- **B3 (per-token H2D upload) — answered.** The token is staged
  through a pinned host buffer allocated at Executor
  construction (`graph_token_host_`); the captured memcpy
  node's source address is that buffer forever, and the token
  is NOT part of the cache key — a replay evaluates whatever
  token is staged at the captured position against the cache's
  current contents, exactly what an eager Forward of that
  token at that position computes.
- **B4 (copy-runs realloc) — answered by pre-sizing.** The
  copy-runs buffer is allocated at capacity 1024 at Executor
  construction when graph mode is enabled, outside any capture
  window; CopyRuns is never called inside the capture region
  (the region is Forward's interior only).
- **Loud fallback (roadmap gate).** `GraphTelemetry`
  (graph_telemetry.hpp, the F16-030 PleTelemetry pattern)
  counts attempts / captures / replays / recaptures (LRU
  evictions) / fallbacks; every fallback records its reason and
  prints it to stderr the first time that reason fires — never
  silent. Counters surface through `Session::Statistics`
  (graph_* fields, synced beside the PLE fields). Eligibility
  declines that are by design (prefill/batched forwards) run
  eager uncounted; decode-shaped forwards blocked by
  images/siblings/hooks/fences/tap count one loud fallback.
  One honest wrinkle: if ForwardEager throws under capture, the
  capture is torn down, the fallback is counted, and the
  exception rethrows — but PLE telemetry counters incremented
  during the captured pass stay incremented (they double-count
  that forward's gathers/injections symmetrically, so the
  F16-030 balance equalities still hold).

## Gate evidence (roadmap: graph path byte-identical to eager on
the probe set; tg gain measured; loud fallback)

**Byte-identity — PASS.** New model-backed test
`gemma4.graph_decode` (tests/graph_decode_test.cpp), E4B F16
rung, fixed 8-token prompt, greedy, speculation off so every
cycle is one single-token Forward:
- graph greedy tokens == eager greedy tokens (16 tokens);
- graph final logits **memcmp-equal** to eager (full vocab row);
- pass 1 telemetry: attempts=15 captures=15 replays=0
  fallbacks=0 (15 forwards for 16 collected tokens — the first
  token is sampled from prefill logits, the DecodeStep
  mechanics the test header documents);
- snapshot restored → pass 2: attempts=30 captures=15
  (unchanged) **replays=15** recaptures=0 fallbacks=0, tokens
  and logits again memcmp-identical to pass 1.
Standalone run exit 0 (graph_test.log); the test also passed
inside the model-backed ctest battery (12.75 s).

**tg — measured, and it is a loss in the autoregressive
pattern.** Alternating A/B under the flock, eager = the
F16-051 base binary (d873bb6c…), `-p 128 -n 256 -r 1`:
- d0: base 21.13/21.13/21.08, new-eager 21.10/21.10/21.08,
  **new-graph 20.16/20.03/20.02 → −5.2% vs eager**;
- d2048: base 20.60/20.63, new-eager 20.64/20.64,
  **new-graph 19.34/19.35 → −6.3% vs eager**.
Autoregressive decode visits a new position every step, so
every step pays hipStreamBeginCapture + EndCapture +
hipGraphInstantiate + hipGraphLaunch for a ~535-node graph;
that host cost exceeds the ≈1.5–1.6 ms/token launch gap the
census bounded as the prize (the step's kernel time is
45.8 ms — the capture machinery costs ~2.5 ms/token against a
≤1.6 ms/token ceiling). A bench `-r 3` probe (rep_*.log) does
not rescue it: bench reps do not re-evaluate positions on the
same cache, so no replays accrue there either (21.04 eager vs
19.70 graph). **Where the win exists:** re-evaluated positions
(snapshot restore + re-decode, repeated scoring) replay at one
hipGraphLaunch per step with zero capture cost — proven
correct above; a replay-only tg at scale was not measured and
is not claimed. The path therefore ships **opt-in, default
off** (GUFO_GRAPH_DECODE=1); with the flag unset the new binary
matches the base binary within noise at both depths
(21.10 vs 21.13; 20.64 vs 20.60) — no regression is banked
into any default path.

**Named remainder (for the Phase 3/6 graph work that follows):**
device-resident position. Until RoPE/KV-scatter/attention read
the position from device memory instead of kernel arguments, a
capture is valid only at its captured position and
autoregressive generation must recapture per step — measured
above to cost more than it saves. The census's B2 bound said
the whole prize was ≈1.5–1.6 ms/token; this slice's evidence
adds the other side of the ledger: capture+instantiate of a
535-node graph costs ≈2.5 ms/token on this stack. Any future
graph slice should either land device-resident position first
or target re-evaluation workloads (speculative verify replays,
snapshot-branch scoring) where one capture serves many
launches.

## Battery

- CPU ctest -L gemma4: **18/18 passed** (ctest_cpu.log).
- GPU ctest -L gemma4 (no model): **36/36 passed** — the
  F16-052 baseline was 35; growth is exactly the new
  graph_decode test (skips without a model).
- GPU model-backed: **35/36**, sole failure
  `gemma4.artifact` — the documented pre-existing failure, the
  allowed set; `gemma4.graph_decode` Passed.
- Full GPU build: green except the two documented pre-existing
  unbuildable mainline targets (qwen_image_21 weight-upload,
  qwen27b serving) — identical on the pristine tree per the
  integrated-tree verification record.

## Discipline

Resident supervisor pid 3666125 verified alive before, during
and after every leg, never touched; all GPU legs under
~/src/.gufo-sr-gpu.lock, one at a time; MemAvailable ~115 GiB
throughout. No execution-risk flag fired during this
re-dispatched crew's work (the first crew's halt is recorded
in CAMPAIGN_STATE.md; per Household Law 15 the standing
authorizations were quoted in this crew's brief). F16-045 not
approached.
