# F16-058 RECORD — GQA group-batched decode attention

**Slice:** F16-058 (Phase 3). **Verdict: GATE PASS.**
**Branch:** `yrsa/f16-058-gqa-grouped` @
`a85627904adcf5b09c6392b03afd1cc825adc1b0` (fork ls-remote
verified; base F16-056 `ad1f90b5`, fetch + remote-diff first,
remote branch absent, explicit refspec push). Worktree
~/src/gufo-f16-gqa58 on purpleraider; evidence
~/src/gufo-f16-bench/gqa58/. Resident supervisor pid 3666125
alive before/after, never touched; all GPU runs under the
flock ~/src/.gufo-sr-gpu.lock; MemAvailable ~115 GiB
throughout; GUFO_GRAPH_DECODE off for all A/B (F16-053 B1
honoured). Fixture: E4B F16 rung sha256
b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3,
re-verified on device.

## Shape (read from the tree + config, not assumed)

E4B: heads=8, kv_heads=2 at both head dims — **G = 4** for the
sliding family (D=256, chunk 128) and the global family
(D=512, chunk 512). The roadmap's G=4/G=6 examples are other
families; the one family built here is gemma4 per the roadmap
text, at its actual grouping.

## Audit — where the redundancy was

`RowSplitAttentionKernel` already assigns the G query heads of
one KV head to the waves of one block (head = blockIdx.y*G +
wave%G), but its LDS-staged road (`kStaged`) engaged only at
G == kWaves (8). At G=4 the decode launch ran CW=2 chunks per
block and **every wave streamed the chunk's K and V rows from
global memory for itself** — the same KV bytes issued G=4
times per chunk (L2 absorbed part of it; the issue traffic and
the latency exposure were real). The single-pass
`AttentionKernel` road is one wave per head by construction
and does not serve E4B decode (F16-056); it is untouched.

## Work banked (one file, hip/kernels.hip.cpp, +34/−9)

- `kGrouped = (G == 4 && R == 1 && CW == 1)`: the staged road
  now also engages for the E4B decode instantiation. A new
  `kStageBlockThreads` (= G*kWave = 128 on that instantiation,
  = kBlockThreads everywhere else) drives the staging thread
  count and the rotated-tile load/store strides, which
  previously assumed the staging block is kThreads wide.
- `LaunchSplitAttention` rows==1, G==4: launches
  `RowSplitAttentionKernel<D, G, 1, 1, 1>` with grid
  (1, kv_heads, splits) and G*kWave threads — one chunk per
  block, the block's 4 waves are the group's 4 query heads,
  each 32-key K/V tile is staged **once** into shared memory
  by all 128 threads (the kernel's existing pipelined staged
  flow: next tile's loads issue under the current tile's
  products) and read G times from LDS. The q8_0 cache roads
  (KV-07/KV-09) run through the same staged branches the G=8
  road already used.
- Nothing else changes: prefill (R>1) instantiations, the
  G=2/G=8 groupings, the merge kernel, and every arithmetic
  expression are untouched.

**Fidelity (A-111): NO reduction-order change.** Per head, the
scores, online-softmax order, and accumulations are the split
kernel's own, in the same order, over the same values; only
the load source for K/V tiles changes (global → LDS copy of
the same bytes). Proven end-to-end: greedy `gufo prompt`
(64 tokens, seed 42) on the E4B F16 rung is byte-identical
between the F16-056 binary and the new binary, modulo the
[Model Load] timing banner (prompt_base.log / prompt_new.log
in the evidence dir).

## Gate

### KV-side traffic

By construction, issued global KV loads per chunk fall by
exactly G=4: one staged load of each tile per block replaces
one full stream per wave. (rocprofv3 PMC DRAM counters —
TCC_EA_RDREQ[_32B] and the TCC_EA0_* namings — are **not
exposed on gfx1151** by this rocprofv3 build: "Unable to find
all counters … Found: []", pmc_run.log in the evidence dir.
The counter leg is therefore evidenced by the issued-load
accounting, the micro-bench, and kernel times, stated
plainly rather than dressed as a counter read.)

Micro-bench (evidence gqa58_scan.hip.cpp / scan_base.log;
replicates the decode scan's access pattern and arithmetic in
both variants, only the load source differs; partials
**memcmp-identical, max diff 0, in every cell**):

| shape | A: per-head waves | B: group LDS | reading |
|---|---|---|---|
| D=512 @8192 | 0.932 ms (issued 144 GB/s) | 0.325 ms (103 GB/s unique) | B 2.87× |
| D=512 @24576 | 0.609 ms (issued 661 GB/s) | 1.283 ms (78 GB/s unique) | B 0.48× — bench artefact, see below |
| D=256 @1024 | 0.065 ms | 0.039 ms | B 1.70× |
| D=256 @8192 | 0.104 ms | 0.056 ms (298 GB/s unique) | B 1.85× |

The bench's B is deliberately naive (no load/compute
pipelining); its @24576 regression did **not** reproduce in
the production kernel, whose staged road pipelines the next
tile's loads under the current tile's products — the
production numbers below govern.

### Production kernel time (rocprofv3 kernel trace, F16-004
protocol, bench -p 128 -n 256 -r 1, last-255-forwards segment,
agg58.py; profiler-inflated absolutes, same-method A/B)

| kernel | d8192 before | d8192 after | d24576 before | d24576 after |
|---|---|---|---|---|
| RowSplit<256> µs/tok | 1610.5 | **658.1 (−59%)** | 1611.1 | **667.3 (−59%)** |
| RowSplit<512> µs/tok | 2083.8 | **1132.6 (−46%)** | 5172.5 | **3166.6 (−39%)** |

### tg (bench, alternating A/B, same binaries)

| depth | before (F16-056 binary) | after | delta |
|---|---|---|---|
| 0 | 21.09 / 21.08 | 21.67 / 21.68 | **+2.7%** |
| 8192 | 20.49 / 20.43 | 21.27 / 21.23 | **+3.9%** |
| 24576 | 19.15 / 19.12 | 20.35 / 20.34 | **+6.3%** |

The gate asks for tg at depth 8192 to improve: **20.46 →
21.25 t/s**, with the attention kernel's time down ~half.
End-to-end decode is not attention-only, so the kernel-side
~2× lands as +3.9% at 8192 and +6.3% at 24576, where the
attention share is larger.

## F16-057 hand-off — head-major inside the grouped kernel

Re-measured as instructed, by the numbers above: the grouped
kernel's staging loads already take each KV byte exactly
once, in sequential uint4 order across the block — the
sequential-stream property F16-057's +5.3% head-major cell
rested on — without a cache-layout flip. F16-057's reopen
criteria (≥10% **end-to-end tg** at depth 8192+ on the global
family from head-major reads) are **not met** (+3.9% @8192,
+6.3% @24576 for the whole group-batching change, of which a
layout flip could only ever be a part). **The layout question
stays closed**; token-major stands.

## Battery (gqa58 build)

- CPU ctest -L gemma4: **18/18** (ctest_cpu.log).
- GPU ctest -L gemma4 (no model): **36/36 exit 0**
  (gpu_battery.log).
- GPU model-backed (E4B F16 rung): **35/36** — sole failure
  gemma4.artifact, the documented pre-existing failure
  (gpu_model.log). Failure set unchanged, no growth.
- GPU build exit 1 solely from the two documented
  pre-existing core-side qwen test targets (same class as
  F16-048/F16-056).

## Notes

- No execution-risk flag fired this run. The campaign and the
  extension repo stand authorized by Volmarr (2026-11-30 /
  2026-12-01), per Household Law 15.
- Named remainders: (1) the single-pass AttentionKernel road
  remains one-wave-per-head — it does not serve E4B decode and
  its shapes are the prefill-fallback class; a group-batched
  single-pass variant is a separate slice if a family that
  decodes through it is ever admitted. (2) Prefill (R>1)
  G=4 blocks still stream per wave across CW=2 chunks; the
  staged prefill road exists only at G=8 (KV-11/KV-12 roads
  govern prefill). (3) DRAM PMC counters on gfx1151 remain
  unavailable to rocprofv3 — if a future profiler build
  exposes TCC counters, the issued-traffic claim here is the
  first thing to re-verify with them.
