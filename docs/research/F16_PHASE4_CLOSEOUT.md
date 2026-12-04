# F16-084 — Phase 4 close-out + Aesir banking — RECORD

**Slice:** F16-084 (Phase 4, F16-067…084 — the LAST slice of
Phase 4). **Machine:** purpleraider (homelink-775910, ROG Flow
Z13, gfx1151). **Date:** 2026-12-04 EST. **Work:** docs + git
only — no GPU work, no code changed, resident never touched.
**Base:** this record is stacked on F16-083 tip `b5f56c18`
(branch `yrsa/f16-084-phase4-closeout`), so the record ships
with `docs/internal/DELTA_ATTENTION.md` in-tree. Ugla main at
close-out: `4a36218b96ef46d7ee9a8c0664c5cc7541f63eef`
(ls-remote verified this tick; main is 1 slice behind the
phase tree — below the 5-slice integration threshold, so
integration is the keeper's later duty, not this slice's).

**Verdict: PHASE 4 CLOSED — GATE PASS with named gaps.**
Slices F16-067…083 are all banked (17/17 before this
close-out). Phase 4 was the attention phase: it took the
Phase-0 baseline behaviour — whole-model decode collapsing
~14x by depth 24576 (Zen IQ2_S 52.12 → 3.69 t/s) and the
largest llama-family cell timing out at 24576 — and replaced
it with kernel-level, oracle-graded attention for every
admitted (family, head_dim) pair, with proven context caps
per family (below). The two headline campaigns inside the
phase: the **wide-head fix** (F16-067…073: head_dim 128/512/64
made first-class — tiled + split-K decode, register-blocked
wide-head fallback, hd512 telemetry + depth gate, hd64/96
kernels, sliding-window depth proof) and the **slope attack**
(F16-074…083: DPP tile-softmax, 65536 context proof + soak,
long-context slope to 65536, numerics at length, prefill/decode
consistency, chunked-prefill boundaries + a real bounds-guard
defect fixed, telemetry path proof, the reg82 regression
battery, and the F16-083 interim verdict DELTA_ATTENTION.md).

## Resident / carried gates (stated plainly)

- Resident Gufo supervisor pid **3453405** verified alive
  before and after this slice (device `system.run`); never
  touched. MemAvailable ~120,916,340 kB at the pre-check,
  machine up 19 days 19 h, GPU flock free, no live campaign
  process at the pre-check.
- **F16-045 (resident redeploy) is a Phase 2 gate and remains
  Volmarr's alone.** It is carried open exactly as the keeper
  states it; this slice does not touch it, does not cross it,
  and states it here only as a carried item. The default-rung
  decision is likewise Volmarr's alone and untouched.

## Proven context caps per family (F16-083, keeper-verified)

- **llama: 65536** — kernel level, both softmax paths
  (F16-075 oracle legs at 49152/65536, rank 0, gap 0.000000,
  dims 64/128/512, serial + DPP; soaked byte-identical in
  F16-076, soak76/results76.txt sha256
  0f257c49a2e37dc1c9bcbddedc14b7a3c3c6fcf06b4b3693d5c90a1c98676822).
- **qwen kernel: 65536** — F16-077 split-K slope proven to
  65536 (1540.4 us/dispatch vs tiled 2420.47 at 65536;
  SLOPE77_KERNEL_PASS), numerics inside the F16-007 sqrt(K)
  band to 65536 (F16-078). Model-level Zen serving stops at
  the model's own context limit (passes to d24576, stops at
  32768) — not an attention-kernel cap; not conflated.
- **gemma4: global 16384 + sliding 256** — global-512 graded
  at oracle grade to 16384 keys (reg82, marginal slope
  175.055 GB/s, worst_abs 2.43797e-06 @16384); the sliding
  path's cap is the 256-key window by design, curve flat past
  it (F16-073 timed sweep: decode time flat vs depth,
  depths 512…32768).

## Slice-by-slice table, F16-067…083

| Slice | Verdict (from banked commit / bench record on disk) | Branch tip |
|---|---|---|
| F16-067 | Tiled decode attention for head_dim 128 (F16 KV) | `yrsa/f16-067-tiled-attn-128`, slice commit `016b7a0e` |
| F16-068 | Grid split-K decode attention for head_dim 128 (F16 KV) | `yrsa/f16-068-splitk-128`, slice commit `2df88c6b` |
| F16-069 | Split-K in the graph-decode road — no distinct slice commit beyond the F16-068 tip exists on its branch (verified from disk this tick); graph-decode attention behaviour is evidenced by F16-079 (qwen tile+WMMA vs graph decode) and the reg82 qwen 256 graph-decode row | `yrsa/f16-069-splitk-graph` (tip = F16-068 commit + hygiene commits) |
| F16-070 | Register-blocked accumulator for the wide-head llama attention fallback — the wide-head fix core | `yrsa/f16-070-wide-head`, slice commit `36ede64a` |
| F16-071 | head_dim 512 attention path telemetry + depth gate (4096/16384/32768); GATE PASS — hd512 was already first-class (RowSplit + WMMA instantiations), the gap was telemetry, now closed (bench hd512-71/F16-071_RECORD.md) | `yrsa/f16-071-ugla-bank` @ `8399adb3` |
| F16-072 | head_dim 64/96 first-class kernels + graph-decode silent-no-op audit | `yrsa/f16-072-hd64-kernels` @ `7c10609b` |
| F16-073 | E4B sliding-window depth gate — timed sweep proves decode time flat vs depth (window 512 era record; reg82 confirms the 256-key window cap behaviour) | `yrsa/f16-073-sliding-window` @ `26cae42d` |
| F16-074 | DPP intra-wave tile-softmax variant behind GUFO_F16_074_DPP_EXP — gate PASS: kernel −27.3%/−20.9%/−18.7% time at d2048/8192/24576 | `yrsa/f16-074-serial-exp` @ `f3b0f8d6` |
| F16-075 | Context 65536 proven — oracle legs at 49152/65536 (rank 0, gap 0.000000, dims 64/128/512, serial + DPP) + KV admission; new llama_attention_context_test | `yrsa/f16-075-context-65536` @ `67f1b53f` |
| F16-076 | Context soak — gate ctx=49152 and ctx=65536, 5/5 runs byte-identical per path (soak76/results76.txt); endurance caveat on file (full-64 output not byte-identical to fresh-64; first-8 tokens match) | shared tip `67f1b53f` (measurement on the F16-075 build) |
| F16-077 | Long-context decode slope to 65536 — kernel slope table (split-K winner, oracle-graded 8192…65536) + Zen anchors to 24576; mild final-interval re-steepening named (DRAM-streaming regime, KV 256 MiB >> 32 MiB Infinity Cache) | `yrsa/f16-077-longctx-slope` @ `8220ba08` |
| F16-078 | Attention numerics at length — graded 16384/32768/65536 vs the F16-007 sqrt(K) band; all inside band, no depth limit | `yrsa/f16-078-attention-numerics` @ `b8a443e7` |
| F16-079 | Prefill/decode attention consistency battery (qwen tile+WMMA vs graph decode, llama store-pattern, gemma4 WMMA vs RowSplit) | `yrsa/f16-079-prefill-decode-consistency` @ `3a94dd5f` |
| F16-080 | Chunked-prefill attention boundary cases (seams 1024/4096, tile edges) for llama/qwen/gemma4 + StoreKvKernel bounds-guard defect found and fixed | `yrsa/f16-080-chunked-prefill-boundaries` @ `4846bc84` |
| F16-081 | Attention telemetry path proof — per-request records name kernel + shape + fast/fallback path; on by default in bench, sampled 1/64 in serve; fallbacks visible, never silent; no behaviour change | `yrsa/f16-081-attention-telemetry` @ `dc4893bc` |
| F16-082 | Decode attention regression battery — depth curves 512/4096/16384 + marginal-slope collapse floors + oracle grade at every depth + F16-081 telemetry proof for every admitted pair; battery green, failure set unchanged (the one reg82 timeout was a nested-flock deadlock in the battery runner — missing GUFO_GPU_FLOCK_HELD=1; guarded re-run passes, rerun_exit=0) | `yrsa/f16-082-attention-regression` @ `bc079b91` |
| F16-083 | Interim attention verdict — DELTA_ATTENTION.md: start-vs-now slopes and the proven caps above; GATE PASS with two named gaps | `yrsa/f16-083-interim-attention-verdict` @ `b5f56c18` |

## Named gaps carried forward (not failures)

1. **No Phase-0 kernel-level slope archive** (F16-083 gap 1):
   the baseline era filed model-level curves only, so no
   numeric kernel-slope delta (start GB/s → now GB/s) can be
   stated without inventing the start figure. The start-vs-now
   claim rests on model-level collapse curves vs now
   kernel-level grades/slopes, each fully sourced.
2. **No gemma4 attention proof beyond 16384** (F16-083
   gap 2): no slice has claimed 32768/65536 gemma4 attention
   yet. Carried to the next phase that takes it up.
3. **F16-069** carries no distinct slice commit (see table) —
   recorded from disk, not papered over.
4. **F16-045** remains open on Volmarr's word (Phase 2 gate,
   carried — see above). The default-rung decision likewise.
5. F16-076 endurance caveat (above) stands as filed.

## Aesir banking (this slice's second leg)

Phase 4's evidence is exactly Aesir-vault material — the
slope attack and the wide-head fix are kernel knowledge the
Aesir engine work draws on. Banked on branch
`yrsa/f16-phase4-evidence` in RuneForgeAI-Project-Aesir
(base: Aesir main `bf17778e`, untouched), F16_PHASE4_-prefixed
byte-identical copies under `docs/research/`, sha256-checked
against their on-device sources at bank time (F16-014 pattern):

- `F16_PHASE4_CLOSEOUT.md` — this record.
- `F16_PHASE4_DELTA_ATTENTION.md` — F16-083's verdict doc
  (source: Ugla tree `docs/internal/DELTA_ATTENTION.md`).
- `F16_PHASE4_F16-071_RECORD.md` — the wide-head hd512 record
  (source: bench `hd512-71/F16-071_RECORD.md`).
- `F16_PHASE4_F16-073_SLIDING_AUDIT.md` — the sliding-window
  audit (source: bench `slide73/AUDIT.md`).

The Aesir bank's own commit head and ls-remote verification
are appended to the campaign record by the keeper from this
worker's report; Aesir main before/after must read identical.

## Fidelity

n/a for code (docs-only slice, per roadmap). Every number
above names its on-device source; branch tips and caps were
re-read from disk / ls-remote on this tick, never carried
from a report.
