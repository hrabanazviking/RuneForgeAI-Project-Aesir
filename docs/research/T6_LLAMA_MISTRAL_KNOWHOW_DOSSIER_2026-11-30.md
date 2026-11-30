# T6 — Llama/Mistral Know-How Dossier: Aesir-Side Record (2026-11-30)

**What was done.** Under the Aesir⇄Gufo forward-work campaign (roadmap
item T6), Aesir's CPU-proven architecture record was distilled into the
design dossier a future Llama- or Mistral-family Gufo extension crew
starts from. This file is the Aesir-side summary record; the dossier
itself lives in the Gufo fork, not here. Aesir code and `main` are
untouched — this record is docs-only, on branch
`yrsa/t6-dossier-2026-11-30`.

**Where the dossier lives.** Fork `hrabanazviking/gufo-RuneForgeAI-
Hacks-and-Experiments`, branch `yrsa/t6-llama-mistral-dossier`
(off `yrsa/our-gufo` @ 5438fa98), folder
`research/llama-mistral-knowhow/` — a sibling of the cross-audit folder
`research/aesir-gufo-cross-audit/`:

- `README.md` — pack index, proof discipline, headline rules.
- `01-llama-architecture-record.md` — llama record (below).
- `02-mistral-record.md` — mistral3 first landing + YaRN risk.
- `03-transferable-lessons-qwen3-gemma4.md` — qwen3/gemma4 lessons.
- `04-gufo-family-build-plan.md` — the Gufo-law build plan.

**What it covers (headline).**

- **Llama:** the Stheno Q3_K_M crown (full ladder PROVEN, tf rank ≤2 =
  195/200 every rung, S-037) and the SmolLM2/Oprius ladders; the S-011
  spill token-identity proof (gpu_layers=31/32 token-identical to
  whole-GPU, generalised by J-021) stated as a residency design rule;
  llama GGUF anatomy (tensor naming, NeoX RoPE, per-file templates —
  Stheno's two-space template detail included); quant mixes in the
  wild (270/271 files mixed-type; IQ2_M recipe anatomy; the i1 files
  already pinned on the Z13 — SmolLM2 IQ1_S/IQ2_M, Oprius IQ1_S, with
  sha256s); and every llama pitfall as a numbered design rule — the
  IQ-embedding `<unk>` trap (fail-closed embedding dispatch), the
  stack-escaped IQ codebook, the template-rendered-oracle trap, the
  scalar-decode pocket (S-030), the Q8_0-at-scale refutation (S-150),
  file degeneracy, and OPEN item D-03.
- **Mistral:** the Ministral-3 first landing (all rungs CORRECT, Q2_K
  notably robust, tokenizer parity exact at 174 tokens, `[INST]`
  template from the file, Q5_K embedding in its IQ files); YaRN
  factor-16 handling as a metadata-driven design rule; and the
  **unexercised YaRN-at-length road S-104 flagged OPEN** — the
  dossier's build plan adds a mandatory length leg to mistral3
  admission because of it.
- **Transferable lessons:** qwen3's NeoX-RoPE + no-BOS gates (S-025)
  and gemma4's shared-KV relational validation + array-valued
  metadata collapse (S-039) as general family-building rules, with
  the standing note that Gemma is not to be duplicated (the community
  gemma4 extension exists and is ahead).
- **Proof discipline:** PROVEN rows only; designed-only/unproven
  material (the build plan itself, S-104, D-03, D-04) is labelled as
  such in place, never upgraded. Every design rule carries its
  evidence pointer into the cross-audit inventory or the wave record.

**Build plan headline (dossier §04).** A `src/families/llama/` family
library + `src/models/llama/` extension mirroring `src/models/qwen/`
file-by-file (probe + factory, config/weights/forward surfaces,
family `hip_common` route table); mainstream K/Q8 routes need no new
quant math (Sub16 design + core CPU dequant carry over), the genuinely
new work is GQA attention, YaRN, and possibly tekken tokenizer
support. Five-part admission gate per model: census → matched-token
grading vs CPU oracle → QUALITY.md → HTTP pp2048/tg128 with reference
column → speculative==AR. Sized: S recon → M skeleton → M CPU-oracle
grading → L GPU routes (first llama model ≈6–10 crew-weeks total) →
S–M per further artifact → M–L Mistral delta. Candidate first
artifacts: SmolLM2-1.7B i1 (pinned on the Z13), a mainstream
Q4_K_M/Q8_0 llama GGUF (Stheno Q3_K_M named for its crown grades;
pin recorded at acquisition), a Ministral-3 GGUF (new admission;
length leg mandatory).
