# F16-042 RECORD — Side-instance dress rehearsal

**Date:** 2026-12-02 ~09:37–09:50 EST, purpleraider (homelink-775910).
**Verdict: GATE PASS.** The crossed build, served on a spare port
with the resident's exact config, serves the resident model at
parity or better on every row, byte-identical to the current build
on the fixed prompt set; rollback to the current build was proven
by doing it (same port, same config, same prompts).
**Evidence:** ~/src/gufo-f16-bench/ext-rehearsal/ on purpleraider
(run_rehearsal.sh, run_vision.sh, client.py, manifest.log,
parity_crossed.json, raw/, logs_serve_*.log, logs_harness*.log).
No branch, no code changes — rehearsal/proof slice.
**Resident:** supervisor pid 3666125 verified alive before, during
(manifest start line), and after every leg; never touched, no
signal, no config change. Spare ports 18742/18743 free afterwards,
no stray serve processes. MemAvailable 121,100,528 kB at start.
All GPU legs under the flock ~/src/.gufo-sr-gpu.lock, serialized.

## Builds

- CROSSED (rehearsal): ~/src/gufo-f16-bench/ext-integ/build-gpu/gufo
  — mainline core ~/src/gufo-dev @ e4a8857b (API 0.3.56) + crossed
  extension yrsa/f16-041-integration @ 487b3c98 (the F16-041
  combined build, used as-is; no rebuild needed). sha256
  c839c400df61b2de72db9957a85d913d6848bfd2dc817bc5fc6f8e44be616a99.
- CURRENT (rollback): the resident's own live binary
  ~/.local/lib/gufo-resident/gufo-wired-4938016, sha256
  66291eb5a6ec5114e3f891d1a85e97f3ee67f6c29fffe1d838f07722e3509549.
- Model: the resident's own /home/volmarr/models/gufo/
  gemma-4-26B-A4B-it-heretic.Q8_0.gguf, sha256 1f2e89b8… (matches
  the F16-002 pin byte-for-byte). MTP drafter: the resident's own
  /home/volmarr/models/gufo-speed/mtp-gemma-4-26B-A4B-it.gguf.

## Config replication (drop-ins 20/30/40, read-only from disk)

Resident effective config, from /etc/systemd/system/
gufo-resident.service + .d/20-context-trim.conf (GUFO_CONTEXT_TRIM
=oldest) + .d/30-vision.conf (GUFO_BIN, superseded) +
.d/40-speculative.conf (GUFO_BIN=gufo-wired-4938016,
GUFO_SPECULATIVE=mtp, GUFO_MTP_MODEL=…), and the supervisor's
child-launch code (gufo_supervisor.py:507-522). The engine child
the supervisor launches is exactly:

```
gufo serve llm --host 127.0.0.1 --port <child 18100>
  --model <resident GGUF> --served-model-name <base filename>
  --cache-ram-bytes off --speculative mtp --mtp-model <drafter>
  env GUFO_KV_CACHE_TYPE=f16
```

The rehearsal replicated this verbatim on spare port 18742 (only
the port differs): no draft limit (the supervisor passes none;
on the crossed build -d is deprecated/ignored — each model sets
its draft length), no serve-side temperature/seed (the supervisor
passes none; greedy/seed 42 were set request-side by the client,
as a resident client would), no explicit context (model native),
KV f16 via env exactly as the supervisor sets it. Supervisor-side
behaviours that are NOT engine config (context trim "oldest",
idle unload 1200 s, keep-alive 1800 s, system-prompt file) live in
the supervisor process itself, which F16-045 keeps — they are not
the engine child's to replicate and are noted here so the runbook
(F16-043) states it.

## Leg 1 — crossed build, resident-exact config (MTP on)

Fixed prompt set = the F16-008 set (sha256 54b3e11b…; prose/code
byte-identical to F16-002, long = PARA×30), greedy, seed 42, one
warm-up discarded. Server-reported timings:

| Row | Depth | Gen | Prefill t/s | Decode t/s | Content sha256 |
|---|---|---|---|---|---|
| prose | 61 | 256 | 608.3 | 57.04 | d7fe379207027e43… |
| code | 49 | 256 | 552.0 | 98.21 | 3390f08517788f77… |
| long | 3,473 | 45 (EOS) | 2,778.9 | 99.38 | b1edd48da11c1bef… |

MTP really engaged: draft tokens proposed/accepted — prose
241/126, code 275/207, long 58/38 (usage block, manifest.log).
All rows coherent, HTTP 200 throughout.

## Leg 2 — F16-008 serve-parity harness on the crossed build

Harness as banked (yrsa/f16-008-serve-parity, think-off fix
included), its own serve leg (speculative off per harness design)
on port 18743 vs the in-process bench path, same binary + model
(parity_crossed.json):

| Row | Bench tg | Serve tg | Delta | Bytes |
|---|---|---|---|---|
| prose | 41.15 | 40.96 | −0.46% | IDENTICAL |
| code | 41.16 | 40.61 | −1.34% | IDENTICAL |
| long | 39.12 | 39.76 | +1.64% | IDENTICAL |

**Zero named rows.** Harness exit 0. (Serve-off tg ≈41 t/s vs the
MTP leg's 57–99 t/s is the expected speculation delta, not a
parity signal; the harness's bench path and serve path agree.)

## Leg 3 — ROLLBACK PROOF (current build, same port/config/set)

The crossed instance was shut down and the resident's current
binary (gufo-wired-4938016) served the identical command line on
the same port 18742; the same client ran the same set:

| Row | Prefill t/s (crossed → current) | Decode t/s (crossed → current) | Bytes |
|---|---|---|---|
| prose | 608.3 → 608.8 | 57.04 → 56.98 | IDENTICAL |
| code | 552.0 → 552.7 | 98.21 → 97.78 | IDENTICAL |
| long | 2,778.9 → 2,738.1 | 99.38 → 98.44 | IDENTICAL |

Crossed-vs-current decode deltas: +0.1% / +0.4% / +1.0% — parity
or better on every row, and the generated bytes are identical on
all three rows in both directions (cmp-verified in manifest.log).
Rollback is therefore proven by doing it: the current build takes
the same config, the same port, and the same prompts and serves
the same bytes. (The MTP prose body is also byte-identical to the
spec-off harness prose body, sha d7fe3792… — speculation changes
speed only, on both builds.)

## Surprise, named — the vision door ACCEPTS on resident config

F16-040's named limitation said the vision acceptance path was
not exercisable on either line and belonged to this rehearsal.
Exercised here (F16-040's red 16×16 PNG request, resident-exact
MTP config): **both builds ACCEPT the image and answer "Red" —
byte-identical** (raw/vision_crossed.txt = raw/vision_rollback.txt
= "OK: Red"). The F16-040 400s were an artefact of that slice's
serve invocation, not of either build or the fixture: under the
resident's exact serve configuration the vision door works, at
parity. The limitation is CLOSED, positively.

## Findings carried forward

- GAP-F16-040-1 (serve-side prompt-lookup) stands as filed and
  does not affect the rehearsal: the resident runs MTP, which the
  crossed build serves at parity (Legs 1/3). Noted, not improvised
  around. (Both builds' MTP cycles additionally report small
  in-cycle lookup counters — lookup_n 7/15 on the crossed rows —
  the in-MTP-cycle lookup audited Present in F16-036.)
- No resident config element failed to replicate: drop-ins 20/30/
  40's engine-relevant content is the binary choice + MTP (40),
  context trim (20, supervisor-side), and the superseded binary
  (30) — all accounted for above.
- DEFAULT RUNG = F16 remains Volmarr's decided word for F16-045;
  this rehearsal deliberately served the resident's CURRENT model
  (Q8_0 control) because the slice is a redeploy rehearsal, not a
  model change. No default or resident config was changed.

## Gate verdict

**PASS.** Rehearsal serves at parity or better on every row
(harness deltas −1.34%…+1.64%, zero named rows; MTP rows
+0.1%…+1.0% vs the current build); byte-identical on the fixed
prompt set in every comparison (serve-vs-bench, crossed-vs-
current, MTP-vs-off, vision); rollback to the current build
proven by doing it once. F16-045 (the actual redeploy) remains
Volmarr's word alone and was NOT crossed. Next: F16-043 (redeploy
runbook, written against this log) and F16-044 (crossed-build
soak, side instance).
