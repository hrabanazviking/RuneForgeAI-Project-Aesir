# F16-168 — HTTP semantics for F16-era errors — RECORD

**Slice:** F16-168 (Phase 10 — Serve path & integration).
**Machine:** purpleraider (homelink-775910, ROG Flow Z13,
gfx1151). **Date:** 2026-12-10 EST. **Work:** extend the serve
hardening suite (`tests/cli/http_serve_hardening_test.cpp`,
the item-9/sr9 abuse matrix) to the error surface the F16
campaign added after it — Phase 7 budget admission, Phase 1
PLE load failure, Phase 1/4/5 shape refusals — with
exact-boundary cases and a live probe on a side serve
instance. **Code changed:** tests + shared test support
only; no engine code in the banked slice (one engine change
was tried, proven wrong against a banked contract, and
reverted — see Investigation).

**Verdict: GATE MET.** The extended hardening suite is
green, the five HTTP neighbour suites pass 5/5, the full
`ctest -L gemma4` battery shows exactly the documented
allowed failure set, and the live probe on the real E4B F16
rung returns the contract shape for every probed refusal —
including the over-context prompt refused identically
(400 `context_length_exceeded`, sized message) streamed and
non-streamed, and the PLE load-failure leg exiting 1 with
the sized load error after its 503 loading window.

## The new error surface, enumerated from source

Read from the integrated tree (Ugla main @ a57dd3c0), not
assumed:

1. **Budget admission (Phase 7).** The scheduler's Submit
   admission line (`text_generation_scheduler.cpp`) and the
   shared-state claim (`ReserveState`, ibid.) refuse with
   `TextGenerationError` codes, mapped by
   `text_generation_backend.hpp` (`http_status()` /
   `stable_code()` / `retryable()`) and shaped by
   `TextGenerationErrorResponse` (Rust
   `text_generation_error_json`): error object
   `{message, type:"server_error", code}` plus
   `required_bytes`/`remaining_bytes` when the producer
   carries them, mirrored under `usage.gufo`; `Retry-After: 1`
   exactly when retryable.
   - prompt-state budget / host reserve → `kInsufficientMemory`
     → **503** `insufficient_memory`, retryable, byte fields.
     Admission boundary in source: `PromptBudget::TryReserve`
     refuses iff `bytes > remaining` — a claim at exactly the
     remaining budget is admitted, one byte past is refused.
   - shared-state never-fits (prompt > `MaxPromptTokens()`;
     the boundary is `>` — exactly-at-max is admitted) →
     `kInsufficientMemoryPermanent` → **507**
     `insufficient_memory_permanent`, NOT retryable, no byte
     fields (the producer carries none).
   - state preemption → `kMemoryPressure` → **503**
     `memory_pressure`, retryable.
   - queue admission → `kQueueFull` → **429** `queue_full`,
     retryable.
   Prior HTTP coverage: only `insufficient_memory` (main
   suite's `TestPromptMemoryRefusalDetails`, openai_chat
   test). The 507, memory-pressure and queue shapes had NO
   HTTP-layer coverage anywhere; none of the family was in
   the hardening suite.
2. **PLE load failure (Phase 1).** Load-time surface, two
   shapes: (a) during load, the Rust `LoadingResponder`
   holds the port and answers EVERY route **503** with
   `{"error":{"message":"Loading model","type":
   "unavailable_error","code":"loading"},"progress":…,
   "message":…}` + `Retry-After: 1` (covered before only by
   the main suite's `TestLoadingResponder`); (b) a backend
   that exists but is not ready refuses the readiness
   aliases with **503** `not_ready` (`type:"server_error"`)
   while `/health` (liveness) stays 200. After a failed
   load the serve process exits 1 with the sized error on
   stderr — there is no HTTP server to probe, which the
   live leg records as the surface. The FakeBackend's
   `ready()` was hardcoded `true`, so shape (b) was
   untestable before this slice.
3. **Shape refusals (Phase 1/4/5).** Provider refusals
   sized by F16-156 (e.g. config.cpp's "gemma4 head
   dimensions must be positive multiples of 64: head
   dimension 100 is not") cross the provider boundary as
   `std::invalid_argument`; context refusals as
   `std::length_error` / `core::PromptTooLong` (thrown at
   scheduler Submit, `text_generation_scheduler.cpp:3044`,
   and in request-time token counting). The endpoint
   handlers shape request-time throws as **400**
   `invalid_prompt` / **400** `context_length_exceeded`
   (`type:"invalid_request_error"`, producer message
   intact). A plain `std::runtime_error` is a genuine
   internal failure: **500** `server_exception`
   (`type:"internal_error"`).

## What the slice built

Four new test functions in the hardening suite (+301
lines), each refusal followed by the suite's health proof
(a normal greedy completion + `/health` on the same server
instance):

- `TestBudgetAdmissionRefusals` — 507 permanent (status,
  code, no Retry-After, no `required_bytes`, no `usage`
  block, producer message intact) on completions + chat;
  503 `memory_pressure` and 429 `queue_full` with
  Retry-After on both; the exact-boundary byte cases
  (required == remaining == 4096, and required ==
  remaining+1 == 4097) carried verbatim in the error object
  AND the `usage.gufo` mirror; submit-time refusal
  (`reject_memory`) synchronous — 503, no SSE — on
  `stream:true` completions and chat.
- `TestBudgetAdmissionStreaming` — a `TextGenerationError`
  thrown before the stream's start keeps its synchronous
  shape (507 / 503 as above); thrown after the start
  (backend `admit` fires first) it rides the terminal SSE
  error event under its stable code, followed by `[DONE]`,
  status already committed at 200.
- `TestShapeRefusals` — the gemma4 head-dimension refusal
  as `std::invalid_argument`: 400 `invalid_prompt` with the
  sized message on non-streaming completions + chat;
  request-time counting refusals on
  `/v1/responses/input_tokens`: 400
  `context_length_exceeded` (length_error) and 400
  `invalid_prompt` (invalid_argument); after stream start,
  the same refusal is the terminal SSE event under
  `generation_failed`, message intact; a plain
  runtime_error (with and without a message) stays 500
  `server_exception`. Wait-time pre-start exceptions are
  pinned at 500 — see Investigation.
- `TestLoadFailureSurface` — not-ready backend: 503
  `not_ready` on `/ready`, `/v1/ready`, `/readyz`; `/health`
  200 throughout; ready again → 200. Plus the real
  `LoadingResponder`: 503 `loading` shape + Retry-After on
  `/ready` and on a generation POST, and the progress
  report (`SetProgress(0.5, "Loading weights")` reflected
  in the body).

Support (`tests/cli/http_server_test_support.hpp`, +33):
FakeBackend gains failure modes 10–15 carrying the
producers' own messages (10 permanent-507, 11
memory-pressure, 12 queue-full, 13 the head-dimension
shape refusal, 14/15 the boundary byte pairs) and a
configurable `ready_flag` (default `true`; the main and
signals suites that share the header are behaviourally
unchanged — both pass).

## Investigation: one engine change tried and reverted

The first run of the new suite failed exactly one
expectation: a shape refusal thrown from generation
(`Wait`) on a not-yet-started streaming request returned
**500 `server_exception`** where the test expected the
non-streaming 400. A dispatch-level fix was built (catch
`std::length_error` / `std::invalid_argument` in
`http_server.cpp`'s request dispatch, shaping them as the
endpoint handlers do) and the hardening suite went green —
but the main suite's `http_server_test` then aborted at
`TestGenerationFailureLogsCause`, which **banked-pins**
the 500 for exactly this case (with its sibling test at
http_server_test.cpp:2235), under the stated contract: a
failure out of generation is a generation failure whose
cause is kept in the server log; request refusals are
shaped by the endpoint handlers at request time. Source
confirms no F16-era producer refuses from `Wait`:
PromptTooLong throws at scheduler Submit, shape/binding
refusals throw at load or request time, budget refusals
are `TextGenerationError` (which already has its own
dispatch catch and correct shapes). **The dispatch fix
was reverted in full**; the hardening tests were re-aimed
to pin the true contract (request-time → 400 shapes;
Wait-time → 500 `server_exception` / post-start SSE
`generation_failed`), and the live probe independently
confirmed the real over-context refusal is synchronous
400 on streaming requests. Net engine change: none. The
first-run failure log is preserved in the evidence folder
(`hardening_run1.log`, request r184).

## Live probe (side instance only, never the resident)

Script `probe.py` in the evidence folder; final run on the
banked tree (binary sha256 `d0618af2…`), E4B F16 rung
(sha256 `b1945ca2…`), port 18771, context 1024:

| Probe | Result |
|---|---|
| GET /ready during load | **503** `{"error":{"message":"Loading model","type":"unavailable_error","code":"loading"},"progress":0,"message":"Opening model"}`, Retry-After: 1 |
| GET /ready after load | 200 `{"status":"ready","model":"Hf"}` |
| GET /health | 200 `{"status":"ok"}` |
| POST /v1/completions (normal) | 200, completion returned |
| POST /v1/completions, 4,001-token prompt vs 1,024 ctx | **400** `context_length_exceeded`, "prompt has 4001 tokens but the context is 1024; increase --context or shorten the conversation" |
| Same, `stream:true` | **400** `context_length_exceeded`, identical body |
| POST /v1/completions, unknown model | **404** `model_not_found` |
| POST /v1/completions, malformed JSON | **400** `parse_error` |
| POST /v1/chat/completions, unknown model | **404** `model_not_found` |
| PLE load failure: serve a truncated COPY of the E4B file (original untouched) | process exits **rc=1**; stderr `Error loading model '…/truncated_e4b.gguf': Failed to open GGUF: Malformed or truncated GGUF` + loader `event=load_failed` log line. The failure precedes the first poll, so no 503 window was captured on this leg — stated plainly; the window shape itself is proven by the leg-1 capture above and by `TestLoadFailureSurface`. |

## Stack and pins (all verified from disk/device this slice)

- Tree: worktree `~/src/gufo-f16-http168` on branch
  `yrsa/f16-168-http-semantics`, based on fork/main @
  `a57dd3c0b8a4b605e8232bc3df9afaf45e9298b0` (fetch +
  ls-remote verified before worktree creation and at
  banking; main unmoved).
- Banked: commit `de2ed1a215a689df2a9b049980704fcc780bb536`
  on `yrsa/f16-168-http-semantics` (2 files, +333/−1:
  `tests/cli/http_serve_hardening_test.cpp` +301, sha256
  `5b0c349273405df38ec3e67890e9beeb18f0a9d5d3f400af9fac54fc6d956667`;
  `tests/cli/http_server_test_support.hpp` +33/−1, sha256
  `35c8a637384cf6a595807e75ba603be301ef06012d9ed35d6dfb3bdf81924b45`).
  Push: explicit refspec, ls-remote verified at `de2ed1a2…`
  after push.
- Build: the F16-167 pattern (nix develop, cmake gpu tree,
  `-DGUFO_EXTENSIONS=*`,
  `-DGUFO_EXTENSION_DIRS=$W/extensions/gemma4`, targets
  `gufo http_serve_hardening_test http_server_test
  gemma4_tests` + neighbour targets); configure_exit=0,
  build_exit=0. Final binary `build-gpu/gufo` sha256
  `d0618af2c77ca313db87c9bd46fa2a2d63178404d06af704b922755d7392c0e8`;
  hardening test binary sha256
  `e65a6264264aa76eb662545ea150f5908afbf2cb4662117efef40262c7051239`.
- Evidence: `~/src/gufo-f16-bench/http168/` on purpleraider
  (`build.sh`/`rebuild.sh`/`battery.sh`/`final.sh`/
  `final2.sh`, configure/build/rebuild logs,
  `hardening_run1.log` (the defect-candidate run),
  `hardening_run2.log`, `ctest_neighbours.log`,
  `ctest_final.log`, `ctest_final2.log`, `ctest_gemma4.log`,
  `probe.py`, `probe_results.txt`,
  `probe_results_final.txt`, `serve_live.log`,
  `serve_badload.log`, `truncated_e4b.gguf` — the truncated
  COPY used by the load-failure leg; the original model
  file was never modified).
- Resident Gufo supervisor pid 3453405 verified alive
  before/after every leg (etime 7-11:14 → 7-11:55), never
  touched. GPU flock held per leg by the runner scripts;
  free at close. MemAvailable ~121 GiB throughout.
  Transient Ollama :11437 never touched.

## Slice battery

- New/extended suite: `http_serve_hardening_test` —
  **Passed** (all pre-existing item-9 cases + the four new
  F16-168 functions).
- Neighbours (`ctest -R 'http_server|http_serve_hardening|
  openai_chat|metrics_golden'`, final tree): **5/5 Passed**
  — openai_chat_test, http_server_test,
  http_serve_hardening_test, metrics_golden_test,
  http_server_signals_test. (The intermediate run with the
  reverted dispatch change failed http_server_test at
  `TestGenerationFailureLogsCause`, as recorded above;
  the final tree passes it.)
- Full `ctest -L gemma4` (extension surface: the shared
  test-support header is core-side, but the battery ran
  per the slice's rails): **59 passed / 2 skipped / 3
  failed of 64** — the 3 failures are EXACTLY the
  F16-159 documented allowed three (gemma4.artifact,
  gemma4.target, gemma4.kv_q8_recheck / F16-139-D1);
  skips are the vision pair. This leg ran on the tree
  carrying the later-reverted dispatch hunk; the revert
  touches only `src/cli/serve/http_server.cpp` dispatch
  catches, which no gemma4 test binary links — and the
  final tree's gufo binary was re-probed live with
  identical results (`probe_results_final.txt`).

## Rails held

- Resident Gufo supervisor pid 3453405 verified alive
  before and after every leg, never touched, signalled, or
  reconfigured. Live probes used side instances on ports
  18771/18772 only. Transient Ollama :11437 never touched.
- GPU flock: held by each runner script; free at close.
  Machine up 25 days (no just-booted concern). No permanent
  services; plain processes only. No Docker, no hardcoded
  IPs, no README changes. The truncated model was a copy
  in the bench folder; no picture or data file touched.
- Banking: fetch + remote-diff before push (fork/main
  verified unmoved @ a57dd3c0), explicit refspec push,
  ls-remote verification after push; worktree clean at
  close. Nothing pushed to main; integration is the
  keeper's duty. F16-045 gate untouched and unneeded.

**Phase 10: F16-168 banked. GATE MET — the serve
hardening suite now covers the full F16-era error surface
(budget admission incl. the 507 permanent and
memory-pressure shapes and the exact-boundary byte cases,
the PLE load-failure window and not-ready shapes, and the
shape-refusal shapes at request time), the one defect
candidate found on the way was investigated to a banked
contract and honestly closed as no-change, and the live
probe passes on the real F16 rung. Next: F16-169
(streaming behaviour at F16). F16-139-D1 stands as
before. F16-045 gate unchanged.**
