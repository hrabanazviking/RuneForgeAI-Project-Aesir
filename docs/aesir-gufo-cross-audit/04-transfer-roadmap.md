# TRANSFER ROADMAP — Aesir × Gufo Cross-Audit, Piece 04 (headline deliverable)

**The Jarl's question:** can code from Project Aesir be merged into Gufo to
make Gufo faster, better, more robust, more advanced, and better at running
a wider range of models faster?

**The honest answer, in one breath:** literal code — no. Aesir is Mojo;
Gufo is C++20/HIP with a compiled-in extension law whose public boundary is
`include/gufo/ext/` only. No Mojo file can land in that build, and Gufo's
own rules would reject it if it could. **Designs, corpora, and methodology
— yes, concretely.** Aesir spent a 216-slice campaign and a nine-family
quant wave learning things Gufo has not yet learned, and three of those
lessons map onto real, evidenced holes in Gufo's surface (Piece 03). This
roadmap orders the transplants. Each item states what "transplant"
mechanically means, the Aesir evidence it stands on, the Gufo-law shape it
must take, and the proof it must pass under Gufo's quality contract before
it may land. Nothing here is started by this study; Aesir stays paused and
Gufo's trees are untouched.

**Gufo's quality contract (the gate every item must pass):** speculative
output must equal autoregressive output; matched-token grading against an
independent reference (full next-token distributions — non-finite counts,
normalized-logit error, KL, teacher-token NLL, top-1/top-k agreement);
benchmarks through the HTTP server (pp2048/tg128) with the reference
implementation in the same table; timings per request and per phase, never
averaged; failures and inconclusive results stay visible in the model's
`BENCHMARKS.md` / `QUALITY.md` / `EXPERIMENTS.md`. "An optimization that
changes the output isn't one."

---

## T1 — Low-bit IQ GPU GEMM/GEMV for the Qwen family route · PRIORITY 1

- **What:** GPU decode + prefill routes for IQ2_XS, IQ2_S, IQ3_XXS (first
  tranche), then IQ1_S, IQ1_M (second tranche, gated on T3). Today the
  Qwen route table rejects all five; every GGUF quantized to these rungs —
  the entire "i1" model class — is a hard reject on Gufo's flagship
  family.
- **Aesir evidence:** the complete IQ implementation record — decode-once
  width-16 SIMD GEMM for all IQ kinds, dequant bit-exact vs ggml CPU
  (Piece 01 §1.3); the exact f32 polynomial grid evaluations and sign
  arithmetic Aesir's SIMD decoders preserve (IQ2: −9d³+27.5d²−1.5d+8;
  IQ1_S: −0.5d³+1.5d²−1; IQ3_XXS: 4+8d+2·(d//7)); S-030's proof that
  lane-vectorized decode is the whole game in single-row GEMM (01 §2.2).
- **Gufo-law shape:** family-owned kernel work in `src/families/qwen/` —
  new `DecodeQuantSub16`-class decoders in `hip_common/quant_ops.hpp`,
  route-table admission in `hip_common/gemm_route.hpp`, wave32-first
  (matching the existing Sub16 occupancy finding), wave64 prefill only if
  it earns its place by measurement. No extension-API change: the work is
  inside one family's boundary. Gufo's own CPU `Dequantize*` functions are
  the in-tree parity oracle — Aesir's designs are re-implemented against
  them, never pasted.
- **What "transplant" means:** re-implementation from the design (decode
  strategy, grid-value arithmetic, per-kind block geometry), validated
  against two independent references — Gufo's CPU dequant and Aesir's
  published verdicts (via T2).
- **Proof gate:** (a) settle U1 first — verify or condemn the vendored MMQ
  IQ vecdot code; if it verifies, it becomes a candidate base and this
  item shrinks; (b) matched-token grading of a real pinned IQ artifact
  (an i1 GGUF, HF-pinned by revision + size + sha256 per house law)
  against the CPU-dequant reference path; (c) per-rung QUALITY.md entries
  for each admitted type, including failures; (d) HTTP pp2048/tg128 with
  llama.cpp in the reference column; (e) speculative==AR unchanged (the
  route is decode-side, but the contract is checked, not assumed).
- **Difficulty:** high (the campaign's main event). **Dependencies:** T2
  fixtures for grading; artifact acquisition (small i1 models suffice —
  Aesir's wave used 1–4B files); Devlab time on the Z13.

## T2 — IQ fidelity corpus adoption · PRIORITY 1 (lands before/with T1)

- **What:** Aesir's ladder verdicts become Gufo-side grading fixtures:
  the nine families' per-rung teacher-forcing verdicts (Piece 01 §4.1)
  transcribed as prior evidence into the relevant models'
  `EXPERIMENTS.md`, plus a fixture set in A-046 style — a pinned tiny
  F16 model re-quantized to every IQ rung + a synthetic wide-row file
  forcing genuine IQ tensors — so any IQ kernel work grades against
  known expectations instead of vibes.
- **Aesir evidence:** the full wave corpus (01 §4) incl. the S-079 census
  discipline (270/271 real files are mixed-type — fixtures must be too)
  and the A-046 census design (pinned sha256 fixtures, drift recorded as
  match counts, never hidden).
- **Gufo-law shape:** fixture corpus + methodology adoption — test
  fixtures under the owning model's tests, evidence notes under
  `docs/internal/models/`. No production code.
- **What "transplant" means:** corpus adoption — verdict *tables* and
  fixture *designs* move; model files are re-fetched by their HF pins
  (the wave store was wiped by the Jarl's order; the S-026 pin road is
  the way back) for the small fixture subset only.
- **Proof gate:** the fixtures must reproduce Aesir's verdict classes on
  Gufo's existing CPU path first (IQ2_M-class mixes faithful; IQ1_S in
  the coherence class, never token-exact) — a corpus that cannot
  reproduce known verdicts on a known-good path is not a corpus.
- **Difficulty:** medium. **Dependencies:** none to start; T1 depends on
  it for grading.

## T3 — IQ1_S coherence grading (Aesir's S-095 design) · PRIORITY 2

- **What:** adopt Aesir's designed successor measure for sub-2-bit
  rungs: since token-exact parity is *impossible by construction*
  (ggml's own CPU and CUDA IQ1_S kernels disagree — Piece 01 §1.3,
  court D-01), acceptance for IQ1_S is defined as coherence expectations
  derived from the reference implementation's own behaviour on the same
  files, with the disagreement itself recorded as the standing caveat.
- **Gufo-law shape:** methodology adoption — a section in
  `docs/internal/testing.md` practice for the fork (and a QUALITY.md
  criteria block in any model admitting IQ1_S), written in Gufo's
  documentation voice if it ever goes upstream.
- **What "transplant" means:** methodology adoption, verbatim in
  substance: the verdict class, the evidence standard, the re-open
  criteria.
- **Proof gate:** the method must classify Aesir's four known IQ1_S
  family cases (Zen, SmolLM2, Oprius-i1, Gemma-4) into the same classes
  Aesir's court reached, from Gufo-side measurements.
- **Difficulty:** low–medium. **Dependencies:** T2 fixtures; gates T1's
  second tranche.

## T4 — Divergence-court governance for the fork's kernel campaigns · PRIORITY 2

- **What:** adopt Aesir's court pattern as house practice for Gufo fork
  campaigns: every divergence gets a written verdict from a named class
  list — near-tie (rank ≤2, sub-logit gap), comparator artifact (template
  rendering / BOS rendering / backend mismatch / step-0 boundary),
  file degeneracy, site contention, engine defect (fixed in-sweep), or
  carried-open with re-open criteria — and **no unexplained rows**.
  Includes the raw-oracle rule: never grade against a template-rendered
  comparator.
- **Aesir evidence:** the S-048 court, D-01–D-16, and the retrospective
  lessons (Piece 01 §3) — including the Zen "root cause #2" that existed
  only because a comparator template-rendered the prompt.
- **Gufo-law shape:** methodology adoption at fork level first (campaign
  records + `EXPERIMENTS.md` practice); Gufo's matched-token machinery
  already supplies the measurements — the court supplies the *verdict
  discipline* on top. Upstream donation, if ever, is a docs RFC, their
  call.
- **Proof gate:** one worked example — take the 27B QUALITY.md's standing
  inconclusive entry (cause "not established") and either classify it
  under the court classes with evidence or carry it with named re-open
  criteria. The pattern proves itself on a real row or it doesn't land.
- **Difficulty:** low. **Dependencies:** none.

## T5 — CPU reference-path scalar-pocket audit · PRIORITY 3

- **What:** check Gufo's CPU dequant/dot helpers (the grading reference
  for everything) for Aesir's S-150 pocket shape — a scalar per-lane
  decode loop feeding a full-width f32 scratch — and fix any instance
  found. A slow reference path silently taxes every campaign that grades
  against it.
- **Aesir evidence:** S-150/D-11 root-cause text (Piece 01 §7) + S-030's
  general rule (01 §2.2). Honestly scoped: Gufo's production is GPU; this
  is reference hygiene, not a serving speedup, and the audit may find
  nothing — a clean bill, recorded, is a valid outcome.
- **Gufo-law shape:** audit note + any fix inside `src/core/quant/` under
  core's own gates (CPU contracts in hosted CI).
- **Proof gate:** before/after CPU dequant+dot timings per request/phase
  on a pinned Q8_0/IQ row set, with bit-identical outputs.
- **Difficulty:** low. **Dependencies:** none.

## T6 — Llama/Mistral architecture know-how pack · PRIORITY 3

- **What:** distill Aesir's CPU-proven architecture record — llama
  (Stheno crown + spill token-identity), qwen3's RoPE/BOS pitfalls,
  mistral3 first-landing, gemma4's shared-KV and array-valued-metadata
  lessons (Piece 01 §5.1) — into the design dossier a future Llama- or
  Mistral-family Gufo extension crew starts from, instead of re-deriving
  two years of pitfalls. (Gemma is explicitly *not* duplicated: the
  community gemma4 extension exists and is ahead — Piece 02 §7.)
- **Gufo-law shape:** research dossier (a sibling of this folder) now;
  an extension, when and if commissioned, follows §2.3 of Piece 02 —
  probe + factory, compiled in, per-model docs and pins.
- **Proof gate:** the dossier's claims are the inventory's proven rows
  only; the extension itself, if built, passes the full quality contract
  per model.
- **Difficulty:** medium (dossier) / high (extension). **Dependencies:**
  none for the dossier.

## T7 — Legacy-quant route completion (Q4_0/Q4_1/Q5_0/Q5_1) · PRIORITY 4

- **What:** Qwen-route admission for the legacy types, using Aesir's
  E-MASTER known-value fixture discipline (hand-calculated raw blocks,
  fused-vs-reference bit parity) as the test pattern.
- **Honest scope:** breadth insurance, not speed — Aesir's own census
  marks these formats LATENT in modern file sets (Piece 01 §1.4). Do
  this only after T1/T2, or when a concrete legacy file the Jarl wants
  to run appears.
- **Difficulty:** medium. **Proof gate:** matched-token grading on a
  pinned legacy-quant artifact per type.

## T8 — Ternary (TQ1_0/TQ2_0) reader + dequant · PRIORITY 4, DORMANT

- **What:** core `GgmlType` + CPU dequant parity for TQ types from
  Aesir's designs/tests (Piece 01 §1.5), *only if* a real ternary model
  the Jarl wants appears. Gufo's enum lacks TQ entirely today; Aesir's
  support is itself fixture-gated with no real file run. Dormant until
  triggered — recorded so the option isn't lost.

---

## DO NOT TRANSPLANT — with reasons

1. **Aesir's Mojo code, literally.** Wrong language, wrong build, and
   Gufo's boundary law (extensions see only `include/gufo/ext/`) forbids
   foreign code in the core. Every item above is a re-implementation,
   a corpus adoption, or a methodology adoption — never a paste.
2. **ARM/NEON kernels, Android and Pi work.** Gufo's one-machine law is
   constitutive: the build accepts only `gfx1151`. Aesir's ARM surface
   (Piece 01 §5.4) answers a question Gufo refuses to ask.
3. **CPU threading knobs and sweep results as settings.** Aesir's three
   no-gain sweeps (S-036/S-038/S-043) proved those knobs buy nothing on
   Zen 2 CPU; Gufo's GPU decode is DRAM-bound with its own width study.
   The *conclusions* transfer (don't chase knobs); the values don't.
4. **Aesir's session/residency machinery** (conversation snapshots,
   autosave, content-addressed store, spill). Gufo's checkpoint
   continuation cache is strictly stronger for serving (Piece 03 #13);
   Aesir's machinery serves a different product shape.
5. **External-format primitives (GPTQ/AWQ/EXL2/HQQ/SmoothQuant).**
   Host-only checked primitives even inside Aesir — no loader or model
   integration exists to transplant — and they sit outside Gufo's
   curated GGUF/safetensors surface by design.
6. **The VNNI int8 path.** Proven no-op on Zen 2 by Aesir's own sweeps;
   moot in a HIP venue.
7. **Aesir's Q8_K rejection as a decision.** Aesir rejects Q8_K on a
   CPU-era census (zero weight tensors in its store). Gufo already runs
   Q8_K in production (27B UD-Q8_K_XL; Q8_K dot at Q8). Opposite,
   evidenced choices for different venues — nobody should "fix" Gufo
   with Aesir's census.
8. **Wave wall-clock numbers as targets.** Aesir's wave walls were
   measured under heavy contention on a CPU venue; the record itself
   forbids citing them as baselines. Ratios, verdicts, and designs
   transfer — absolute seconds do not.
9. **`DATA_FORMATS.md` §4 and `PERFORMANCE_BUDGETS.md` as sources.**
   Flagged stale/proposed-only inside Aesir's own tree (Piece 01 §1.7);
   the S-092 kind registry + source are the format truth.

## Sequencing at a glance

T2 (corpus) and T4 (court) can start immediately and cheaply; T3 rides
on T2; T1 is the main campaign and consumes all three; T5 is a spare-hour
audit; T6's dossier is writing work; T7/T8 wait for their triggers. If
only one thing is ever done, it is T1 with T2 as its grading spine: that
pair is what actually widens the range of models Gufo can run, at speed,
with proof.
