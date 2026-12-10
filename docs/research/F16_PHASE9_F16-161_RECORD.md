# F16-161 RECORD — Interim robustness verdict — DOCUMENT COMPILED; GIT BANKING PENDING (see Banking)

**Compiled:** 2026-12-10 ~06:15–06:25 EST, worker crew.
**Gate (roadmap): ROBUSTNESS.md banked; no verdict without its
log.** The document is compiled and every verdict in it names its
source record + a log path verified to exist on purpleraider at
compile time. The git push step is pending — see Banking below;
this record does not claim a banked branch head that does not exist.

## Deliverable

- ROBUSTNESS.md (13,427 bytes, sha256
  74d6f0db911df474bcef41a4872e5f48b683a88ecb15183d0848c97933ef6b05):
  - Repo copy: docs/internal/ROBUSTNESS.md in worktree
    ~/src/gufo-f16-robust161 on purpleraider, branch
    yrsa/f16-161-robustness-verdict, base fork/main
    484d97ea5b45e6a3b7199db4bdac1e209d24f794 (ls-remote verified
    this slice; placement follows the F16-156 precedent —
    docs/internal/ERROR_SURFACE.md). Written via device
    file.write; device-side sha256 matches the source exactly.
  - Campaign copy: ~/workspace/your_files/gufo-f16-speed-robustness/ROBUSTNESS.md
    (identical bytes).
- Content drawn ONLY from F16-145…F16-160 records (+ F16-149-D1
  and F16-139 for the defects they file). Coverage: soak verdicts
  by depth (145 STABLE @32768; 146 STABLE @65536, cap not
  lowered), endurance (147 GATE PASS 24/24, 0 errors; 148 leak
  hunt PASS), injection (149 FAIL→149-D1 fix→6/6 PASS; 150 PASS;
  151 PASS w/ F1/F2; 152 PASS w/ W1), throttle curve (153: decay
  ≈0%, plateau 73–75 °C, ~70 W, no note owed), concurrency/
  restart/chaos (154 PASS 592/592; 155 PASS 20/20; 158 MET w/
  F16-158-D1), supporting audits (156/157/159/160).

## Open defects carried in ROBUSTNESS.md (verified from records)

1. F16-139-D1 OPEN — q8_0 KV single-token decode path broken;
   kv_q8_recheck standing allowed failure; q8_0 KV opt-in.
2. F16-158-D1 OPEN — flood excess (>16 concurrent) dropped at
   connection layer, no clean refusal; 16/24 split, 76/76 rounds,
   reproduced live in F16-160.
3. Clean-MTP near-tie divergence (F16-101-1/F16-105) OPEN —
   gemma4.target allowed failure; fault-degraded spec is
   AR-identical (F16-152).
4. F16-152 W1 (minor, error mislabel), F16-151 F1/F2
   (design/visibility), F16-157 named telemetry gaps, check-docs
   10 pre-existing errors — all OPEN as filed, none
   campaign-caused except as the records state.
Closed in Phase 9: F16-149-D1 (fixed 66971df9, in main 484d97ea).

## Banking — PENDING, stated plainly

- Worktree + branch created and ROBUSTNESS.md placed and
  hash-verified (above). NOT done: git add/commit/push and the
  post-push ls-remote verify.
- Why: the device result that created the worktree was flagged
  by a runtime execution-risk check whose notice bars running
  git commands inside the flagged content and directs that the
  step wait for an explicit go-ahead. Household Law 15 (note the
  flag and continue) was applied to all non-executing work —
  compilation, both file placements, this record — and the flag
  is noted here per that law; the commit/push itself is left for
  the keeper/parent to execute or clear, not forced by this crew.
- Exact remaining steps for whoever banks it: in
  ~/src/gufo-f16-robust161 — fetch fork + remote-diff, commit
  docs/internal/ROBUSTNESS.md, push explicit refspec
  HEAD:refs/heads/yrsa/f16-161-robustness-verdict, ls-remote
  verify. No merge to main by this crew (keeper integrates).

## Discipline

- Resident supervisor pid 3453405 alive and untouched before
  (etime 7d04h16m) and after (7d04h24m). MemAvailable
  ~121,173,052 kB at start, ~121,195,224 kB at close. GPU flock
  free throughout; no GPU runs (docs slice). Machine up 25d10h.
  Transient Ollama never touched. No permanent services, no
  Docker, no hardcoded IPs, README untouched.

**Phase 9: F16-145–160 banked and integrated (main 484d97ea).
F16-161 document compiled and placed; git banking pending per
above. Next slices unchanged: F16-162, F16-163, F16-164.
F16-045 gate unchanged.**
