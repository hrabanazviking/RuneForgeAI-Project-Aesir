# Gufo Speed Campaign — Wave 2 evidence for Project Aesir's docs

Prepared 2026-11-30 for banking into Aesir's docs tree beside the
Aesir × Gufo cross-audit, on the same branch as the Wave 1 evidence
(`docs/research/GUFO_SPEED_WAVE1_2026-11-30.md`). Aesir's build
state is unchanged by everything below (127/216, read-only
throughout; this banking is docs/research only).

## The headline: the artifact gate was the whole gate

Wave 1 closed with MTP — the largest known decode lever — parked
purely on possessing a drafter artifact, the same shape of gate
Aesir's IQ1_S/IQ1_M tranche sits behind (noted in the Wave 1
evidence). The Jarl's word (2026-11-30 ~07:16 EST) authorized the
fetch, and the lever paid at first measurement, with **zero code
changed**: the engine's MTP path already existed end to end; only
the drafter was missing. Lesson in both directions: when a
capability is gated on an artifact, name the artifact, pin it, and
let one decision unblock it — do not engineer around the absence.

Drafter pin (recorded before first use): `unsloth/gemma-4-26B-A4B-it-GGUF`
@ `c099eb48e663fd284577b04978a94ffccb261841`, file
`mtp-gemma-4-26B-A4B-it.gguf` (Q8_0 `gemma4-assistant`),
461,766,816 B, sha256
`6326fb9f5e487aa8dcdd313a091e3c67724cb2a666ec3b7d2895b5b26d93ed1b`,
verified on disk. The target is a heretic fine-tune of the base;
the extension's model README rules that fine-tunes draft with the
base model's drafter, at an acceptance depending on how far they
moved — measured below at 52–77% on real prompts, inside the
family of the card's 0.73 on the unmodified base.

## Measured evidence (purpleraider, gfx1151, Gemma-4-26B-A4B heretic Q8_0)

Warm, greedy, same-chain before/after; campaign build (core
4938016 + extension), side instances only; raw logs
`~/gufo-speed-bench/w2-*.log`.

- Bench tg128 @ d0: AR 42.35 → lookup 62.16 → **MTP 94.67 tok/s
  (2.24× AR)**. pp2048 unchanged in all modes (2960–2974).
  Draft-token cap is not the controlling knob (cap 3/7/15 →
  95.55/94.67/95.26); the calibrated draft policy is. Verbose
  counters: 35 cycles, MTP drafted 108 / accepted 91 (84%),
  prompt lookup composed in-cycle 50/50.
- Prompt rows, 256 tok — the honest workload spread: structured
  JSON 41.65 → **88.87 (2.13×)**; Python code 41.70 → **103.28
  (2.48×)**; free prose 41.82 → **56.77 (1.36×)**. Acceptance:
  JSON 68.0%, code 77.4%, prose 52.5%. Speculation pays in
  proportion to how predictable the text is; prose is the floor,
  and the floor is still +36%.
- A depth number recorded WITH its artifact warning: tg128 @
  d8192 read 184.70 vs AR 40.26 — but the bench prefix at depth
  is a deterministic repeated sequence the generation continues
  verbatim (10 cycles for 128 tokens, drafted 117/117, lookup
  99/99). A rate without its counters would have been a false
  claim; the counters are the verdict class (comparator
  artifact, per Aesir's court discipline).
- Fidelity: greedy output **byte-identical** across AR / lookup /
  MTP on all three prompts (md5-matched); `ctest -R gemma4`
  22/22. Speculative verification is exact — the speed is free.

## What Aesir's knowledge bought Gufo (wave 2)

- The comparator discipline again: same-chain pairs, counters
  beside every rate, and the d8192 artifact caught BY the counters
  rather than shipped as a headline.
- Wave 1's physics (decode is bandwidth-saturated; speculation is
  the only vast lever) predicted this wave's result shape exactly:
  multiple verified tokens per weight-read is the only road past
  the LPDDR5X ceiling on this machine class.

## Remaining roads (standing program)

Serve-path wiring of the speculative modes (extension API 0.3.x
port + core TextSpeculativeBackend) — until it lands, the resident
still decodes pure AR and MTP lives in side instances. Per-model
baselines for newly admitted types (dense Qwen3 next). Decode-width
KV-12 remains the re-open path for the q8 KV regression.

Full records: extension repo docs/models/gemma-4-26b-a4b/
BENCHMARKS.md (fork yrsa/gufo-speedups @ 5845341); workspace
~/workspace/your_files/gufo-speedups/.
