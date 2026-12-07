# MIGRATION_AUDIT.md — F16-119 page-fault & migration audit

**Slice:** F16-119 (Phase 7). **Date:** 2026-12-06.
**Machine:** purpleraider (homelink-775910, ROG Flow Z13,
gfx1151, 128 GB unified LPDDR5X, up 22 days). **Tree:** branch
`yrsa/f16-119-migration-audit` stacked on F16-118 tip `9f6be144`.
**Binary audited:** the F16-118 build
(`~/src/gufo-f16-kv118/build/gpu-test/gufo` @ `9f6be144`) — this
slice changes no code, so the audited binary is exactly the
banked Phase 7 tip. **Evidence:** `~/src/gufo-f16-bench/mig119/`
(`audit.py` harness + `hog.py` pressure process, `samples.csv`
2 s counter series, `results.json` per-leg records,
`analysis.json`, per-leg bench logs under `logs/`).

## Question

Unified memory can silently migrate pages under pressure,
taxing decode unpredictably. During soak-class decode runs, do
page-fault / page-migration events occur, and does any tg dip
correlate with them? Gate: audit filed; if migration is
observed, a pinning fix is sliced from the evidence; if not,
the negative result is the deliverable.

## Verdict — negative result for decode-relevant migration

**No migration of any kind was observed during unpressured
soak-class decode, on any fixture, and no tg dip anywhere in
the audit correlates with a migration event.** The one
migration storm the audit did produce — deliberately, under
artificial memory pressure — was kernel compaction migrating
the pressure process's own anonymous pages, and decode ran at
full speed through it (the storm leg was the *fastest* of its
series). The gate's pinning-fix condition — migration taxing
decode — is therefore **not triggered**; see §4 for the exact
reasoning and the re-open condition.

## Counters used, and their limits (discovered on this machine)

- `/proc/vmstat`: `pgfault`, `pgmajfault`, `pgmigrate_success`,
  `pgmigrate_fail`, `numa_pages_migrated`, `numa_hint_faults`,
  `compact_stall`, `allocstall_*`, `pgscan/pgsteal_direct`,
  THP fields. These are system-wide, not per-process and not
  per-allocation: attribution is by time-window correlation
  against the bench legs, with an idle baseline for drift.
- Per-process minor/major faults from `/proc/<bench pid>/stat`
  (fields 10/12), sampled at 2 s.
- AMDGPU sysfs `mem_info_gtt_used` / `mem_info_vram_used` /
  `mem_info_vis_vram_used` (card1): watches the engine's GTT
  footprint for silent movement between budgets.
- `/proc/meminfo` MemAvailable at 2 s.
- **Limits, honestly:** `/sys/kernel/debug/dri` is
  permission-denied for this user, so AMDGPU eviction/BO-move
  debug counters were not readable; `perf` exists but no
  page-migration tracepoint distinguishes *which* pages
  `pgmigrate_*` moved — the compaction attribution in §3 rests
  on the coincidence of the storm with the pressure process's
  allocation phase, `compact_stall`/`allocstall` rising in the
  same window, `numa_pages_migrated` staying 0, and the GTT
  footprint not moving. The machine is a single NUMA node with
  NUMA demotion disabled (`numa/demotion_enabled = false`) and
  `numa_hint_faults` has never fired: the NUMA-balancing
  migration channel the roadmap feared is structurally inert
  here. Engine allocations (hipMalloc device / GTT) are not
  movable by kernel compaction in the first place.

## Method

All legs under the campaign GPU flock (`GUFO_GPU_FLOCK_HELD=1`
set only by the flock-holding runner), resident supervisor
pid 3453405 live and untouched, MemAvailable ~115 GiB at
start. Sampler thread recorded the counters above every 2 s
with a phase label; every bench leg also recorded whole-leg
vmstat deltas.

- **Idle baseline:** 20 s, resident live, no bench.
- **Series legs** (dip detection): 6 sequential
  `gufo bench -p 2048 -n 256 -r 1` invocations per fixture —
  Zen IQ3_XXS (qwen3), SmolLM2 IQ2_M (llama), gemma4 E4B F16
  ladder rung — tg per invocation from the bench table, so a
  dip is a per-invocation event that can be matched against
  that invocation's counter deltas.
- **Deep soaks:** Zen `-p 8192 -n 1024`; gemma4 E4B
  `-p 2048 -n 512` — sustained decode at depth with the 2 s
  counter series running throughout.
- **Pressure leg:** a separate process touched and held
  40 GiB of anonymous memory (MemAvailable fell to 65.3 GiB),
  then 4 more Zen series invocations ran under that pressure.

## Results

### Unpressured legs — zero migration, tg flat

Per-invocation tg (t/s) and whole-leg migration deltas:

| series | tg median | tg range | pgmigrate_success | pgmigrate_fail | numa_pages_migrated | pgmajfault |
|---|---|---|---|---|---|---|
| Zen ×6 (p2048 n256) | 51.17 | 51.10–51.57 (first run 55.28, warm-up) | 0 | 0 | 0 | ≤2/leg |
| SmolLM2 ×6 | 63.66 | 63.42–63.79 (±0.37%) | 0 | 0 | 0 | 0 |
| gemma4 E4B ×6 | 21.65 | 21.64–21.66 (±0.07%) | 0 | 0 | 0 | 0 |
| Zen deep soak (p8192 n1024) | 50.09 | single leg | 0 | 0 | 0 | 0 |
| gemma4 deep soak (p2048 n512) | 21.57 | single leg | 0 | 0 | 0 | 9 total |

The 2 s series agrees: every unpressured phase totals
`pgmigrate_success = pgmigrate_fail = numa_pages_migrated =
compact_stall = allocstall = 0` across 162 sampled intervals.
The only fault activity is load-time minor faults
(`pgfault` ~205k–290k per leg — mmap/first-touch of weights,
the expected F16-009/F16-115 picture; the gemma4 deep soak's
8.69M `pgfault` is its 15 GiB F16 load being touched in, at up
to 2.74M faults/2 s during load, with 9 major faults total).
GTT used was stable within each phase (Zen 9.77 GiB, SmolLM2
8.63 GiB, gemma4 15.71 GiB peaks) — no budget movement.
No invocation in any series dipped more than 0.46% below its
series median after the first (warm-up) run, and the dips that
exist sit in legs whose migration deltas are exactly zero —
there is nothing to correlate.

### Pressure leg — a real migration storm, and decode ignored it

The 40 GiB pressure process forced the kernel into direct
compaction. Inside the first pressure invocation's window:

- `pgmigrate_success` **+2,891,708**, `pgmigrate_fail`
  **+207,490** (peak rate 1,068,787 migrations in one 2 s
  interval), `compact_stall` +3,776, `allocstall_normal`
  +32, `pgscan_direct` +1,666 — and `numa_pages_migrated`
  still **0**.
- Zen tg under pressure: 51.86 / 50.76 / 50.89 / 50.59 t/s,
  median **50.83 vs 51.17 unpressured (−0.66%)**; the
  invocation whose window contains the entire storm,
  `zen_press_0`, was the fastest of the four (+2.04% vs the
  pressure median). Major faults stayed ≤15 per leg.
- The migrated pages were the pressure process's anonymous
  pages being compacted; the engine's GTT footprint did not
  move (9.77 GiB throughout) and its decode did not slow.

## Why no pinning fix is sliced

The gate slices a pinning fix *from the evidence* when
migration is observed taxing decode. The evidence shows:
(1) the feared channel — silent migration of engine/unified
pages during decode — does not occur on this machine in
soak-class runs, pressured or not; (2) the only migration
that occurs at all is compaction of ordinary anonymous pages,
which cannot move hipMalloc/GTT allocations and measurably
costs decode nothing (−0.66% median under a 2.9M-page storm,
inside the ±3% contention band of F16-010). Pinning engine
allocations against a migration that cannot touch them would
be a change without an evidenced defect. **Re-open
condition:** if any future soak (Phase 9's 24 h endurance,
F16-146+, or a multi-model residency run under F16-121)
records `numa_pages_migrated > 0`, or a tg dip >3% in a leg
whose migration deltas are non-zero, this audit's harness
(`mig119/audit.py`, reusable as-is) re-runs and the pinning
fix is sliced from that evidence.

## Fidelity

Audit only: no code, no behaviour change. The banked change
is this document alone.

## Discipline

Resident supervisor pid 3453405 verified alive before and
after (etime 3-18:46 → 3-18:54), never touched. Transient
Ollama on :11437 never touched. GPU flock held only by the
audit runner and released after (verified free). MemAvailable
~115 GiB before/after; the pressure process exited and its
40 GiB was fully released (post-pressure MemAvailable
115.44 GiB). No permanent services; plain processes only.
F16-045 gate untouched. F16-120 not started.
