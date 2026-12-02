# F16-036 Record — Port Branch Audit

Date: 2026-12-02. Worker: F16-036 crew (subagent). Audit only.

## Method
- All work on purpleraider (homelink-775910) via device `system.run`
  in `~/src/gemma4-gufo-extension`; every claim traced to
  `git grep` / `git diff` / `git show` output read in both trees.
- Resident: liveness check only — supervisor pid 3666125 alive
  (elapsed 1-22:35 at check). Never touched.

## Where the port was found
- Remote `origin` = github.com/franzmoca/gemma4-gufo-extension.
  Commit `4b11c6bf` is contained in `origin/main` (head a71716a)
  and every other `origin/*` branch. It is not a house (`fork`)
  branch.

## Commits verified from disk
- Port: `4b11c6bffbcd25d85ccc1c316cea22d5792859b6`
  "chore(gemma4): release 0.2.0", parent 8c0b5ab.
- House running: `4a42e3a3d530bdf6cc9830cea85ed9a5ac2a7914`
  (`yrsa/gufo-speedups`, checked-out HEAD).
- House consolidated: `e8e6696a8edfc89316300134c618f142036c1154`
  (`yrsa/f16-031-ple-battery`).
- Merge-base a31ce42b; port-only 9 commits, house-only 89.

## Gate
- `PORT_AUDIT.md` banked beside this record: parity table,
  counts Present 4 / Different 1 / Absent 5 / UNRESOLVED 1,
  plus the port's own 6 additions the house line lacks.
