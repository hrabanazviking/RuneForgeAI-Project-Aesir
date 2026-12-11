# F16-170 — TTFT engineering — RECORD

**Slice:** F16-170 (Phase 10 — Serve path & integration).
**Machine:** purpleraider (homelink-775910, ROG Flow Z13,
gfx1151). **Date:** 2026-12-10 EST. **Work:** TTFT table by
prompt length (512–32768) on the integrated tree vs the
Phase 0 baseline. Measurement-only slice: no engine code
changed; the banked commit is the gate document itself
(`docs/internal/TTFT_DELTA.md` in-tree).

**Verdict: GATE MET — TTFT_DELTA.md filed; no length got
slower.** At every length where a Phase 0 baseline cell
exists (512 / 2048 / 4096 / 8192), the integrated tree's
serve TTFT beats every baseline fixture row's implied TTFT
(−37.5% to −61.5% vs the Zen IQ3_XXS control). Against the
one same-fixture Phase-0 serve point (F16-028, E4B F16,
6,323 tok, TTFT 2,498.9 ms) the current tree is flat
(−1.4% interpolated, within noise). The four lengths with
no baseline cell (1024 / 16384 / 24576 / 32768) are named
as such in the delta document — no baseline value was
interpolated or invented for them.

## Method

- Side serve instance only (port 18774, context 40960,
  `--cache-ram-bytes off`, `--think off`,
  `--speculative off`, server `-t 0 -s 42`,
  `GUFO_KV_CACHE_TYPE=f16`), never the resident. Harness
  `probe.py` in the evidence folder (sha256 pinned below).
- TTFT = client wall from request send to the first SSE
  chunk carrying generated text, streamed
  `/v1/completions`, greedy, seed 42, `max_tokens 8`;
  median of 3 reps per length. The server's own
  `timings.prompt_ms` is recorded beside each cell and
  tracks client TTFT within ~3 ms at every length.
- Prompt construction (depth-stated, F16-004 protocol;
  the F16-169 filler): whole-sentence filler + fixed
  suffix question, calibrated on the serve's own
  completion-usage counts; admitted prompt tokens stated
  per row (516 / 1,034 / 2,056 / 4,100 / 8,202 / 16,392 /
  24,582 / 32,772). `cache_n = 0` in every rep — the RAM
  prefix cache is off, so every cell is a full cold
  prefill (warm repeat TTFT is F16-166's ground: 936.0 →
  2.3 ms at 2,476 tokens). One non-streamed cross-check
  per length agrees (server prompt_ms within noise).
- Baseline side: BASELINE_TABLE.md §3 (tree 1266de51)
  carries bench-mode prefill rates, not serve TTFT; the
  delta uses its implied TTFT (length / pp-rate) at the
  four matched lengths, cross-fixture, stated plainly in
  TTFT_DELTA.md. The E4B F16 fixture has no baseline bench
  row (load-blocked on the as-is tree); its Phase-0 serve
  anchor is F16-028's long row.

## Results (integrated tree, E4B F16 rung)

| Target | Admitted tok | Client TTFT median (ms) | Server prompt_ms median | Effective prefill (tok/s) |
|---:|---:|---:|---:|---:|
| 512 | 516 | 211.83 | 210.86 | 2,447 |
| 1024 | 1,034 | 367.34 | 366.85 | 2,819 |
| 2048 | 2,056 | 765.15 | 764.01 | 2,691 |
| 4096 | 4,100 | 1,553.09 | 1,551.64 | 2,642 |
| 8192 | 8,202 | 3,233.82 | 3,232.06 | 2,538 |
| 16384 | 16,392 | 7,053.60 | 7,051.63 | 2,325 |
| 24576 | 24,582 | 11,448.94 | 11,446.61 | 2,148 |
| 32768 | 32,772 | 16,416.54 | 16,413.86 | 1,997 |

All eight lengths ran at context 40960; none was
unrunnable. Rep spread < 0.5% at every length. Shape,
named: effective prefill rate peaks at 1024 (2,819 tok/s)
and declines monotonically to 1,997 tok/s at 32768
(−29% across the range) — the long-length attention
slope. Delta vs baseline implied TTFT (Zen IQ3_XXS
control): 512 −47.8%, 2048 −37.5%, 4096 −48.5%,
8192 −61.5%; vs Zen IQ1_S −48.4 / −37.8 / −48.8 / −62.3%;
vs SmolLM2 IQ2_M −90.8 / −93.4 / −96.1 / −97.5%.
F16-165's integrated-tree long row (3,473 tok, TTFT
1.320 s) sits on this curve (interpolated ~1,317 ms),
cross-checking the method.

## Stack and pins (verified from disk/device this slice)

- Tree: worktree `~/src/gufo-f16-ttft170` on branch
  `yrsa/f16-170-ttft`, based on fork/main @
  `a57dd3c0b8a4b605e8232bc3df9afaf45e9298b0` (fetch +
  ls-remote verified before worktree creation and at
  banking; main unmoved). "Integrated tree" here is main
  as-is: banked slices F16-167/168/169 are not in this
  main yet — stated plainly in TTFT_DELTA.md; none of
  them touches the prefill path this slice measures.
- Banked: commit `2f6d6d32ef7e6aec26c0b3c4d7d9071b0ba7abd1`
  on `yrsa/f16-170-ttft` (1 file, +117:
  `docs/internal/TTFT_DELTA.md`, sha256
  `c4c36f049c1dc4fb67ad3b7a213135f0d72768077de52e9be4e981119f540da9`
  — the gate document; measurement-only, no engine code).
  Push: explicit refspec, ls-remote verified at
  `2f6d6d32…` after push; worktree clean at close.
- Build: the F16-169 pattern (nix develop, cmake gpu
  tree, `-DGUFO_EXTENSIONS=*`,
  `-DGUFO_EXTENSION_DIRS=$W/extensions/gemma4`);
  configure_exit=0, build_exit=0. Binary
  `build-gpu/gufo` sha256
  `20d299a801af98bbd990737951fa7c6245ca058bbede8f476d0f59c8f2bc171c`.
- Fixture: E4B F16 rung
  `/home/volmarr/models/gufo/gemma4-e4b-heretic-housetuned.F16.gguf`,
  sha256
  `b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3`
  (re-verified from disk this slice).
- Evidence: `~/src/gufo-f16-bench/ttft170/` on
  purpleraider (`build.sh`, `run_probe.sh`, `probe.py`
  sha256
  `ef0b804d86fd27270fc39a4fd4f1fb642760425b662adb768a8d08c9320493b0`,
  `probe_results.txt` (VERDICT DONE, all 8 lengths),
  `probe_state.txt`, `serve_ttft.log`, `run_battery.sh`,
  `build_neighbours.log`, `ctest_neighbours.log`,
  `ctest_gemma4.log`, `battery_state.txt`, configure/
  build logs, `state.txt`).
- Resident Gufo supervisor pid 3453405 verified alive
  before/after every leg (etime 7-14:53 → 7-15:29),
  never touched. GPU flock held per leg by the runner
  scripts; free at close. MemAvailable ~121 GiB
  throughout. Transient Ollama :11437 never touched.

## Slice battery

- The slice's own gate: the eight-length TTFT table +
  TTFT_DELTA.md above — **PASS** (probe VERDICT DONE,
  exit 0).
- Neighbours (`ctest -R 'http_server|http_serve_hardening|
  openai_chat|metrics_golden'`): **5/5 Passed** —
  openai_chat_test, http_server_test,
  http_serve_hardening_test, metrics_golden_test,
  http_server_signals_test (neighbours_exit=0).
- Full `ctest -L gemma4`: **59 passed / 2 skipped / 3
  failed of 64** — the 3 failures are EXACTLY the
  F16-159 documented allowed three (gemma4.artifact,
  gemma4.target, gemma4.kv_q8_recheck / F16-139-D1);
  skips are the vision pair. Identical tally to
  F16-168/169. gemma4.decode_regression and
  gemma4.prefill_regression both Passed outright.

## Rails held

- Resident pid 3453405 verified alive before/after every
  leg, never touched, signalled, or reconfigured. Probes
  used a side instance on port 18774 only. Transient
  Ollama :11437 never touched.
- GPU flock: held by each runner script; free at close.
  Machine up 25 days. No permanent services; plain
  processes only. No Docker, no hardcoded IPs, no README
  changes, no picture/data files touched. No engine code
  changed — measurement only.
- Banking: fetch + remote-diff before push (fork/main
  verified unmoved @ a57dd3c0), explicit refspec push,
  ls-remote verification after push. Nothing pushed to
  main; integration is the keeper's duty. F16-045 gate
  untouched and unneeded.

**Phase 10: F16-170 banked. GATE MET — TTFT table by
prompt length 512–32768 measured for real on the
integrated tree (client TTFT 211.83 ms @ 516 tok →
16,416.54 ms @ 32,772 tok; effective prefill 2,819 →
1,997 tok/s across the range), TTFT_DELTA.md filed, and
no length slower than any Phase 0 baseline row at any
matched length; the same-fixture F16-028 anchor is flat
within noise, and the four no-baseline lengths are named.
Next: F16-171 (multi-tenant fairness). F16-139-D1 stands
as before. F16-045 gate unchanged.**
