# F16-036 — Port Branch Audit (PORT_AUDIT)

**Audit only — no code changed, resident untouched (liveness only).**
Date: 2026-12-02. Auditor: F16-036 crew worker, on purpleraider.

## Trees compared (verified from disk, `~/src/gemma4-gufo-extension`)

| Tree | Commit | Identity |
|---|---|---|
| Upstream port | `4b11c6bffbcd25d85ccc1c316cea22d5792859b6` | `chore(gemma4): release 0.2.0` (2026-11-17, Francesco Moca); `extension.json` version 0.2.0, `api_version >= 0.3.20`. Found on `origin/main` and all other `origin/*` branches (origin = github.com/franzmoca/gemma4-gufo-extension). |
| House running line | `4a42e3a3d530bdf6cc9830cea85ed9a5ac2a7914` | `yrsa/gufo-speedups` (checked-out HEAD); version 0.1.0, `api_version >= 0.2.14`. |
| House consolidated line | `e8e6696a8edfc89316300134c618f142036c1154` | `yrsa/f16-031-ple-battery` (fork remote, ls-verified in branch list). |

Merge-base of port and house: `a31ce42b`. Divergence since base:
port-only **9 commits**, house-only **89 commits** (to e8e6696a).
Port-only commits: API 0.3 build (088b5eb), v0.35.0 scheduling
profile (40c573f), cache-lease sizing (ac84232), prefill-chunk end
(f0a194f), tool-call number spelling (737b34b), ICU link (ea358d0),
release 0.2.0 + 2 docs commits.

## Feature-parity table

| # | House feature | Port verdict | Evidence (port ‖ house) | Behavioural note |
|---|---|---|---|---|
| 1 | MTP speculation wiring (GUFO_SPECULATIVE=mtp, Unsloth gemma4-assistant drafter) | **PRESENT** | port `drivers.cpp:96-106`, `provider.cpp:40`, `runner.cpp:92-95`, `extension.json` speculative `["mtp"]` + `--mtp-model` ‖ same lines in house | Resident's MTP path exists in the port unchanged in shape. |
| 2 | Prompt-lookup copies inside the MTP cycle | **PRESENT** | port `engine.cpp:940-1032` (`lookup_.Step/Find`), `prompt_lookup.hpp` ‖ house `engine.cpp:954-1046` | Lookup as a copy proposer alongside MTP drafts is in both. |
| 3 | Prompt-lookup as a standalone speculative backend (Wave 3, `--speculative lookup`) | **ABSENT** | port `extension.json` speculative lacks `"lookup"`; `drivers.cpp:97-98,407-408` reject any backend but mtp; no `kLookup`/`lookup_speculation` in port runner/provider ‖ house `runner.cpp:918-937`, `drivers.cpp:97-108`, `provider.cpp:46`, commits 6e6f963 + 4a42e3a | Port cannot run lookup-only speculation at all — CLI, HTTP runner and provider defaults all lack it. |
| 4 | KV cache format: `--kv-cache-type` / `GUFO_KV_CACHE_TYPE`, f16/q8_0 `KvCacheFormat` (KV-01..16 campaign) | **ABSENT** | port: no `kv_cache_format.hpp` file, no `--kv-cache-type` option, zero `KvCacheFormat` hits in engine/executor ‖ house `kv_cache_format.hpp`, `engine.hpp:81-82`, `hip/executor.cpp:208+`, `extension.json` `--kv-cache-type` | Port KV is f16-only; the whole q8_0 KV storage line is missing. |
| 5 | Packed q8 KV loads / dequant-on-load in WMMA attention (Wave 2 slice 3 verdict work, KV-12b/R2) | **ABSENT** | port `hip/attention_wmma.hip.cpp`: 0 q8 hits ‖ house: 94 q8 hits, `DequantQ8Packed` at `hip/attention_wmma.hip.cpp:101,190-196` | Follows from #4 — no q8 KV, no packed-load path. |
| 6 | Format-aware snapshot machinery (KV-13) | **ABSENT** | port: no `tests/kv13_machinery_test.cpp` / `kv13_movekey_test.cpp`, no format field to be aware of ‖ house: both tests present, commit 2b61bc2 | Generic snapshots exist (row 7); the q8-format-aware restore does not. |
| 7 | Continuation / snapshot hooks (generic) | **PRESENT** | `continuation_adapter.cpp/.hpp`, `continuation_hooks.hpp` byte-identical between port and house (empty diff); port `engine.hpp:372-374` `RestoreSnapshot`, `runner.cpp:11` component-cache include ‖ house `engine.hpp:388-390` | Same adapter code; only line offsets moved by the API port. |
| 8 | Prefix reuse / prefix-cache capture plumbing | **PRESENT-BUT-DIFFERENT** | both: `runner.cpp` `prefix_reuse=true` (port:274 ‖ house:263), `cache_prefix_tokens` (port:390 ‖ house:364), `PreparePrefixReuse` (port:465 ‖ house:439). Different: port sizes cache-transfer leases from serving slots, `runner.cpp:218` `CreateComponentCacheResourcesForSessions` (commit ac84232) | Prefix reuse semantics match; the cache-resource/lease sizing underneath is the port's own 0.3.x design, not the house's. |
| 9 | Vision door plumbing (extension side) | **PRESENT** | `vision/` tree byte-identical (empty diff port↔house); `--image-tokens` in both `extension.json`/`provider_options.hpp`; runner vision identity both | Extension-side vision is identical. The HTTP door itself (`/v1/chat/completions`) lives in Gufo core, outside this repo — see UNRESOLVED note. |
| 10 | Phase 1 PLE surface (config admission, weight binding, gather/proj/inject, layer_scalar, telemetry, quant rungs) | **ABSENT** | port `config.cpp:200-202`: `Fail("gemma4 per-layer embeddings are not supported")`; no `ple_*` files/tests/targets ‖ house e8e6696a: PLE config admission (e77dfe6), binding, gather/proj/inject, 12+ PLE test targets in `extension.json` | Port still hard-rejects every PLE model — the Phase 1 gate stays shut on the port. (House running line 4a42e3a rejects too, at the same config.cpp:200; PLE exists only on the consolidated line.) |
| 11 | HIP graph capture of decode (Wave 2 slice 2) | **UNRESOLVED** | Neither extension tree contains graph-capture code (0 `hipGraph` hits in both). House verdict (67260bf, BENCHMARKS.md) was "does not pay here" and names a HipGraphDecodeExecutor shim in Gufo **core** | No extension-side code to compare; core-side shim parity was outside this slice's repo scope and is not guessed. |

## Port additions the house line lacks

| Addition | Evidence | Note |
|---|---|---|
| Extension API 0.3.x target | `extension.json`: version 0.2.0, `api_version >= 0.3.20` (088b5eb, 40c573f) | The port's whole reason to exist; house is `>= 0.2.14`. |
| `TextSchedulingProfile` declaration | port `runner.cpp:282-283` (40c573f) | Required by API 0.3; house runner has none. |
| Cache-transfer leases sized from serving slots | port `runner.cpp:218` (ac84232) | See row 8 — interacts with any crossing of the house continuation/prefix code. |
| Prefill step ends at engine chunk | f0a194f, runner.cpp | Host regains control per chunk during long prefills; house runner lacks this fix. |
| Tool-call number-spelling preservation | 737b34b: `tool_syntax.cpp`, `text_contract.cpp` + tests (template/text/tool tests +23/+11/+10 lines vs house) | House line loses these fixes if it simply takes the port wholesale in reverse. |
| ICU link for chat template | ea358d0: `extension.cmake` +1 | Build fix, house lacks it. |

## Summary count

- **Present: 4** (rows 1, 2, 7, 9)
- **Present-but-different: 1** (row 8)
- **Absent: 5** (rows 3, 4, 5, 6, 10)
- **UNRESOLVED: 1** (row 11 — core-side graph shim, out of this repo)

**Biggest gaps:** (1) PLE — port hard-rejects PLE models, Phase 1
must be re-crossed; (2) the entire q8_0 KV line (format, packed
loads, format-aware snapshots) is missing; (3) lookup-only
speculation (Wave 3) is missing in CLI, provider and HTTP runner.
