# F16-113 RECORD — Interim speculation verdict

**Date:** 2026-12-06 (EST), keeper tick 11:02 EST.
**Gate artifact:** SPEC_DELTA.md in this folder.
**Verdict: GATE PASS — banked.** SPEC_DELTA.md files AR vs
best-speculative at F16 per fixture/class with the acceptance
evidence from F16-101…F16-112, and names the one losing class
with its numbers (Q8_0 rung, long: AR 32.50 → MTP 10.07 tok/s,
0.31×, acceptance 72.44% — F16-105, recorded as measured with
its anomaly caveat carried unsoftened). No F16-rung class
lost on speed; the Q4 creative-loss precedent does not
reproduce at F16 (prose is the largest gain, 2.97×).

**Method:** assembly-only slice, like F16-101/103/104's
measurement banking — no new GPU runs, no code changes, no
commit, nothing pushed. Every number in SPEC_DELTA.md was
re-read this tick from the banked records on disk
(F16-101/103/104/105/106/107/108/110/111/112_RECORD.md);
two visibly noisy F16-105 legs (Q4_K_M prose AR, Q8_0 long
AR anomaly) are handled exactly as their source record
handles them — one excluded from ratios, one named as the
loss with its caveat.

**Live pins (this tick):** resident supervisor pid 3453405
alive (etime 3-09:04), never touched; MemAvailable
121,262,328 kB; up 21 days 15:04; GPU flock free, no holder;
no live campaign process at check (work had stopped —
F16-112 banked 09:03 EST, >2 h before this tick, no
f16-113 branch/worktree — keeper continued the road itself
per its charter). Fork ls-remote: Ugla main @ b3239bff,
yrsa/f16-112-spec-regression @ e13c6704 (matches banked
record); no f16-113 branch (docs-only banking, this folder).

**Integration:** main-integration count unchanged — banked
code slices past integrated main remain 109–112 (4, below
the 5-slice threshold); F16-113 adds no code. No integration
due this tick.

**Next:** F16-114 — Phase 6 close-out + Aesir banking.
F16-045 gate unchanged.
