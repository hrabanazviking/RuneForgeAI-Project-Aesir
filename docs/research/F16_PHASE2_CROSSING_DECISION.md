# F16-037 — Crossing Decision: Extension API 0.2.14 → 0.3.56

**Slice:** F16-037 (Phase 2, crossing strategy). **Date:** 2026-12-02.
**Decision maker:** campaign coordinator seat (technical choice, Household Law 1),
recorded in CAMPAIGN_STATE.md (F16-037 decision entry, 2026-12-02 ~07:55 EST).
**This record:** written by the F16-037 worker crew, docs-only — no code,
no GPU, no resident contact. Resident Gufo supervisor pid 3666125 was
not touched by this slice.

## Decision (headline)

**PORT THE HOUSE LINE FORWARD to mainline Gufo Extension API 0.3.56.**

- **F16-038 = the mechanical half:** the 47 mechanical contract items
  from F16-035, so the house extension configures and builds against
  mainline API 0.3.56 and the configure-time refusal is gone.
- **F16-039 = the semantic half:** the 15 semantic deltas S1–S15 from
  F16-035, **one delta per commit**, each with its own test.
- The upstream port — franzmoca/gemma4-gufo-extension @ `4b11c6bf`
  (ext 0.2.0) — is **reference material plus cherry-picks**, not a base.
  Cherry-pick candidates, where compatible: the prefill-chunk-end fix,
  tool-call number-spelling preservation, and cache-lease sizing.

Rejected roads (grounds in §4): adopt-the-port-as-base; backport the
0.3 API to the 0.2.14 core; dual-target.

## §1 Evidence map — F16-035 (API surface diff)

Source: API_DIFF.md (347 lines, 20,642 B) + F16-035_RECORD.md (2,384 B)
in this folder. Audit only; surfaces verified from disk on purpleraider.

Surfaces:

| Surface | Tree | Commit | Version |
|---|---|---|---|
| Resident / house core | `~/src/gufo-speed-core` | `4ffd50d2` | API 0.2.14 |
| Mainline core | `~/src/gufo-dev` | `e4a8857b` | API 0.3.56 |
| House extension (running line) | `~/src/gemma4-gufo-extension` | `4a42e3a` | ext 0.1.0, api `>= 0.2.14` |
| Upstream port | `~/src/gemma4-ext-item11` | `4b11c6bf` | ext 0.2.0, api `>= 0.3.20` |

Resident binary: `~/.local/lib/gufo-resident/gufo-wired-4938016`.
Mainline version proof: `api-series.json` {0,3,0} + 57 records in
`changes/0.3/` ⇒ 0.3.56. Change records between the surfaces: **69**
(12 late-0.2 + 57 of series 0.3).

SURFACE path totals (old 122 paths → new 209 paths):

- **Added: 61** — all wholly new header/library areas.
- **Changed: 39** — 21 additions-only at line level, 18 with deletions.
- **Removed: 0** — no 0.2.14 SURFACE path is absent at 0.3.56.
- **Unchanged: 83** — including `continuation.hpp`, `host.hpp`,
  `cache.hpp`, `core_options.def`, `component_cache_resources.hpp`.

Classification (symbol/contract level):

- **MECHANICAL: 47 items** — additive symbols, defaulted virtuals,
  new optional fields, new headers, metadata additions.
- **SEMANTIC: 15 deltas (S1–S15)** — F16-039's work list.
- **UNRESOLVED: 3 (U1–U3)** — named, not guessed: U1 WAV surface
  provenance (house impact nil either way), U2 three small
  deletion-bearing core headers (F16-038's build surfaces any real
  break), U3 added-file symbol census granularity (additive by
  construction).

Key facts:

- Exactly **one** upstream-labeled BREAKING delta touches the house
  extension: **S1, the required `TextSchedulingProfile`** — the host
  rejects a runner at load if `pass_tokens`, `max_layer_groups`, or
  `max_yield_decode_width` is zero; the port sets it at
  `runner.cpp:283`, the house runner sets none.
- Registration entry symbols and `extension.cpp` are **byte-identical**
  between house and port.
- Semantic clusters beyond S1: S2 scheduling/layered prefill,
  S3 cache cost estimates driving waits, S4 audio surface (no house
  impact found), S5 component-cache as the only continuation contract,
  S6 option applicability, S7 provider HIP queues / non-HIP providers,
  S8 model sources, S9 session state declarations & shared state,
  S10 `TextRunnerResourceClaim` restructure, S11 transfer-pool shared
  leases, S12 disk cache contract, S13 JSON number spelling,
  S14 deprecated draft options, S15 loadable modules / build plumbing
  rework (999 diff lines in `cmake/GufoExtension.cmake`).
- Bottom line in API_DIFF.md §6: the gap is narrow at symbol level and
  wide only at contract level.

## §2 Evidence map — F16-036 (port branch audit)

Source: PORT_AUDIT.md (58 lines, 7,058 B) + F16-036_RECORD.md (1,225 B)
in this folder. Audit only; no code changed.

Trees: port `4b11c6bffbcd25d85ccc1c316cea22d5792859b6` (ext 0.2.0,
2026-11-17, on `origin/main` of franzmoca/gemma4-gufo-extension);
house running `4a42e3a`; house consolidated `e8e6696a`
(`yrsa/f16-031-ple-battery`). **Merge-base `a31ce42b`; port-only
9 commits vs house-only 89 commits** to the consolidated line.
Port-only commits: API 0.3 build, scheduling profile, cache-lease
sizing, prefill-chunk end, tool-call number spelling, ICU link,
release 0.2.0 + 2 docs commits.

Feature parity: **Present 4 / Present-but-different 1 / Absent 5 /
UNRESOLVED 1** (11 rows).

- **Present (4):** MTP speculation wiring; prompt-lookup copies inside
  the MTP cycle; continuation/snapshot hooks (generic —
  `continuation_adapter.cpp/.hpp`, `continuation_hooks.hpp`
  byte-identical); vision plumbing (`vision/` tree byte-identical).
- **Different (1):** prefix reuse — semantics match, but the port
  sizes cache-transfer leases from serving slots
  (`runner.cpp:218`, commit ac84232).
- **Absent (5) — the decisive gaps:**
  1. Standalone prompt-lookup speculation (Wave 3, `--speculative
     lookup`) — port CLI/provider/runner reject any backend but MTP.
  2. KV cache format line — no `kv_cache_format.hpp`, no
     `--kv-cache-type`, f16-only KV; the whole q8_0 KV line missing.
  3. Packed q8 KV loads / dequant-on-load in WMMA attention —
     port 0 q8 hits vs house 94, `DequantQ8Packed` absent.
  4. Format-aware snapshot machinery (KV-13) — tests and format
     field absent.
  5. **PLE — the port hard-rejects PLE models at
     `config.cpp:200-202`** (`Fail("gemma4 per-layer embeddings are
     not supported")`); no `ple_*` files/tests/targets. All of
     Phase 1 (F16-015…033, 19 slices, consolidated at e8e6696a)
     would have to be re-crossed onto a port-based line.
- **UNRESOLVED (1):** HIP graph capture of decode — lives in Gufo
  core, outside the extension repo; no extension-side code to compare
  in either tree.

Port additions the house lacks (6): API 0.3.x target (`>= 0.3.20`),
`TextSchedulingProfile` declaration, cache-transfer leases sized from
serving slots, prefill-chunk-end fix, tool-call number-spelling
preservation, ICU link for the chat template. The first two are
absorbed by the crossing itself; the last three named items (plus
lease sizing) are the cherry-pick list in the decision headline.

## §3 The chosen road — port the house line forward

Work shape, per the roadmap:

- **F16-038 (1 slice):** mechanical half — 47 items; symbol /
  registration / lifecycle / build-plumbing updates so the house
  extension configures and builds against mainline 0.3.56. Gate:
  configure + build green on purpleraider, configure-time refusal
  gone, extension battery passes unchanged, no behavioural change.
- **F16-039 (1 slice, 15 commits):** semantic deltas S1–S15, one
  delta per commit, each with its own test; battery stays green;
  byte-identical greedy output vs the 0.2.14 build on the control
  fixture.
- Downstream Phase 2 slices already in the roadmap then prove and
  stage the crossing: F16-040 parity proof, F16-041 integration
  build, F16-042 dress rehearsal, F16-043 runbook, F16-044 soak,
  F16-045 redeploy (hard gate, §6), F16-046 close-out.

**Estimated effort: 2 crossing slices (038 + 039)** — the estimate is
the roadmap's own slice structure, sized by the measured gap
(47 mechanical items in one slice; 15 semantic deltas as 15 commits
in one slice). No additional crossing slices are expected; U2 is the
named contingency (a real break in a deletion-bearing header would
surface in F16-038's build and be fixed inside that slice per
Household Law 5).

Why the size is credible: 0 removed paths, 83/122 paths unchanged,
registration and `extension.cpp` byte-identical, and the one BREAKING
delta (S1) is already proven portable by the port's `runner.cpp:283`.

## §4 Rejected roads — estimates and grounds

Estimates below are this record's estimates, derived from the
measured counts in §1–§2 (commit counts, absent-feature rows, Phase 1
slice count). They are estimates, not measurements.

### R1 — Adopt the upstream port as the base — REJECTED

- **Estimated effort: ≥ 19 slices to re-cross Phase 1 alone**
  (F16-015…033), plus re-implementing the other four absent rows:
  the q8_0 KV line (format, packed WMMA loads, KV-13 format-aware
  snapshots — the KV-01…16 campaign's extension-side work) and
  Wave 3 lookup-only speculation. Realistic total: **well over
  20 slices**, all re-doing work already banked and graded.
- **Grounds:** the port is 9 commits past the merge-base against the
  house's 89; it hard-rejects PLE (Phase 1's entire subject), has no
  q8_0 KV line, and no lookup-only speculation. Adoption discards
  the consolidated, battery-green Phase 1 line at e8e6696a and
  re-opens gates already passed (three rungs FAITHFUL, probes CLEAN).
- **Risks if chosen:** re-crossing regressions on graded surfaces;
  the port's own lease-sizing design (row 8, Different) would have to
  be reconciled with house continuation/prefix code anyway; schedule
  cost dwarfs the chosen road's 2 slices for zero new capability —
  the port's genuine additions are cherry-pickable (§5).

### R2 — Backport the 0.3 API to the 0.2.14 core — REJECTED

- **Estimated effort: ≥ the chosen road's 2 slices, spent in the
  wrong tree, plus a permanent fork-maintenance tail.** The 69 change
  records / 61 added paths would have to be re-created inside
  `~/src/gufo-speed-core` @ 4ffd50d2 instead of consumed from
  mainline, and every future mainline record would need re-porting.
- **Grounds (coordinator, CAMPAIGN_STATE.md):** it strands the house
  line against mainline's future. Phase 2 exists because mainline
  improvements cannot reach the resident until the extension speaks
  mainline's API; a backport keeps the resident's core frozen at
  0.2.14 while mainline moves on.
- **Risks if chosen:** a private API fork to maintain forever;
  semantic deltas (S5/S9/S10/S11 contracts) re-implemented without
  upstream's own tests; the crossing would have to be done again,
  properly, the first time a mainline feature is actually needed.

### R3 — Dual-target (build against both 0.2.14 and 0.3.56) — REJECTED

- **Estimated effort: the chosen road's 2 slices, plus a second
  target's build/test/parity cost on every subsequent slice —
  permanently.** Every future delta, battery, and parity proof runs
  twice, and S1-class conditionals accumulate in the runner.
- **Grounds (coordinator, CAMPAIGN_STATE.md):** permanent double cost
  for a one-time crossing. The gap is measured and finite
  (47 + 15, zero removals); nothing in the evidence suggests the
  0.2.14 target must keep living once F16-045 flips the resident.
- **Risks if chosen:** divergence between targets (a fix landing on
  one only), doubled battery time on a shared GPU machine, and no
  natural end — dual-target ends only by doing the chosen road later
  anyway.

## §5 Why the chosen road wins

1. **The measured gap is small and mostly additive** — 47 mechanical
   + 15 semantic, 0 removed, 83/122 paths unchanged (F16-035).
2. **The house line carries the value** — 89 house commits vs the
   port's 9 past the merge-base, including all of Phase 1 PLE, the
   q8_0 KV line, and Wave 3 lookup-only speculation, none of which
   the port has (F16-036). The chosen road keeps every banked gate.
3. **The port's real contributions are portable without its base** —
   prefill-chunk-end fix, tool-call number-spelling preservation,
   and cache-lease sizing cherry-pick onto the house line; S1's
   scheduling profile is proven by the port's own runner.
4. **It ends the stranding** — after F16-038/039 the extension speaks
   mainline 0.3.56, so mainline improvements (and the rest of this
   roadmap) can reach the resident through the Phase 2 staging
   slices instead of accumulating behind a configure-time refusal.
5. **Cheapest by an order of magnitude** — 2 slices vs ≥ 20 (R1),
   a permanent fork tail (R2), or permanent double cost (R3).

Risks of the chosen road, named: S5/S9/S10/S11 are contract changes
around the house KV/continuation work and may interact in ways the
header diff cannot show (mitigation: one delta per commit in
F16-039, each with its own test, byte-parity gate on the control
fixture); S13 JSON spelling can move byte-parity fixtures
(mitigation: the port's number-spelling preservation is a named
cherry-pick); U2's three deletion-bearing headers are untraced at
symbol level (mitigation: F16-038's build surfaces any break
immediately); S15's build-plumbing rework means F16-038's configure
step must target the new plumbing, not the 0.2.14 one.

## §6 F16-038 entry conditions

All must hold before F16-038 starts:

- **Base:** the consolidated house line
  `yrsa/f16-031-ple-battery` @ **e8e6696a** in the
  gemma4-gufo-extension fork (Phase 1 consolidation, ls-remote
  verified at banking).
- **Fold-in:** the tests-only F16-032 branch
  `yrsa/f16-032-e2b-shape` @ **5952cc5d** (+137 lines, tests only, no
  production change) folds into the base at F16-038 — the first
  Phase 2 code slice (per CAMPAIGN_STATE.md Phase 1 close entry).
- **Target:** mainline core `~/src/gufo-dev` @ **e4a8857b**
  (`yrsa/our-gufo`), API **0.3.56**.
- **Reference surfaces (read/cherry-pick sources, not bases):**
  - 0.2.14 core: `~/src/gufo-speed-core` @ **4ffd50d2**.
  - House extension running line: @ **4a42e3a**.
  - Port checkout: `~/src/gemma4-ext-item11` @ **4b11c6bf**
    (cherry-picks: prefill-chunk-end fix, tool-call number-spelling
    preservation, cache-lease sizing).
- Git discipline per Household Law 11: fetch + remote-diff before
  push, explicit refspecs, ls-remote verify after every push;
  per-worker worktrees, one writer per worktree.
- GPU discipline: one heavy GPU job at a time under the flock,
  MemAvailable checked before heavy runs, resident never touched.

## §7 Hard gates ahead

- **F16-045 (the resident redeploy) is Volmarr's word alone** —
  this campaign builds up to it (F16-038…044) and never crosses it
  without his explicit word at execution time. No decision in this
  record changes the resident, its config, or its build.
- **Default rung = F16** — decided by Volmarr's word 2026-12-02
  (~06:28 EST, recorded in CAMPAIGN_STATE.md): "yes F16 can be the
  default"; all other rungs continue to be built ("I want all the
  other ones continued to all be built too"). That word alone makes
  no resident config change; the resident changes only at F16-045.

## Gate

**F16-037 gate = this record, CROSSING_DECISION.md, banked** in
`~/workspace/your_files/gufo-f16-speed-robustness/`, with the
F16-035/036 evidence maps, per-road estimates, risks, entry
conditions, and hard gates above. Next slice: F16-038.
