# F16-176 — Phase 10 close-out + Aesir banking — RECORD

**Worker:** F16-176 crew, Gufo F16 speed + robustness campaign
**Date:** 2026-12-11 (EST). **Venue:** VM (assembly + git-database
banking) + purpleraider (homelink-775910, ls-remote + on-device
sha256 verification + resident liveness only — no GPU work,
resident Gufo supervisor pid 3207193 never touched).
**Verdict: GATE PASSED.** Phase 10 is closed: the phase record
is filed below, the Aesir evidence set is banked and
ls-remote verified with all copied files sha256-matched
(13/13, re-computed on-device from the pushed commit), and
the STATE.md gate is met (one stale entry hand-edited and
banked). **No code changed anywhere in this slice.**
**F16-172 stands GATE FAIL, unbanked** — carried open as
remainder R1; it is not re-baselined and its bisect was not
worked in this slice, per the main-agent ruling
2026-12-10 22:54 EST.

Every number below was re-read from the slice records on disk
in this folder this session (Law 12); each row names its
source record.

## Phase 10 — slice by slice (F16-165…176)

| Slice | Work | Branch / commit (or venue) | Gate / headline |
|---|---|---|---|
| F16-165 | Serve-path F16 profile — F16-008 parity harness re-run on the integrated tree | record-only; worktree branch `yrsa/f16-165-serve-profile` @ a57dd3c0, no commit (clean) | **GATE MET** — all rows within ±1.04%, **byte-identity 18/18** across E4B F16, 26B-A4B Q8_0 and Zen fixtures; zero named rows (Zen long-row remainder F16-165-R1: bench-side variance, serve stable to 0.13%, serve-FASTER direction) |
| F16-166 | Prefix cache with PLE + F16 | record-only; branch `yrsa/f16-166-prefix-cache-ple` @ a57dd3c0, no commit | **GATE MET** — capture/restore end-to-end for a PLE model with F16 KV; zero `capture_failed`/`snapshot_skipped`; exact repeat restored 2,476/2,476 tokens from RAM, prefilled 0; **TTFT 936.0 ms cold → 2.3 ms warm** |
| F16-167 | Continuation matrix | `yrsa/f16-167-continuation-matrix` @ `7f950ae9bdec80385c0bff5db1a36178d26ad005` (3 files, +413); integrated as merge 780116ea | **GATE MET** — all 8 cells ran; 4 eager cells byte-identical outright; the graph axis met by named designed refusals, on record |
| F16-168 | HTTP semantics hardening | `yrsa/f16-168-http-semantics` @ `de2ed1a215a689df2a9b049980704fcc780bb536` (2 files, +333/−1); integrated as merge 69236f77 | **GATE MET** — extended hardening suite green; five HTTP neighbour suites 5/5; full `ctest -L gemma4` shows exactly the documented allowed set |
| F16-169 | Streaming F16 (item-3 proof on the integrated tree) | `yrsa/f16-169-streaming-f16` @ `ca675604fcacd46a0f2d4e215c421f50998cdf7d` (1 file, +57); integrated as merge d71d42f9 | **GATE MET — byte-identical everywhere**: all 6 cells (3 depths × 2 speculation modes) produce exactly the same bytes streamed and non-streamed |
| F16-170 | TTFT by prompt length | `yrsa/f16-170-ttft` @ `2f6d6d32ef7e6aec26c0b3c4d7d9071b0ba7abd1` (1 file, +117); integrated as merge bced8392 | **GATE MET** — TTFT_DELTA.md filed (branch-only doc: `docs/internal/TTFT_DELTA.md` on this branch/commit, cited here per the close-out brief — not copied); **no length got slower**; integrated-tree TTFT 211.83 ms @ 516 tok → 16,416.54 ms @ 32,772 tok |
| F16-171 | Multi-tenant fairness | `yrsa/f16-171-fairness` @ `ff1be6ecb02b1f309af4b94c9f69b8addd1a1455` (1 file, +154); integrated as merge ac806793 (the current main head) | **GATE MET — inflation filed**: short-stream ITL inflation under a concurrent 32,772-token long stream **1.0005×**; the cost lands at admission (TTFT/admission 4.67×). Gate doc FAIRNESS_F16.md is branch-only (`docs/internal/FAIRNESS_F16.md` on this branch/commit, cited, not copied). Scheduling-slice recommendation filed in the record, unimplemented (remainder R5) |
| F16-172 | Vision-door final check | **NOT BANKED** — branch `yrsa/f16-172-vision-final` local only @ ac806793, no commits, no push | **GATE FAIL** — photo case PASS byte-identical (output sha256 `4fef0914…` = F16-097 baseline); red case FAIL: deterministic `Red` (sha256 `ba19e9c3…`) vs F16-097 baseline `OK: Red` (sha256 `5285cbaa…`), first-token divergence, prompt tokens identical (282). Flip window **fe71fccb..ac806793**; no culprit named, no bisect run. See remainder R1 |
| F16-173 | Full integration battery on main @ ac806793 | record-only; no code, nothing to push | **GATE PASS** — 460 tests, 96% passed, **17 failed, all 17 classified** into documented allowed sets (VERIFY_1266de51 Sets A/B, F16-159 gemma4 three, pristine-proven extension gates ×2, stale-pid artifact ×1 — memory_regression fails only on the stale pid-3453405 liveness line and PASSes with RESIDENT_PID=3207193; test not silently fixed). Zero growth, zero new failures |
| F16-174 | Final baseline table | docs-only (F16-174 pattern); `FINAL_TABLE.md` in this folder, cell-for-cell vs BASELINE_TABLE.md | **GATE PASS with two named gaps** (R4) — Zen decode depth slope transformed (d8192 quant 9.7–10.0 → 37.7–44.6 t/s; d24576 3.7 → 25.0–27.6 t/s); PLE gate gone (all three E4B rungs load + generate, LOAD-BLOCKED at baseline); Ministral d24576 TIMEOUT closed (median 10.50 t/s); binary sha256 `e2211299…` @ main ac806793 |
| F16-175 | Serving guidance | docs-only; `SERVING_GUIDANCE_F16.md` (30,619 B, 655 lines) in this folder | **GATE PASS** — every recommendation cites its slice's numbers; seven gaps named with no guidance written; F16-172 carried as §6 known item only |
| F16-176 | This close-out | this record + Aesir branch + STATE.md branch (below) | **GATE PASSED** — see Bank |

**Integration:** slices 165–171 + 173 are in Ugla main @
`ac80679384066534e8f5b13881eddf94d0321031` (165/166
record-only on the a57dd3c0 base; 167–171 integrated in
roadmap order as merges 780116ea → 69236f77 → d71d42f9 →
bced8392 → ac806793; 173 ran on that main). 174/175 are
docs-only in this folder. 172 is in no tree — gate-failed.

## Phase verdict

Phase 10 (Serve path & integration) is **COMPLETE with one
named open remainder**: the serve path on the final tree is
at parity with the bench path (165), the prefix cache works
with PLE + F16 KV (166), continuation and streaming are
byte-exact (167, 169), HTTP semantics are hardened (168),
TTFT is measured at every length with no regression (170),
multi-tenant fairness is filed with the cost at admission,
not in decode (171), the full battery on the integrated main
shows zero failure growth (173), the final table is
cell-for-cell comparable with the Phase 0 baseline (174),
and serving guidance is written from filed evidence only
(175). The one failure is the vision door's red case (172):
a deterministic first-token flip against the campaign-start
baseline, carried open for bisection — it does not block the
phase close (never-block-banking) and it is not papered
over.

## Reproducibility pins

- **Ugla main:** `hrabanazviking/RuneForgeAI-Ugla` main @
  `ac80679384066534e8f5b13881eddf94d0321031` (ls-remote
  verified from purpleraider this session; unmoved).
- **Resident binary:** `gufo-main-ac806793`, sha256
  `0eefc889c0ac18dbbd4154e500e47fb8536de6e890f98046b99bd008fc1b826c`
  (F16-045R_RECORD.md; installed
  ~/.local/lib/gufo-resident/gufo-main-ac806793).
- **Resident supervisor pid:** **3207193** (systemd
  gufo-resident.service, MainPID verified live this session
  before and after all banking; etime 05:56:43 at close;
  never touched). MemAvailable ~120,426,492 kB at close;
  machine up 26 days.
- **Phase battery binary (173/174):** sha256
  `e22112996d37161f20de825e072ca898fbf25d7e1ed1af2aea7405cc7825470e`
  @ main ac806793.

## Named remainders carried forward (none papered over)

1. **R1 — F16-172 GATE FAIL stands unbanked.** Red vision
   case: current tree answers `Red` (sha256 `ba19e9c3…`)
   where the F16-097 baseline answers `OK: Red` (sha256
   `5285cbaa…`); photo case PASS byte-identical. Flip window
   **fe71fccb..ac806793** (352 commits). Per the main-agent
   ruling 2026-12-10 22:54 EST: **bisect required before any
   re-baseline**; do NOT re-baseline on `Red` without the
   bisect verdict. If the flip traces to a deliberate change,
   re-baseline honestly with the reason recorded; if to a
   regression, file it in the defect register for the
   Phase 11/12 road and keep the F16-097 baseline standing.
   The bisect was NOT worked in this slice.
2. **R2 — F16-139-D1** (named since Phase 8): the q8_0 KV
   single-token decode attention path defect — decode leg of
   `gemma4.kv_q8_recheck` produces non-finite/wrong logits
   while the prefill leg passes; q8_0 KV remains opt-in, f16
   the default. Acceptance for its repair slice:
   `gemma4.kv_q8_recheck` green unmodified (F16-139_RECORD.md).
3. **R3 — GAP-F16-040-1**: prompt-lookup speculation —
   core 0.3.56 removed `TextSpeculativeBackend::kLookup`;
   restoration is core-side only. The resident runs MTP, not
   lookup — not a resident dependency (F16-040_RECORD.md).
4. **R4 — FINAL_TABLE.md's two named gaps:** (a) the F16-012
   greedy archive directory (`~/src/gufo-f16-bench/baseline/`
   on purpleraider) is absent on device, so the prescribed
   file-level greedy diff could not be executed — all 9
   final174 greedy sha256s DIFFER from BASELINE_TABLE §7's
   published values, with the file-level verdict awaiting
   the archive's recovery; (b) prompt-lookup speculation has
   no tok/s or acceptance numbers in any campaign record —
   nonexistent, carried as a named gap, not estimated
   (FINAL_TABLE.md §8/§9; F16-174_RECORD.md).
5. **R5 — F16-171 scheduling-slice recommendation**: filed
   in F16-171_RECORD.md from the fairness evidence (the
   admission-side cost, TTFT/admission 4.67×, is where a
   scheduling slice would act); **unimplemented** — no
   scheduling change was made in Phase 10.
6. **R6 — F16-045R rollback window OPEN** until
   **2026-12-13 22:03 EST**: remove drop-in
   60-f16-045r.conf → resident returns to
   gufo-fixed-aa84aa2e. Change B (default-rung → E4B F16)
   was NOT executed; the resident default stays 26B Q8_0.
7. **R7 — F16-165-R1** (minor, filed in its record): the Zen
   long-row +5.44% first-run naming was bench-side
   measurement variance (re-run +3.49%, zero named rows;
   serve side stable to 0.13%; direction serve-FASTER).
8. **R8 — stale-pid test line** (filed at F16-172/173):
   `gemma4.memory_regression`'s liveness check still defaults
   to the pre-redeploy supervisor pid (3453405) at
   memory_churn.py:24; it PASSes with RESIDENT_PID=3207193.
   Pinpointed, deliberately NOT silently fixed by these
   slices.

## STATE.md gate (mirror of F16-046)

File: `extensions/gemma4/campaign/STATE.md` in the Ugla repo
(the folded-in extension campaign state). **One entry was
stale and was hand-edited in place** — the Vision campaign
section's RESOLVED (F16-046) entry still asserted as current
state that "The redeploy itself (F16-045) has NOT happened
and awaits Volmarr's explicit word at execution; the resident
still runs the current build (binary gufo-wired-4938016 …)".
That is no longer true: F16-045R was executed 2026-12-10.
The edit appends a dated **[UPDATE 2026-12-11, F16-176 …]**
block inside that same entry recording the F16-045R
execution (resident on gufo-main-ac806793, sha256
0eefc889…, supervisor pid 3207193, Change B not executed,
rollback window to 2026-12-13 22:03 EST) and the Phase 10
close (165–171 + 173 integrated @ ac806793; 174/175 docs;
F16-172 gate fail carried open, bisect required). Diff:
1 file, +14/−1 lines (the entry's closing sentence reflowed);
no other content removed or altered; the historical text
stands above the update, per the F16-046 pattern.
Banked: branch `yrsa/f16-176-phase10-closeout` @
`0c3f4c04c972843bae920c7c8a902bec18da0f75` in
`hrabanazviking/RuneForgeAI-Ugla` — branch created at main
ac806793 via the GitHub API after fetch + remote-diff
(remote branch absent, main unmoved @ ac806793), evidence
commit pushed through the gh-yrsa-push git-database helper
from the edited file, **ls-remote verified from
purpleraider** (branch @ 0c3f4c04…; main unmoved @
ac806793); the pushed blob's sha256 re-computed via the API
matches the edited file exactly
(`7b27e4c9dbaf9642cdfc6a84b3514ca639fc9c4faf048e400ad4542bf839ea10`,
9,036 B). Ugla main untouched by this leg.

## Aesir banking

Branch `yrsa/f16-phase10-evidence` in
`hrabanazviking/RuneForgeAI-Project-Aesir` @ commit
**`261cf574b4cd466491da780a504ba694cef82da0`**, parented on
Aesir main's campaign pin `bf17778e23dced41826c4ce133faa1b90af4e5e7`
(branch ref created at bf17778e via the GitHub API, evidence
commit pushed through the F16-034/046 git-database helper
`gh-yrsa-push` from the VM originals). **Aesir main
UNTOUCHED** — note, verified this session: Aesir main has
advanced by its own (non-campaign) work to
`b5eb7d9b066667c8faf1383c490e45c4068bff09` since the bf17778e
pin; this slice did not move it (ls-remote before/after:
main @ b5eb7d9b…). Aesir's build remains PAUSED at 127/216.
13 files under `docs/research/`, `F16_PHASE10_`-prefixed,
following the F16-034/046 pattern. Every file's sha256 was
computed from the VM original and **re-verified on-device
from the pushed commit** (`git show 261cf574…:<path>` in a
throwaway fetch on purpleraider): **13/13 MATCH**.

| File (docs/research/) | sha256 (VM original = pushed blob) |
|---|---|
| F16_PHASE10_F16-165_RECORD.md | `02ace9a7cd894e5951366e56647ac86b9945d7366bdbbfa046feceebb20768c8` |
| F16_PHASE10_F16-166_RECORD.md | `30e71f4a9f8c4460ae6020d5dc8a0f6fabd49e80941ffc2482d9bd804ae1b475` |
| F16_PHASE10_F16-167_RECORD.md | `ee237ee8c3aaed0f051bed253668ff4a77477d03741e3c9bd664518f62c7847a` |
| F16_PHASE10_F16-168_RECORD.md | `78aacb450931cd95688284531a99645626ef2743ac28f58a3d86005c130b4b62` |
| F16_PHASE10_F16-169_RECORD.md | `0a4ade1b66f7e6d84a14cc1c5cc60c7009eafa530da9589bba7a817c7c728fb4` |
| F16_PHASE10_F16-170_RECORD.md | `e449fdb67197390cf2c245c0af8e55252b6ee275db1fb4579445315b4ac829d7` |
| F16_PHASE10_F16-171_RECORD.md | `ab4a5e639d20b314dbb9f754557394ca23f7dd4bc91f9b7fa79921e9dcc2979b` |
| F16_PHASE10_F16-172_RECORD.md | `79f9e9bd742d5452122bac470138b030f76ee71aaa19f8dd4eb8b84a7e6c94a6` |
| F16_PHASE10_F16-173_RECORD.md | `9d66b9febef6e86f075a86d2549de693dce9c5f4a472115bc32c0554cd7dca57` |
| F16_PHASE10_F16-174_RECORD.md | `d835b418e930ad946ed146c8811efc202ff00aa58f82e6f3bd8c9f1895aa3a2f` |
| F16_PHASE10_F16-175_RECORD.md | `26a228c300ce14a9e92833b22e7c43a004eab028c121a47b24f8a9f5ecc38ed4` |
| F16_PHASE10_FINAL_TABLE.md | `a571c1de63ec5f97f12fbf3760519f17a7b70810ef29dcd19b4b42932e558312` |
| F16_PHASE10_SERVING_GUIDANCE_F16.md | `091a8267aaeec55570dcccb518a3e1515d82106c68e31e25b689a3442ae59322` |

ls-remote (from purpleraider, this session):
```
b5eb7d9b066667c8faf1383c490e45c4068bff09  refs/heads/main
261cf574b4cd466491da780a504ba694cef82da0  refs/heads/yrsa/f16-phase10-evidence
```
Not copied, by design (branch-only docs, cited in the table
above instead of copied unverified): `docs/internal/TTFT_DELTA.md`
(F16-170 branch @ 2f6d6d32…) and `docs/internal/FAIRNESS_F16.md`
(F16-171 branch @ ff1be6ec…), both also integrated into Ugla
main @ ac806793. This record itself is not in the Aesir set,
following the F16-034/046 pattern (the close-out record is
filed in the campaign folder; the phase's slice records and
deliverables are the evidence set).

## Rails held

- Close-out + banking only: no code changes anywhere, no
  GPU work; resident Gufo supervisor pid 3207193
  liveness-checked only this session (alive before and
  after), never touched. Transient Ollama :11437 untouched.
- No README touched; no file deleted; no service, timer, or
  config change; no Docker; no hardcoded IPs.
- Aesir stays PAUSED as a build (127/216); evidence banks on
  a `yrsa/` branch only, main untouched. Ugla main untouched
  by this slice (the STATE.md edit banks on its own branch).
- No execution-risk flag fired on any road this slice; had
  one fired, Household Law 15 + the 2026-11-30 two-way Aesir
  flow ruling govern (the F16-046 finisher precedent).

F16-176: COMPLETE — Phase 10: 10/12 banked + integrated/docs
(165–171, 173, 174, 175), F16-172 gate-failed and carried
open (R1), close-out banked.
