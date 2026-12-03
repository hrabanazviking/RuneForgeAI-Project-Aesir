# F16-066 — Phase 3 close-out + Aesir banking — RECORD

**Slice:** F16-066 (Phase 3, F16-047…066 — the LAST slice of
Phase 3). **Machine:** purpleraider (homelink-775910, ROG Flow
Z13, gfx1151). **Date:** 2026-12-03 EST. **Work:** docs + git
only — no GPU work, no code changed, resident never touched.

**Verdict: PHASE 3 CLOSED.** Slices F16-047…065 are all banked
(19/19 before this close-out). The phase's consolidated
extension line tip is `yrsa/f16-064-decode-regression-battery`
@ `6ab361f3` (F16-065 was measurement-only, no branch). The
Aesir banking leg's outcome is in the Aesir section at the end
of this record (appended on completion, F16-046 pattern).

## Resident / F16-045 status (stated plainly)

The F16-045 redeploy HAS happened under Volmarr's word — it is
not pending. Change A is in force, F16-045-B is complete, and
F16-045-C WS1/WS3 are banked: the resident runs the fixed build
`aa84aa2e` (supervisor pid **3453405**, verified alive by this
crew before and after this slice via device `system.run`;
MemAvailable ~115 GiB / 121,157,708 kB at the pre-check,
machine up 18 days). Change A's 72-hour rollback window opened
2026-12-03 ~00:19 EST and is still open. Default rung remains
the 26B-A4B Q8_0+MTP profile (headline 84.8 class); E4B profiles
are switchable by name inside the resident per F16-045-B/C.

## Slice-by-slice table, F16-047…065

| Slice | Subject | Branch / commit (or measurement-only) |
|---|---|---|
| F16-047 | F16 GEMV census-to-kernel map (GEMV_MAP.md) | measurement-only, no branch |
| F16-048 | Vectorized F16 weight streaming (short-K HalfGemv) | `yrsa/f16-048-vectorized-streaming` @ `d6efc59b45a888a7ad95b81cd5a613e2cb195999` |
| F16-049 | LDS-staged GEMV tiles (batched HalfGemv) | `yrsa/f16-049-lds-gemv` @ `7af40c92e767a8bf4db09a350509def998d2d462` |
| F16-050 | Fused QKV + RoPE + QK-norm (honest filed wash) | `yrsa/f16-050-fused-qkv` @ `083633592c54cb2e93788c0b705d3fc3ead5b9ce` |
| F16-051 | Fused SwiGLU GEMV chain (tg +4.9% d0 median) | `yrsa/f16-051-fused-swiglu` @ `5172ff8cd1aa8c76d7f9561799ddc89a70a8f960` |
| F16-052 | lm_head streaming profile (gate pass, no change justified) | measurement-only, no branch |
| F16-053 | Decode kernel-launch census + graph eligibility (LAUNCH_CENSUS.md) | census-only, no branch |
| F16-054 | Graph-captured F16 decode step (opt-in, default-off; autoregressive tg loss filed honestly) | `yrsa/f16-054-graph-decode` @ `46d7c1bc` |
| F16-055 | Attention-epilogue fusion (dispatches/token 534.99 → 492.99) | `yrsa/f16-055-attn-epilogue` @ `28af0af4` |
| F16-056 | KV read path: wide-load decode scan (byte-identical, filed wash) | `yrsa/f16-056-kv-wide-scan` @ `ad1f90b548198bf0d234d5ece7880972e284a151` |
| F16-057 | KV layout experiment (LAYOUT.md; verdict shape-dependent / do not adopt) | measurement-only, no push (local branch at F16-056 base) |
| F16-058 | GQA group-batched decode attention (tg +3.9% @d8192, +6.3% @d24576) | `yrsa/f16-058-gqa-grouped` @ `a85627904adcf5b09c6392b03afd1cc825adc1b0` |
| F16-059 | Config-caching audit, serve path (CONFIG_CACHING_AUDIT.md; disease absent) | audit-only, zero code changes, no push |
| F16-060 | Sampler-path trim (SAMPLER_PROFILE.md; core lockstep penalty walk) | core branch `yrsa/f16-060-sampler-path` @ `5f63032ffd15d6d421875b35896bf849986a22c8` (extension side measurement-only) |
| F16-061 | Batched-decode F16 efficiency (BATCH_SCALING.md; batch-4 per-token cost 27.8% of batch-1) | `yrsa/f16-061-batched-decode` @ `f860b8c152fd56bf459a13e60659207f570a01d9` |
| F16-062 | Persistent decode kernel pilot — verdict ADOPT (integration = F16-062A, see remainders) | standalone HIP bench, no branch (F16-057 pattern) |
| F16-063 | Achieved-bandwidth dashboard (BASELINE_ROOFLINE.md) | `yrsa/f16-063-bandwidth-dashboard` @ `107eeb92` |
| F16-064 | Decode regression battery (red gate proven resident-active contention; harness guard made absolute) | `yrsa/f16-064-decode-regression-battery` @ `6ab361f3` |
| F16-065 | Interim decode verdict (DELTA_DECODE.md) | measurement-only, no branch |
| F16-066 | This close-out + Aesir banking | docs only (this record); Aesir branch below |

## GATE — decode roofline % at phase start and phase end, per fixture

Roofline denominator throughout: **242.2 GB/s pure READ**
(F16-001). Every number below is traced to its source record;
nothing is invented. Where a per-fixture roofline figure does
not exist on record, that is stated plainly.

### E4B F16 rung (the phase's own fixture — shape-derived bytes)

- **Phase start (F16-047, GEMV_MAP.md):** HalfGemv = 90.13% of
  decode kernel time @ d0; **blended 210.9 GB/s = 87.1% of
  roofline**. Per kernel @ d0: ffn gate_up 209.2 GB/s (86.4%),
  ffn_down 238.2 (98.3% — at its limit), lm_head 210.6 (87.0%),
  fused QKV 201.2 (83.1%), attn_output 229.7 (94.8%),
  ple_model_proj 207.1 (85.5%), ple_inp_gate 137.6 (56.8%);
  ple_proj the lone sub-50% kernel at 46.3 GB/s = 19.1%.
- **Phase end (F16-065, DELTA_DECODE.md §3, E4B regression
  leg, resident-quiet window, VERDICT PASS):** tg ratios
  1.0000–1.0056 across d0–d24576, control drift 0.09%;
  **roofline blended 219.19 GB/s = 90.5% of the 242.2 GB/s
  roofline**.
- **Net: 87.1% → 90.5% blended (+3.4 points)** on the E4B F16
  rung, with the phase's per-slice gains on record (F16-048
  ple_proj 18.9% → 57.1% of roofline; F16-051 tg +4.9% @ d0
  median; F16-058 tg +3.9% @ d8192 / +6.3% @ d24576; F16-060
  sampler trim; F16-061 batched decode).
- Honest intermediate reading, not hidden: F16-063's dashboard
  on the F16-061 build read blended attributed 175.94 GB/s =
  72.6% @ d0. F16-064's investigation proved that class of
  reading is resident-ACTIVE contention on the shared APU (up
  to −57% tg; ~16.3 t/s is the resident-partly-busy rate), not
  an engine regression — the battery's contention guard is now
  absolute (CONTENTION_SUSPECT withheld, never an engine
  conviction). The phase-end figure that governs is F16-065's
  quiet-window leg above.

### Phase 0 fixtures (file-size proxy — F16-063 BASELINE_ROOFLINE.md)

Phase-start % of roofline @ d0 (effective GB/s = GGUF file
bytes × tg; an upper-bound proxy, stated as such in the
source): zen_iq2_s 30.5%, zen_iq2_xs 31.1%, zen_iq2_m 33.1%,
zen_iq3_xxs 36.1%, smol_iq2_m 23.2%, smol_iq1_s 18.1%,
ministral_q4km 47.9%. The zen_f32 row reads 142.6% on this
proxy, which **falsifies the proxy for F32** (flagged in the
source doc; no valid F32 roofline % exists on record).

**Phase end for these fixtures: no phase-tree roofline % exists
on record, plainly stated.** Per F16-065 remainder R1, the
mainline phase-tree build has no qwen3/llama provider, so the
F16-065 delta for the llama/qwen3 fixtures is a baseline-tree
control re-run (F16-012 protocol, F16-012 binaries): every cell
inside the F16-010 ±3% null band (largest: Zen IQ2_S d0
+2.76%; largest regression IQ3_XXS d2048 −1.30%) — no
regression beyond noise, no gain claimed, and their roofline
% is therefore the phase-start % within noise, not a new
measurement. A true phase-end per-fixture roofline % for these
fixtures awaits a phase-tree provider (R1).

## Named remainders carried forward (none papered over)

1. **F16-062A — persistent-kernel integration (named next
   slice from F16-062's ADOPT verdict):** port the persistent
   schedule for the global D=512 pair behind a default-off
   flag, byte-identity + F16-010 rig gate. **Its open finding
   blocks integration until localized:** the F16-062 pilot's
   shared GPU math vs its own double-precision CPU reference
   sits at cosine 0.695–0.738 (all modes bit-identical to each
   other, deterministic) — outside the F16-007 bounds; the
   GPU-vs-CPU divergence must be resolved or superseded first.
2. **F16-065 R1** — no phase-tree llama/qwen3 provider (see
   the gate section above); reopen when a provider lands.
3. **F16-065 R2** — Ministral Q4_K_M d24576 TIMEOUT, unchanged
   from F16-012 (900 s harness cap, all reps).
4. **F16-065 R3** — blocked rows unchanged from F16-012,
   re-probed rc=1: stories260K F16 and synth512 F32.
5. **F16-061 batch ≥ 8 limiter** — register/occupancy growth
   in the non-staged GEMV kernels at kRows=8 (per-launch ~2×;
   HalfGemvKernel VGPR 48→88) makes step time +86%/+90% at
   batch 8; the restructure is F16-049-family work.
6. **F16-054 device-resident position remainder** — the graph
   path answers census break B2 only at the boundary:
   ReadArgmax's sync stays outside the graph and position
   enters ~150 kernel args/step; device-resident position
   (rewriting those contracts) is the named remainder. The
   graph path itself ships opt-in (`GUFO_GRAPH_DECODE=1`),
   default-off, after its filed autoregressive tg loss.
7. **WS2 E4B-vision residue bisection (from
   F16-045C_RECORD.md)** — E4B vision is NOT in the resident.
   Two engine defects were found and fixed in the debug build
   (PLE order-of-operations; bidirectional image attention now
   derived from hidden_size), the encoder is exonerated
   (oracle embeddings cosine 0.9975), but the photo gate still
   fails: scalar reference and GPU executor agree to cosine
   ≈1.0000 yet both diverge from llama (mean 0.955, worst
   0.51) only at positions attending to image rows. Named next
   bisection: per-layer hidden-state dump in the scalar
   reference vs llama at image positions 5–260. E4B profiles
   carry no mmproj key until the photo gate passes on a side
   instance.
8. **Phase 6 verify-forward item (from F16-045-C C1)** — the
   E4B-MTP long-row byte delta is characterized as a
   0.0292-nat near-tie flip at generated token 10 in the
   verify forward (250-cycle draft trace filed); a real fix
   requires the verify forward to bit-match the single-token
   AR forward — that is Phase 6 work (F16-101…114).

## Phase verdict

Phase 3 delivered its currency: the E4B F16 decode stream runs
at **90.5% of the measured roofline** at phase end (87.1% at
phase start), sustained across depth on the regression leg;
the lone sub-50% kernel was lifted out of that class; batched
decode, GQA grouping, fusion, and the sampler trim are banked
with fidelity grades; and every wash, loss, and contention
artefact found on the way is filed as itself, not rounded up.
Phase 4 (F16-067…084, F16 attention) is next in roadmap order.

