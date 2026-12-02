# F16-030_RECORD.md — PLE silent-skip audit

**Slice:** F16-030 (Phase 1). **Date:** 2026-12-02. **Machine:** purpleraider (homelink-775910).
**Branch:** `yrsa/f16-030-ple-audit` from `bd6a8245b2a45572bbe15e2d9687d584faf38120` (F16-027, ls-remote verified by coordinator).
**Worktree:** `~/src/gufo-f16-ext-audit` on purpleraider. **Logs:** `~/src/gufo-f16-bench/ext-audit/`.
**Resident:** supervisor pid 3666125 verified alive before work; never touched.
**Rung:** E4B F16 at `/mnt/vault/finetune-master/gguf-ladder/gemma4-e4b-heretic-housetuned.F16.gguf`, L=42 layers.

## Purpose
Prove no PLE path can silently no-op, degrade, or fall back without a loud error. Audit every PLE branch/fallback (config admission, binding, gather, projection, injection, executor, prefill+decode), add telemetry counters (injections per layer per token), and gate: (a) disabling injection per layer fails loudly; (b) live serve shows exactly L=42 injections per token.

Status: IN PROGRESS — audit started.

## 1. Audit table (every PLE branch/fallback, from disk at bd6a8245)

| # | Site | Branch / fallback | Behaviour | Verdict |
|---|------|-------------------|-----------|---------|
| 1 | config.cpp ValidatePerLayerInputs | PLE width set, no PLE tensors, real file (tensor count != 0) | r.Fail named | LOUD |
| 2 | config.cpp ValidatePerLayerInputs | PLE width set, header-only image (0 tensors) | defers presence to binding; binding Get() Fails missing tensor (weights.cpp) | LOUD at load (by design) |
| 3 | config.cpp ValidatePerLayerInputs | any of 3 global PLE tensors missing / wrong shape | r.Fail with actual + expected shapes | LOUD |
| 4 | config.cpp ReadCommon | PLE tensors present but width 0/missing | r.Fail named | LOUD |
| 5 | config.cpp ReadDraft | draft config carries PLE width | r.Fail "drafts do not carry per-layer embeddings" | LOUD |
| 6 | weights.cpp Binder::Get (all PLE tensors, required=true) | missing / wrong shape / wrong type | Fail("missing tensor …" / shape msg); load aborts | LOUD |
| 7 | weights.cpp binding proof (F16-018) | any expected PLE tensor unbound after bind | Fail "PLE binding incomplete: tensor … (N of M)" | LOUD |
| 8 | weights.cpp Scalar (layer_output_scale) | present but malformed/non-finite | Fail; absent → scale 1.0 + has_output_scale=false, counted in PleBindReport (x/42 visible) | OBSERVABLE |
| 9 | ple_gather.hpp CPU GatherPerLayerTokenEmbeddings | unbound table / token OOV / wrong span / no dequant path | returns false → reference.cpp throws invalid_argument | LOUD |
| 10 | ple_proj.hpp CPU ProjectPerLayerInputs | pure op, no internal dims validation | only called under HasPerLayerEmbeddings() with config-validated dims; ple_raw always exists (no-token fallback explicitly not implemented, spec §9.2) | GUARDED by caller |
| 11 | reference.cpp Forward steps 0+1 | gather failure | throws; ple_in built once per forward before block loop | LOUD |
| 12 | reference.cpp block loop injection | has_ple false (non-PLE model) | no injection — correct, model carries no PLE | N/A |
| 13 | reference.cpp shared-KV tail | shared blocks read source KV, inject PLE like every block (injection is outside KV logic) | per F16-022 gate cos ≥ 0.9999998 on shared layers | CORRECT |
| 14 | hip/device_model.cpp | PLE globals/layers uploaded only under HasPLE; empty copies stay empty | empties caught by executor ctor (#16) | LOUD downstream |
| 15 | hip/device_model.cpp half_prefill admission | PLE projections join the binary16 admission loop | half_prefill cannot claim a path it cannot serve (F16-023) | CORRECT |
| 16 | hip/executor.cpp ctor | PLE table/proj missing or non-F16 resident; any layer missing PLE tensors | throws invalid_argument by name (F16-023) | LOUD |
| 17 | hip/ple_gather PleGatherPerLayerEmbeddings | null/0 rows/non-F16 type | returns false without launching → executor throws "unsupported per-layer table format" | LOUD |
| 18 | hip/ple_proj PleProjectPerLayerInputs | ple_dim != 256, rows 0 or > kMaxHalfGemvRows, hidden 0 | returns false → executor throws "projection rejected its shape" (shape restriction: E4B/E2B both P=256) | LOUD |
| 19 | hip/executor.cpp Forward proj | Batched proj declines → chunked sequential loop (F16-024) | same computation, batch-invariant; chunked failure throws. Was unobservable — NOW counted (batched vs chunked counters, §2) | FALLBACK, now OBSERVABLE |
| 20 | hip/ple_inject PleGateActivate | null/rows 0/ple_dim 0 or >1024/layer OOB | returns false → executor throws "gate-activate rejected" | LOUD |
| 21 | hip/executor.cpp block loop | MoE + PLE | throws invalid_argument by name (no admitted model pairs them) | LOUD |
| 22 | hip/executor.cpp block loop | dense + PLE | split finish: norm+residual (scale 1) → inp_gate → PleGateActivate → proj → finish (post_norm, real scale) — exactly once per layer | CORRECT (F16-022/023 gates) |
| 23 | hip/executor Forward overloads | single-segment Forward delegates to segment Forward; DraftChain runs the draft model only (drafts reject PLE, #5); speculation verifies through the same target Forward | no alternate target path bypasses injection | CORRECT |
| 24 | continuation (F16-026) | PLE state never enters KV/snapshot; ple_in recomputed from token ids every Forward | restore test byte-identical | CORRECT |
| 25 | hip/ggml/prefill_embed (F16-023 find) | F16 token_embd previously decoded as zeros (QuantBlockQK(kF16)==0) | fixed in F16-023 with explicit kF16 case; present at this base | FIXED prior slice |

**Audit verdict: 25 rows — 0 silent no-ops found in PLE paths.** The one unobservable fallback (#19) and the scale-default row (#8) become counter-observable in this slice. No new silent-skip bug; nothing to fix under Law 5 in the PLE path itself.

## 2. Telemetry + disable switch (this slice)
- New `ple_telemetry.hpp`: PleTelemetry counters (forwards, token_rows, gathers, projections_batched, projections_chunked, injections_per_layer[]) + the test-only sabotage switch `GUFO_PLE_DISABLE_LAYERS` (comma-separated layer indices; parsed once). A disabled layer's injection is skipped AND not counted — the suite assertion on counters then fails loudly, which is gate (a).
- Wired into reference.cpp (CPU) and hip/executor.cpp (device) at gather/proj/injection sites; surfaced via Reference::PleTelemetry() / Executor::ple_telemetry(), engine Session::Statistics() SpeculativeStats ple_* fields, and a `[PLE]:` line in drivers.cpp next to `[Speculative]:`.

## 3. Gate (a) — disabling injection fails loudly: PASS
- CPU battery: `ctest -L gemma4` **100% passed, 0 failed out of 17** (1 skipped, gemma4.artifact) — battery grew 16 → 17 with `gemma4.ple_audit` (`ctest_cpu.log`).
- `gemma4_ple_audit_test` normal run: **PASS** (exit 0) — counters: forwards=2, token_rows=3, gathers=3, projections_cpu=2, injections_per_layer={3,3}, Balanced (`audit_normal.log`).
- Same binary with `GUFO_PLE_DISABLE_LAYERS=1`: **FAIL** (exit 1) — `FAIL: PLE layer 1 must inject exactly once per token row (silent-skip audit)` (`audit_disabled.log`). The sabotage is caught by the counter assertion, exactly as the gate demands; the banked form is the asserting test.

## 4. Gate (b) — exactly L=42 injections per token on a live serve: PASS
- Session-API side instance (`audit_probe`, same Model+Session stack `gufo serve` drives; flock, MemAvailable ~120 GB): `LOAD_OK layers=42`, prefill of the F16-022 fixed 8 ids + 16 greedy decode steps → `PLE token_rows=23 gathers=23 injections=966 layers=42 proj_batched=16 proj_chunked=0` → **PLE_PER_TOKEN=42 BALANCED**, probe exit 0 (`audit_probe.log`). (23 rows = 8 prefill + 15 decode forwards; the first decode token rides the prefill's last-row logits — 16 forwards total, all on the batched projection road.)
- HTTP side serve (this build, port 18730, plain process): `/v1/models` 200; chat completion (model `Hf`, greedy) returned a coherent reply ("…Hello there!"), client exit 0 (`serve_client.log`, `serve_reply.json`); serve killed after; port free; resident pid 3666125 alive throughout.
- Device-path sabotage check: probe with `GUFO_PLE_DISABLE_LAYERS=5` — see §5.

## 5. Battery
- CPU `ctest -L gemma4`: **100% passed, 0 failed out of 17** (1 skipped) — §3.
- GPU `ctest -L gemma4` (under flock): **100% tests passed, 0 failed out of 33** (`ctest_gpu.log`). Failure set unchanged (zero growth).
- Rung sha256 prefix re-verified after all runs: `b1945ca2bf4b1855…` — untouched.
- Device sabotage: probe with `GUFO_PLE_DISABLE_LAYERS=5` → `injections=943` (= 966 − 23, layer 5's share missing) → **PLE_UNBALANCED, probe exit 1** (`audit_probe_disabled.log`). The disable switch is caught on the device path as well as the CPU suite.

## 6. Verdict
**GATE PASS.** 25-row audit: no silent PLE no-op exists at bd6a8245; every branch fails loudly or is now counter-observable. Telemetry counters (gathers / batched-vs-chunked projections / per-layer injections) are wired through Reference, Executor, Session::Statistics and the drivers' `[PLE]:` line, asserted by `gemma4.ple_audit`. Both gate legs proven in both configurations (enabled: balanced at exactly L per token; disabled: loud failure, CPU suite + device probe).

## 7. Banking + resident
- Commit `30f782bffdffb591fe87265f6e5d4f8c4c9b042b` on `yrsa/f16-030-ple-audit` (11 files: ple_telemetry.hpp + tests/ple_audit_test.cpp new; reference, hip/executor, engine, drivers, extension.cmake/json wired); pushed with explicit refspec to `fork`; `git ls-remote` verified at that commit.
- Resident supervisor pid 3666125 verified alive with unchanged cmdline before, during and after; never touched. Side port 18730 free at end; no stray processes. Logs: `~/src/gufo-f16-bench/ext-audit/` on purpleraider.
