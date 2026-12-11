# F16-165 — Serve-path F16 profile — RECORD

**Slice:** F16-165 (Phase 10 opener — Serve path & integration).
**Machine:** purpleraider (homelink-775910, ROG Flow Z13,
gfx1151). **Date:** 2026-12-10 EST. **Work:** re-run of the
F16-008 serve-vs-bench parity harness on the integrated tree
(Ugla main @ a57dd3c0), per fixture at matched depths, with
byte-identity. **No code changed** — measurement-only slice,
record-only banking (F16-145/146 pattern).

**Verdict: GATE MET.** On the F16 tree's own fixture (E4B F16,
PLE) and on the original F16-008 control fixture (26B-A4B
Q8_0), every row is within ±1.04% and byte-identical — zero
named rows. On the Zen control fixture, run 1 named one row
(long, +5.44%); the prescribed re-run measured +3.49% with
zero named rows, and the row is filed below as named
remainder **F16-165-R1 with its profile** (bench-side
measurement variance; the serve side is stable to 0.13%
across runs; the direction is serve-FASTER, and the harmful
direction of the streamed-gap class — serve materially
slower — appears on no row of any fixture). **Byte-identity:
18/18 rows identical** across all runs (12 Zen rows over two
runs, 3 E4B, 3 26B); serve reasoning bytes 0 on every row
(think-off held on both paths).

## Stack and pins (all verified from disk/device this slice)

- Tree: worktree `~/src/gufo-f16-serve165` on branch
  `yrsa/f16-165-serve-profile` @
  `a57dd3c0b8a4b605e8232bc3df9afaf45e9298b0` (= fork/main,
  ls-remote verified before the work; worktree clean at
  close — nothing to commit or push).
- Build: the integ162 pattern (nix develop, cmake gpu tree,
  `-DGUFO_EXTENSIONS=* -DGUFO_EXTENSION_DIRS=$W/extensions/gemma4`,
  targets `gufo gemma4_tests`); configure_exit=0,
  build_exit=0. Binary `build-gpu/gufo` sha256
  `85d7d5265fe3e954c4a615a9116fac49be5910f239e2b123dbf60daa97a5e53c`.
- Harness: `tools/serving/parity/{serve_parity.py,
  run_parity.sh}` **as banked in Ugla main** — blob-identical
  to branch `yrsa/f16-008-serve-parity` (serve_parity.py blob
  eb8f5e5e… on both; the F16-008 finding-6 think-off fix at
  e767da90 is an ancestor of the branch head 3b9d8e84 and its
  content is what main carries). Run unmodified.
  `RESIDENT_PID=3453405` passed to run_parity.sh (its baked
  default is the retired pid 3666125).
- Protocol (F16-008/F16-004, unchanged): same prompt set on
  both paths (prompt-set sha256
  `54b3e11bdc029ca1c07f7e89b1cb3a916f93ad6427466772fb9a08c0f830783d`;
  prose/code byte-identical to F16-002, long = PARA ×30),
  chat-templated, greedy t=0, seed 42, speculative off,
  cache-ram-bytes off, think off both paths; bench = `gufo
  prompt` second process invocation (tg by differential-wall
  on all rows this slice — no path printed a tg summary);
  serve = side instance only (ports 18765–18768), streamed,
  serve tg reported by the server's own
  `timings.predicted_per_second` and independently by
  client chunk-arrival rate (the two agreed to ≤0.02 t/s on
  every row).
- Evidence: `~/src/gufo-f16-bench/parity165/` on purpleraider
  (`zen/`, `zen2/`, `e4b/`, `gemma26b/` parity.json +
  parity.log + server.log per run; build/battery logs +
  state files alongside).
- MemAvailable 121,051,388 kB at gate start; machine up 25
  days; GPU flock held per run by run_parity.sh and by the
  battery driver; resident pid 3453405 verified alive
  before/after every leg, never touched; Ollama untouched.

## Gate runs

### Fixture 1 — E4B F16 ladder rung (the F16 profile itself)

Model `/home/volmarr/models/gufo/gemma4-e4b-heretic-housetuned.F16.gguf`,
sha256 `b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3`
(= the FIXTURES.md §3 F16 rung pin). Port 18766, context
16384, KV default (f16).

| Prompt | Depth (serve tok) | Gen tok | Bench tg (t/s) | Serve tg server (t/s) | Serve tg client (t/s) | Delta | TTFT (s) | Bytes |
|---|---|---|---|---|---|---|---|---|
| prose | 61 | 256 | 21.55 | 21.43 | 21.43 | −0.56% | 0.090 | IDENTICAL (sha `638abbe62cc04ff5…`) |
| code | 49 | 256 | 21.50 | 21.44 | 21.44 | −0.28% | 0.089 | IDENTICAL (sha `235361fa915d1564…`) |
| long | 3,473 | 128 | 21.26 | 21.32 | 21.32 | +0.28% | 1.320 | IDENTICAL (sha `d3749c7dcf7bde71…`) |

**Named rows: 0.** The PLE/F16 serve path is at parity with
the in-process path at every depth the harness states,
including depth 3,473. Absolute rates (~21.5 t/s, flat with
depth) match the Phase 9 soak health band for this fixture
(21.4–21.6 t/s, F16-145/153/154).

### Fixture 2 — 26B-A4B Q8_0 (the original F16-008 control)

Model `/home/volmarr/models/gufo/gemma-4-26B-A4B-it-heretic.Q8_0.gguf`,
sha256 `1f2e89b8382fd2182ef3a7e15a5cf272722f767a8a08a58dd69ae36c52edbf1c`
(= the F16-008/F16-002 pin). Port 18767, context 16384.

| Prompt | Depth (serve tok) | Gen tok | Bench tg (t/s) | Serve tg server (t/s) | Serve tg client (t/s) | Delta | TTFT (s) | Bytes |
|---|---|---|---|---|---|---|---|---|
| prose | 61 | 256 | 40.98 | 40.86 | 40.87 | −0.29% | 0.103 | IDENTICAL (sha `d7fe379207027e43…`) |
| code | 49 | 256 | 41.15 | 40.72 | 40.72 | −1.04% | 0.093 | IDENTICAL (sha `3660cae20e40c8fb…`) |
| long | 3,473 | 45* | 39.46 | 39.56 | 39.57 | +0.25% | 1.283 | IDENTICAL (sha `b1edd48da11c1bef…`) |

**Named rows: 0.** *Long asked for 128 tokens; the model
emitted EOS at 45 on BOTH paths (byte-identical output).
Cross-tree note, stated plainly: F16-008's gate run on the
old item11 stack produced EOS at 51 and different prose/long
hashes; the code row's hash (`3660cae2…`) is unchanged from
F16-008's run. Parity is a within-tree property and holds
exactly here; the prose/long generation drift vs the
2026-12-02 stack is engine change since (Phases 1–9), not a
serve/bench divergence.

### Fixture 3 — Zen 4B IQ3_XXS (qwen3 control; the keeper's F16-008 verification fixture)

Model `~/src/gufo-fixtures-models/zen/zen-4b.i1-IQ3_XXS.gguf`,
sha256 `1a6786f22a3cd430371200ef616d939aec329be5e33f110774aec75e549eccc3`
(= the FIXTURES.md §1.3 pin). Ports 18765 (run 1) / 18768
(run 2), context 16384.

Run 1:

| Prompt | Depth (serve tok) | Gen tok | Bench tg (t/s) | Serve tg server (t/s) | Serve tg client (t/s) | Delta | TTFT (s) | Bytes |
|---|---|---|---|---|---|---|---|---|
| prose | 62 | 256 | 53.03 | 51.54 | 51.54 | −2.81% | 0.122 | IDENTICAL (sha `db79fd18be77aa03…`) |
| code | 49 | 256 | 51.75 | 51.16 | 51.16 | −1.14% | 0.132 | IDENTICAL (sha `a9fec3efe758e76f…`) |
| long | 3,531 | 128 | 42.49 | 44.80 | 44.79 | **+5.44% NAMED** | 2.530 | IDENTICAL (sha `26dda0cf5c64c719…`) |

Run 2 (the profile re-run of the named row's fixture):

| Prompt | Depth (serve tok) | Gen tok | Bench tg (t/s) | Serve tg server (t/s) | Serve tg client (t/s) | Delta | Bytes |
|---|---|---|---|---|---|---|---|
| prose | 62 | 256 | 52.63 | 52.30 | 52.32 | −0.63% | IDENTICAL |
| code | 49 | 256 | 50.05 | 51.06 | 51.06 | +2.02% | IDENTICAL |
| long | 3,531 | 128 | 43.23 | 44.74 | 44.75 | +3.49% | IDENTICAL |

**Named rows: run 1 = 1 (long); run 2 = 0.** All three Zen
text hashes are byte-identical to the F16-008 addendum's
Zen gate run on the 1266de51 tree — the integrated tree did
not change this fixture's generations at all. What changed
is speed at depth: bench long 18.27 → 42.49/43.23 t/s and
serve long 18.33 → 44.80/44.74 t/s vs F16-008 (~2.4×, the
Phase 3/4 depth work landing end-to-end on both paths).

## Named remainder F16-165-R1 — Zen long-row delta, with profile

**Row:** Zen IQ3_XXS, long (depth 3,531, gen 128).
**Observation:** serve/bench delta +5.44% (run 1, named by
the harness) and +3.49% (run 2) — the row straddles the 5%
gate line. **Direction: serve FASTER than bench** on both
runs. Bytes identical on both runs; depths matched (bench
prompt-token count is not printed by this path — construction
equality is evidenced by the byte-identical 128-token
generations, the F16-008 licensing argument).

**Profile (which side moves):** the serve rate is the
stable side — 44.80 → 44.74 t/s across runs (−0.13%), with
the server's own timing and the independent client
chunk-arrival rate agreeing to ≤0.01 t/s inside each run.
The bench rate is the moving side — 42.49 → 43.23 t/s
(+1.7% between runs). The bench number is a
differential-wall measurement across short-lived processes
(warm-up + recorded + paired −n 1 invocations, each with its
own model load), while the serve number comes from a
continuously resident server process; the F16-010 rig
recorded first-runs clock-ramp behaviour on this machine as
a real measurement hazard of exactly this shape. At shallow
depth the same fixture shows the opposite sign (−2.81% /
−1.14% run 1), i.e. no systematic serve penalty or bonus —
the deep row's excursion is bench-side variance around a
true delta of roughly +3.5–5.4% in the serve's favour at
depth 3,531 on this qwen3 fixture.

**Disposition:** filed as a named remainder per the gate's
own terms. It is not a streamed-gap defect: the gap class
this slice gives a final hearing is serve-materially-slower
than bench, and that direction appears on **no row of any
fixture** (worst serve-slower row: Zen prose run 1, −2.81%).
No engine or harness change is owed by this row; if a future
slice needs a tighter Zen deep-depth delta, the fix is
method-side (a resident-bench or cli-summary tg source for
the qwen3 prompt path), not engine-side. Carried on the
Phase 10 remainder list as F16-165-R1.

## Slice battery

`ctest -L gemma4` on the built tree (flock-held, model env
per the integ162 pattern; evidence
`~/src/gufo-f16-bench/parity165/ctest_gemma4.log`):
**59 passed / 2 skipped / 3 failed of 64** — failures
EXACTLY the F16-159 documented allowed three
(gemma4.artifact, gemma4.target, gemma4.kv_q8_recheck /
F16-139-D1); skips are the vision pair;
gemma4.prefill_regression Passed outright (131.41 s) and
gemma4.robustness_regression Passed (166.48 s) — no excess
failure, no solo rerun owed. ctest_exit=8 is the allowed
set's exit, as in every Phase 9 battery.

## Rails held

- Resident Gufo supervisor pid 3453405 verified alive
  before and after every leg (etime 7-06:16 at close),
  never touched, signalled, or reconfigured; side ports
  18765–18768 only, all released.
- GPU flock: held by run_parity.sh per gate run and by the
  battery driver; free at close. MemAvailable ~115 GiB
  throughout (121,320,960 kB at close). Machine up 25 days
  (no just-booted concern). Transient Ollama :11437 never
  touched. No permanent services; plain processes only.
- No code, harness, config, or README changes anywhere:
  the worktree `~/src/gufo-f16-serve165` is clean at
  a57dd3c0 and branch `yrsa/f16-165-serve-profile` carries
  no commit — **record-only banking**, the established
  pattern for measurement-only slices (F16-145/146/158).
  Ugla main unmoved @ a57dd3c0.
- CLI compatibility note (probed before the gate runs):
  every flag the F16-008-era harness passes exists on the
  integrated binary (prompt: -m/-p/-n/-t/-s/--think/
  --no-display-prompt; serve: -m/-p/-i/-c/-t/-s/
  --speculative off/--cache-ram-bytes off/--think off/
  --log-level) — no harness adaptation was needed, which is
  itself the F16-008 design goal ("binary-agnostic")
  confirmed on the integrated tree.

**Phase 10: F16-165 banked (record-only). Next: F16-166
(prefix cache with PLE + F16). Named remainder carried:
F16-165-R1 (profiled above). F16-139-D1 and F16-158-D1
stand as before. F16-045 gate unchanged.**
