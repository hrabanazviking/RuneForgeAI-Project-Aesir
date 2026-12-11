# F16-166 — Prefix cache with PLE + F16 — RECORD

**Slice:** F16-166 (Phase 10 — Serve path & integration).
**Machine:** purpleraider (homelink-775910, ROG Flow Z13,
gfx1151). **Date:** 2026-12-10 EST. **Work:** capture/restore
tests + a shared-prefix serve bench on the E4B F16 rung, on
the integrated tree (Ugla main @ a57dd3c0). **No code
changed** — the capture path proved correct as-is;
measurement + test slice, record-only banking (F16-165
pattern).

**Verdict: GATE MET.** Component-cache capture and restore
work end-to-end for a PLE model with F16 KV on the serve
path. Zero `capture_failed`, zero `snapshot_skipped` in the
bench server log. The exact repeat of a 2,476-token prompt
restored all 2,476 tokens from RAM (`reuse=ram`,
`selected_tokens=2476`, 100,546,240 bytes restored in
2.01 ms) and prefilled **0 tokens**: server prompt time
**934.19 ms cold → 0 ms warm**, TTFT **936.0 ms → 2.3 ms**
— a larger gain than the roadmap's 1506→469 ms reference
class (the llama proof retained a 469 ms tail prefill; the
gemma4 restore covers the whole prompt). A shared-prefix
variant restored 2,048 of 2,478 tokens and prefilled only
the 430-token remainder in 205.67 ms. **Fidelity:
byte-identical** — cold, RAM-restored, and cache-disabled
responses share sha256 `8cc15759b7bb…` (48/48 tokens each).

## Why no code change was needed (the investigation)

The 244e4241 defect was llama-specific by construction: the
llama runner's host allocator called `ledger.Reserve()`
unconditionally, and `Reserve()` refuses the
`kBackingAssigned` category that full append-row capture
chunks arrive as (see
`docs/internal/llama-cache-capture-fix.md` in-tree). The
gemma4 runner never had that allocator:
`extensions/gemma4/runner.cpp` `CreateCacheResources`
delegates to `hip::CreateHipComponentCacheResources` — the
pooled HIP provider the 244e doc names as the correct
pattern (TryAcquire + Convert / ReserveBacking). The bench
confirms it behaviourally: the cold request's ledger shows
`backing_assigned` peak 86,507,520 bytes converted to
`backing_materialized` (120,258,560 bytes) with 3 captures
totalling 142,540,800 bytes of captured capacity and
136,894,324 copied payload bytes — the exact category flow
the llama fix had to special-case, happening natively here.
PLE state needs no capture of its own (PLE_SPEC §7–8:
`ple_in` is a pure function of the current forward's token
ids, never part of the KV cache or any continuation
component), and F16 is the native KV row format
(`KvCacheRowBytes(values, kF16) = values × 2`); the bench
ran with `GUFO_KV_CACHE_TYPE=f16` pinned explicitly.

## Stack and pins (all verified from disk/device this slice)

- Tree: worktree `~/src/gufo-f16-prefix166` on branch
  `yrsa/f16-166-prefix-cache-ple` @
  `a57dd3c0b8a4b605e8232bc3df9afaf45e9298b0` (= fork/main,
  ls-remote verified before and after; worktree clean at
  close — nothing to commit or push).
- Build: the integ162/F16-165 pattern (nix develop, cmake
  gpu tree, `-DGUFO_EXTENSIONS=*`,
  `-DGUFO_EXTENSION_DIRS=$W/extensions/gemma4`, targets
  `gufo gemma4_tests`); configure_exit=0, build_exit=0.
  Binary `build-gpu/gufo` sha256
  `7f6184d0319f367b6fc13293b00982c2d6dfbdbc62a002df946882e978c80b5a`.
- Model: `/home/volmarr/models/gufo/gemma4-e4b-heretic-housetuned.F16.gguf`,
  sha256 `b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3`
  (= the FIXTURES.md F16 rung pin; the PLE ladder rung).
- Evidence: `~/src/gufo-f16-bench/prefix166/` on purpleraider
  (`prefix_bench.py` + `prefix_bench.json`, `server.log`,
  `bench.log`/`bench_state.txt`, build/configure logs,
  `ctest_continuation_f16.log`, `ctest_gemma4.log`,
  `ctest_decode_regression_solo.log`,
  `ctest_decode_regression_solo2.log`, state files).
- Resident Gufo supervisor pid 3453405 verified alive
  before/after every leg (etime 7-07:08 at close), never
  touched; side port 18771 only, released. GPU flock held
  per leg by the runner scripts; free at close. Transient
  Ollama :11437 never touched. A runtime execution-risk
  flag was raised on one device result early in the slice;
  noted per Household Law 15 and work continued.

## Shared-prefix serve bench (E4B F16, PLE, F16 KV)

Side instance `gufo serve llm` on port 18771, context
16384, greedy t=0, seed 42, speculative off, think off,
`GUFO_KV_CACHE_TYPE=f16`, RAM cache at its default (auto —
NOT disabled; the F16-165 parity harness disables it, this
bench deliberately does not). `cache_prompt` defaults true
and was passed explicitly. Prompt construction: a
~2,420-token shared prefix (30 numbered repetitions of a
harbour-ledger paragraph) + suffix; chat-templated prompt
totals below are the server's own counts. One unrelated
warm-up request discarded first. All numbers from the
response `timings` object and the server's `[http]`
completion lines in `server.log` (agree exactly).

| Row | Prompt tok | Prefill tok | Cached tok | Prompt ms | TTFT ms | Gen | Bytes |
|---|---|---|---|---|---|---|---|
| A cold | 2,476 | 2,476 | 0 | 934.19 | 936.0 | 48 | `8cc15759b7bb…` |
| A warm (exact repeat) | 2,476 | **0** | **2,476** | **0** | **2.3** | 48 | IDENTICAL |
| B shared prefix, new suffix | 2,478 | 430 | 2,048 | 205.67 | 207.4 | 48 | `b0b05709ca21…` (own text) |
| A with `cache_prompt=false` | 2,476 | 2,476 | 0 | 968.99 | 970.5 | 48 | IDENTICAL |

- **Repeat-prefill gain (the gate):** 934.19 ms → 0 ms of
  prefill on the exact repeat (restore cost 2.01 ms,
  `cache_n=2476`); TTFT 936.0 → 2.3 ms (~400×). The
  cache-disabled control re-prefills in 968.99 ms, proving
  the warm number is the cache, not machine drift. The
  shared-prefix row shows the partial case: 2,048 tokens
  restored (restore 1.31 ms), only the 430-token suffix
  prefilled — 205.67 ms vs the ~935 ms a cold 2,478-token
  prompt costs.
- **Capture health:** cold A captured 3 checkpoints
  (ids 6, 687, 1123; 142,540,800 B capacity, 136,894,324 B
  payload); B captured 2 more. Whole-log counts:
  `capture_failed` = 0, `snapshot_skipped` = 0.
- **Fidelity gate:** A cold == A warm == A no-cache,
  byte-identical (sha256 `8cc15759b7bb…`); the restored
  response is the uninterrupted response.

## Capture/restore tests (PLE + F16 KV)

`ctest -R 'gemma4.(ple_)?continuation'` under the flock
with `GUFO_GEMMA4_MODEL` = the E4B F16 rung and
`GUFO_KV_CACHE_TYPE=f16` pinned (evidence
`ctest_continuation_f16.log`): **3/3 Passed** —
gemma4.continuation (10.26 s), gemma4.ple_continuation
(2.68 s), gemma4.continuation_perturbed (8.30 s).
ple_continuation (F16-026) is the adapter-level proof: a
PLE session checkpoint captured mid-stream and restored
into a slot poisoned by a different token stream continues
byte-identically (tokens + full logits) to the
uninterrupted run; this slice re-proves it with the KV
format pinned to F16 explicitly, and the serve bench above
proves the same capture/restore through the production
component-cache path the 244e4241 fix concerned.

## Slice battery

`ctest -L gemma4` on the built tree (flock-held; evidence
`ctest_gemma4.log`): **58 passed / 2 skipped / 4 failed of
64** — three failures are EXACTLY the F16-159 documented
allowed three (gemma4.artifact, gemma4.target,
gemma4.kv_q8_recheck / F16-139-D1); skips are the vision
pair; gemma4.prefill_regression Passed outright and
gemma4.robustness_regression Passed. The fourth failure,
**gemma4.decode_regression, is classified a contention
artifact, with proof:** in the battery it failed its
tg d8192 band check (18.64 vs baseline 21.19 t/s, ratio
0.8797, band [0.97, 1.03]); solo rerun #1 under the flock
returned the test's own **CONTENTION_SUSPECT** verdict
(control drift > 3%, the F16-010 rig rule — no verdict);
solo rerun #2 **Passed outright** (exit 0, 100%) on the
identical tree. The contention source is named: the
resident's own serve child (pid 2181089, 26B-A4B Q8_0 +
MTP, started 08:21 during this slice) was actively serving
throughout the battery window — MemAvailable sat at
~79.7 GiB vs ~115 GiB at slice start — i.e. Volmarr's own
use of the machine, which the campaign yields to. The
identical tree passed this test in F16-165's battery hours
earlier. No code change is owed by this row.

## Rails held

- Resident Gufo supervisor pid 3453405 verified alive
  before and after every leg, never touched, signalled, or
  reconfigured; its serve child was observed, never
  touched. Side port 18771 only, released at close.
- GPU flock: held by each runner script; free at close.
  Machine up 25 days (no just-booted concern). No
  permanent services; plain processes only. No Docker, no
  hardcoded IPs, no README changes.
- **Record-only banking:** no code, test, harness, or
  config change anywhere — the worktree
  `~/src/gufo-f16-prefix166` is clean at a57dd3c0 and
  branch `yrsa/f16-166-prefix-cache-ple` carries no commit;
  nothing pushed; Ugla main unmoved @ a57dd3c0 (ls-remote
  verified at close).

**Phase 10: F16-166 banked (record-only). GATE MET —
prefix capture/restore proven for PLE + F16 KV with the
repeat-prefill gain measured (934→0 ms prefill; TTFT
936→2.3 ms) and byte-identical restored responses. Next:
F16-167 (continuation matrix). F16-139-D1 stands as
before. F16-045 gate unchanged.**
