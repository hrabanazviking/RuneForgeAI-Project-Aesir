# F16-062 RECORD — Persistent decode kernel pilot

**Verdict: ADOPT the persistent decode schedule** — as a named
next slice only (below); NO integration in this slice, per the
gate ("no silent adoption"). The pilot's question — can one
persistent launch hold bandwidth where launch-per-layer cannot?
— is answered YES on the pilot pair: **PERSIST is 18–22% faster
per step than EAGER at every depth run, with bit-identical
outputs**, and it holds 184.6–193.4 GB/s against EAGER's
144.0–158.2 GB/s (campaign roofline denominator 242.2 GB/s,
F16-001). GRAPH replay is a wash at pilot scale and GRAPHRC
(capture+instantiate per step, F16-054's AR economics) is a
consistent loss, corroborating F16-054 at small node count.

**Crew:** keeper finisher crew, 2026-12-03 ~01:54–02:00 EST.
The first crew built the standalone pilot 2026-12-02 23:52 EST
and banked nothing (no runs, no verdict); this crew ran it,
found and fixed a pilot bug (Law 5), re-ran, and files here.
Evidence: ~/src/gufo-f16-bench/persist62/ on purpleraider
(smoke_d512*.log = original binary; fixed_smoke_d512*.log,
run_fixed_d{128,512,2048}.log = fixed binary). Standalone HIP
pilot, no extension worktree, no branch, nothing pushed — the
F16-057 standalone-bench pattern.

## The pilot (as built by the first crew)

Pair: gemma4 GLOBAL-family decode attention (D=512, kv_heads=2,
heads=8, G=4) + attn_output GEMV (N=2560, K=4096), F16
weights/KV, L=7 layers, PB=32 persistent blocks, SPLITS=16.
Four modes share the same __device__ functions and reduction
orders: EAGER (scan+merge+GEMV launches per layer per step,
21 launches/step), GRAPH (capture once per step-shape, replay
per step), GRAPHRC (capture+instantiate+launch per step),
PERSIST (one launch total; grid loops steps×layers with a
software grid barrier between attention/merge/GEMV phases).
CLI: `persist_pilot [depth] [steps] [rounds]`, seeded RNG,
built-in fidelity block (1 step per mode into separate buffers
+ a double-precision CPU reference for layer 0) and rotating-
order interleaved timing with discarded warm-ups (F16-010 rig
discipline in spirit). Pins: original source sha256
0a0b908e…, original binary sha256 78380988… (built 23:52:30,
2 s after the source — NOT stale; not rebuilt).

## BUG FOUND + FIXED in the pilot (Law 5) — original binary's
## fidelity FAILS; its timings are not the verdict's basis

Three identical-seed runs of the ORIGINAL binary gave
DIFFERENT fidelity lines each time (nondeterministic):
eager_vs_persist cosine 0.586 / 0.523 / 0.562, eager_vs_graph
0.529 / 0.496 / 0.590, eager_vs_cpu_ref_layer0 cosine
+0.026 / +0.032 / −0.015 (≈0), ndiff = all 17,920 outputs,
every run. Root cause, in scan_block's intra-block wave merge:
the shared array was declared `sa[WAVES][D/WAVE]` (8 floats per
wave) and every one of the 64 lanes wrote its own D-slice
partial `acc[i]` into the same `sa[wave][i]` slots — a
last-writer-wins race conflating the head dimension; wave 0
then merged the survivor's slice. Fix (3 lines, in a COPY —
original source and binary untouched on device):
`sa[WAVES][D]`, write `sa[wave][lane*P+i]=acc[i]`, read
`sa[w][lane*P+i]*c`. Fixed source persist_pilot_fixed.hip.cpp
sha256 c3a17708…, fixed binary persist_pilot_fixed sha256
8fe28833… (same hipcc -O3 road as build.sh). After the fix,
all modes are BIT-IDENTICAL to each other and the fidelity
lines are identical across repeat runs (deterministic).

## Fidelity (fixed binary; the A-111 leg of the gate)

Inter-mode, 1-step buffers, all depths run: **eager_vs_persist
max_abs=0, ndiff=0, cosine=1.000000000; eager_vs_graph
max_abs=0, ndiff=0, cosine=1.000000000** — bit-exact, stronger
than the A-111 band. The four launch strategies compute the
same thing; the timing comparison below is apples-to-apples.

**OPEN FINDING (honest, blocks integration, favours no mode):**
against the pilot's own double-precision CPU reference
(layer 0), the GPU result — shared bit-exactly by ALL modes —
sits at cosine 0.702 (d128) / 0.695 (d512) / 0.738 (d2048),
max_abs 0.0211 / 0.0113 / 0.0049. That is far outside the
F16-007 filed bounds, so ONE side of the pilot's shared math
(the common __device__ functions or the CPU reference itself)
diverges semantically; it is NOT a launch-mode effect and
cannot bias the verdict, but no persistent kernel may be
ported into the extension until it is localized and closed.
It is step 1 of the adoption slice below.

## Interleaved timing (fixed binary; medians of 5 rounds,
## rotating order, warm-ups discarded; steps=300/round-leg,
## GRAPHRC timed over its 60-step cap; all under the flock)

| depth | mode | ms/step | GB/s | vs eager |
|---|---|---|---|---|
| 128 | eager | 1.0450 | 144.0 | — |
| 128 | graph | 1.0461 | 143.8 | +0.11% |
| 128 | graphrc | 1.1188 | 134.5 | +7.06% |
| 128 | **persist** | **0.8150** | **184.6** | **−22.01%** |
| 512 | eager | 1.0976 | 147.1 | — |
| 512 | graph | 1.1006 | 146.7 | +0.28% |
| 512 | graphrc | 1.1648 | 138.6 | +6.12% |
| 512 | **persist** | **0.8591** | **188.0** | **−21.72%** |
| 2048 | eager | 1.2992 | 158.2 | — |
| 2048 | graph | 1.3009 | 158.0 | +0.13% |
| 2048 | graphrc | 1.3713 | 149.9 | +5.55% |
| 2048 | **persist** | **1.0637** | **193.2** | **−18.13%** |

Bytes/step: 150.5 MB (d128), 161.5 MB (d512), 205.5 MB
(d2048). Round spreads are tight (persist rounds within
~1.5% of their median at every depth; the one soft cell is
d2048 round-4 graph/graphrc, which the medians absorb).
Reading: (1) PERSIST's win is consistent and depth-robust —
removing 21 launches/step and the inter-kernel gaps lets the
pair sustain ~185–193 GB/s where eager sustains ~144–158.
(2) GRAPH replay ≈ eager at pilot scale: with only 21
launches/step and ~1.0–1.3 ms of kernel work, the launch gap
is a small fraction — the pilot does NOT reproduce F16-054's
535-launch regime, and its graph numbers must not be read
against F16-054's real-decode result. (3) GRAPHRC's
capture+instantiate tax is visible even at 21 nodes/step
(+0.07 ms/step ≈ +5.6–7.1%), the same sign as F16-054's
≈2.5 ms/token at 535 nodes — the two records corroborate.
(4) Scale honesty: the pilot pair is ~1.0–1.3 ms/step of
synthetic work vs ~46 ms/token for real E4B decode; the
persistent win here is a launch/gap-elimination proof on the
pair, NOT a promised e2e tg gain. The real decode step's
launch census (F16-053: ~535 dispatches/token) is exactly
the regime where the eliminated gaps are larger — and where
the grid barrier's cost across 42 layers must be re-proven.

## What ADOPT means — the named next slice (not done here)

**F16-062A — persistent decode schedule, extension port
(gemma4 GLOBAL family first).** In order:
1. Localize and close the pilot's GPU-vs-CPU-reference
   divergence (cosine ~0.70, above) — or formally supersede
   the pilot kernels by porting the schedule onto the
   extension's already-proven RowSplit/GEMV kernels, stating
   which in the slice record.
2. Port the persistent schedule (one launch per decode step;
   grid loops layers; software grid barrier between
   attention/merge/GEMV phases) for the GLOBAL D=512 family
   decode attention + attn_output GEMV pair in the extension,
   behind a default-off flag (GUFO_PERSIST_DECODE pattern of
   F16-054's GUFO_GRAPH_DECODE), eager fallback loud.
3. Gate: greedy byte-identity vs the eager path on the E4B
   F16 rung + the F16-010 contention rig A/B at d0/d2048/
   d8192 before any default change is even proposed; grid-
   barrier occupancy on gfx1151 proven at 42 layers (the
   pilot proved 7 layers / 32 blocks co-resident).
Nothing in this slice (F16-062) touches the extension tree,
the resident, or any default.

## Discipline

Resident supervisor pid 3270594 (post-F16-045-C recorded pid;
child serving gufo-fixed-aa84aa2e on :18100, 26B-A4B Q8_0 +
MTP) verified alive BEFORE (etime 25:21) and AFTER (etime
29:13) — same pid, never touched; its config and ports
untouched; the transient Ollama :11437 (Skein rig) untouched.
All GPU runs under flock ~/src/.gufo-sr-gpu.lock, one at a
time, in turn with the F16-045-C crews (never preempted;
flock free at every acquisition check). MemAvailable ~83 GiB
at start and end (87,195,776 → 87,075,372 kB); machine up
18 days. No Docker, no services, no hardcoded IPs, README
untouched, no execution-risk flag fired.
