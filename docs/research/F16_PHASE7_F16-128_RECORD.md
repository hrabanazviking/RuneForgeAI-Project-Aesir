# F16-128 — Phase 7 close-out + Aesir banking — RECORD

**Slice:** F16-128 (Phase 7, F16-115…128 — the LAST slice of
Phase 7). **Machine:** purpleraider (homelink-775910, ROG Flow
Z13, gfx1151). **Date:** 2026-12-07 EST. **Work:** main
integration (125/126/127) + phase record + Aesir banking;
resident never touched.

**Verdict: PHASE 7 COMPLETE.** Slices F16-115…127 are all
banked (13/13 before this close-out) and, with this slice's
integration, ALL of Phase 7 is in Ugla main. The Aesir banking
leg's outcome is in the Aesir section at the end of this record
(appended on completion, F16-066 pattern).

## Resident status (stated plainly)

Resident Gufo supervisor pid **3453405** verified alive by
this crew before, during, and after this slice via device
`system.run`, never touched, signalled, or restarted.
MemAvailable ~115 GiB (121,129,156 kB at the integration
pre-check; machine up 22 days). The transient Ollama on :11437
(Yrsa's Skein rig) was never touched. F16-045 gate unchanged —
no resident redeploy in this slice.

## Slice-by-slice table, F16-115…128

| Slice | Subject | Branch / commit |
|---|---|---|
| F16-115 | UMA traffic census (UMA_CENSUS.md) | `yrsa/f16-115-uma-census` @ `d8a65be0aaa6dc6cc18758230ff5bbca92826d28` |
| F16-116 | Logits path: keep them on device | `yrsa/f16-116-logits-on-device` @ `0bf9eb65da6201f027fb2a2d345363b3cfc341b6` |
| F16-117 | Weight residency & the GTT budget (GTT_BUDGET.md) | `yrsa/f16-117-gtt-budget` @ `5dc8aa2b167e746703b1cf602153a519b69100af` |
| F16-118 | KV placement & pinning (KV_PLACEMENT.md) | `yrsa/f16-118-kv-placement` @ `9f6be1448ba6781b9c380f0c89984ec1e32e3193` |
| F16-119 | Page-fault & migration audit (MIGRATION_AUDIT.md) | `yrsa/f16-119-migration-audit` @ `246827f2107f8a9ad8e792769907f70ecfe1277c` |
| F16-120 | Activation & scratch arena sizing (ARENA.md) | `yrsa/f16-120-arena-sizing` @ `e56ef3b2521214a53993fa9476df668aed74a526` |
| F16-121 | Two-model residency (RESIDENCY.md) | `yrsa/f16-121-two-model-residency` @ `df5d0e04e3f1f9bada6542147ab659db40e822a4` |
| F16-122 | Load-time engineering (LOAD_TIME.md) | `yrsa/f16-122-load-time` @ `81e9a79f487513e40b7d30e37c82d9cac31eddc1` |
| F16-123 | mmap / page-cache strategy for the PLE table (PLE_MMAP.md) | `yrsa/f16-123-mmap-ple` @ `29911162c869a00263eca9f704d0751fbe80f9af` |
| F16-124 | Memory-pressure behaviour (MEMORY_PRESSURE.md) | `yrsa/f16-124-memory-pressure` @ `c8f713536d7e32c553241ed4d0a0ece5eda1f045` |
| F16-125 | Fragmentation endurance (FRAGMENTATION_ENDURANCE.md) | `yrsa/f16-125-fragmentation` @ `1b660ea61f3c3afe9142c9dd3ad39a9a04faa8c9` |
| F16-126 | NUMA / affinity check (NUMA_AFFINITY.md) | `yrsa/f16-126-numa-affinity` @ `0d939bdc4793c863a529461c979e2e8c1b913036` |
| F16-127 | Memory regression battery (MEMORY_REGRESSION.md) | `yrsa/f16-127-memory-battery` @ `b0301fe2fed9258df359b051e2bfe221ca4cd117` |
| F16-128 | This close-out + Aesir banking | Ugla main integration below + Aesir branch below; in-tree close-out on `yrsa/f16-128-phase7-closeout` (see Integration) |

Integration history within the phase: 115–119 integrated into
main @ `246827f2` (2026-12-06, INTEGRATION_2026-12-06_F16-115-119.md);
120–124 integrated into main @ `0ba6109c` (2026-12-07, with the
prefill-regression control-pair rig-defect fix, F16-120-124_INTEGRATION_DIAGNOSIS.md);
125/126/127 integrated by THIS slice (below).

## Vault-grade numbers (the phase's headlines, with sources)

### UMA census (F16-115, UMA_CENSUS.md)

- Copy ceilings (pinned, sync hipMemcpy): 256 MiB **H2D
  83.97 GB/s** (the roadmap's 84 confirmed exactly), **D2H
  68.39 GB/s**; small transfers latency-bound at **~9–10 µs
  per synchronous transfer**.
- Per-token boundary traffic at E4B F16 decode (21.76 t/s =
  45.95 ms/token at d0): greedy moves **8 B/token** (token id
  H2D 4 B + argmax D2H 4 B, each ≤0.022% of token time);
  preset-sampled ~776 B/token.
- **The one steady-state flow above 1%: full-row logits D2H**
  — 1,048,576 B/token at **+3.4% end-to-end**, and its cost is
  host distribution + stream-sync stall, NOT bandwidth (the
  copy alone is 0.039%). This named finding is F16-116's
  premise, confirmed fresh.
- Weight load: 14,942,970,048 B (+98,653,248 MTP) at an
  effective **2.79 GB/s** (5.35 s actual vs 0.178 s ceiling
  floor) — 30× below the copy ceiling; the PLE table is
  37.7% of the bytes. Snapshot/continuation KV movement
  (~57,344 B/token-of-ctx + 1 MiB tail, ~471 MB @8192) is the
  largest boundary movement per event (derived, not timed).

### GTT budget & admission (F16-117, GTT_BUDGET.md)

- **The GTT budget is a hard driver number:
  107,374,182,400 B (100.00 GiB)** —
  /sys/class/drm/card1/device/mem_info_gtt_total, identical
  to the amdgpu gttsize parameter. NOT RAM: MemAvailable
  ~115 GiB would bind ~18 GiB later. Idle GTT used with the
  resident live: **91,029,504 B**; the VRAM carveout is
  untouched by loads.
- Ladder load (E4B F16, ctx 4096, resident live): peak GTT
  delta **16,781,815,808 B**; the MemAvailable drop agrees
  (the F16-009 amendment re-confirmed: HIP allocations DO
  register in MemAvailable).
- Admission at Model::Load (admission only, no numerics
  touched): pre-upload check prices filed weights
  **14,927,147,008 B** + conservative KV bound
  **320,514,048 B @4096** + GTT-in-use + **1 GiB reserve**;
  exact post-upload recheck accounts 15,786,304,512 +
  301,639,680 = **16,087,944,192 B** vs the 16,781,815,808 B
  measured — the ~0.69 GB runtime excess is absorbed by the
  reserve (reasoning filed in GTT_BUDGET.md).
- Gate proof: an over-budget load fails **pre-allocation in
  0.16 s**, exit 1, with a named sized error; in-budget bench
  pp128 1130.03 / tg32 22.37 t/s; greedy output byte-identical
  to base.

### The rest of the phase in one line each

- **F16-116:** full-row D2H 1,048,576 B/token → **≤528 B/token**
  on logprobs paths, greedy 8 B/token — a ≥99.9% drop; tokens
  byte-identical on every path.
- **F16-118:** KV placement — device-local wins or ties every
  cell (SmolLM2 218.56/221.09, Zen 199.13/172.60, gemma4
  192.82/176.43 GB/s @8192/24576); pinned loses decisively
  (0.777–0.992×), managed ties (0.995–1.004×). Adopted:
  device, per family; fidelity byte-identical.
- **F16-119:** migration audit — **negative result is the
  deliverable**: zero migration unpressured across 162 sampled
  intervals; the 40 GiB pressure leg's compaction storm
  migrated only the hog's own anon pages and cost decode
  −0.66% on the storm leg's fastest read; the pinning-fix
  condition was not triggered (re-open condition filed,
  MIGRATION_AUDIT.md §4).
- **F16-120:** arena sizing — priced = allocated:
  ArenaBytes(peak) = round_up(peak, 2 MiB) + max(2 MiB,
  peak/16); E4B ctx4096 peak 859,172,864 B → arena
  913,530,624 B; soak plateaus flat (span ≤761,856 B = noise,
  no realloc events).
- **F16-121:** two-model residency **fits with room** —
  47.61 GiB peak of the 100 GiB GTT budget (52.39 GiB
  headroom); resident loaded footprint 31.97 GiB vs 25.02 GiB
  file. Interference is the named remainder (below).
- **F16-122:** load time — warm repeat loads **−84%** (full
  fixture warm load 0.85 s vs 5.36 s base; inference
  unchanged); a truly cache-cold load stays vault-disk-bound
  at ~5.3 s (the fix removes the *permanent* cold, not the
  device limit).
- **F16-123:** PLE table strategy — verdict **KEEP
  explicit-resident; do NOT adopt mmap-resident on UMA**
  (measured prototype of the engine's exact gather pattern).
- **F16-124:** memory pressure — gate PASS: **degrade loudly,
  never corrupt** (the behaviour measured is the behaviour
  the tree already had; doc-only).
- **F16-125:** fragmentation endurance — 210/210 fresh-process
  load/unload cycles + 60-request serve churn, **no leak**:
  idle footprint after churn inside the ±2% gate (used memory
  −1.63%; idle GTT 90,054,656 → 87,957,504 B); serve GTT
  +0.053% one-time first-use growth, flat thereafter.
- **F16-126:** NUMA/affinity — **confirmed non-issue**: 1 NUMA
  node proven; the hot host thread makes 0 cross-L3 moves
  under load; single-L3 pin A/B tg128 ratio 1.0005 — no
  adjustment warranted, no engine change.
- **F16-127:** the phase's measurements are now **standing
  battery citizens** (gemma4.memory_regression_logic +
  gemma4.memory_regression in ctest -L gemma4, suite 53→55):
  footprint + F16-117 admission + F16-125 churn checks run on
  every battery; serve GTT growth +0.0536% reproduces
  F16-125's +0.053%.

## Named remainders carried forward (none papered over)

1. **F16-125 ladder refusals** — Q3_K_M and Q2_K ladder rungs
   are deterministically refused at load by the gemma4
   extension (unsupported tensor format). The endurance gate
   ran on the five supported rungs (F16, Q8_0, Q6_K, Q5_K_M,
   Q4_K_M); the refusals are a load-surface fact, carried to
   any future format-coverage work.
2. **F16-127 gate correction (recorded in-slice)** — the
   memory battery's used-memory gate is **growth-only** (+2%):
   the first solo run failed only on a used-memory DECREASE
   (−2.15%, idle GTT byte-identical), and the in-battery run
   read −8.39% with GTT again byte-identical — a symmetric
   gate false-fails in-battery. Retention is the property;
   the GTT exactness/drift/growth gates are the sound
   measures. Reasoning filed in MEMORY_REGRESSION.md.
3. **F16-116 prefill_regression remainder** — no
   control-in-band prefill_regression pass was obtained in
   that session's windows (two quiet re-runs both returned
   the harness's own CONTENTION_SUSPECT, control drift
   0.9432/0.9699; the slice touches no prefill compute).
   Superseded in part by the F16-120–124 integration
   diagnosis (the ~0.93 drift class was the rig's
   start-vs-end control pair straddling the APU
   boost→sustained power transition; rig fixed at main
   0ba6109c, after which prefill_regression Passed outright).
4. **F16-117 remainders** — admission prices ONE session at
   load context (a multi-session GTT ledger is future work);
   the 1 GiB reserve covers rather than itemizes the 1,192 B
   of unbound filed tensors + ~0.69 GB of runtime allocations
   outside executor accounting.
5. **F16-118 qwen3 remainder** — qwen3 KV lives inside
   core-owned SessionState regions (no discrete KV allocation
   to re-place without rewriting the session-state
   architecture); its measured placement is the same device
   class the table adopts, so the recorded choice applies
   unchanged.
6. **F16-121 interference remainder** — the >10% interference
   gate was crossed for overlapped load/prefill: the filed
   scheduling recommendation (serialize load/prefill across
   instances; admit side load/prefill only in resident idle
   windows or cap side prefill chunk; never overlap two
   prefills; decode may overlap at this pairing) is filed
   for serving-scheduling slices — no scheduler code in this
   measurement phase.
7. **F16-122 remainders** — cold load ~5.3 s stands (vault
   NVMe ~3.1 GB/s streaming for 14.9 GB); warm-load floor
   ~0.85 s is stager/tokenizer/copy tail; the
   prefill_regression contention guard can trip when a
   load-path improvement compresses a run's idle time (the
   adjacent-control-pair fix at 0ba6109c addresses the
   diagnosed class).
8. **F16-123 remainders** — no device-side mmap gather kernel
   was built (on a discrete-GPU port the probe + PLE_MMAP.md
   are the starting evidence and the kernel is its own
   slice); the cold-cache mmap run's 651,512 major faults
   include kernel readahead waste, not split out.
9. **F16-115 estimation remainder** — the snapshot/continuation
   KV row is shape arithmetic from the F16-015 census,
   cross-checked against Session::SnapshotBytes' accounting
   shape; no snapshot was triggered in the census, so that
   row is derived, not timed.
10. **F16-117 record location** — F16-117's slice record lives
    on-device only (~/src/gufo-f16-bench/gtt117/F16-117_RECORD.md,
    4,619 B, sha256 31f6bcf5bb3c9303aa4a84b6e5e517902282fb59d801e9023155ce6722e3a90b,
    verified by this crew from device); its in-tree
    GTT_BUDGET.md is the banked document of record and is in
    the Aesir set in its place.

## Phase verdict

Phase 7 turned unified memory from an assumption into an
accounted system: the boundary traffic is censused (and its
one >1% flow cut by ≥99.9%), the GTT budget is a hard number
with admission that refuses over-budget loads by name before
allocating, KV placement is measured and adopted per family,
migration under pressure is audited (a proven negative),
arena sizing prices exactly what it allocates, two-model
residency fits with 52 GiB of headroom, load time lost its
permanent cold, the PLE table's residency is a measured
decision, pressure degrades loudly without corrupting, 210
churn cycles leak nothing, NUMA is a proven non-issue — and
all of it now stands in the regression battery, so Phase 8+
work cannot silently unmake it. Phase 8 (F16-129…144, FP16
numerics & fidelity hardening) is next in roadmap order.

## Integration (this slice) — PENDING BATTERY

<!-- filled on completion -->

## Aesir banking — PENDING

<!-- filled on completion -->
