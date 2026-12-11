# F16-178 — Claim-by-claim audit — RECORD

**Worker:** F16-178 crew (keeper-dispatched 2026-12-11).
**Date:** 2026-12-11 EST. **Venue:** VM (records) +
purpleraider (homelink-775910) — evidence read from disk
only; **no GPU bench was re-run** (none was needed: no
number was found mismatched or record-less).
**Verdict: GATE PASS.** Zero untraced numbers in
FINAL_TABLE.md. Full audit: `CLAIM_AUDIT.md` in this folder
(banked in-repo, below).

## Counts

206 numeric claims audited (method: CLAIM_AUDIT.md §1):

| Verdict | Count |
|---|---:|
| TRACED (surviving log/results file, exact match) | 166 |
| TRACED-WITH-NOTE (exact in the named campaign record; that record's raw log tree absent on device) | 40 |
| UNTRACED | **0** |
| Struck | **0** |
| Re-measured | **0** |

Highlights: all 30 §2a + 11 §2b decode cells exact in
final174/results.json; all 36 §3 prefill cells exact (Zen
rows read from the logs' `pp @ d0` tables, per the filed
results.json null caveat); all 27 §4 parity values + 18/18
byte-identity exact in parity165 parity.json files; §6
blocked rows verbatim; §7 TTFT medians re-computed from
ttft170 per-rep lines, exact to 0.01 ms; §9 final174 greedy
sha256s independently re-hashed 9/9. Derived headline ratios
(§2a slope 3.8–4.5× / 6.8–7.4×, §3 +76% / +66%, §7 −61.5%,
§8 pooled 78.5%) re-computed from traced operands, all exact.

## Findings filed (none papered over)

1. **Log-absence generalises R4a:** the bench trees
   `baseline/`, `raw/`, `census-f16-009/`, `rig/`, `spec101/`,
   `parity/` no longer exist on purpleraider (verified by
   listing + find). All Phase 10 trees survive intact. The
   carried sections' values match their campaign records
   exactly and are corroborated where a second source exists,
   so they are TRACED-WITH-NOTE, not struck. Carried to
   F16-179 as a remainder (see below).
2. **§5 narrative stale:** FINAL_TABLE §5's "MemAvailable
   cross-check remains inapplicable" sentence is superseded
   by MEMORY_BASELINE.md's 2026-12-02 amendment. No number
   changes. FINAL_TABLE.md annotated by append (dated audit
   note); in-place correction left to the close-out slice.
3. Known gaps stand as filed, carrying no auditable claim:
   R4a (greedy archive absent), R4b / GAP-F16-040-1
   (prompt-lookup numbers nonexistent), R1 (F16-172 gate
   fail), R2 (F16-139-D1). None worked by this slice.

## Bank

- `CLAIM_AUDIT.md` in this folder — the gate document,
  following the F16-177 pattern (VERIFICATION.md): a gate doc
  banks in-repo. Size + sha256 in the banking entry the
  keeper files from this record (computed at close, below in
  the crew's report).
- Repo copy: `docs/internal/CLAIM_AUDIT.md` on branch
  **`yrsa/f16-178-claim-audit`** from Ugla main @ d63d1622,
  in a fresh worktree on purpleraider; fetch + remote-diff
  first, explicit-refspec push to `fork`, ls-remote verified
  (details in the crew's report to the keeper). **Ugla main
  not moved** (no main-integration this slice — below the
  5-slice threshold; F16-177's branch also still awaits the
  keeper's integration duty).

## Rails held

Resident Gufo supervisor pid **3207193** verified alive
before and after the audit (opening ps etime 11:21:14);
never touched. Transient Ollama :11437 untouched. GPU flock
verified free; never taken (no GPU work). MemAvailable
78,655,928 kB at opening check; machine up 26 days. No
engine code changed; FINAL_TABLE.md annotated by append
only, never overwritten; CAMPAIGN_STATE.md not edited (the
keeper files the banking entry); no README touched; no file
deleted; no Docker; no services; no hardcoded IPs.

## Remainder carried to F16-179

- The early-log-tree absence (finding 1): any future
  re-audit of FINAL_TABLE §§1, 5, 8, 9-baseline, 10 can go
  no deeper than the campaign records. If the close-out
  wants those sections log-backed again, the road is
  re-measurement (roofline + spec101-class runs), not
  recovery — the trees are gone.
- §5's stale MemAvailable sentence awaits in-place
  correction at close-out.
- R1, R2, R4a, R4b stand as before.

**F16-178: COMPLETE — GATE PASS, banked. Phase 11: 2/10
(177, 178). Next per roadmap: F16-179.**
