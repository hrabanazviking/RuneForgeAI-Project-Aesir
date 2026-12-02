# F16-040 — FEATURE PARITY: crossed extension vs the resident's line

**Gate: every feature row PASS or a named, filed gap. Fidelity:
speculative outputs byte-identical old vs new.**

Builds compared, side by side on purpleraider (2026-12-02,
evidence `~/src/gufo-f16-bench/ext-parity/` — `run_parity.sh`,
`run_parity2.sh`, `client.py`, `logs/manifest.log`,
`logs/manifest2.log`, `raw/`):

- OLD (resident's line): `~/src/gufo-f16-bench/first-light/build-gpu/gufo`
  — API 0.2.14, extension line of F16-027 @ bd6a8245 (the Phase 1
  consolidated house line, pre-crossing).
- NEW (crossed line): `~/src/gufo-f16-bench/ext-sem39/build-gpu/gufo`
  — API 0.3.56 (core ~/src/gufo-dev @ e4a8857b), extension
  `yrsa/f16-039-semantic-deltas` @ 487b3c98.
- Fixtures: control = the resident's own model class,
  `/mnt/vault/models/gguf/gemma-4-26B-A4B-it-heretic.Q8_0.gguf`;
  PLE rung = `/mnt/vault/finetune-master/gguf-ladder/gemma4-e4b-heretic-housetuned.F16.gguf`
  (sha256 b1945ca2…, per F16-028 pins). All GPU legs ran under the
  flock `~/src/.gufo-sr-gpu.lock`, one at a time; side instances
  on ports 18740/18741 only. Resident supervisor pid 3666125
  verified alive before and after every leg, never touched.

## The matrix

| # | Feature | Verdict | Evidence |
|---|---|---|---|
| 1 | MTP speculation | **PASS** | Both builds served the control fixture with `--speculative mtp --mtp-model /home/volmarr/models/gufo-speed/mtp-gemma-4-26B-A4B-it.gguf -d 4` (the resident's own drafter file, from the supervisor's live env). Draft traces: OLD 48 cycles, NEW 46 cycles (`raw/trace_old_mtp.jsonl`, `raw/trace_new_mtp.jsonl` — real verification cycles, `accepted`/`drafter_steps` fields populated). Outputs: MTP vs speculative-off **byte-identical within each build**, and MTP old-vs-new **byte-identical** (`CMP_OLD_MTP_VS_OFF IDENTICAL`, `CMP_NEW_MTP_VS_OFF IDENTICAL`, `CMP_MTP_OLD_VS_NEW IDENTICAL` in manifest2.log). Both builds also fail identically without a drafter: `Gemma 4 MTP requires --mtp-model and a positive draft limit`. |
| 2 | Prompt-lookup speculation | **FILED GAP** (see below) | OLD serve accepts `--speculative lookup` (HTTP 200 on /v1/models). NEW rejects it at startup, exit 2: `Error: speculative backend 'lookup' is not supported by the HTTP server` (`logs/serve_new_lookup.log`). Root cause is core-side: API 0.3.56 removed `TextSpeculativeBackend::kLookup`; the core serve driver maps only off/dflash2/dspark/mtp (F16-039 NEW+S14). No extension-side code can restore it. The in-process surface is unchanged: `include/gufo/ext/prompt_lookup.hpp` is byte-identical between the cores (API_DIFF.md §5), and lookup-inside-the-MTP-cycle was audited Present in F16-036. |
| 3 | Vision door (`/v1/chat/completions`) | **PASS** (behavioural parity; acceptance path not exercisable on either line — named limitation) | Identical request (red 16×16 PNG, data URI, `image_url` part) to both builds on BOTH fixtures: all four serves returned the byte-identical response `HTTP 400 {"error":{"message":"model does not support image input",…}}` (`raw/serve_*_vision.txt`, `raw/serve_ctrl_*_vision.txt`; `VISION-CTRL IDENTICAL`). The rejection is the core's media-budget gate (`accepts_images` false for these served sessions, gufo-dev `src/core/image.cpp:301`) — a property of the house fixtures/config, present identically on the OLD line, so the crossing loses nothing. The extension's `vision/` tree is byte-identical house-vs-port (F16-036). Exercising the acceptance path needs a vision-declaring fixture/config, which neither line produced in this slice; it belongs to the F16-041/042 dress rehearsal on the resident's exact serve configuration. |
| 4 | Continuation | **PASS** | Serve level: the same greedy request issued twice against one running instance returned byte-identical responses on BOTH builds (`repeat_identical True` ×2, manifest.log). Battery level (crossed build): `gemma4.continuation` Passed 10.58 s, `gemma4.ple_continuation` Passed 7.03 s, `gemma4.continuation_perturbed` Passed 10.54 s (`logs/ctest_continuation_new.log`; the other 7 regex-matched tests are other families' Not Run entries, not failures). The continuation adapter is byte-identical across the crossing: md5 `5f101dbeebd4db6951e817e227fcfcfa` for both `~/src/gemma4-gufo-extension/continuation_adapter.cpp` and the crossed tree's copy. |
| 5 | KV settings | **PASS** | `--kv-cache-type q8_0` accepted by both builds' serve (option present in both `--help` outputs, with the same `GUFO_KV_CACHE_TYPE` env). Q8_0-KV serve outputs **byte-identical old-vs-new** (`CMP_KVQ8 IDENTICAL`), and on this fixture also byte-identical to the F16-KV outputs (sha256 `7292df7d…` for old/new × f16/q8_0 serve prose). The q8_0 KV line the port lacked (F16-036) is present and working on the crossed house line. |

## Fidelity — the formal old-vs-new byte comparison (F16-039 remainder, settled)

Greedy (temperature 0, seed 42), `gufo prompt`, 96 tokens, prompt
"The old lighthouse keeper climbed the stairs each evening and":

- Control fixture (26B-A4B Q8_0): generated bodies **byte-identical**
  old vs new (sha256 `4a70af28…` both; `prompt_ctrl_*.body` in raw/).
- E4B F16 rung: generated bodies **byte-identical** old vs new
  (sha256 `23e1c0db…` both).
- The only differing bytes in the raw stdout are the driver's
  `[Model Load]: X s` timing banner on line 1 — a wall-clock
  banner, not generated output; recorded plainly, not hidden.
- Serve path: prose outputs byte-identical old-vs-new on both
  fixtures (`CMP_SERVE_OFF IDENTICAL`, `CMP_CTRL_SERVE_OFF IDENTICAL`),
  and speculative outputs byte-identical per row 1. **The fidelity
  rule is met.**

## Owed item 1 — the S5 position (from F16-039_RECORD.md)

**Position: the crossed line's continuation contract IS the
component-cache contract — adopted, exclusively.** Evidence:
(a) the crossed runner implements continuation only through the
component-cache hooks — `CreateComponentCacheResources` and
`CreateComponentCacheResourcesForSessions` in
`~/src/gufo-f16-ext-sem39/runner.cpp:210-228`, constructing the
`ContinuationAdapter` inside `hip::CreateHipComponentCacheResources`;
no second continuation mechanism exists in the tree;
(b) `continuation_adapter.cpp` is byte-identical across the
crossing (md5 above) — the adapter survived, its contract around
it became the component cache, exactly as API_DIFF.md S5 describes;
(c) the contract works end-to-end on the crossed build: the three
gemma4 continuation battery tests pass (row 4) and serve-level
repeats are byte-identical. There is no legacy continuation path
left to preserve; F16-041+ build on the component-cache contract.

## Owed item 2 — the S8 decision (model sources)

**Decision: FORMALLY IGNORE model sources for the house line.**
Grounds: (a) neither the house extension nor the upstream 0.3.x
port declares any — grep finds no `AddModelSource` / `model_source`
reference and no top-level `models` array in either tree's
extension sources or `extension.json` (verified this slice on
`~/src/gufo-f16-ext-sem39/` and `~/src/gemma4-ext-item11/`);
(b) nothing the resident depends on uses the category — the
resident and every house serve load local GGUF paths directly;
(c) adopting it would add install-time model resolution the house
does not need. The category stays available upstream; adopting it
later is additive and breaks nothing. Decision recorded here so
the crossing carries no silent S8 debt.

## Filed gap (the matrix's one non-PASS row)

**GAP-F16-040-1 — serve-side prompt-lookup speculation is absent
on the crossed line.** OLD: `--speculative lookup` serves.
NEW: startup rejection, exit 2, `speculative backend 'lookup' is
not supported by the HTTP server`. Cause: core API 0.3.56 removed
`TextSpeculativeBackend::kLookup` (F16-039 commit 303ccd0 decided
this core-side and made the rejection truthful). Restoration is a
Gufo core change, outside the extension repo and outside this
campaign's crossing scope; the resident runs MTP (row 1, PASS),
not lookup, so no resident-depended feature is lost. Re-open
criterion: a core slice restoring a lookup backend enum, or
Volmarr directing lookup's return.

## Verdict

**PARITY PROVEN with one filed gap.** Every feature the resident
depends on — MTP speculation, the vision door, continuation, KV
settings — behaves identically on the crossed build, with
byte-identical greedy and speculative outputs old vs new. The
single loss (serve-side lookup) is core-side, pre-decided in
F16-039, and not a resident dependency.
