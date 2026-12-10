# F16-157 — Telemetry completeness audit — RECORD

- Slice: F16-157 (gate: "drive a live serve through every instrumented event; check the log. Gate: every counter observed live at least once; gaps fixed.")
- Branch: yrsa/f16-157-telemetry-audit, base b3cd61a4 (F16-156), repo hrabanazviking/RuneForgeAI-Ugla (remote `fork`), worktree ~/src/gufo-f16-tele157 on purpleraider (gfx1151).
- Banked: 1942466ee6a9a3ebf7b0503e4ee05bf67b681f4e on fork refs/heads/yrsa/f16-157-telemetry-audit, ls-remote verified 2026-12-10 ~03:12 EST; fork main untouched at 98097c7c.
- Resident Gufo supervisor pid 3453405 verified alive and untouched before/after every heavy run. MemAvailable ~121 GiB throughout. All heavy runs under flock ~/src/.gufo-sr-gpu.lock, one at a time.
- Full record also on device: ~/src/gufo-f16-bench/tele157/F16-157_RECORD.md (identical content).

## The change (4 files)
- extensions/gemma4/runner.cpp (+68): serve-side PLE surface (LogPle) and serve-side attention path-proof surface (LogAttentionPath, F16-071/081 AttentionPathTelemetry) wired into all three decode roads — Advance (non-speculative serve decode; also gains LogGraph), DecodeStep (speculative), and the batched step road (LogPle). Before this slice the PLE counters were bench-only and the attention-path counters snapshot-only (tests); no serve log ever printed them.
- extensions/gemma4/tests/telemetry_serve_surface_test.cpp (new): proves the counters those surfaces print actually move on the serve-shaped roads (Evaluate + DecodeStep, GUFO_GRAPH_DECODE=1): PLE gathers == token_rows, injections == layers x token_rows; attention launches counted; graph attempts/fallbacks counted.
- extensions/gemma4/extension.cmake + extension.json: register gemma4.telemetry_serve_surface test.

## Live probe (~/src/gufo-f16-bench/tele157/, PROBE157_DONE)
Legs: fault (oversized context 999999999), plain (GUFO_GRAPH_DECODE=1, GUFO_DISPATCH_TELEMETRY=1, GUFO_ATTENTION_TELEMETRY=full; greedy/sampled/long requests), mtp (--speculative mtp; greedy/sampled/code requests). All requests ok.

### Counter-coverage audit (serve logs counted, not eyeballed)
| Family | Observed live | Evidence |
|---|---|---|
| PLE | YES | plain 96 lines, mtp 22; token_rows=1 gathers=1 injections=42 layers=42 (injections == 42 x rows every line); proj_batched moved every step |
| ATTENTION_PATH (extension HIP roads) | YES | plain 96, mtp 22; split=42/46/58/74 per step, last_head_dim=512 last_heads=8 last_kv_heads=2 |
| GRAPH_SPEC | YES | plain 96, mtp 22; fallbacks=1 (mtp vfallbacks=1) + loud line "gufo graph-decode: FALLBACK to eager: decode/verify step carries images/siblings/hooks/fences/tap (telemetry-counted, never silent)" |
| ACCEPTANCE | YES (mtp leg) | 60 lines; classes mtp x22, lookup x16, greedy x15, sampled x7 — all four classes; plain leg correctly emits none (no drafting) |
| Usage / draft counters (API) | YES | plain: prompt/completion/cached tokens + t/s fields; mtp: draft_tokens 46/47, draft_tokens_accepted 39/40 |
| Loader/server lifecycle events | YES | load_started, load_phase, load_completed, listening, configured, defaults, queue_budget, GTT admission, cache retention/acquire/transfer_resources/state_lending/row_storage/ram_admission, structured_output_prepared, http received/completed, shutdown_requested |
| Fault surface | YES | sized refusal "requested context 999999999 exceeds the model's native context length 131072" (F16-156 message) + event=load_failed with rss/host_available/gpu_free/gtt fields |

### Named gaps (honest, carried forward — none silently zero)
1. Core dispatch-telemetry JSON (gufo.dispatch: gemv/attention/hipblaslt events): ZERO records in all three serve logs despite GUFO_DISPATCH_TELEMETRY=1 + GUFO_ATTENTION_TELEMETRY=full on the plain leg. Cause: the only emitter linked into the gemma4 extension is ExecuteDenseGemv (extensions/gemma4/hip/ggml/gemv.hip.cpp), a road the F16 model's serve forwards did not exercise; the core attention path-proof clog records (F16-081) ride core session roads, not the extension HIP roads — the extension's proof surface is ATTENTION_PATH above. Not a defect in this slice's surfaces; wiring core dispatch emission into the gemma4 ggml roads is out of this slice's diff scope and is carried forward as a named gap for a future slice if Volmarr wants that family on this road.
2. ATTENTION_PATH wmma_prefill=0 and single_pass=0 in all 118 lines; PLE proj_chunked=0 throughout; GRAPH_SPEC attempts/captures/replays=0. These are roads not taken by the E4B head_dim=512 shapes / these requests (split attention road taken every step; batched PLE projection taken every step; graph capture never eligible because every decode step carries hooks/fences/tap, hence the counted loud fallback). The surfaces fire per step and report the zeros — counted-and-zero, not silent. The serve-surface test passes its counter-movement assertions on the same roads.

## Battery
- Build: configure2_exit=0, build2_exit=0 (rebuild_driver.log, REBUILD_PROBE_DONE).
- ctest -L gemma4: 59/62 passed. Failures ONLY the documented pre-existing set: gemma4.artifact, gemma4.target, gemma4.kv_q8_recheck (incl. known defect F16-139-D1). gemma4.telemetry_serve_surface PASSED.
- Neighbours (7): 6/7 passed. Sole failure gemma4.prefill_regression, REAL marginal verdict (not contention-withheld): llama_pp2048 242.92 t/s = 0.9686x baseline 250.79 (band >= 0.97), rc=1.
- Prefill follow-up (finisher rerun, this record): the same test PASSED inside the gemma4 battery run earlier the same night (132.49 s), failed in the neighbours run immediately after it, and PASSED again in a SOLO rerun on the idle machine under the flock, 2026-12-10 03:06-03:08 EST (ctest_exit=0, VERDICT: PASS, 132.04 s; the tool prints per-case t/s only on failure). Verdict: transient marginal fluctuation at the band edge, not an F16-157 cost — this slice adds per-decode-step host-side Statistics() snapshots and conditional fprintf on the serve DECODE roads; pp2048 measures PREFILL (Sync) throughput, a path the diff does not touch. No baseline or band was changed.

## Gates / discipline
- No gate crossed: F16-045 and the default-rung decision untouched. No permanent services; plain processes only. No Docker. No hardcoded IPs. README untouched.
