# F16-109 RECORD — Speculative + graph capture

**Verdict: GATE PASS** (with one named serve-side limitation, filed below).
**Banked:** commit `0e9a829ec3abd79fce48738edd9f2efe887ec720` on branch
`yrsa/f16-109-spec-graph` (base `b3239bff`, Ugla main after the
F16-102–108 integration; fetch + remote-diff before push, explicit
refspec to remote `fork` = hrabanazviking/RuneForgeAI-Ugla, ls-remote
verified; Ugla main untouched @ b3239bff).
**Change:** 10 files, +355/−21. Worktree
`~/src/gufo-f16-graph109` on purpleraider; bench tree
`~/src/gufo-f16-bench/graph109/`. This was a continuation: the first
worker's 7-file diff was reviewed line-by-line, kept, and completed
(two telemetry-surface fixes + the gate test were added by the
continuation crew — see "Completion fixes").

## Roadmap gate

Gate text: *graph+spec combination byte-identical; hit rate filed;
eager fallback loud in telemetry.* Fidelity: byte-identical.

## Implementation (the engineered interaction)

Speculation's variable shapes are bucketed, never discovered:

- `Executor::TryGraphForward` now also captures the speculative
  VERIFY step. A verify forward is graph-eligible only as one fixed
  shape per draft length: single segment, rows in
  [2, `kMaxGraphStagedTokens` = 16 = 1 + `kMaxDraftTokens`], no
  images/hooks/fences/tap. The capture key is (cache, exact
  first_position, rows, siblings, logit-row shape) — every
  position-bearing argument of a verify forward is a function of
  that key, and every row's token is data staged through the pinned
  buffer, so a replay verifies new drafts at the captured
  position/shape exactly as eager would.
- The pinned staging buffer (`graph_token_host_`) widens from 1 to
  16 tokens (static_assert against `kMaxDraftTokens`); the F16-054
  decode bucket (rows == 1) is unchanged in behaviour and its entry
  key gains rows/siblings fields defaulting to the decode shape.
- Verify split of graph telemetry: `verify_attempts / _captures /
  _replays / _fallbacks` + `verify_attempts_by_rows[17]` in
  `GraphTelemetry`, copied into `Session::SpeculativeStats` by
  `SyncPleStats`, printed by drivers as `[GraphSpec]` and by the
  serve runner per speculative step as `GRAPH_SPEC …` (stderr).
  Serve hit rate = vreplays / (vcaptures + vreplays), computable
  per bucket from the filed counters.
- Wider verify forwards, batched multi-segment forwards and
  prefill stay eager by design (uncounted, as before).

## Gate evidence (all under the GPU flock, purpleraider)

Fixture for every leg: F16 E4B rung
`gemma4-e4b-heretic-housetuned.F16.gguf` + MTP drafter
`mtp-gemma-4-E4B-it.Q8_0.gguf`, greedy.

**1. In-process gate test — new `gemma4.graph_spec`**
(`tests/graph_spec_test.cpp`, registered in extension.cmake +
extension.json): **GRAPH_SPEC GATE PASS** (run twice, incl. after
the telemetry fix; exit 0 both times; log `graph_spec.log` /
`graph_spec2.log`).

- Eager spec reference: drafted=96 over 48 greedy tokens.
- Pass 1 (graph on): tokens == eager AND final logits memcmp-equal;
  `vattempts=21 vcaptures=21 vreplays=0 vfallbacks=0` — every
  verify forward captured, zero fallbacks. Buckets seen:
  rows4=2, rows5=3, rows7=3, rows8=13 (rows = draft length + 1).
- Pass 2 (snapshot restore, same positions): byte-identical again;
  cumulative `vcaptures=22 vreplays=19` → **hit rate 19/41 =
  0.4634**; the restored pass added 19 replays and only 1 capture.
- Loud-fallback leg (layer tap installed): 9 verify forwards
  refused by the graph path, counted (`vfallbacks=9`), the reason
  printed to stderr by `NoteFallback` ("decode/verify step carries
  images/siblings/hooks/fences/tap"), tokens byte-identical to the
  graph pass via the eager path.

**2. Neighbour graph test:** `gemma4.graph_decode` (F16-054) GATE
PASS unchanged (pass1 16 captures; pass2 15 replays, 0 fallbacks).
`mtp_precision` PASS.

**3. Serve A/B (the hit-rate measurement in serve):** `gufo serve`
with `--speculative mtp`, graph off vs `GUFO_GRAPH_DECODE=1`, the
standard 4-class client sweep (prose/code/repeat/long), raw trees
in `graph109/raw/`, aggregate in `graph109/serve_gate.json`:

- **Byte-identical on all 4 rows** (graph-on vs graph-off):
  prose sha256 `638abbe6…` (980 B), code `19615d18…` (1185 B),
  repeat `631c3edc…` (1248 B), long `2011a7c03…` (527 B) — and the
  second serve run reproduced the same sha256s exactly.
- **Serve hit rate: 0.0000 — filed, with the reason.** Aggregated
  over 221 `GRAPH_SPEC` lines in the graph-on serve log:
  attempts=0, captures=0, replays=0, fallbacks=221,
  verify_attempts=0, verify_captures=0, verify_replays=0,
  **verify_fallbacks=218**. In serve, the ContinuationAdapter
  (component-cache/snapshot machinery) installs itself as the
  executor's `ContinuationFences` for its whole lifetime
  (`continuation_adapter.cpp:380`), and graph eligibility
  requires `fences_ == nullptr` — soundly, because ForwardEager
  calls `fences_->BeforeMutation(...)`, host-side ordering work
  that cannot be captured into a graph. So every serve
  decode/verify step is refused by the graph path, counted, and
  the refusal reason is printed to the serve log (present in
  `logs/serve_f16_mtp_on.log`). This fences block applies equally
  to the F16-054 decode graphs — it is a pre-existing serve-path
  property this slice measured and named, not a regression.

## Completion fixes by the continuation crew (Law 5)

1. The first worker's serve surface never printed in serve:
   `runner.cpp LogGraph` fired only when `graph_attempts` moved,
   but fence-refused steps move only the fallback counters, so a
   fence-blocked serve filed nothing. Fixed: LogGraph (and the
   drivers `[GraphSpec]` print) now fire on fallback deltas too.
   After the fix the serve log carries the full counters above.
2. The gate test target was undeclared: added
   `gemma4_graph_spec_test` to `extension.json` targets and the
   `_gemma4_test(graph_spec …)` registration in extension.cmake
   (the first configure failed on exactly this; fixed, rebuilt
   green).

## Battery classification

- Build: configure + build exit 0 (only the two documented
  pre-existing unbuildable targets absent, as in every prior
  battery; the slice build itself is clean — build.log/build2.log).
- `ctest -L gemma4` (47 tests, model env set): **45 passed**, 2
  failed, both classified non-regressions:
  - `gemma4.artifact` — failed in 0.07 s with "FAIL: 31B
    dimensions" ONLY because this crew's driver exported
    `GUFO_GEMMA4_MODEL` (the E4B file) into the ctest session;
    run without the env it exits 77 (skip), its standard-battery
    behaviour. Driver-env artifact, not a code regression.
  - `gemma4.target` — "FAIL: verification rows differ from
    single-token decode". The pristine base binary
    (`~/src/gufo-ugla-integrate-108` @ b3239bff, same model env)
    fails **identically** (target_base.log, exit 1): pre-existing
    at base with a real model env (prior "46/46" batteries ran
    without the env, so target skipped). Not a regression; the
    near-tie verify-vs-decode exactness question is F16-112's
    home, as recorded at F16-105/107.
- `ctest -L speculative` (9 tests, all targets built): **8
  passed**, sole failure `persistent_deltanet_test` — documented
  pre-existing (unchanged deltanet code).
- New test `gemma4.graph_spec` passes (also inside the gemma4
  battery run: it is test 47's added entry — battery count grew
  46 → 47 with it green).

Resident Gufo supervisor pid 3453405 alive before/during/after,
never touched; transient Ollama untouched; MemAvailable ~115 GiB
throughout; up 21 days.

## Named gaps (not papered over)

1. **Serve graph hit rate is 0% by construction today**: the
   continuation fences block ALL graph capture in serve (decode
   and verify alike). Lifting it needs a fence-aware capture
   design (e.g. capture only between fence-quiet windows, or
   hoisting BeforeMutation out of the captured region with its
   ordering proven) — a design slice of its own, NOT attempted
   here; the gate's measurement + loud-fallback requirements are
   met and the number is filed.
2. `gemma4.target`'s verify-rows exactness failure at base
   (pre-existing) remains F16-112's to answer.
