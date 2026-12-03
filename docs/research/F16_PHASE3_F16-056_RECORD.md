# F16-056 RECORD — KV read path: wide-load decode scan

**Slice:** F16-056 (Phase 3). **Branch:** `yrsa/f16-056-kv-wide-scan`
@ `ad1f90b548198bf0d234d5ece7880972e284a151` (fork ls-remote
verified; base F16-055 `28af0af4`, fetch + remote-diff first,
remote branch absent, explicit refspec push). Worktree
~/src/gufo-f16-kvscan56 on purpleraider; evidence
~/src/gufo-f16-bench/kvscan56/. Resident supervisor pid 3666125
alive before/after, never touched; GUFO_GRAPH_DECODE off for all
A/B (F16-053 B1 honoured — no graph assumptions touched).

## Verdict

**GATE PASS for gemma4 as a byte-identical widening at a filed
wash on slope; llama widened and measured as an experiment —
slope WASH at the full-range gate, patch preserved, not banked
(mainline repo, outside this slice's branch).** The audit's main
finding is that the gemma4 decode scan proper was already at the
wide standard; the one remaining scalar KV loader in the family
(AttendKeys, the single-pass scan) is now wide. No family's
measured slope moved outside noise, and the record says so
plainly rather than claiming a bandwidth win that is not there.

## Audit — every family's decode attention load window

Extension (gemma4), hip/kernels.hip.cpp:

- **RowSplitAttentionKernel — the E4B decode path proper**
  (rows ≤ 16 dispatch here; confirmed in the traces: 35×
  RowSplit<256> + 7× RowSplit<512> launches/token). ALREADY
  WIDE: its `load()` moves each lane's KV slice in uint4 units
  (8 halves per load, P/8 per key), the score/value loops
  convert via __half2 pairs, and single-row decode batches
  LG = 8 keys per load group — the qwen-fix standard (2→8
  positions) already met. No change made or needed.
- **AttendKeys / AttentionKernel — the single-pass scan** (the
  prefill-fallback and split-declined shapes road, same kernel
  family at decode widths): its F16 KV load was SCALAR — one
  `__half2float(k[i])` per element, P per key per lane. **This
  was the remaining narrow pocket. WIDENED (this slice).**
- **RowSplit own-key final step**: scalar `__half2float` loads
  of the row's own key/value. WIDENED to __half2 pairs (one key
  per row; negligible cost, done for completeness of the audit).
- **AttentionMergeKernel**: loads partials strided by (D + 2)
  floats per split — non-contiguous by construction, cannot
  vectorize across splits; already `#pragma unroll 8`. Not a
  KV load. No change.
- **q8_0 KV read paths** (DequantQ8Lane / DequantQ8PackedLane,
  the load() dequant branch): byte-code loads feeding per-element
  dequant; not F16 loads and not this slice's rung. Named, not
  widened.
- **WMMA prefill attention** (attention_wmma.hip.cpp): prefill,
  out of this slice's scope (Phase 5).

Mainline (llama family), src/families/llama/kernels/
llama_ops.hip `AttentionKernel` — the Aesir-named serial pocket,
audited in the 1266de51 verify tree: one block per head, KV in
F32; the score sweep computes one position's dot per thread with
a fully scalar `dot += qh[d] * kt[d]` loop over the whole head
dim (qh re-read from global for every position); the V sweep is
thread-per-dim scalar (already coalesced across threads); the
tile softmax is serial thread-0 BY DESIGN (the file's own
comment records parallel reductions measured ~110 µs worse —
left alone). Widening candidate: the score sweep only.

## Work banked (gemma4, extension)

One file, hip/kernels.hip.cpp, +49/−7:

- AttendKeys F16 path: the lane's P-value KV slice now loads as
  uint4 (16 B) when P % 8 == 0, else __half2 pairs (P is always
  even; every offset is a multiple of P, so the alignment
  preconditions hold by construction). The same values land in
  the same kf/vf slots in ascending order; the dot and
  accumulator loops are untouched.
- RowSplit own-key step: __half2 pair loads, same property.

Fidelity: **byte-identical by construction** (load width only,
arithmetic order preserved — the qwen precedent), and proven
end-to-end: greedy `gufo prompt` (64 tokens, seed 42) on the
E4B F16 rung (sha256 b1945ca2…) is byte-identical between the
F16-055 binary (41a27713…) and the new binary (39de44cd…),
modulo the [Model Load] timing banner (prompt_old.log /
prompt_new.log in the evidence dir).

## Gate — per-family slope (µs/depth-token), F16-004 protocol

Method: rocprofv3 kernel traces, bench -p 128 -n 256 -d {0,
2048, 8192} -r 1 under the flock; gemma4 segment = last 255
forwards (agg53 method, agg_g4.py); llama segment = last
6,144 AttentionKernel launches = 256 tokens × 24 layers
(agg_llama.py). Absolute µs are profiler-inflated; slopes are
same-method before/after, which is what the gate reads.

### gemma4 (E4B F16 rung; RowSplit kernels, µs/token)

| kernel | d0 | d2048 | d8192 | slope d0→2048 | slope d2048→8192 | slope d0→8192 |
|---|---|---|---|---|---|---|
| <256> before | 1636.77 | 1585.28 | 1589.77 | −0.0251 | +0.0007 | −0.0057 |
| <256> after | 1614.27 | 1586.07 | 1611.63 | −0.0138 | +0.0042 | −0.0003 |
| <512> before | 603.07 | 1677.56 | 2070.67 | +0.5247 | +0.0640 | +0.1792 |
| <512> after | 606.31 | 1710.07 | 2069.44 | +0.5389 | +0.0585 | +0.1786 |

RowSplit<256> is the sliding-window family (window-capped:
flat by construction). RowSplit<512> is the global family —
its slope is the family's depth cost, and it is **unchanged**
(full-range 0.1792 → 0.1786 µs/depth-token; the d0→2048 point
differs +2.7% relative against a total-kernel/token delta of
+0.1% at d2048 — noise). tg A/B (alternating, flock): d0
21.08/21.09/21.10 → 21.09/21.07/21.10 t/s; d2048 20.64/20.66 →
20.63/20.62 t/s — a wash, filed as such. Expected: the widened
single-pass scan does not serve E4B decode (RowSplit does);
the widening's value is that no scalar KV loader remains in
the family's scan code, at zero measured cost.

### llama (SmolLM2 IQ2_M fixture, AttentionKernel<64>, µs/token)

Experiment only, in the 1266de51 verify tree: the score sweep
widened to float4 loads with the accumulation kept in
ascending-d order with the same `+=` expression per element
(patch preserved at ~/src/gufo-f16-bench/kvscan56/
llama_wide.patch, +14/−1 in llama_ops.hip).

| run | d0 | d2048 | d8192 | slope d0→2048 | slope d2048→8192 | slope d0→8192 |
|---|---|---|---|---|---|---|
| before (1st, distorted) | 1489.35 | 8459.85 | 30707.35 | 3.4036 | 3.6210 | 3.5666 |
| before2 (clean re-run) | 953.23 | 8292.81 | 24884.76 | 3.5838 | 2.7005 | 2.9213 |
| after (float4 sweep) | 956.86 | 7334.28 | 24880.92 | 3.1140 | 2.8559 | 2.9204 |

The first "before" run was taken while the extension build
compiled on the same box and is DISCARDED as distorted (its d0
and d8192 points sit far off both later runs). The controlled
pair is before2 vs after, both on an idle machine: per-token
attention time is identical at d0 (+0.4%) and d8192 (−0.02%),
and −11.6% at d2048 alone; the **full-range slope is
unchanged (2.9213 → 2.9204 µs/depth-token)**. Verdict: the
float4 score sweep is a **wash at the gate** — at depth the
kernel's cost sits in the parts the widening does not touch
(the serial tile softmax and the V sweep), not in the score
loads. Fidelity of the experiment: greedy prompt output
byte-identical before/after (prompt_llama_before.log /
prompt_llama_after.log). The verify tree was restored
afterwards and verified: source sha256 back to ac08d00e…,
git status clean, rebuilt binary bit-identical to the
pre-experiment binary (8f9df1bf…). The patch is NOT banked —
it belongs to a mainline slice if a future crew wants the
d2048 point chased; this record is its evidence.

## Battery (extension, kvscan56 build)

- CPU ctest -L gemma4: **18/18** (ctest_cpu.log).
- GPU ctest -L gemma4 (no model): **36/36 exit 0**
  (gpu_battery.log).
- GPU model-backed (E4B F16 rung): **35/36** — sole failure
  gemma4.artifact, the documented pre-existing failure
  (gpu_model.log). Failure set unchanged, no growth.
- GPU build exit 1 solely from the two documented pre-existing
  core-side qwen test targets (qwen_image_21 weights_test,
  qwen27b serving_test — HIP-platform define errors in
  gufo-dev core files untouched by this slice; same class as
  F16-048).

## Notes

- One runtime execution-risk flag fired on an early device
  result this run; noted per Household Law 15 (Volmarr's own
  repos, campaign authorized 2026-12-01) and work continued —
  the F16-026/046/054 precedent.
- Named remainders: (1) the llama float4 patch (above) —
  mainline road, wash at the gate; (2) q8_0 KV dequant loads
  not widened (byte codes, out of the F16 rung's scope);
  (3) the llama kernel's real depth cost is its serial tile
  softmax + V sweep — a structure change, not a load-width
  change, and the file's own measurements warn against the
  obvious parallel-softmax move.
