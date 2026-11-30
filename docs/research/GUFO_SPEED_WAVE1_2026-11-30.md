# Gufo Speed Campaign — Wave 1 evidence for Project Aesir's docs

Prepared 2026-11-30 for banking into Aesir's docs tree beside the
Aesir × Gufo cross-audit. NOT banked by the speed campaign itself:
at preparation time ~/aesir-forge stood behind its remote (4) with
untracked residency dirs, and Aesir is PAUSED — its docs banking
follows its own line's hygiene. Yrsa: bank this file (or its content)
into Aesir's docs at the next Aesir touch. Aesir's build state is
unchanged by everything below (127/216, read-only throughout).

## What Aesir's knowledge bought Gufo (the two-way flow, wave 1)
- Aesir's banked lesson — *scalar decode is the cost; decode is the
  lever* — set the campaign's priorities and was confirmed on Gufo's
  Gemma4 path: decode is bandwidth-saturated, prefill is not where
  the resident workload hurts.
- Aesir's comparator discipline (raw prompts, oracle recorded, no
  template-rendered comparators) governed every fidelity gate.

## Measured evidence (purpleraider, gfx1151, Gemma-4-26B-A4B heretic Q8_0)
- Warm baseline: pp2048 2987 tok/s; tg128 42.4 (d0) / 40.25 (d8192) /
  37.72 (d32768). Cold-session first prefill reads ~2× slow — a
  methodology law for any future Aesir bench on this machine class:
  warm first, discard the run.
- AR decode moves ~5.5–6 GB/token ≈ 240 GB/s effective ≈ the
  LPDDR5X ceiling. Kernel tuning of an AR step on unified-memory
  APUs is bounded to single digits; speculation (multiple verified
  tokens per weight-read) is the only vast lever.
- **Lookup-only speculative decoding works and is exact**: prompt
  lookup proposals verified through the existing batched verify path
  need no draft model. Bench tg +47% (42.32 → 62.28), structured
  output +17%, prose/code ±0%, greedy output byte-identical on/off.
  Verify-width is the controlling knob: width 7 cost code −12%,
  width 3 kept every gain. (Banked: gemma4 extension fork
  yrsa/gufo-speedups @ 6e6f963.)
- HIP graph capture of a decode step: bounded at ~2–3% on this
  workload class (launch+drain slack inside a 23.6 ms token) — does
  not pay at 26B scale; re-open for small models or batched serving.
- q8_0 KV cache is a **regression** on this engine (−17% at d8192,
  −18% at d32768): scalar dequant-on-read + scale-plane gathers beat
  the bandwidth saving. Packed/vectorized code loads measured and
  falsified as the fix (33.38 → 33.00). The credible fix is a
  decode-width dequantize-once-into-LDS-tile attention path.
  Guidance: f16 KV is the fast setting at every depth here; q8 KV
  buys memory only.
- `--prefill-weights` decoded/compact modes are inert for Q8_0 at
  hidden 2816 by design (a lever that silently does nothing is
  worth recording in both projects).
- MTP remains the largest known lever (card: ~1.5–1.7× tg) and is
  gated purely on possessing a drafter artifact — the same shape of
  gate Aesir's IQ1_S tranche sits behind. One Jarl decision unlocks
  both styles of work.

Full records: extension repo docs/models/gemma-4-26b-a4b/
SPEED-CAMPAIGN-BASELINE.md + BENCHMARKS.md (fork yrsa/gufo-speedups
@ 67260bf); workspace ~/workspace/your_files/gufo-speedups/.
