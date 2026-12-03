# F16-059 — CONFIG-CACHING AUDIT, serve path (gemma4 extension)

**Slice:** F16-059 (Phase 3). **Verdict: GATE PASS — the
per-dispatch config re-read disease is ABSENT on this path.**
No per-token / per-dispatch re-read of any session-constant
value was found, statically or dynamically. No fix was needed,
so no before/after dispatch-time measurement exists — the
gate's fix clause is conditional on a found re-read, and none
was found. Audit-only banking, zero code changes (the
F16-057 pattern); see F16-059_RECORD.md.

**Scope audited:** the gemma4 extension tree in worktree
~/src/gufo-f16-cfg59 on purpleraider (branch
`yrsa/f16-059-config-caching`, clean at the F16-058 base
a8562790) — serve/decode dispatch path: hip/executor.cpp,
engine.cpp, runner.cpp, drivers.cpp, provider_options.hpp,
graph_telemetry.hpp, ple_telemetry.hpp, config accessors,
draft-cost path. Evidence: ~/src/gufo-f16-bench/cfg59/ on
purpleraider (grep census + LD_PRELOAD interposer + control
legs, all landed 2026-12-02 19:49–19:52 EST by the original
crew; classification + banking completed by the keeper
finisher, verified from disk).

## Method

1. **Static census** — grep the whole non-test tree for
   `getenv` variants, sysfs/proc paths, file opens, `Parse*`
   call sites, `FindOption` call sites, map `.find/.at/[]`
   in serve files, `config()` accessor uses, HIP device
   queries, and tensor name lookups; then read the context
   of every getenv site and every hot-path call site
   (getenv_contexts.txt, executor_contexts.txt, and the
   grep_*.txt census files in the evidence dir).
2. **Dynamic census** — an LD_PRELOAD `getenv` interposer
   (getenv_count.c/.so) counting every getenv by name over
   two full runs of the F16-058-line binary
   (~/src/gufo-f16-bench/gqa58/build-gpu/gufo) on the E4B
   F16 rung, under the GPU flock: a bench run
   (`bench -p 128 -n 256`, tg256 21.67 t/s) and a prompt run
   (`prompt -n 64`, greedy). dyn_state.txt records bench=0,
   prompt=0, flock held, resident pid 3666125 verified.
3. **Control legs** — prove the audit surface is live: a
   bogus env value must be rejected loudly, and the one
   opt-in env flag must actually take effect.

## Static census — every getenv site (3 in non-test sources)

| Site | Variable | When it fires | Class |
|---|---|---|---|
| provider_options.hpp:50 (`ApplyProviderOptions`) | `GUFO_KV_CACHE_TYPE` | Once per model load — call sites drivers.cpp:113, drivers.cpp:460, runner.cpp:995, all on the load path | init / load-time |
| graph_telemetry.hpp:54 (`GraphDecodeRequested`) | `GUFO_GRAPH_DECODE` | Once per Executor construction — sole call site hip/executor.cpp:447, in the constructor | session-constant, read at construction |
| ple_telemetry.hpp:67 (`PleDisabledLayers`) | `GUFO_PLE_DISABLE_LAYERS` (TEST-ONLY sabotage switch, F16-030) | The call site `PleLayerDisabled(l, …)` IS reached per layer per forward (hip/executor.cpp:1635; reference.cpp:473), but the parse is behind a `static` cache keyed on the layer count: getenv runs only on the first call for a given layer count, never again in the process | per-layer call site, **already cached** — effective read is once per process |

That is the complete getenv surface: 3 sites in non-test
sources, 0 in hip/, 0 in engine/runner/provider/drivers/
extension/session files beyond the load-path site above
(grep_device_session.txt). 14 further getenv sites exist in
tests only — excluded surface, counted for completeness.

## Static census — everything else the roadmap named

- **Sysfs / proc reads:** none. The sysfs/proc section of
  grep_env_sysfs_files.txt is empty.
- **File opens in the dispatch path:** none. `ifstream`/
  `ofstream` hits are tools-only (draft_replay, llama_logits,
  llama_vision) plus cycle_trace.hpp's trace stream — no
  per-token file I/O in serve/decode sources.
- **Config parses (`Parse*` / `FindOption`):** all on the
  load path. ApplyProviderOptions' FindOption/Parse* calls
  (draft calibration, draft trace, prefill weights, KV cache
  type, image tokens) run from drivers.cpp/runner.cpp at
  model load; ParseDraftPolicy likewise (drivers.cpp:112/459,
  runner.cpp:994). No Parse* call site exists in executor or
  engine dispatch code.
- **`Model::config()`:** returns `weights_->config` by const
  reference (engine.cpp:371) — an in-memory struct read.
  Its many uses in executor.cpp/engine.cpp (per-forward
  `const Config& c = model_.config()`) bind a reference to
  the already-parsed struct; fields such as `KvDim(layer)`
  are integer arithmetic over resident arrays. No re-parse,
  no map, no I/O. This is the correct pattern, and it is
  already universal on this path.
- **Map lookups:** no `unordered_map` members in the
  executor/engine headers; the only `.at()` hits in serve
  files index per-request image/logprob vectors
  (runner.cpp:136/843, drivers.cpp:197) — request data, not
  config.
- **Tensor name lookups (`FindTensor`):** weights.cpp only,
  at bind/load time (weights.cpp:97–262). None in dispatch.
- **HIP device queries:** `hipDeviceSynchronize` calls in
  hip/device_model.cpp are load/teardown-path
  synchronisation, not per-dispatch property re-queries; no
  `hipGetDeviceProperties`/`hipGetDeviceCount` in the
  extension's dispatch sources (the two hits are a campaign
  spike tool, not shipped code).
- **`DraftCostsAt(context, experts)`** (engine.cpp:1013,
  per cycle): a pure arithmetic function of its two
  arguments (draft_policy.cpp:167) — no env, file, or map
  access. Per-cycle by design, and cheap by construction.

## Dynamic census — interposer results

getenv_counts_bench.txt and getenv_counts_prompt.txt are
byte-identical (sha256 f56ece1d85ad559c… for both, verified
on device). Across a full model load + tg256 bench and a
full load + 64-token prompt generation:

- **ZERO `GUFO_*` getenv calls of any kind** — no
  GUFO_KV_CACHE_TYPE, no GUFO_GRAPH_DECODE, no
  GUFO_PLE_DISABLE_LAYERS reads were observed during either
  run. (The runs did not set those variables; the point the
  interposer proves is that nothing in the run re-reads
  them per token — any per-token getenv of any name would
  have appeared with a count in the hundreds.)
- Everything observed is library/init-time, counts 1–4:
  LLVM (LLVM_OVERRIDE_PRODUCER 1, LLVM_IGNORED_ENV_VAR 2),
  GLOG/GOOGLE_* (~35 names, count 1 each), TERM 1, USER 1,
  ROCm registration (ROCPROFILER_REGISTER_* /
  ROCP_TOOL_*, counts 1–4), HIP/rocBLAS/OpenMP one-offs.
  No name's count scales with tokens generated (256 bench
  tokens and 64 prompt tokens produced identical tables).

## Control legs

- **Bogus value rejected loudly by name:**
  `GUFO_KV_CACHE_TYPE=BOGUS_VALUE` →
  `Error: GUFO_KV_CACHE_TYPE: unknown KV cache type
  'BOGUS_VALUE'; use f16 or q8_0` (ctrl_kv_bogus.log) — the
  load-time parse validates and names its source; there is
  no silent fallback to re-read or guess later.
- **Opt-in flag live:** `GUFO_GRAPH_DECODE=1` prompt run
  completed end-to-end on the crossed/F16-058-line binary
  (ctrl_graph1.log: model load 5.37 s, correct greedy
  completion) — the construction-time read in
  GraphDecodeRequested does take effect, once, where the
  census says it should.

## Verdict

The Aesir disease (12.81% of CPU decode cycles in
per-dispatch config re-reads) does **not** exist on the
gemma4 GPU serve/decode path: configuration is parsed once
at load into the resident `Config` struct and reached by
const reference thereafter; the only env reads are
load-time, construction-time, or already process-cached.
Nothing to cache that is not already cached; no code
change, no before/after. The one stylistic note worth
keeping: `PleLayerDisabled`'s call site sits in the
per-layer loop — any future edit to ple_telemetry.hpp must
preserve the static cache behind it, or this slice's
verdict stops holding.
