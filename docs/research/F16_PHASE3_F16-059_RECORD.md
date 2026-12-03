# F16-059 RECORD — Config-caching audit, serve path

**Slice:** F16-059 (Phase 3). **Verdict: GATE PASS —
audit-only.** The per-dispatch config re-read disease is
absent on the gemma4 GPU serve/decode path; no fix was
needed, so no before/after dispatch-time measurement
exists. Full audit: CONFIG_CACHING_AUDIT.md (same folder).

**Banking:** measurement/audit-only — no code changed, so
nothing is pushed and no commit is fabricated. The local
branch `yrsa/f16-059-config-caching` (worktree
~/src/gufo-f16-cfg59 on purpleraider) sits clean at the
F16-058 base a8562790 (`git status --porcelain` empty,
HEAD a8562790, verified from disk by the finisher).
Evidence: ~/src/gufo-f16-bench/cfg59/ on purpleraider
(grep census ×8 files, getenv_count.c/.so interposer,
getenv_counts_bench.txt + getenv_counts_prompt.txt,
dyn_state.txt, ctrl_kv_bogus.log, ctrl_graph1.log;
dyn.done + ctrl.done present).

**History of the slice:** the original crew landed all
audit legs on 2026-12-02 19:49–19:52 EST but banked no
record before going quiet; the keeper dispatched this
finisher crew (2026-12-02 20:42 EST tick), which completed
the static classification from the landed contexts and
filed the audit + this record. No GPU runs were re-done —
the landed dynamic legs are complete and self-consistent
(see below); re-running them would only duplicate GPU time.

## Headline findings

- **Dynamic:** LD_PRELOAD getenv interposer over a bench
  run (tg256 21.67 t/s) and a prompt run (64 greedy tokens)
  on the F16-058-line binary + E4B F16 rung, under the
  flock: **ZERO `GUFO_*` getenv calls during either run.**
  The two count files are byte-identical (sha256
  f56ece1d85ad559c…); every observed read is
  library/init-time (LLVM, GLOG, TERM, ROCm registration),
  counts 1–4, none scaling with token count.
- **Static:** exactly 3 getenv sites in non-test sources,
  all session-constant in effect — `GUFO_KV_CACHE_TYPE`
  once per model load (provider_options.hpp:50),
  `GUFO_GRAPH_DECODE` once per Executor construction
  (graph_telemetry.hpp:54 ← executor.cpp:447), and the
  TEST-ONLY `GUFO_PLE_DISABLE_LAYERS` parse
  (ple_telemetry.hpp:67), whose per-layer call site
  (executor.cpp:1635) is already behind a process-static
  cache. No sysfs/proc reads, no per-token file opens, no
  Parse*/FindOption outside the load path, no config maps;
  `Model::config()` is a const-reference read of the
  resident struct (engine.cpp:371).
- **Controls:** `GUFO_KV_CACHE_TYPE=BOGUS_VALUE` rejected
  loudly by name (`unknown KV cache type 'BOGUS_VALUE';
  use f16 or q8_0`); `GUFO_GRAPH_DECODE=1` run completes
  end-to-end (load 5.37 s, correct completion).

## Gate reading

The roadmap gate — "audit filed; any found re-read is
fixed with a before/after dispatch-time measurement" —
is met by the filed audit: no re-read was found, so the
conditional fix clause does not trigger. Fidelity: no
numerics touched; no code changed at all.

## Battery

None run by the finisher, and none owed: the tree is
byte-identical to F16-058's banked build (worktree clean
at a8562790), whose battery stands — CPU 18/18, GPU
36/36, model-backed 35/36 (sole failure gemma4.artifact,
documented pre-existing). Failure set unchanged by
construction.

## Standing conditions

Resident supervisor pid 3666125 alive before (dyn_state.txt,
19:51 EST), during, and after (finisher check 20:44 EST),
never touched. GPU flock free at finisher check;
MemAvailable ~115 GiB (121,104,052 kB); machine up 18 days.
No execution-risk flag fired during the finisher's work.
