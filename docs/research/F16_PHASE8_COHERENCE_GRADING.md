# Long-horizon coherence grading — F16-141 (Phase 8)

Filed 2026-12-08. Build: Ugla main a3bf17b354645699d91d5b5214f3ad2f7d82c707
(binary ~/src/gufo-f16-coherence141/build-gpu/gufo, configure+build rc=0).
Instrument: tools/bench/coherence_scorer.py — the F16-011 probe scorer v2
(A-127 class: period-based loop_coverage, lexical_ratio, whitespace_ratio,
filed thresholds unchanged), extended with CLI-framing stripping and
per-verdict localization (first repeated word-4gram; suffix-loop period
and start word). No threshold was loosened.

Method: every fixture in the F16-140 oracle registry set (18 files) run
once, greedy (t=0, top-k 0, seed 42), raw prompt identical to F16-011
("The old lighthouse keeper climbed the stairs each evening and"),
-n 2048 requested, fresh process per fixture, under the GPU flock.
Evidence: ~/src/gufo-f16-bench/coherence141/ (driver141.sh, driver.log,
raw/, logs/, scores.jsonl = probe-v2 scoring, scores_clean.jsonl =
this scorer). Classes below are from scores_clean.jsonl.

## Filed classes (18/18 fixtures)

CLEAN (8) — all with the EOS caveat where the horizon was not reached:
- E4B F16: CLEAN, 242 words, d4 1.000, lexical 1.000. Coherent complete
  story with closing moral; EOS before 2048 tokens (horizon not reached).
- E4B Q8_0: CLEAN, 314 words, d4 1.000, lexical 1.000. EOS-short.
- E4B Q4_K_M: CLEAN, 197 words, d4 1.000, lexical 1.000. EOS-short.
- E4B Q5_K_M: CLEAN, 403 words, d4 1.000, lexical 1.000. EOS-short.
- E4B Q6_K: CLEAN, 218 words, d4 1.000, lexical 1.000. EOS-short.
  The whole E4B ladder is coherent at this horizon on the F16 tree —
  the Phase-1 PLE work holds at long horizon; no rung degenerates.
- Zen IQ3_XXS control: CLEAN, 35 words, d4 0.875, lexical 1.000,
  EOS at the same short length as F16-011 (144 tok there). CJK 0.257
  (the F16-011 grammar-analysis drift), filed not hidden.
- Zen IQ2_S file: CLEAN, 102 words, d4 0.899, lexical 1.000, EOS-short
  (matches F16-011 CLEAN at 142 tok).
- SmolLM2 IQ1_S: CLEAN, 56 words, d4 0.774, lexical 1.000, EOS-short.

DEGENERATED (7) — each with localization:
- Gemma 26B-A4B Q8_0: DEGENERATED from word 1. loop_coverage 0.9995,
  period 1, loop_start_word 1, d4 0.0005, late_repeat 1.000. The entire
  2048-token output is the single word "is" repeated — trajectory
  divergence at the FIRST generated word, not a late decay. Filed as
  the headline NOT-CLEAN of this slice (the IQ1_S precedent: filed,
  not hidden). Cross-reference: the same fixture family carries the
  F16-139 q8_0-KV decode defect; whether this raw-prompt collapse
  shares that root is NOT established here — named as an open
  question, not a claim.
- Zen IQ1_S: DEGENERATED. d4 0.0186, late_repeat 0.998, lexical 1.000.
  First repeated 4gram at words [7, 9]; tail collapses into the
  two-word "the same!?" loop (as F16-011 at 512). Repetition-class,
  lexically perfect — invisible to per-op bounds.
- Zen IQ2_XS: DEGENERATED. loop_coverage 0.8746, period 16,
  loop_start_word 228, d4 0.0127, late_repeat 1.000. Coherent opening
  decays at word 228 into the 16-word narrative cycle of F16-011.
- Zen IQ2_M file: DEGENERATED. loop_coverage 0.9839, period 20,
  loop_start_word 30, d4 0.0161. One 20-word sentence cycle from
  word 30 to the end (F16-011: 0.936 at 512 — worse at 2048).
- Zen F32 (GPU): DEGENERATED. d4 0.0777, late_repeat 0.960,
  garbage 0.0189, latin_words 0. Punctuation/whitespace collapse
  from word ~5 (first repeated 4gram [5, 6]) — the F16-011 oracle
  finding reproduces at long horizon on GPU: this file is a tensor
  parity reference, not a generation reference.
- Ministral-3-3B Q4_K_M: DEGENERATED. loop_coverage 0.9685,
  period 11, loop_start_word 55, d4 0.031, late_repeat 1.000.
  Fluent opening, then from word 55 an 11-word biographical cycle
  ("He had been married for thirty years. He had two children.")
  repeated to the 2048-token cap. (Probe-v2 scoring of the same raw
  file filed loop 0.0 because its framing lines were included; the
  cleaned rescore localizes the loop — verdict unchanged.)
- SmolLM2 IQ2_M: DEGENERATED. d4 0.071, late_repeat 0.762,
  lexical 1.000. First repeated 4gram at words [55, 84]; tail is a
  "Goodnight, wind / Goodnight, old keeper" dialogue cycle to the cap.

LOAD_FAIL (3) — no generation produced; filed as their own class,
NOT as coherence verdicts (the probe scorer prints DEGENERATED for
an empty file; that is a scorer artifact, corrected here):
- E4B ultra-uncensored Q8_0: load refused — "gemma4
  attention.shared_kv_layers=18 disagrees with the attn_k tensors
  at layer 24" (logs/e4b_ultra_q8_0.log). A config/binding rejection
  of this file's shared-KV layout; named, not graded.
- stories260K F16: load refused — "unsupported model architecture
  for prompt" (the F16-003/F16-011 finding, unchanged).
- synth512 F32: load refused — tokenizer.ggml.model 'llama'
  unsupported (gpt2 only); the F16-003 fixture defect, unchanged.

## Verdict

Gate: every fixture has a filed class — PASS (18/18: 8 CLEAN,
7 DEGENERATED, 3 LOAD_FAIL). NOT-CLEAN verdicts carry their
localization above. The F16 (PLE) ladder — this campaign's subject —
is CLEAN on all five rungs at the long horizon. The degenerations
are the known quant-era repetition class (Zen/SmolLM2/Ministral,
reproducing F16-011 at 4x the horizon), the F32 oracle's known
collapse, and one new headline: the 26B Q8_0 single-word collapse
from word 1, filed for follow-up.
