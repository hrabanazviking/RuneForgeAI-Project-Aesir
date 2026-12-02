# F16-037 RECORD — The crossing strategy (docs-only)

**Slice:** F16-037. **Date:** 2026-12-02. **Worker:** F16-037 crew
(keeper-dispatched). Docs only — no code, no GPU, no resident contact,
no git branch changed, CAMPAIGN_STATE.md not edited (coordinator/keeper
updates it).

## Sources read (verified from disk)

| Source | Size | Content used |
|---|---|---|
| CAMPAIGN_STATE.md | 89,202 B / 865 lines | F16-035 entry, F16-036 entry, F16-037 decision entry, SUCCESSOR-SEAT HANDOFF, Volmarr's 2026-12-02 decisions (default rung) |
| API_DIFF.md | 20,642 B / 347 lines | F16-035 evidence map |
| F16-035_RECORD.md | 2,384 B / 45 lines | Surfaces + method for F16-035 |
| PORT_AUDIT.md | 7,058 B / 58 lines | F16-036 parity table |
| F16-036_RECORD.md | 1,225 B / 30 lines | Port location + commits for F16-036 |
| GUFO_F16_SPEED_ROBUSTNESS_ROADMAP.md | (Phase 2 section) | Slice definitions F16-035…046 |

Commits cited (from the sources above): mainline core
`~/src/gufo-dev` @ e4a8857b (API 0.3.56); 0.2.14 core
`~/src/gufo-speed-core` @ 4ffd50d2; house ext running line @ 4a42e3a;
house consolidated line `yrsa/f16-031-ple-battery` @ e8e6696a;
F16-032 tests-only branch @ 5952cc5d; upstream port
franzmoca/gemma4-gufo-extension @ 4b11c6bf; merge-base a31ce42b.

## Decision restated

**PORT THE HOUSE LINE FORWARD to mainline API 0.3.56** — F16-038 =
mechanical half (47 items), F16-039 = semantic deltas S1–S15, one per
commit; upstream port @ 4b11c6bf as reference + cherry-picks
(prefill-chunk-end fix, tool-call number-spelling preservation,
cache-lease sizing). Rejected: adopt-the-port-as-base, backport 0.3
API to the 0.2.14 core, dual-target. Full evidence, per-road
estimates, risks, F16-038 entry conditions, and hard gates
(F16-045 = Volmarr's word alone; default rung = F16 by his word
2026-12-02) are in CROSSING_DECISION.md.

## Gate

**Gate = CROSSING_DECISION.md banked** in this folder, beside this
record. F16-037 complete.
