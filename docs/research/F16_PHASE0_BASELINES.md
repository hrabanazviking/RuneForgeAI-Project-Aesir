# GUFO F16 — BASELINES (F16-001 roofline calibration)

> **F16-014 Phase 0 assembly (2026-12-02):** this file is now the
> Phase 0 unit. The F16-001 roofline below is intact and unchanged;
> the phase assembly (all 13 other slices, headline numbers +
> pointers) is appended at the end under "Phase 0 Assembly —
> F16-014". No number in the assembly appears that is not in its
> source record.

Banked 2026-12-01 ~23:40 EST by the F16-001 worker. Machine:
purpleraider (ROG Flow Z13, Ryzen AI MAX+ 395, Radeon 8060S
gfx1151, 128 GB unified LPDDR5X-8000). Theory peak: **256 GB/s**.

## Headline rates (idle, mean of 3 runs)

| Stream | GB/s | Spread (max-min)/mean | % of 256 GB/s theory |
|---|---|---|---|
| READ (pure read, 1 GiB buffer) | **242.2** | 0.07% | **94.6%** |
| WRITE (pure write, 1 GiB buffer) | **221.9** | 0.12% | 86.7% |
| COPY (read+write, counted as bytes moved) | **212.5** | 0.19% | 83.0% |
| TRIAD (2 reads + 1 write, bytes moved) | **214.1** | 0.30% | 83.6% |

The campaign denominator: use **COPY/TRIAD ≈ 213 GB/s (83% of
theory)** as the sustained mixed-stream roofline for decode
claims (weights are read while KV is read+written), and
**242 GB/s (94.6%)** as the pure-read ceiling. Prior references
checked: the literature "read ~212–230 GB/s" matches our
copy/triad streams, not pure read — pure read on this rig
sustains 242 GB/s. Cross-check: hipMemcpy D2D counted
one-direction is 105.5 GB/s = 211 GB/s moved, matching the
COPY kernel (212.5) within 1%.

## CPU↔GPU copy rate on UMA (hipMemcpy, 1 GiB, mean of 3)

| Path | GB/s | Spread |
|---|---|---|
| Host→Device, pinned host memory | **84.2** | 0.44% |
| Device→Host, pinned host memory | **85.1** | 0.38% |
| Host→Device, pageable host memory | 61.7 | 6.0% |
| Device→Host, pageable host memory | 67.5 | 0.56% |

Canonical UMA copy rate: **~84–85 GB/s per direction (pinned)** —
confirms the prior ~84 GB/s reference. Pageable H2D is both
slower and the only leg outside the ±3% reproducibility gate
(59.9–63.6 GB/s across runs); placement/copy path must use
pinned staging. Even on unified memory, an explicit copy costs
~2.5× the per-byte time of a GPU-side stream — placement still
matters, exactly as RESEARCH §3 warned.

## Resident-live leg

The resident Gufo supervisor (pid 3666125) was live and untouched
throughout; it was never restarted or reconfigured. One extra
full bench run was made explicitly in that state
(`raw/run_resident_live.txt`): READ **241.8 GB/s** vs the idle
mean 242.2 GB/s — delta **−0.2%**, inside run-to-run noise.
Note: at measurement time `rocm-smi --showpids` showed no KFD
process — the supervisor was live in its normal serving-idle
state with no GPU inference process active, so this leg measures
resident-idle contention (≈ none), not contention against an
actively decoding resident. A decode-concurrent re-measure is
owed if a future slice needs that number.

## Method

- `rocm_bandwidth_test` is **absent** on this machine (checked
  /opt, /usr, nix store, ROCm merged tree) — so per the slice, a
  house streaming micro-bench was written:
  `~/src/gufo-f16-bench/stream_bench.hip.cpp` on purpleraider.
- Kernels: float4 (128-bit) grid-stride streams over 1 GiB
  device buffers; WRITE = store only, READ = load + reduction
  sink, COPY = load+store, TRIAD = 2 loads + 1 store. Timing by
  hipEvent over 20 iterations per leg, after warmup fills.
  Copy rates count total bytes moved (read + write).
- Memcpy legs: hipMemcpy of the same 1 GiB, pinned
  (hipHostAlloc) and pageable host buffers, both directions,
  plus a device-to-device control.
- Toolchain: hipcc from the nix ROCm 7.2 merged tree
  (`/nix/store/p2w1zz…-rocm-merged`, `--rocm-path` set,
  `--offload-arch=gfx1151`, -O3), runtime libamdhip64.so.7.
- All GPU runs under the house flock
  `~/src/.gufo-sr-gpu.lock`, one job at a time.
- Machine state: up 17 days (not freshly booted), load ~0.2 at
  start, MemAvailable 117,454,032 kB before runs and
  113,305,368 kB after the resident-live run.

## Raw evidence (on purpleraider, ~/src/gufo-f16-bench/)

- `raw/run_idle_1.txt`, `raw/run_idle_2.txt`, `raw/run_idle_3.txt`
  — the three idle replicates behind every mean above.
- `raw/run_resident_live.txt` — resident-live replicate.
- `raw/state_before.txt`, `raw/state_resident.txt` — machine
  state snapshots (MemAvailable, uptime, resident pid).
- `stream_bench.hip.cpp` + `stream_bench` — bench source/binary.

Gate check: the three headline streams and the pinned copy
rates reproduce within **±0.5%** across 3 runs — well inside
the ±3% gate. Sole exception: pageable H2D memcpy (6.0%
spread), recorded above, not used as a canonical rate.

---

# Phase 0 Assembly — F16-014 (2026-12-02)

Phase 0 (F16-001…014) as a unit. Tree judged throughout:
`yrsa/our-gufo` @ `1266de51b99779c2f704b1b94837a34a268aa0e8`
unless a slice states its own stack. Machine: purpleraider
(gfx1151, 128 GB unified). Resident Gufo supervisor pid 3666125
verified alive before/after every GPU session in every slice;
never touched. Each section below is a tight summary; the full
record named in it governs.

## F16-001 — Roofline (this file, above)
READ **242.2 GB/s** (94.6% of 256 GB/s theory), WRITE 221.9,
COPY 212.5, TRIAD 214.1; pinned hipMemcpy 84.2/85.1 GB/s.
Campaign denominators: pure-read ceiling 242.2; sustained mixed
roofline ≈213 GB/s. Headline streams reproduce within ±0.5%
across 3 runs (gate ±3%); sole exception pageable H2D (6.0%).
Resident-live READ 241.8 (−0.2%, resident-idle, not
decode-concurrent — stated limit in the roofline section).

## F16-002 — Item-11 harness revival → F16-002_RECORD.md
GATE PASSED on the PLE-free control rung (Gemma-4-26B-A4B Q8_0):
prose 41.95, code 41.79, long 40.27 decode t/s; peak footprint
≈29.0 GiB. Two harness defects found and fixed in the harness
only (readiness curl gained `-f`; bench model id discovered from
`GET /v1/models`, not hardcoded). The E4B rungs stay PLE-blocked;
F16-028 re-runs this harness unchanged after Phase 1.

## F16-003 — Fixtures → FIXTURES.md
14 files pinned by sha256 and censused from GGUF headers, never
filenames (K12 traps verified: the files named IQ2_S / IQ2_M /
SmolLM2 IQ2_M contain zero tensors of their filename type).
Live load checks (wave 2): **9 LOAD OK, 2 LOAD FAIL** —
stories260K F16 (`unsupported model architecture for prompt`)
and synth512 F32 (tokenizer refuses `llama` model, gpt2 only) —
plus the PLE ladder live-confirmed blocked (extension error
`gemma4 per-layer embeddings are not supported`,
config.cpp:200-201).

## F16-004 — Depth-stated protocol → F16-004_RECORD.md
Every tg number must carry depth / construction / generation
length / warm state. Bench gained `--depth-curve`; row names
state depth unconditionally. GPU leg (Zen IQ1_S, tg128, warm):
d0 **69.23 ± 0.12**, d512 48.51 ± 0.11, d2048 27.24 ± 0.11,
d8192 10.01 ± 0.06, d24576 3.72 ± 0.01 t/s — shape matches the
after-fix anchors (d0→d2048 ratio 2.54× vs ~2.5×); d512 reads
−4.9% vs its 51.0 anchor, recorded as a minor deviation.
Branch `yrsa/f16-004-depth-protocol` @ d575e026.

## F16-005 — Decode census → CENSUS_F16_DECODE.md
No true F16 fixture loads, so the closest loadable pair stands
in (SmolLM2 IQ2_M llama + Zen IQ3_XXS qwen3), substitution
stated in the record. Decode-segment shares: at d0 GEMV-class
is **77.1% (llama) / 84.0% (qwen3)** of decode kernel time; at
d2048 attention is #1 on both (**50.9% / 58.2%**), per-dispatch
cost ×7.6 / ×14.1. Zen's once-per-token lm_head-shaped GEMV
(~1.4–1.5 ms/token, 8.2% @ d0) is the F16-052 candidate.
Pockets: Phase 3 = GEMV at d0; Phase 4 = attention depth slope.

## F16-006 — Prefill census → CENSUS_F16_PREFILL.md
Profiled pp rates pp512→8192: SmolLM2 175.87→62.81 t/s; Zen
1242.85→975.43 t/s (peak 1676.84 @ pp2048). Short prompts live
in GEMM + dequant: llama DenseGemm 74.88% @ pp512 on a
dequant→F32 fallback path (dequant tax 11.53%); Zen's
dequantize-to-BF16 is the single largest kernel @ pp512
(27.74%). Long prompts live in attention: 77.37% (SmolLM2) /
51.64% (Zen) @ pp8192. Crossover between pp2048 and pp4096 on
both families.

## F16-007 — GPU precision bounds → PRECISION_BOUNDS_GPU.md
First GPU F16 bounds for gfx1151 (A-047 is CPU-only). F32
accumulate (engine policy): GEMV filed rel bound 1e-5 at all K;
GEMM filed 1.2e-4 @ K=16384 (measured max_rel 5.76e-5);
attention scores max_abs ≤ 6.7e-7 at any T; P·V output max_abs
≤ 4.0e-8 — grade attention output on abs, not rel. Pure F16
accumulate is disqualifying at every K (GEMM max_rel 0.94 @
K=16384): F16 storage, F32 accumulate, no exceptions.

## F16-008 — Serve-vs-bench parity → F16-008_RECORD.md
GATE PASSED, zero named rows, on two control fixtures. 26B-A4B
Q8_0 (F16-002 stack): prose −0.57%, code −0.97%, long +0.79%,
all byte-identical. Zen IQ3_XXS (house build, addendum):
−0.89% / −2.20% / +0.33%, all byte-identical. Findings: the
pinned mainline cannot drive the item-11 extension build; the
extension prompt driver hardcodes a 4096-token session context;
thinking models stream reasoning in `delta.reasoning_content`
— harness fix (think-off both paths) banked @ e767da90 on
`yrsa/f16-008-serve-parity` (base harness 2ea9f640).

## F16-009 — Memory baseline → MEMORY_BASELINE.md
KV B/token (exact header arithmetic, trace-evidenced dtype):
Zen **147,456** (F16 KV) → 4.50 GiB @ ctx 32768; SmolLM2
**393,216** (F32 KV — a finding in itself; F16 KV would halve
it). Weights+KV @ ctx 4096: Zen IQ3_XXS 2.12 GiB, SmolLM2
IQ2_M 2.07 GiB. The 131,072 B/token headline matches neither
fixture (a 32-layer shape) — explained per-shape in the record.
**Caveat carried by F16-014:** the record's MemAvailable
cross-check leg is disputed by CAMPAIGN_STATE (keeper tick
2026-12-02 00:24: the original run's logs show load failure,
so "HIP pool invisible to MemAvailable" is not supported by
that evidence; a corrected re-run was owed/in flight). The KV
and weights figures are unaffected — they are header arithmetic
plus the engine's own size printout. See F16-014_RECORD.md.

## F16-010 — Contention rig → F16-010_RECORD.md
GATE PASSED. Rig: alternating A/B schedule + untouched-type
controls, min-of-medians verdict, ±3% control-drift gate that
withholds verdicts as CONTENTION_SUSPECT. Null gate (binary vs
itself, SmolLM2 IQ1_S): headline ratio **0.9957**, min-of-medians
0.9966, control drift 1.0045, spreads ≤1.54%. Attempt 1 honestly
flagged the first-runs clock ramp and is kept on disk; fixed
with a discarded warm-up run. Engine finding: tg-only
`gufo bench -n` prints no rows on the llama driver.
Branch `yrsa/f16-010-contention-rig` @ e988fd0f.

## F16-011 — Long-generation probe → F16-011_RECORD.md
512 greedy tokens, verdicts by intrinsic metrics (scorer v2;
v1's two bugs found, fixed, recorded). CLEAN: Zen IQ3_XXS
(EOS 144 tok), Zen IQ2_S file (EOS 142 tok). DEGENERATED:
IQ1_S (d4 0.074, two-word loop tail), IQ2_XS (loop_coverage
0.498, period 16), IQ2_M file (loop_coverage 0.936, period 20).
**The Zen F32 oracle itself DEGENERATES on both executors**
(CPU lexical 0.385 word salad; GPU whitespace_ratio 0.770) —
no quant-vs-F32 agreement can be claimed until a
generation-validated F32 reference exists (named gap, Phase 1
inherits the re-run when a true F16 fixture lands).

## F16-012 — Baseline table → BASELINE_TABLE.md
The phase's judging table: **PASS, no empty or estimated
cells** — every cell is measured, carried-and-cited, or a named
row (SmolLM2 d8192/d24576 NOT RUNNABLE, native ctx 8192;
Ministral d24576 TIMEOUT >900 s in depth pre-fill; blocked
fixtures re-probed with exact errors). Headlines: Zen rungs
52–56 t/s tg128 @ d0 (IQ1_S 69.23) converging with F32 to
3.3–3.7 t/s @ d24576 — deep decode is attention-bound and
quant-independent; best prefill 1709.37 t/s (IQ2_S file,
pp2048); SmolLM2 IQ1_S 106.51 @ d0. Greedy archives for all 9
loadable fixtures sha256-pinned in the table §7. Llama bench
mislabels its model column for every model — values keyed by
`-m` path + log name. Branch `yrsa/f16-012-baseline-table`
@ 45c7ce60.

## F16-013 — Extension load surface → LOAD_SURFACE.md
**42 rejection sites** in the gemma4 extension's config.cpp
(30) + weights.cpp (12): PLE 1 · per-layer-width 4 · shape 16 ·
other 21. The single PLE site is config.cpp:201 — but removing
it alone loads a PLE model silently wrong: weights.cpp binds
no PLE tensor at all, and its embedding list excludes F16, so
the F16 ladder rung would next fail at weights.cpp:112.
Phase 1 inherits all three facts, stated whole in §5 of the
record.
