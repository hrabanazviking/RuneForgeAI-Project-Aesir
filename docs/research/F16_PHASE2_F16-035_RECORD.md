# F16-035 RECORD — API surface diff (audit only)

## Method
1. Read the slice definition + Phase 2 header in
   GUFO_F16_SPEED_ROBUSTNESS_ROADMAP.md (lines ~430–455).
2. On purpleraider (device homelink-775910), located both surfaces
   from disk; diffed the SURFACE-defined API path sets
   (`include/gufo/ext/SURFACE` in each tree) file by file, then the
   changed headers at declaration level, then upstream's own change
   records (`include/gufo/ext/changes/**`), then the consumer trees
   (house extension vs upstream port) for forced-change evidence.
3. Resident contact: liveness check only — supervisor pid 3666125
   alive (python3, elapsed 1-22:35 at 2026-12-02 06:37 EST). Nothing
   resident-adjacent was built, reconfigured, or restarted.
4. Raw on-device evidence kept at `~/f16-035/` on purpleraider
   (audit1–7 logs, `files_diff.txt`, `surface_status.txt`,
   `old/`, `new/` header copies).

## Where each surface was found
- Resident/house API 0.2.14: `~/src/gufo-speed-core` @ `4ffd50d2`
  (`yrsa/gufo-speedups-core4938016`) — the resident core source;
  generated `build/gpu-test/src/ext/public-include/gufo/ext/detail/api_version.hpp`
  reads `kApiVersion = "0.2.14"`. Resident binary:
  `~/.local/lib/gufo-resident/gufo-wired-4938016` (ELF, 287 MB),
  supervisor `~/.local/lib/gufo-resident/gufo_supervisor.py`.
- Mainline API 0.3.56: `~/src/gufo-dev` @ `e4a8857b`
  (`yrsa/our-gufo`; main @ `38039464`) — `api-series.json` {0,3,0} +
  57 records in `changes/0.3/` ⇒ 0.3.56 per
  `cmake/GufoExtensionVersion.cmake`.
- House extension: `~/src/gemma4-gufo-extension` @ `4a42e3a`
  (`yrsa/gufo-speedups`), `extension.json` api_version `>= 0.2.14`.
- Upstream 0.3.x port: `~/src/gemma4-ext-item11` @ `4b11c6bf`
  (detached HEAD, ext release 0.2.0), `extension.json`
  api_version `>= 0.3.20`.

## Result
- API_DIFF.md banked in this folder: 61 SURFACE paths added,
  39 changed, 0 removed, 83 unchanged; 47 mechanical contract items,
  15 semantic deltas (S1–S15, F16-039's work list), 3 unresolved
  items (U1–U3) named rather than guessed.
- Headline: exactly one upstream-labeled BREAKING delta touches the
  house extension — S1, the required `TextSchedulingProfile`
  (port evidence: `gemma4-ext-item11/runner.cpp:283`; house runner
  sets none). Registration entry symbols and `extension.cpp` are
  byte-identical between house and port.
