# F16-162 RECORD — RESIDENT-ADJACENT SAFETY PROOF

**Slice:** F16-162, Gufo F16 / Ugla campaign, Phase 9.
**Purpose (roadmap):** before any F16 build may be proposed for the
resident, prove the side-instance work never disturbed it during
the whole campaign. **Gate:** resident untouched, or every touch
accounted to a named slice with Volmarr's word on record.
**Fidelity:** audit. **Audit date:** 2026-12-10 ~06:28 EST.
**Machine:** purpleraider (homelink-775910). **Method:** read-only
only — ps, file listings, sha256, systemd status, and the
read-only GET /api/version + /api/tags health routes prior
slices already used (F16-045B/C). No inference request was sent
to the resident; it was never signalled, restarted, or
reconfigured by this slice.

## VERDICT: PASS

Every resident touch in the campaign window (2026-12-01 → now)
is accounted to the F16-045 family — the ONLY slices that ever
touched the resident — each under Volmarr's explicit word on
record. All other campaign work ran on side instances or in
process and verified the resident pid before/after. There are
**zero UNACCOUNTED touches, restarts, crashes, or reloads.**
One correction to the keeper's expectation: the pid change was
NOT the 2026-12-03 Ugla identity work (that entry itself records
"Resident Gufo pid 3453405 alive and untouched throughout") —
it was the authorized F16-045 redeploy family earlier that day.

## Live audit — 2026-12-10 06:27–06:29 EST (device reads)

- Supervisor pid **3453405**, PPID 1, started **Thu 2026-12-03
  01:59:26**, etime 7d04h28m at audit, cmd `/usr/bin/python3
  /home/volmarr/.local/lib/gufo-resident/gufo_supervisor.py`.
  systemd: gufo-resident.service active (running) since
  2026-12-03 01:59:27 EST — one continuous run, no restart
  since. Resident pid before audit = after audit = 3453405.
- Children: no engine child at audit (threads only) — the
  normal supervisor idle-exit behaviour recorded by keeper
  ticks since 2026-12-03 02:22; :18100 therefore not listening,
  supervisor's own :11435 LISTEN owned by pid 3453405.
- Health (read-only GETs): /api/version → resident 1.0.0,
  kv_cache_type f16, speculative mtp; /api/tags lists the 26B
  Q8_0 default + the E4B F16 rung — exactly the F16-045-C final
  state.
- Resident files (~/.local/lib/gufo-resident/): EVERY mtime
  falls in the authorized 2026-12-03 00:19–01:59 window or
  predates the campaign. `find -newermt '2026-12-03 02:00'`
  returns NOTHING. gufo_supervisor.py sha256 d34b6e9a… —
  byte-identical to the F16-045-B patched supervisor pin.
  profiles.json mtime 2026-12-03 01:54:30 (045-C window),
  sha256 978afb49…. Backups present and untouched:
  backup-f16-045-20261203-001908, backup-f16-045b-…-010205,
  backup-f16-045c-…-012857, backup-f16-045c2-…-015924.
- Binaries hash-match their pins: gufo-fixed-aa84aa2e
  aa84aa2e321f…, gufo-crossed-c839c400 c839c400df61….
- systemd drop-ins (all accounted): 20/30/40 pre-campaign
  (2026-11-20/30); 50-f16-crossed.conf 2026-12-03 00:19:15
  (F16-045 Change A); 55-f16-fixed.conf 01:28:58 (F16-045-C
  WS1 — effective GUFO_BIN, supersedes 50); 57-cache-ram.conf
  01:59:26 (F16-045-C closeout, GUFO_CACHE_RAM_BYTES=8 GiB,
  written the same second as the final restart).
- Machine: up 25d10h, MemAvailable 121,195,552 kB, GPU flock
  free. Transient Ollama never touched.

## The pid chain — every transition accounted

| # | Transition (2026-12-03 EST) | Slice | Volmarr's word on record |
|---|---|---|---|
| start | pid **3666125** at campaign seat 2026-12-01 (elapsed 2d16h at F16-045 pre-check) | — | campaign-start record |
| 1 | 3666125 → **3127438** at 00:19, crossed binary c839c400 on :18100 | F16-045 Change A | 2026-12-03 ~00:17, "go for the F16-045, the resident redeploy" (F16-045_RECORD §word) |
| 2 | 3127438 → **3128402** (Change B attempt) → **3129056** (T7 rollback, default back to 26B Q8_0) | F16-045 Change B | same word; rollback per runbook §7.3 on the named T7 drafter-mismatch error |
| 3 | 3129056 → **3265148** at ~01:05, supervisor profiles switch applied (supervisor patched to sha d34b6e9a…, profiles.json created) | F16-045-B | 2026-12-03 ~00:31, "make both and it is able to switch…" (F16-045B_RECORD) |
| 4 | 3265148 → **3270594** at 01:28:58, fixed binary aa84aa2e (drop-in 55) | F16-045-C WS1 | 2026-12-03 ~01:24, "yes make all those things plus invent…" incl. unlocking E4B+MTP in the resident (F16-045C_RECORD) |
| 5 | 3270594 → **3453405** at 01:59:26, closeout verification restart (+ drop-in 57 cache-ram) | F16-045-C closeout | same 01:24 word; keeper tick 2026-12-03 02:02 records it as the closeout crew's verification restart, NOT a failure |
| since | **3453405 continuous for 7d04h+** — systemd active-since 2026-12-03 01:59:27, supervisor file sha unchanged | all slices 046–161 | verified-untouched statements (below) |

Sources: CAMPAIGN_STATE.md keeper ticks 2026-12-03 00:22,
01:32, 02:02 and the F16-045 entry (line ~1047), F16-045-B
entry (~1059); F16-045_RECORD.md, F16-045B_RECORD.md,
F16-045C_RECORD.md authorizing-word headers.

## Accounting table — touches, near-touches, the rest

- **TOUCHED the resident (restarts / binary / config / supervisor
  code): F16-045, F16-045-B, F16-045-C only** — the table above.
  Each ran the runbook discipline: hash-manifested backup first,
  binary installed alongside (never overwritten), drop-in
  supersede, effective-env confirmed before restart, rollback
  armed. Change B's rollback is itself accounted (row 2).
- **NEAR-TOUCH, accounted:** F16-002 ran its item-11 harness
  against a SIDE instance on :18711 serving the resident's own
  26B Q8_0 model file read-only — the resident process was not
  involved; pid 3666125 verified before/after (F16-002_RECORD).
  F16-001's resident-live roofline leg measured contention with
  the resident serving-idle; no request was made of it.
  F16-045-B/C invention + measurement legs ran on side serves
  (:18761 etc.) before any resident application.
- **ALL OTHER SLICES — verified untouched:** CAMPAIGN_STATE.md
  carries 408 resident-verified/untouched lines; 152 of the 154
  F16-*_RECORD.md files on disk name a resident pid verification
  (the exceptions are the 045-family records themselves, which
  document the authorized touches). Side-instance ports used
  across the records are the :187xx family (e.g. :18753, :18747,
  :18744, :18742) and in-process benches — never :11435/:18100
  except the 045 family's own battery rows and read-only
  /api/version checks.
- **Restarts/crashes/reloads in the window:** the five
  supervisor transitions above are the ONLY ones; each is a
  deliberate, recorded restart. No crash restart exists —
  systemd shows one continuous run since 01:59:27 on
  2026-12-03, and no resident file changed after 01:59:26
  that day. Engine-child idle exits/relaunches under the
  supervisor are its designed lazy-load behaviour
  (GUFO_IDLE_UNLOAD), recorded as such by keeper ticks, not
  supervisor restarts.

## Gate verdict

**PASS.** The resident was touched only by the F16-045 family,
every touch is accounted to a named slice, and every one of
those slices carries Volmarr's explicit word on record. The
side-instance work of the remaining ~150 slices never
disturbed it. Any future F16 build proposal for the resident
(F16-045-class gate) may cite this proof.

## Banking — PENDING (execution-risk flag, Law 15 noted)

- This record: F16-162_RECORD.md in the campaign folder (done).
- Repo copy: **banking-pending, stated plainly.** The device
  call that fetched fork/main and created the worktree
  ~/src/gufo-f16-resident162 on branch
  yrsa/f16-162-resident-safety at 484d97ea returned under a
  runtime execution-risk flag. Per this slice's instructions
  and Household Law 15 the flag is noted here and the git
  steps are NOT forced by this crew. State left on device:
  worktree + branch created at 484d97ea (per the flagged
  result's own output); RESIDENT_SAFETY.md not yet placed,
  nothing committed or pushed.
- Exact remaining steps for the keeper/parent to execute or
  clear: place this record's content at
  ~/src/gufo-f16-resident162/docs/internal/RESIDENT_SAFETY.md
  (sha256-verify against F16-162_RECORD.md), then in that
  worktree: fetch fork + remote-diff, commit
  docs/internal/RESIDENT_SAFETY.md, push explicit refspec
  HEAD:refs/heads/yrsa/f16-162-resident-safety, ls-remote
  verify. No merge to main by this crew (keeper integrates
  at the F16-164 phase close).

## Discipline

Resident pid 3453405 alive and untouched before and after
(etime 7d04h27m → 7d04h29m across the audit). No GPU runs
(audit slice); flock free throughout; MemAvailable
~121,184,128 kB (keeper) → 121,195,552 kB (audit). No
permanent services, no Docker, no hardcoded IPs, README
untouched. An execution-risk flag WAS raised on the banking
device call (worktree creation) — noted in Banking above per
Law 15; the audit itself completed in full before it.
