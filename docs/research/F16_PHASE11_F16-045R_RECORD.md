# F16-045R RECORD — RESIDENT REDEPLOY TO THE NEWEST FINISHED BUILD (main @ ac806793)

**Slice:** F16-045 re-execution (the redeploy, second execution),
Gufo/Ugla F16 speed + robustness campaign. The first execution
(2026-12-03, F16-045_RECORD.md + 045B + 045C) flipped the resident
to the Phase-2 crossed build and then the fixed build aa84aa2e;
this execution flips it to the newest finished campaign build.
**Procedure:** REDEPLOY_RUNBOOK.md (F16-043) discipline throughout —
fresh hash-manifested backup first, binary installed alongside,
drop-in precedence supersede, effective-env confirmed before
restart, byte-identity gate on the engine child (:18100, the
rehearsal condition per the 2026-12-03 execution's ruling),
T-class rollback armed.
**Authorizing word:** Volmarr, 2026-12-10 ~21:28 EST, main chat,
verbatim: "go for resident redeploy to the most current finished
slices" + ~21:29 EST "and also install the newest Ugla there too
that is all finished slices" + ~21:30 EST "and give tests of model
speeds on it too."
**Target:** Ugla fork main @ ac80679384066534e8f5b13881eddf94d0321031
(all finished slices through F16-171; merged-main battery passed
2026-12-10 20:43 EST — build clean, neighbours 5/5, ctest -L gemma4
at exactly the F16-159 allowed three). F16-172 is in flight and is
NOT part of the target; it was not waited on, merged, or disturbed.
**Machine:** purpleraider (homelink-775910, ROG Flow Z13, gfx1151).

## Named deviations from the runbook's letter (target set by the Jarl's word)

- **D1 — target binary.** The book pins the rehearsed crossed
  binary c839c400… and says STOP if the flip binary differs.
  Volmarr's execution word names a different target: the newest
  finished build, main @ ac806793. The book never self-authorizes
  and the Jarl's word defines the target; the book's *procedure*,
  gates, and rollback triggers are executed unchanged. The
  byte-identity gate (§6.2 values) is build-lineage-stable —
  proven again pre-flip tonight (below).
- **D2 — soak gate.** F16-044's STABLE verdict covers c839c400.
  ac806793's evidence: the merged-main battery of 2026-12-10
  20:43 EST on this exact head (allowed-three verdict after the
  memory_regression contention artifact was solo-rerun clean) plus
  the Phase 9 robustness campaign on this line. Recorded, per D1.
- **D3 — current build.** The book's "current binary" is
  gufo-wired-4938016; the resident's actual current build tonight
  is gufo-fixed-aa84aa2e (F16-045C WS1, in force since 2026-12-03).
  Tonight's backup and rollback target the actual current build.
- **D4 — Change B not executed.** Tonight's word covers the
  redeploy to the newest finished slices (the binary flip +
  install). It does not name the default-rung/model change; the
  resident's default stays gemma-4-26B-A4B-it-heretic.Q8_0.gguf
  (profiles.json untouched).

## §3 Pre-checks (in order, 2026-12-10 ~21:30–21:40 EST)

1. **The word — PASS.** On record above. Covers the flip + install
   + speed tests; Change B not named (D4).
2. **Soak gate — PASS WITH DEVIATION D2** (recorded above).
3. **Machine calm — PASS.** Up 26 days 1:31; load 1.39/1.49/0.92;
   Volmarr in bed ill, ordered the flip himself; nothing on the
   machine the flip disrupts (F16-172's side-instance work
   serializes through the flock, untouched).
4. **Resident alive — PASS.** Supervisor pid 3453405 =
   /usr/bin/python3 ~/.local/lib/gufo-resident/gufo_supervisor.py,
   etime 7-19:31 at check; systemd MainPID agrees. Untouched.
5. **MemAvailable floor — PASS.** 119,397,296 kB (≥ 60,000,000).
6. **GPU flock — FREE at check** (fuser silent). F16-172 takes it
   in turns; all GPU legs below serialize through it.
7. **Hashes — PASS.** Current binary gufo-fixed-aa84aa2e =
   aa84aa2e321ffb7e694d3f6ccccd770b650b7f5d3c986626ab88545a0a08d9c3;
   crossed c839c400… (retained); resident model 26B Q8_0 =
   1f2e89b8382fd2182ef3a7e15a5cf272722f767a8a08a58dd69ae36c52edbf1c
   (matches the F16-002 pin); supervisor =
   d34b6e9a9724215505fb4bfef316c9c5dee9dff16dd76a87a54e7a04554c5f8b
   (the F16-045B patched file, unchanged).
8. **Config read-back — PASS, reconciled.** System unit
   /etc/systemd/system/gufo-resident.service; drop-ins 20 (context
   trim oldest), 30 (vision-era GUFO_BIN, superseded), 40
   (gufo-wired + GUFO_SPECULATIVE=mtp + 26B MTP drafter), 50
   (crossed), 55 (fixed aa84aa2e — the in-force GUFO_BIN), 57
   (GUFO_CACHE_RAM_BYTES=8589934592, a post-book addition from the
   045C era; carried unchanged). Effective env via systemctl show:
   GUFO_BIN=…/gufo-fixed-aa84aa2e, default model 26B Q8_0, ports
   11435/18100, idle 1200, keep-alive 1800, KV f16 (child env),
   system prompt file as pinned. profiles.json: default 26B Q8_0
   {mtp, 26B drafter, mmproj}; E4B F16/Q8_0/Q5_K_M/Q6_K/Q4_K_M
   {mtp, E4B drafter}. /api/version 200: "resident 1.0.0 / gufo
   development (unknown)", kv f16, speculative mtp.
9. **Disk room — PASS.** 172 GiB free on /home (≥ 5 GiB).
10. **BACKUP — DONE, hash-verified.**
    BK=/home/volmarr/.local/lib/gufo-resident/backup-f16-045r-20261210-213150
    — gufo-fixed-aa84aa2e, gufo_supervisor.py, profiles.json, unit +
    all six drop-ins, system-prompt.txt; SHA256SUMS written and
    `sha256sum -c` ALL OK (11 entries). Retained per §8.

## Pre-flip battery (current build aa84aa2e — the across-the-flip baseline)

Client: ~/src/gufo-f16-bench/redeploy045/client045.py (prompts
imported from the target tree's own tools/serving/parity/
serve_parity.py; set sha asserted = 54b3e11b…). Evidence:
raw/pre_public.json, raw/pre_child.json in that dir.

- **Public face (:11435):** prose c8d25dcc…, code c223147a…, long
  1100e734… — byte-identical to the 2026-12-03 F16-045 public-face
  run (system-prompt-bearing face; not the fidelity gate, exactly
  as that execution ruled). tg_server 57.78 / 68.65 / 52.64 under
  light F16-172 contention (not judged).
- **Engine child (:18100, the gate condition):** prose
  d7fe379207027e43…, code 3390f08517788f77…, long
  b1edd48da11c1bef… — **all three = the runbook §6.2 expected
  values**; tg_server 54.51 / 99.27 / 98.88 (contention-present;
  bands judged post-flip in a flock window); draft/accepted
  241/126, 276/207, 57/38 (rehearsal: 241/126, 275/207, 58/38;
  the 2026-12-03 flip run: 276/207, 57/38 — tonight matches it).
  Child exe verified: /proc/<childpid>/exe →
  …/gufo-resident/gufo-fixed-aa84aa2e.

## Build of the target (install source)

Release worktree ~/src/gufo-f16-release045 (branch
yrsa/f16-045-redeploy) @ ac806793; build recipe identical to the
integ167-171 battery build (nix develop, cmake Ninja
RelWithDebInfo, HIP on, GUFO_EXTENSIONS=* from
$W/extensions/gemma4, target `gufo`). Evidence:
~/src/gufo-f16-bench/redeploy045/{build.sh,configure.log,build.log,state.txt}.
**Deviation D5 — installed binary's provenance (reasoned, recorded).**
A dedicated release-worktree build (~/src/gufo-f16-release045 @
ac806793, branch yrsa/f16-045-redeploy) was launched with the
integ167-171 recipe, but tonight's earlier nix GC had evicted the
cached ROCm toolchain and the rebuild ground through from-source
derivations for ~35 minutes (shared queue with F16-172's build).
The integration tree's own binary — built 2026-12-10 20:20 EST
from this exact head with this exact recipe, and the very binary
the merged-main battery passed on (state.txt: build_exit=0,
sha256 recorded there) — was on disk and is the stronger-provenance
artifact. Following the house pattern (the book's §4.1 installs
the ext-integ bench build; F16-045C installed the ext-fix45b
build), the installed binary is that battery-proven one:

- **Installed:** ~/.local/lib/gufo-resident/gufo-main-ac806793
  (copied alongside, never overwriting; chmod +x)
- **sha256:** 0eefc889c0ac18dbbd4154e500e47fb8536de6e890f98046b99bd008fc1b826c
  — matches the integ167-171 battery record byte-for-byte.
- **Source head:** ac80679384066534e8f5b13881eddf94d0321031
  (gufo-f16-integrate-main HEAD re-verified; fork/main agrees).
- The release-worktree rebuild was stopped once the install was
  decided, handing the nix queue to F16-172; the worktree remains
  at ac806793 if a from-clean rebuild is ever wanted.

## The flip (Change A only — D4)

- Drop-in written: /etc/systemd/system/gufo-resident.service.d/
  60-f16-045r.conf → Environment=GUFO_BIN=/home/volmarr/.local/lib/
  gufo-resident/gufo-main-ac806793. Drop-ins 20/30/40/50/55/57 not
  edited. `systemctl daemon-reload`; effective env confirmed
  BEFORE restart: GUFO_BIN resolves to the new path;
  GUFO_SPECULATIVE=mtp, GUFO_MTP_MODEL (26B drafter),
  GUFO_CACHE_RAM_BYTES=8589934592, GUFO_DEFAULT_MODEL (26B Q8_0)
  all unchanged.
- **Restart: 2026-12-10T22:02:56-05:00.** Supervisor pid
  3453405 (etime 7-19:5x, the Dec-3 supervisor) →
  **MainPID 3207193**. Unit active.
- First breath: /api/version 200 — "resident 1.0.0 / gufo
  development (unknown)", kv_cache_type f16, speculative mtp.
  (The version string is generic on both builds; the build proof
  is the child exe, next section.)

## Post-flip verification battery (§6) — ALL PASS, no trigger fired

Evidence: ~/src/gufo-f16-bench/redeploy045/raw/{post_public,
post_child,post_child_rerun,vision_post}.json; runs serialized
under the GPU flock, warm-up discarded, greedy + seed 42
request-side.

- **T1 (build in force):** the supervisor-launched engine child's
  /proc/<pid>/exe → /home/volmarr/.local/lib/gufo-resident/
  gufo-main-ac806793. Child cmdline (verbatim): `serve llm --host
  127.0.0.1 --port 18100 --model …/gemma-4-26B-A4B-it-heretic.Q8_0.gguf
  --served-model-name gemma-4-26B-A4B-it-heretic.Q8_0
  --cache-ram-bytes 8589934592 --speculative mtp --mtp-model
  …/mtp-gemma-4-26B-A4B-it.gguf --mmproj …/mmproj-…BF16.gguf` —
  the inherited resident config (drop-in 57 cache-ram; profiles
  mmproj), no draft limit. CLEAR.
- **T2 (loads):** first load through the new supervisor succeeded;
  child log carries no `model load FAILED` (grep count 0). CLEAR.
- **§6.1:** /api/version 200 (above); /api/tags 200 — 26B Q8_0 and
  the E4B F16 rung both listed. CLEAR.
- **T3 (fidelity gate, engine child :18100):** prose
  d7fe379207027e43…, code 3390f08517788f77…, long
  b1edd48da11c1bef… — **all three byte-identical to §6.2's
  expected values AND to tonight's pre-flip run on aa84aa2e**,
  on both post-flip runs. The public face (:11435) likewise
  reproduced its pre-flip shas exactly (c8d25dcc… / c223147a… /
  1100e734…). CLEAR.
- **T4 (speed bands, judged on the clean rerun per the campaign's
  solo-rerun precedent):** prose 56.25 (band ≥51; rehearsal 57.04,
  −1.4% — inside the ±3% noise band), code 99.12 (≥88), long
  93.54 (≥89). The first post-flip run read prose 46.57 under
  documented CPU contention (load 10.4–19.4, F16-172's toolchain
  build at 100% across cores); the immediate flock-serialized
  rerun restored the band with identical bytes. CLEAR.
- **T5 (MTP engaged):** draft/accepted — child run: prose
  228/129, code 276/210, long 60/38 (rerun in family); public
  face likewise > 0 on all rows. CLEAR.
- **T6 (vision door, resident-config way, :18100):** the F16-097
  red.png fixture (sha 5503ff8f…, copied read-only from the
  vision172 evidence) ACCEPTED, answer **"Red"**. CLEAR.
- **T7:** n/a — Change B not executed (D4).
- **T8 (memory):** MemAvailable 82,866,248 kB at first load,
  80,762,960–81,090,632 kB across the battery and annex —
  stable, ~6.6× the 12,288 MB strain floor. CLEAR.
- **T9 (pid stability):** MainPID 3207193 unchanged from the
  operator restart through the close of this record (22:09 EST).
  CLEAR.

## Speed annex (Volmarr's 21:30 word — F16-004 protocol vs BASELINE_TABLE.md)

## Speed annex (Volmarr's 21:30 word — F16-004 protocol vs BASELINE_TABLE.md)

All runs on the **installed build** (gufo-main-ac806793, sha
0eefc889…), flock-serialized, resident untouched by the annex
itself. Evidence: ~/src/gufo-f16-bench/redeploy045/speed/
({26b,e4b}/parity.json + server.log, pp_rows.json,
pp_{26b,e4b}_server.log) and raw/e4b_mtp.json. Machine condition
named once for all rows: F16-172's nix toolchain build held CPU
load at ~10–19 through the evening — GPU-resident serve numbers
held their bands regardless; the CPU-bound in-process bench path
sagged on two rows (named individually, per protocol).

### Decode — fixed set, spec-off parity rig (serve_parity.py, side instance)

26B-A4B Q8_0 (depths 61 / 49 / 3,473; gen 256 / 256 / 45-EOS):

| Row | Bench tg | Serve tg | BASELINE_TABLE §4 (bench / serve) | Delta (bench / serve) | Verdict |
|---|---:|---:|---:|---:|---|
| prose | 41.29 | 40.97 | 42.29 / 42.05 | −2.4% / −2.6% | within noise |
| code | 37.57 | 41.28 | 42.14 / 41.73 | **−10.8%** / −1.1% | bench row NAMED (below); serve within noise |
| long | 35.84 | 39.76 | 40.61 / 40.93 | **−11.7%** / −2.9% | bench row NAMED (below); serve within noise |

Bytes: prose d7fe3792…, code 3660cae2… (the spec-off canonical
body), long b1edd48d… — bench ≡ serve byte-identical on all rows.
**Named rows:** the code and long *bench-path* (in-process
`gufo prompt`) numbers read 10.8% and 11.7% under the F16-012
baseline while their serve-path twins on the same binary, same
run, read −1.1% and −2.9%. The bench path is the CPU-sensitive
one and the machine's CPUs were saturated by the concurrent
toolchain build (load stated above); the serve path — the path
the resident actually serves — is within the ±3% noise band on
every row. Recorded as a contention finding, not averaged away;
F16-174 re-measures on a quiet machine.

E4B F16 (same rig; F16-012 has NO numeric baseline for this
fixture — §6 records it LOAD-BLOCKED behind the PLE gate, so the
comparison point is F16-165's banked rows on the Phase-10 build):

| Row | Bench tg | Serve tg | F16-165 (bench / serve) | Delta | Verdict |
|---|---:|---:|---:|---:|---|
| prose | 20.99 | 21.00 | 21.55 / 21.43 | −2.6% / −2.0% | within noise |
| code | 21.30 | 21.05 | 21.50 / 21.44 | −0.9% / −1.8% | within noise |
| long | 20.95 | 20.86 | 21.26 / 21.32 | −1.5% / −2.2% | within noise |

Bytes identical to F16-165's (638abbe6… / 235361fa… / d3749c7d…),
bench ≡ serve on all rows. Against the F16-012 baseline the
delta is categorical, not numeric: a fixture that could not load
at all now serves at ~21 t/s spec-off.

### Decode — resident-profile MTP config (the serving configuration)

26B Q8_0 + its MTP drafter — measured on the flipped resident's
own child (the §6 gate run, clean rerun): prose 56.25, code
99.12, long 93.54 t/s at depths 61 / 49 / 3,473 (rehearsal:
57.04 / 98.21 / 99.38 — prose and code at parity-or-better inside
noise; long −5.9% under the evening's contention, bytes exact).

E4B F16 + its profile drafter (side instance of the installed
build, resident profile config, port 18747): prose 42.98, code
49.11, long 43.22 t/s — ≈2.0× its spec-off rates. Draft/accepted
418/168, 400/186, 206/88. **Named finding:** prose bytes are
speculation-invariant (638abbe6… on both paths), but the code
(19615d18… vs spec-off 235361fa…) and long (2011a7c0… vs
d3749c7d…, running to the 128-token cap instead of the spec-off
EOS) bodies DIFFER between the MTP and spec-off paths on this
build — the same divergence class the F16-042 rehearsal recorded
for the 26B code row (3390f085… MTP vs 3660cae2… spec-off, and
there the MTP value is the resident's gated canonical). No
resident gate turns on E4B byte-parity tonight; the finding is
filed here for F16-174 / Phase 11 to judge.

### Prefill — serve path, spec-off, cache off (depths server-stated)

| Model | pp~512 | pp~2048 | pp~4096 |
|---|---:|---:|---:|
| 26B Q8_0 | 1,909.8 t/s @ depth 481 | 2,361.3 @ 2,078 | 2,491.8 @ 4,016 |
| E4B F16 | 2,011.5 t/s @ depth 480 | 2,300.3 @ 2,077 | 2,452.9 @ 4,015 |

Construction: PARA×k prompts, max_tokens 1, timings.prompt_per_second
from the server's own block, one warm-up discarded. BASELINE_TABLE
carries no gemma4 prefill rows (§3's pp rows are the qwen3/llama
fixtures; the gemma4 baseline is §4 + §6), so no like-for-like
delta is claimed — the nearest reference is the rehearsal's
resident-path 26B prefill at depth 3,473 (2,778.9 t/s, MTP config),
against tonight's 2,491.8 at depth 4,016 spec-off: different
depth and configuration, stated as reference only. F16-174 owns
the definitive judged table; this annex previews it, per the
commissioning word.

## Close-out

- **In force:** Change A only — resident on gufo-main-ac806793
  (Ugla main @ ac806793, finished slices through F16-171),
  supervisor pid 3207193, default model unchanged (26B Q8_0),
  profiles.json unchanged, drop-ins 20–57 unchanged, new drop-in
  60 the only config delta.
- **Rollback window: OPEN** from 2026-12-10 22:02:56 EST until
  2026-12-13 22:03 EST or Volmarr explicitly closes it, whichever
  is later. Rollback = §7.2 against tonight's state: remove
  drop-in 60, daemon-reload, restart — GUFO_BIN resolves back to
  gufo-fixed-aa84aa2e (drop-in 55); the §3 backup
  (backup-f16-045r-20261210-213150, hash-verified) is the restore
  source for binary + supervisor + profiles + config. The old
  binary remains installed alongside; nothing was deleted.
- **Installment statement (Volmarr's 21:29 word):** the newest
  finished Ugla IS the machine's installed build — install path
  /home/volmarr/.local/lib/gufo-resident/gufo-main-ac806793,
  source head ac80679384066534e8f5b13881eddf94d0321031, sha256
  0eefc889c0ac18dbbd4154e500e47fb8536de6e890f98046b99bd008fc1b826c,
  and the resident serves from it (child exe verified).
- F16-172 was not waited on, merged, or disturbed; its nix build
  was given the queue when the release rebuild stood down.
- CURRENT_STATE.md resident note + CAMPAIGN_STATE.md entry made
  the same session.

