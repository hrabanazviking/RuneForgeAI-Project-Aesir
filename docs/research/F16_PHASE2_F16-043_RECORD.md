# F16-043 RECORD — Redeploy runbook

**Date:** 2026-12-02 ~09:45–10:00 EST. **Verdict: GATE PASS.**
**Deliverable:** `REDEPLOY_RUNBOOK.md` in this folder — the
resident flip as a written, reversible procedure, executable by
a fresh operator without improvisation. Docs-only slice: no GPU,
no branch, no code. **The resident was not touched:** supervisor
pid 3666125 verified alive on purpleraider before and after the
writing (device reads only: unit, drop-ins 20/30/40, supervisor
launch code, rehearsal evidence). F16-045 (executing the book)
remains Volmarr's explicit word at execution time.

## What the book contains

- §0 the two changes kept separate: **Change A** (binary flip,
  rehearsed) vs **Change B** (default-rung change to F16,
  Volmarr's word 2026-12-02 ~06:28 EST, *not* rehearsed) — each
  with its own steps, verification, and rollback.
- §1 pinned facts with full sha256s: current binary
  `66291eb5…`, crossed binary `c839c400…` (core e4a8857b API
  0.3.56 + ext 487b3c98), resident model `1f2e89b8…`, F16 rung
  `b1945ca2…`, fixed-set sha `54b3e11b…`, rehearsal expected
  output shas + speeds. A crossed-sha mismatch at flip time is
  a STOP (a different build needs its own rehearsal).
- §2 layer table: engine-child config (exact supervisor launch
  line) vs supervisor behaviours (trim/idle/keep-alive/system
  prompt) vs systemd drop-in layer — who owns what at the flip.
- §3 ten pre-checks with exact commands and expected values:
  Volmarr's word, F16-044 STABLE soak gate, machine calm,
  resident pid, MemAvailable floor ≥ 60,000,000 kB, GPU flock
  free, four hash re-verifications, config read-back against
  the rehearsed config, disk room, and the hash-manifested
  backup of the live binary + supervisor + unit + drop-ins
  (`backup-f16-045-<TS>` under `~/.local/lib/gufo-resident/`).
- §4 Change A: install crossed binary alongside (never
  overwrite), new drop-in `50-f16-crossed.conf` setting
  `GUFO_BIN` (the proven 40-over-30 precedence pattern),
  daemon-reload + effective-environment confirmation *before*
  restart, restart, `/api/version` first breath.
- §5 Change B: models-dir symlink to the vault F16 rung (the
  supervisor resolves defaults only inside `GUFO_MODELS_DIR`;
  original never moved), drop-in `60-default-rung-f16.conf`
  setting `GUFO_DEFAULT_MODEL`, with the plain warning that
  this changes the served default model (26B-A4B → E4B) and
  that the resident's MTP drafter belongs to the 26B model —
  a named E4B load/MTP error is trigger T7, not an improvisation
  prompt.
- §6 verification battery under the flock: /api/version +
  /api/tags, child command-line read-back, the fixed prompt
  set with byte-identity as the gate and per-row speed bands
  (prose ≥ 51, code ≥ 88, long ≥ 89 t/s, from the rehearsal's
  MTP leg), MTP draft-acceptance > 0, the vision door run the
  resident-config way expecting "Red", a memory check graded
  on trend + strain floor (not instant baseline return), and
  §6.3's separate Change-B checks.
- §7 nine named, measurable rollback triggers (T1–T9) and the
  rollback steps for A and B independently; A's rollback is
  verified against the rehearsal Leg-3 numbers.
- §8 rollback window: 72 h from the flip or Volmarr's explicit
  close, whichever is later; backup retained until his word.

## Review checklist — F16-042 rehearsal log → the book

Gate: "runbook reviewed against the F16-042 rehearsal log;
every rehearsal surprise is in the book."

| # | Rehearsal fact / surprise (F16-042_RECORD.md) | Where the book handles it |
|---|---|---|
| 1 | **Vision door ACCEPTS under the resident's exact config** — both builds answer "Red", byte-identical; F16-040's 400s were an artefact of that slice's serve invocation | §6.2 vision step: run only the resident-config way (:18100, resident launch config), expected "Red"; a 400 from any other invocation "proves nothing and must be re-run this way"; T6 fires only on a resident-config failure |
| 2 | **GAP-F16-040-1 stands** (core 0.3.56 removed serve lookup) — resident runs MTP, not a flip blocker | §2 "Known gap" block: stated verbatim, with the explicit do-not-fix-mid-flip instruction and the core-change re-open path |
| 3 | In-MTP-cycle lookup counters (lookup_n 7/15) coexist with the missing serve lookup | §2: distinguished from serve-side lookup so an operator does not read them as the gap being closed or as a fault |
| 4 | **Rollback proven by doing it**: old binary, same port/config/set, byte-identical, decode 56.98/97.78/98.44 | §7 preamble + §7.2 step 4: rollback verification is byte-identity against the *same* expected shas + the Leg-3 speed figures |
| 5 | Supervisor passes **no draft limit**; crossed build deprecates/ignores `-d`, per-model draft length | §2 engine-config block ("No draft limit is passed, ever") + §6.1 child command-line read-back checks its absence |
| 6 | Supervisor passes **no temperature/seed**; greedy/seed 42 are request-side | §2 + §6 preamble: battery sets greedy/seed 42 request-side, "exactly as a resident client would" |
| 7 | Supervisor-side behaviours are **not engine config**: trim=oldest (drop-in 20), idle 1200 s, keep-alive 1800 s, system-prompt file | §2 layer table: each behaviour assigned to its owning layer, "verify they are still in force, do not re-implement them in the engine"; §3 check 8 read-back pins their values |
| 8 | Drop-in archaeology: 30's `GUFO_BIN` superseded by 40's; 40 carries binary + MTP + drafter | §2 drop-in layer + §4 step 2: the flip reuses the proven precedence pattern (new drop-in 50) and edits none of 20/30/40 |
| 9 | MTP really engaged only if drafts are proposed **and accepted** (241/126, 275/207, 58/38) | §6.2 MTP check with the rehearsal counts as reference; T5 fires at `draft_tokens_accepted == 0` |
| 10 | Harness (spec-off) rows ≈41 t/s vs MTP-leg rows 57–99 t/s — the speculation delta is **not** a parity signal | §6.2: "Judge speed against the MTP-leg numbers"; pass bands derived from the MTP leg (≥ ~90%), never from the harness rows |
| 11 | Crossed at parity-or-better on every row (+0.1/+0.4/+1.0% decode) with byte-identical content | §1 expected-output table + §6.2: bytes are the gate (T3), speed is a band (T4) — parity is not re-litigated beyond the rehearsal's verdict |
| 12 | Manifest MemAvailable: 121,100,528 kB at start → 90,437,600 kB at end with all rehearsal serves stopped (stand-down release lags) | §6.2 memory step: pass = above the 12288 MB strain floor + upward trend, explicitly *not* instant return to baseline; T8 fires on floor breach or a 10-minute continuous fall |
| 13 | Rehearsal replicated config from the supervisor's child launch + drop-ins, read-only from disk; no config element failed to replicate | §3 check 8: full config read-back with expected values, drift = STOP; §1 pins the sources |
| 14 | Rehearsal deliberately served the resident's **current** model (Q8_0 control) — no default was changed by F16-042 | §0 + §5: Change B is separated, labelled unrehearsed, given its own verification (§6.3) and its own rollback (§7.3); §5 states plainly that it changes the served default model |
| 15 | Resident pid 3666125 alive before/during/after, never touched; spare ports free, no strays | §3 check 4 (pid verified, anomaly = STOP) + §4 step 3 (the pid *change at the flip itself* is expected and recorded — the one moment the book, not an anomaly, changes it) + §8 T9 for any uncommanded pid change in the window |

No rehearsal surprise is unhandled. Items also carried from
F16-040/PARITY.md: the vision limitation's history (checklist
#1) and GAP-F16-040-1 (#2) — both closed or filed in F16-042,
both restated in the book so a fresh operator meets them before
the flip, not during it.

## Gate verdict

**PASS.** The runbook is complete against the rehearsal log
(checklist above), states its hard gates (Volmarr's word;
F16-044 STABLE for the pinned sha), separates the binary flip
from the default-rung change, and leaves the resident exactly
as found. Next: F16-044 (crossed-build soak). F16-045 remains
Volmarr's word alone.
