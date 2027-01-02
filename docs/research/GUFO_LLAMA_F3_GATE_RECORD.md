# Gufo llama family F3 -- admission gate record (banked from the Gufo campaign, 2026-11-30)

Source of truth: Gufo fork branch `yrsa/llama-family-f3` @ 5fddba1d
(`docs/internal/models/smollm2/F3_RECORD.md` in that tree carries
the full record; this file banks the verdicts + the one finding
Aesir's own record needs to absorb).

## Verdicts (SmolLM2-1.7B-Instruct-heretic i1, both pinned files)

- **IQ2_M: PROVEN faithful in Gufo** -- teacher-forcing vs the
  llama.cpp CPU-oracle (raw prompts, oracle backend: llama.cpp
  dd6b945 on the Z13): band (rank <=2, sub-logit gap) 33/33 =
  100% over two prompts (P1 factual 20 steps: rank-0 18/20, mean
  gap 0.022; P3 structured 13 steps: rank-0 13/13, token-exact
  incl. EOS, output exactly `{"city": "Paris", "country":
  "France"}`). Matches Aesir's class for the rung (S-037 pattern).
- **IQ1_S: COHERENCE-FAITHFUL (T3 class)** -- token-exact not
  demanded (D-01 stands). Reference generation on the file opens
  " often described as the while; ..." (T3's byte-filed sample
  opens identically); Gufo's generation is sentence-shaped,
  degraded, clean EOS stop -- same behaviour class.
- Q5_K embedding (both files): end-to-end decode proof vs the CPU
  oracle on real rows, element-exact (rule L-5 second half closed
  for this family).
- Speculative: NOT APPLICABLE -- no MTP/draft tensors in either
  file's 218-tensor census. HTTP gate leg: TODO in Gufo (no serve
  path until the smollm tokenizer parity corpus lands).
- Gufo surface admitted: CPU decode routes + dense CPU forward.
  GPU (HIP) routes NOT yet admitted in Gufo (family-owned
  hip_common still to build; qwen's is behind the isolation
  boundary). CPU baseline: IQ2_M pp 0.166 / tg 0.167 tok/s
  (scalar pockets named in the Gufo BASELINE record).

## Finding Aesir should absorb: RoPE pairing is a file-layout fact

Gufo's first gate run applied split-half (NeoX) pairing -- the
pairing Aesir's record (dossier 01) names for llama -- and FAILED
the band (75% / 53.8%; step-0 runner-up tokens entirely wrong).
The bisect (step-0 top-5 vs oracle, three variants) proved the
GGUF Q/K layout Gufo consumes takes INTERLEAVED pairing:
interleaved reproduced the oracle's runner-ups to ~0.01 nats
(933 @ -2.438 vs oracle -2.449; 637, 24770 in place), and the
re-grade passed 33/33. Aesir's NeoX statement describes Aesir's
engine-side convention (its loader's weight handling); it does
not transfer as a tensor-layout claim to another consumer of the
same GGUF. Filed as a comparator/layout-artifact lesson beside
D-02/D-05: pairing must be proven against the oracle's
distribution per consumer, never inherited from a dossier
sentence.
