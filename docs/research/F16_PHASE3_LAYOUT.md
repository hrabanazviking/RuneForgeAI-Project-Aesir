# LAYOUT.md — F16-057 KV layout verdict (gemma4, the F16 rung family)

**Question (roadmap F16-057):** does a head-major group-contiguous
KV layout — `cache[kvh][slot][dim]`, each head's token rows stored
contiguously — beat the current token-major layout —
`cache[slot][kvh][dim]` — on decode scan bandwidth at depths
2048 / 8192 / 24576?

**Verdict: SHAPE-DEPENDENT — do not adopt.** The alternative wins
one in-envelope cell (global family, depth 24576, +5.3%), loses
the sliding family's deep cell by 8–11% (a cell real sliding
decode never reaches — the sliding window caps its scan), and is
a wash everywhere else once transient machine states are separated
from layout effects. A cache-layout flip touches the write path
(QkvPost), prefill, the q8_0 split-plane stores, snapshot/restore,
the sliding ring, and shared-KV reads; a ±5% single-cell win does
not pay for that migration. The one real win is handed to
F16-058 (GQA group-batched decode), whose per-group reads are
exactly the access pattern head-major serves — it should
re-measure head-major inside its own kernel for the global
family before this question is reopened.

## Method

Standalone HIP scan bench (evidence: `~/src/gufo-f16-bench/
kvlayout57/kvlayout_scan.hip.cpp`, runs `run2.log`–`run5.log` on
purpleraider; run1 was a superseded 2-block design, kept on
disk). The bench replicates the gemma4 decode scan's access
pattern exactly: one block per (KV head, 1024-token split) —
RowSplit's split structure — 4 waves per block, wave w takes
tokens w, w+4, … ascending; each lane loads its P = D/64 slice
of the token's K and V rows with the F16-056 wide loads (uint4
for P=8, __half2 pairs for P=4); online softmax (m, l) and
weighted V accumulation per wave, waves and splits merged in
fixed order. The ONLY difference between the two kernels is the
address formula. Shapes are the E4B F16 rung's (fixture sha256
b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3,
re-verified on device): global layers D=512, sliding layers
D=256, kv_heads=2 both. Timing: hipEvent, 30 reps after 3 warm,
median reported; bytes counted = K+V bytes scanned. Five runs:
two normal order, one layout-order-swapped, two repeats.

**Fidelity: BYTE-IDENTICAL in every cell of every run** —
per-(head, split) partials (acc, m, l) memcmp-equal between
layouts, max diff 0. Layout only, as the gate requires.

## Numbers (scan GB/s, medians; roofline 242.2 from F16-001)

### Global family — D=512, kv_heads=2 (row = 1 KiB/head)

| depth | token-major | head-major | reading |
|---|---|---|---|
| 2048 | 91.4–92.3 | 91.7–92.7 | wash (4 blocks; latency-bound) |
| 8192 | 83–298, unstable | 290–328, stable | both L2-resident (32 MiB set); best runs equal — no reproducible difference |
| 24576 | 217.1–218.4 | 229.1–229.4 | **head-major +5.3%**, consistent |

### Sliding family — D=256, kv_heads=2 (row = 512 B/head)

| depth | token-major | head-major | reading |
|---|---|---|---|
| 2048 | 49.3–49.7 | 49.2–49.3 | wash |
| 8192 | 160–195, variable | 196.0–196.6, stable | head-major steadier; best token-major ≈ head-major |
| 24576 | 218.6–222.8 | 196.6–203.5 | token-major +8–11% — **out of envelope**: the sliding window caps real sliding scans far below this depth |

## Reading of the evidence

- At DRAM-streaming depth (24576; 96 MiB at D=512, past L2) the
  global family's purely sequential per-head stream beats the
  2 KiB-strided token-major stream by a consistent ~5%. The
  sliding family reverses: its 1 KiB stride streams at full
  roofline (~220 GB/s) while the head-major stream loses
  ~10% — with only 2 KV heads the head-major regions are short
  streams that under-use DRAM parallelism across splits.
- At 8192 the whole KV set is ~32 MiB (D=512) and L2-resident
  across reps: both layouts exceed the DRAM roofline, and
  token-major's occasional collapses (medians 83–164 in two
  runs, 298 in another) tracked transient machine states, not
  layout — the order-swapped run and the final repeat put
  token-major at head-major's level. No claim is filed on the
  unstable cells beyond "no reproducible difference".
- At 2048 the scan is latency/occupancy-bound (~90 GB/s at
  D=512, ~49 at D=256) in both layouts; layout is not the lever
  at shallow depth.

## Cost side (why +5% in one cell does not adopt)

Token-major is load-bearing across the tree: QkvPost writes a
new token's heads as one contiguous row; prefill appends rows;
the q8_0 split-plane layout (kv_cache_format.hpp, layout v2) is
defined per row; snapshot/restore and the continuation adapter
copy rows; the sliding ring indexes slot = key % ring inside a
token-major region; shared-KV tail layers read the source
layer's rows. Head-major is writable in each place, but every
one is a separate correctness surface, and the fidelity bar is
byte-identical end-to-end. That migration is justified by a
uniform win, not by +5% in one family at one depth.

## Hand-off

- **F16-058** (GQA group-batched decode): evaluate a head-major
  (or group-major) read inside the group-batched kernel for the
  **global family only**, where this slice measured the win and
  where per-group reuse already restructures the reads.
- Reopen criteria for a full flip: a group-batched or split-K
  kernel that shows ≥10% at depth 8192+ on the global family
  with head-major reads, measured end-to-end (tg), not in a
  scan micro-bench.
