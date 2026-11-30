# T3 IQ1_S coherence grading — method adoption + four-case classification

Slice T3 of the Aesir→Gufo transfer roadmap (04-transfer-roadmap.md),
executed 2026-11-30 on purpleraider against fork `yrsa/our-gufo`
@ f8d873f0. This record carries (1) the coherence-grading method
adopted into fork practice, (2) the proof gate: Aesir's four known
IQ1_S family cases classified from Gufo-side measurements, and
(3) the exact acceptance measure the T1 second tranche (IQ1_S /
IQ1_M route admission) will be graded under.

## The method (Aesir S-095, adopted)

Token-exact parity is **impossible by construction** for IQ1_S
(Aesir S-029, divergence court D-01, closed NOT PROVEN BY
CONSTRUCTION): ggml's own CPU and CUDA IQ1_S kernels disagree with
each other — at sys3 step 1 the forced ids are 25 (CPU) vs 4142
(CUDA), Aesir 510 — while the Q4_K_M and IQ2_M controls are 16/16
exact in both backends. No faithful implementation can be
token-exact against both of the reference's own backends, so
token-exactness is not an acceptance measure for sub-2-bit rungs.

Acceptance for IQ1_S-class rungs is therefore **coherence grading**
(Aesir road S-095; harness pattern A-127): expectations are derived
from the reference implementation's own behaviour on the same
files, never from an imagined ideal. Concretely, in fork practice:

- **Raw-oracle rule.** Prompts are fed raw. `llama-cli` chat mode and
  `llama-completion`'s auto-enabled conversation mode both render
  the GGUF chat template around the prompt — a named comparator
  artifact class; grading uses `llama-completion -no-cnv`
  (llama.cpp CPU, `-ngl 0`). Oracle backend is recorded per row;
  CPU engine vs CPU comparator only.
- **Census before grading.** Tensor-type histograms are parsed from
  the GGUF header (`tests/fixtures/iq/gguf_hist.py`); filenames lie
  (the T1 census law: the file named IQ2_S holds zero IQ2_S).
- **Dequant parity is the values gate.** Gufo's CPU `DequantizeRow`
  must reproduce ggml's dequantization bit-exactly (max_abs_diff = 0)
  on every quantized tensor of the real pinned artifact. This is
  what makes a Gufo-side verdict about the file meaningful at all.
- **Generation coherence is the behaviour gate.** Greedy generations
  on a fixed raw-prompt battery (factual / prose / structured) are
  scored with a pre-registered text scorer in Aesir's A-127 pattern
  (order: garbage chars → non-alpha content → prompt echo → too
  short → repetition run / low diversity → gibberish words →
  off-topic → pass), and judged **against the reference's own
  generations on the same file and prompt** — the behaviour class,
  not an ideal. Where a proven higher rung of the same family exists
  on disk, its generations on the same prompts are filed beside as
  the family's behaviour-class contrast.
- **Teacher-forcing rank/gap is evidence, not the band.** Where a
  forward surface exists it is recorded; the ≥95% rank≤2 near-tie
  band that grades IQ2_XS/IQ2_S/IQ3_XXS does **not** apply to
  sub-2-bit rungs — replacing it for these rungs is the point of T3.
- **Verdict classes.** `COHERENCE-FAITHFUL` (dequant bit-exact +
  generation in the reference's own behaviour class on the same
  file); `NOT PROVEN BY CONSTRUCTION` (the standing D-01 caveat —
  a property of the rung, recorded, not a rung failure); and
  `comparator-stability re-check` (carried open with re-open
  criteria, the D-03 pattern). No unexplained rows.

The method text also lives in `docs/internal/testing.md`
("Sub-2-bit coherence grading") and the admission criteria block in
this model's QUALITY.md.

## Pins (recorded before first use; verified after fetch)

Pin source: the S-026 wave recon store
(`model-pins-wave-recon/`, per-repo HF metadata JSONs).

| Case | Repo @ revision | File | Size (B) | sha256 |
|---|---|---|---|---|
| Zen (qwen3) | `mradermacher/zen-4b-i1-GGUF` @ f8075c8957a0bda0d5d0ac6f3e9b98277d1d529a | `zen-4b.i1-IQ1_S.gguf` | 1,055,256,256 | ca06b6096738974d60eb2824727806c2cd86d60faf6be443044c6aebce3ba413 |
| Oprius-i1 (llama) | `mradermacher/Oprius-3.1-1.1B-i1-GGUF` @ 2e679e15921e054d2179a1bf852264bee4147309 | `Oprius-3.1-1.1B.i1-IQ1_S.gguf` | 269,968,288 | 704fee0dbbf1d11a1e4c506c30a358be8154ee0be477d1a06e693adaa82432d2 |
| SmolLM2 (llama) | `mradermacher/SmolLM2-1.7B-Instruct-heretic-i1-GGUF` @ a8f47ee57219692c133d28e1dfccc9d9168c8494 | `SmolLM2-1.7B-Instruct-heretic.i1-IQ1_S.gguf` | 412,309,632 | ba83f02cffb22ff1d7f93d57b4276d187e8159f3e54e2154fc03ca2864e16559 |

Fetched this slice into `~/src/t3-fixtures/` (the campaign fixtures
directory is read-only); post-fetch size and sha256 verified exact
for both new files, and the on-disk SmolLM2 file re-verified exact.
Gemma-4: no IQ1_S file was fetched (see its case below).

## Gufo-side measurements (this slice)

Surfaces: Gufo CPU dequant path (`GgufReader` +
`gufo::quant::DequantizeRow` via `tests/quality/iq_fixture_gate_test.cpp`
`--parity`, the T2 gate harness, vs ggml's F32 conversion by
`llama-quantize --allow-requantize`); generation oracle llama.cpp
CPU (`llama-completion -no-cnv -ngl 0`, greedy, temp 0, seed 42,
48 tokens, raw prompts). A first generation pass ran templated
(llama-completion auto conversation mode) and was **discarded in
full** as a comparator artifact; every generation row below is the
raw rerun.

### Censuses (parsed histograms)

| File | Tensors | Histogram |
|---|---|---|
| zen-4b.i1-IQ1_S | 398 | IQ1_S×176, IQ2_XXS×36, Q4_K×36, Q2_K×4, Q5_K×1, F32×145 |
| Oprius-3.1-1.1B.i1-IQ1_S | 201 | IQ1_S×108, IQ2_XXS×22, Q4_K×22, Q2_K×3, Q5_K×1, F32×45 |
| SmolLM2 i1-IQ1_S | 218 | IQ1_S×117, IQ2_XXS×24, Q2_K×27, Q5_K×1, F32×49 (matches T2) |
| zen-4b.i1-IQ2_M (contrast) | 398 | IQ2_S×176, IQ3_S×40, Q4_K×36, Q5_K×1, F32×145 |

All three IQ1_S files carry genuine IQ1_S tensors as their majority
quantized type — the rung being graded is really in the files.

### Dequant parity vs ggml (bit-exact or it does not count)

| File | Tensors compared | Elements | Exact | Max abs diff |
|---|---|---|---|---|
| zen-4b.i1-IQ1_S | 253 | 4,022,272,000 | all | 0 |
| Oprius-3.1-1.1B.i1-IQ1_S | 156 | 1,099,956,224 | all | 0 |
| SmolLM2 i1-IQ1_S (T2, banked) | 169 | 1,711,276,032 | all | 0 |

Gufo's CPU path reproduces ggml's IQ1_S values exactly on every
real file measured. Any future Gufo IQ1_S divergence is therefore
in forward/route code, never in the dequantized values.

### Generation coherence (llama.cpp CPU, raw prompts, greedy)

Scorer: this slice's implementation of the A-127 S-095 pattern
(words / sentences / unique ratio / max repeat run / garbage /
alpha ratio; verdicts in the A-115 code style). Samples are the
reference's own generations on the IQ1_S files — the behaviour
class the rung is graded against.

**Zen IQ1_S** — P1 factual: PASS (38 words, 6 sentences; text is
grammatical but semantically looping: "has been the most important
city in the world. The world's most important is the most
important. (The same thing. Same definition of the same
definition…"). P2 prose: PASS by scorer (23 words; drifts into
fragment and LaTeX debris mid-sample — borderline, recorded).
P3 structured: FAIL_REPETITION_LOW_DIVERSITY ("json" ×11 run; no
JSON produced). Contrast, same prompts on the family's proven
IQ2_M file: P1/P2 coherent prose; P3 emits exactly
`{"city": "Paris", "country": "France"}` and stops. So on this
family the structured-output expectation at IQ1_S is *degraded*
by the reference's own behaviour — the rung does not do at 1 bit
what it does at 2 bits, and that gap is the class, not a defect.

**SmolLM2 IQ1_S** — P1: PASS by scorer, and the generated text is
**byte-identical to the sample T2 filed** for the same prompt
(" often described as the whilekditionallydevasedef, but
thedevisedasdevende, although).") — the T2 coherence
classification reproduces exactly. P2: FAIL_GARBAGE_CHARS (the
reference emits invalid-UTF-8 byte garbage untemplated). P3:
FAIL_NON_ALPHA (quote debris). This matches Aesir's filed record
for the same file: llama.cpp RAW is itself incoherent on it
untemplated; the behaviour class is 1-bit-degraded, and grading
against an ideal would condemn the reference itself.

**Oprius-i1 IQ1_S** — P1: FAIL_REPETITION_LOW_DIVERSITY (one
sentence repeated verbatim: "The capital of France is a major hub
for the French language." ×3+). P2: PASS by scorer, text shows a
repeated-phrase loop ("The old light-saving." ×4) — scorer-lenient
row, recorded with its text. P3: PASS by scorer on length/diversity
but produces no JSON (instruction echo + "[end of text]"). The
file runs, is sentence-shaped, and is repetition-prone — the
1-bit behaviour class, consistent with Aesir's record.

## The four classifications (proof gate)

| Case | Aesir court class | Gufo-side classification | Match |
|---|---|---|---|
| Zen (qwen3) | IQ1_S NOT PROVEN by construction (token-exact); runs coherent | **NOT PROVEN BY CONSTRUCTION** (standing caveat) + coherence class: dequant bit-exact (4.02B elements); reference generations sentence-shaped, semantically degraded, structured output collapsed where IQ2_M succeeds | ✓ |
| SmolLM2 (llama) | CORRECT-as-faithful (coherence class) | **COHERENCE-FAITHFUL**: dequant bit-exact (T2, 1.71B elements); T2's filed generation sample reproduced byte-identically; reference's own raw behaviour on the file is the degraded class the verdict names | ✓ |
| Oprius-i1 (llama) | NOT PROVEN by construction + D-03 anomaly carried open | **NOT PROVEN BY CONSTRUCTION** + **D-03 carried open** (below) | ✓ |
| Gemma-4 (gemma4) | NOT PROVEN by construction (third family confirming S-029) | **NOT PROVEN BY CONSTRUCTION**, classified from Aesir's record — no Gufo-side serving measurement exists or is claimed (below) | ✓ |

All four land in the same classes Aesir's court reached, from
Gufo-side measurements where the fork tree can honestly produce
them. **T3 proof gate: PASS.**

### D-03 — carried open, honestly

Aesir's anomaly: Oprius-i1 IQ1_S t1 step 1 at teacher-forcing rank
38 / logit gap 2.432, at a still-shared context step. Its re-open
criterion (court text): the S-095-pattern comparator-stability
re-check — it re-opens as a defect only if comparator-stable. The
fork has no llama-architecture forward runner (T2 record), so no
Gufo-side teacher-forcing row for this file can be produced in
this tree and the stability re-check **cannot be executed here**;
it is carried open with its criterion unchanged, not resolved and
not hidden. Gufo-side generation on the same pinned file (above)
is consistent with the file's repetition-prone 1-bit class and
neither confirms nor clears the step-1 row.

### Gemma-4 — what is and is not possible in this tree

The fork's `src/families/` holds only the Qwen family; gemma4
serving lives in the separate extension repo
(`~/src/gemma4-gufo-extension`), outside this slice's tree, and no
gemma4 IQ1_S artifact is on disk. What this slice can honestly
file: the fork's shared CPU dequant implements IQ1_S
(`DequantizeIQ1_S`, `src/core/quant/ggml_dequant.cpp`) and is
proven bit-exact vs ggml on 6.8B elements across three other
families' real IQ1_S files (this record + T2) — type-level values
evidence, architecture-independent. No gemma4 forward, serving,
or generation measurement is claimed. The classification rests on
Aesir's record (S-040: IQ1_S NOT PROVEN by construction, third
family confirming S-029) plus that type-level parity. A gemma4
IQ1_S coherence run belongs to the extension repo's own gate, if
commissioned there.

## The acceptance measure the IQ1 tranche inherits (exact)

For IQ1_S / IQ1_M route admission (T1 second tranche), a rung
**passes** iff all of the following hold, and its QUALITY.md entry
records each row including failures:

1. **Census:** parsed header histogram proves genuine target-type
   tensors in the grading artifact (filename never sufficient).
2. **Values:** the new GPU decoder's dequant output is bit-exact
   vs the fork CPU `DequantizeRow` oracle (T1a pattern), and the
   CPU oracle itself is bit-exact vs ggml on the same artifact
   (max_abs_diff = 0, this record's parity rows).
3. **Behaviour:** greedy generations on the fixed raw-prompt
   battery (factual / prose / structured; raw prompts,
   `llama-completion -no-cnv`, oracle backend recorded per row)
   fall in the **same behaviour class as the reference's own
   generations on the same file**: no scorer failure class the
   reference does not itself exhibit on the same prompt, and the
   prose prompts free of garbage / non-alpha failure in the
   candidate where the reference is also free of them.
4. **Not demanded:** token-exact agreement with any backend
   (impossible by construction, D-01); the ≥95% rank≤2 matched-
   token band (superseded for sub-2-bit rungs by this measure).
   Teacher-forcing rank/gap, where a forward surface exists, is
   filed as evidence only.
5. **Verdicts:** COHERENCE-FAITHFUL / NOT PROVEN BY CONSTRUCTION
   (standing caveat, stated in the rung's QUALITY.md entry) /
   comparator-stability re-check carried open with criteria.
   Speculative == AR and the HTTP pp2048/tg128 columns follow the
   campaign's standing gate shape, unchanged.

## Rails held

gufo-resident (LIVE, MTP) never restarted, reconfigured, or
touched; no side instance was needed (CPU-path + docs slice). No
GPU runs; MemAvailable ~69 GB at seating. Downloads limited to the
two pinned IQ1_S fixtures named above. Aesir read-only throughout
(docs evidence only); its side of this record banks as a
byte-identical copy on a docs/research branch, main untouched.
