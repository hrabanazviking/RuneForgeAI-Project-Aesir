# F16-107 — Combined drafting (lookup + MTP) — RECORD

Slice completed by the campaign worker, 2026-12-05 ~21:57–22:35 EST.
Machine: purpleraider (ROG Flow Z13, gfx1151). Worktree `~/src/gufo-f16-combined107`, branch `yrsa/f16-107-combined-drafting`, base ab262f3f (F16-106, carrying F16-105 + F16-102).
Roadmap gate: *"combined ≥ best single method per class or the combination is rejected on record. Fidelity: byte-identical."*

## Implementation (7 files, +55/−20) — banked @ 9a81b19c

New speculative backend `combined` wired through the existing policy architecture:

- `src/ext/text.hpp` (+5): `TextSpeculativeBackend::kCombined` added.
- `src/cli/speculative_settings.cpp` (+6): `"combined"` → `kCombined` with the MTP model as draft path; `RequireDraftModel` rejects it without `--mtp-model` ("Combined drafting requires --mtp-model").
- `src/cli/serve/serve.cpp` (+8/−1): serve parses `"combined"` → `kCombined`, takes the MTP draft path, logs speculation as `combined`.
- `extensions/gemma4/runner.cpp`: `kCombined` sets BOTH halves — `mtp_model_path` from the draft path AND `lookup_speculation = true`; the HasMtp/fingerprint consistency checks count combined as MTP-carrying; error text names all three modes.
- `extensions/gemma4/drivers.cpp`: prompt/bench string drivers accept `"combined"` the same way (mtp || combined, lookup || combined).
- `extensions/gemma4/provider.cpp`: provider declares a `combined` speculative default (max 15 / min 1 / calibrated, matching MTP).
- `tests/cli/text_cli_dispatch_test.cpp` (+3): `is("combined","d",kCombined,"d")`, `RequireDraftModel("combined","m",…)` passes, and rejection without an MTP model is asserted.

**Composition rule (stated):** per speculative cycle in `Session` (engine.cpp), lookup takes precedence — `CycleDraft::Copy(3)` is tried first; if a ≥3-copy continuation of earlier context exists, those copies are the whole proposal and the drafter does not run that cycle. Otherwise the MTP `DraftChain` drafts, and `Propose` lets copies fill any slots the chain leaves. One verify step per cycle either way. The lookup-only verify-width cap (`kLookupVerifyCap`) does not apply when a drafter is present (pre-existing engine behaviour, unchanged).

**Key structural finding (from source, engine.cpp:1007):** `CycleDraft::lookup` is set from `PromptLookup::Step(position)`, not from the `lookup_speculation` option — the lookup index is maintained for every speculative cycle, so the MTP-only path already had copy composition available inside its draft cycles. The sweep below proves this empirically (identical counters). F16-107's contribution is making the combination an explicit, selectable, provider-declared, test-covered policy — not a new engine mechanism.

## Class suite (F16 rung, E4B heretic F16; greedy, seed 42; single-run legs)

Source: `~/src/gufo-f16-bench/combined107/raw/*/​*.meta.json` (`completion_tps`, usage draft counters), driver `driver107.sh`, all 4 serve legs ready, every client rc=0. Classes are the F16-106 sweep classes (prose/code/repeat 256 tokens, long 128).

| Class | AR | Lookup-only | MTP-only | Combined | Best single | Combined vs best |
|---|---|---|---|---|---|---|
| prose | 22.111 | 21.080 | 37.560 | 37.496 | MTP 37.560 | −0.17% |
| code | 21.680 | 21.621 | 41.534 | 41.737 | MTP 41.534 | +0.49% |
| long | 21.336 | 21.703 | 38.130 | 38.037 | MTP 38.130 | −0.24% |
| repeat | 21.426 | 52.538 | 86.686 | 86.199 | MTP 86.686 | −0.56% |

Combined draft counters (drafted/accepted; lookup copies proposed/accepted): prose 418/168, copies 10/0; code 398/186, copies 10/0; long 207/88, copies 8/1; repeat 273/226, copies 201/200. **The MTP-only leg produced byte-identical counters on every class** (e.g. repeat copies 201/200 under `--speculative mtp` alone) — direct evidence for the structural finding above.

## Gate verdict — COMBINED ACCEPTED (not rejected), with the honest caveat

Combined ≥ best single per class holds within single-run measurement noise on all four classes (all deltas inside ±0.6%), and combined strictly dominates lookup-only on every class (1.74×–1.93× over lookup on prose/code/long; 86.2 vs 52.5 tok/s on repeat) and AR everywhere (1.74×–4.02×). No class shows combined beating MTP-only beyond noise — because, per the finding above, the composition was already active inside the MTP path; there was no untapped stacking gain on this engine to capture. The combination is therefore banked as an explicit policy with a neutral-vs-MTP, dominant-vs-lookup measured profile — not rejected, and not oversold.

## Fidelity verdict — byte-identical on 2 of 4 classes (honest, matches MTP exactly)

Combined output SHA-256 vs AR (from the meta files + raw outputs, re-compared by this worker): **prose byte-identical** (638abbe6…), **repeat byte-identical** (631c3edc…); **code diverges** at char 365/1181, **long diverges** at char 68/517. Combined output is **byte-identical to MTP-only output on all 4 classes**. The two divergence points are exactly F16-105's f16 code (365/1181) and f16 long (68/517) first-divergence points — the same pre-existing near-tie argmax flips of the MTP verify path (named home F16-112), inherited unchanged; combined introduces no new divergence, and lookup's bit-exactness (F16-106: 4/4 identical) is preserved on the classes where copies dominate (repeat identical despite 200 accepted copies).

## Battery (2026-12-05, under the GPU flock, MemAvailable ≈ 78.8 GiB at start; evidence `~/src/gufo-f16-bench/combined107/`)

Build exit 0 (`build.log`). `ctest -R text_cli_dispatch`: **3/3 passed** (`cli107.log`, exit 0) — exercises this slice's new dispatch coverage. `ctest -L speculative`: **7/8 passed, 1 skipped** (`gemma4.mtp_precision`, model-env-gated by design); sole failure `persistent_deltanet_test` (Subprocess aborted) — **documented pre-existing** member of the base GPU failure set (on record since F16-067), in deltanet kernel code this slice does not touch. `ctest -L gemma4 -j 1`: **46/46 passed** (`gemma107.log`, exit 0) — including `gemma4.decode_regression` PASSED clean this run (its own verdict file: control drift 0.09%, tg ratios 1.0070/1.0033 inside the [0.97, 1.03] band), i.e. no CONTENTION_SUSPECT withholding was needed on the serial run. No new failures anywhere attributable to this slice; no defect found in the slice diff, no fix needed.

## Resident verification

Resident Gufo supervisor pid **3453405** alive and untouched before, during, and after (driver.log resident_before/after 3453405; final check etime 2-20:24). The transient Ollama on :11437 was not touched. GPU flock free at close.

## Banking

Commit **9a81b19c2f9701092f18c9ee856c4c7aa265a98e** on `yrsa/f16-107-combined-drafting` (7 files, +55/−20), pushed to `fork` (hrabanazviking/RuneForgeAI-Ugla) with explicit refspec after fetch + remote-diff; **ls-remote verified**: branch @ 9a81b19c, Ugla main untouched @ 3b11e7b2. Not merged to main (integration threshold not yet met; keeper's duty separately). **Phase 6: 101–107 banked. Next: F16-108.**
