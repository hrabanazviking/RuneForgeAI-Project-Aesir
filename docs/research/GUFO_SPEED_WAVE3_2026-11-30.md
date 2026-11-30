# Gufo Speed Campaign — Wave 3 evidence for Project Aesir's docs

Prepared 2026-11-30 for banking into Aesir's docs tree beside the
Aesir × Gufo cross-audit, on a fresh branch off origin in the Wave 2
pattern (`docs/research/GUFO_SPEED_WAVE3_2026-11-30.md`). Aesir's
build state is unchanged by everything below (127/216, read-only
throughout; this banking is docs/research only).

## The headline: the serve path, not the engine, was the missing wire

Wave 2 proved speculative decoding in the engine's drivers (bench +
prompt). Wave 3 wired it into Gufo's HTTP serve path and redeployed
the resident on purpleraider (ROG Flow Z13, gfx1151). The expected
work — an Extension API port (0.2.14 core to the fork's 0.3.56) —
proved unnecessary by inspection and by experiment: both cores'
`TextSpeculativeBackend` enums are identical, core 4938016's serve
already builds the full MTP speculative config, and the gemma4
runner already consumes it. The campaign binary served MTP over
HTTP at first test (114.7 vs 42.6 tok/s on one prompt). **Lesson:
test the serve path before porting to reach it — the port was the
presumed road, not the real one.**

What was actually missing, in order of discovery:

1. A `kLookup` backend value (core serve + extension runner +
   provider declaration) so prompt-lookup speculation — Wave 1's
   engine-proven mode — is expressible as serve configuration at
   all. Appended after `kMtp`; existing enum values unrenumbered.
2. Two runner gates keyed on `HasMtp()` alone, either of which
   silently disabled lookup-only serving: the `Descriptor()`'s
   `multi_token_decode` capability (the core scheduler never called
   `DecodeStep` in lookup mode) and `DecodeStep`'s own fallback to
   select-and-advance. Both now read
   `HasMtp() || lookup_speculation`. **Symptom worth remembering:
   draft_rounds=0 with byte-identical output — a speculation mode
   that fails silently looks exactly like a slow correct server.**
   Only the counters told the truth.

## Measured (side instances, resident untouched until the flip)

Fidelity gate, /v1/chat/completions, temperature 0, seed 42,
256 tokens, the three campaign prompts (JSON crew / lighthouse
prose / Fibonacci code): greedy output **byte-identical** with
speculation off vs lookup vs MTP (md5-equal per prompt, three
consecutive suites).

Serving decode (same calls): off 42.6 / 43.0 / 43.2 tok/s; lookup
50.5 on the JSON prompt (+19%, 45/45 copies accepted in 19 draft
rounds), neutral on prose and code — the same character Wave 1
measured in the drivers; MTP 91.0 / 58.7 / 104.5 (Wave 2 drivers:
88.9 / 56.8 / 103.3). The 2026-11-29 six-turn agent chain re-run
through the serve path in MTP mode: **14.03 s against its 26.25 s
autoregressive record (1.87×)**. The gemma4 ctest battery on the
wired build: 100% (15 passed, 7 skipped of 22). Vision through the
wired build: the campaign fixture's text read exactly and the
clipped button flagged — the mmproj pairing is unaffected by the
speculative wiring.

## Deployed

The resident now serves with speculation live, configured
explicitly (never silently on): supervisor env `GUFO_SPECULATIVE`
(off|lookup|mtp) + `GUFO_MTP_MODEL`, validated like
`GUFO_KV_CACHE_TYPE`, passed to the child as flags and reported on
`/api/version`. Deployed by systemd drop-in (40-speculative.conf)
pinning the wired build with MTP + the Wave 2 drafter; rollback is
the drop-in's removal plus the pre-wave supervisor, recorded in
the campaign ledger before the flip. Live proof through the
resident chain (:11435): text generation at 90.6 tok/s eval
(autoregressive record ~41), vision fixture read exactly with
draft counters flowing (451 proposed / 250 accepted in that call),
child cmdline carrying `--speculative mtp --mtp-model <drafter>`.

One pre-existing gap noted, not fixed in this wave: the
supervisor's Ollama-shaped /api/chat translation does not forward
`images` (no version of it ever has); vision's proven path through
the resident is the OpenAI-shaped /v1/chat/completions, as in the
2026-11-29 vision campaign.

## Banked heads

- Core (fork gufo-RuneForgeAI-Hacks-and-Experiments), branch
  `yrsa/gufo-speedups-core4938016` @ 4ffd50d2 — kLookup value +
  serve parse/log/help.
- Extension (fork gemma4-gufo-extension), branch
  `yrsa/gufo-speedups` @ 4a42e3a — runner acceptance, provider
  declaration, the two HasMtp-gate fixes.
- Supervisor (fork, tools/gufo-resident), branch
  `yrsa/gufo-w3-supervisor` @ e2bee3e3 — GUFO_SPECULATIVE wiring;
  the repo copy now matches the deployed supervisor.
- The fork-line (Extension API 0.3.56) mirror of kLookup awaits
  the separate API-port follow-on, as Phase 0 recorded for all
  gemma4 slices.
