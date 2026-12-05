# C-1 — EVOLUTIONARY AUTOTUNING CENSUS: SPACE + BUDGET (recorded BEFORE searching)

Slice C-1 of the Aesir Speed Commission, on unified main @ 28d1922b
(branch yrsa/autotune-census, worktree ~/ai/aesir-census-wt,
purplelongship, RTX 2060 sm_75). Volmarr's blanket implementation
permission (2026-12-05 ~00:42 EST) covers this slice. Commission
standard: speed AND accuracy rise together, or it does not ship;
this census searches SCHEDULE ONLY — any configuration that changes
a single output bit is rejected, not tolerated.

## Matvec space (FP block_matvec path, kinds 12 Q4_K + 14 Q6_K)

The shipped default is: one warp per row, block_dim=128 (4 warps per
block), block loop sequential, grid = ceil(rows*32/128).

Axes (all launch-geometry / tiling / occupancy only; per-row
accumulation order is the shipped order by construction):
- BD  block_dim        in {32, 64, 128, 256, 512}   (warps per block 1..16)
- RPW rows per warp    in {1, 2, 4}  (a warp computes RPW rows
  sequentially, each row's full block loop in the shipped order)
- U   block-loop unroll in {1, 2}   (unrolled iterations still
  accumulate strictly in ascending block order into one chain)

Shapes (M-0's real E2B decode shapes, real tensors from the staged
heretic blob sha256 b458a896..., /tmp/m0 extracts):
  attn_q 1536x2048 k12 | attn_k 1536x256 k12 | attn_v 1536x256 k14 |
  attn_output 2048x1536 k12 | ffn_gate 1536x6144 k12 |
  ffn_down 6144x1536 k12 | ffn_down_big 12288x1536 k12
(Q5_K/kind 13 has no E2B decode shape; not censused.)

## Flash-attention space (flash_attention_kernel + combine)

Axis: split count S in {8, 16, 24, 32, 48, 64, 96, 128}, at
width 512 x count {128, 256, 512, 1024, 4096} and width 256 x
count {512, 4096}. Shipped table (flash_split_count): width 512:
count<=128:16, <=256:32, >256:64; width 256: <=128:8, <=256:16,
>256:32. NOTE: a split-count change re-segments the online-softmax
partials, so flash candidates are ALSO held to this slice's bitwise
rule against the shipped split's output (see Discipline) — the
error-vs-serial-reference in the F-1 tolerance class is recorded
for every candidate as evidence for a possible future gated slice,
but it does NOT make a candidate shippable in C-1.

## Hard exclusions (by name / by construction)
- The packed-Turing schedule family — EXCLUDED BY NAME (forgotten
  verdict: it lost all 28 speed cases on this card; AESIR_
  ARCHAEOLOGY_FOR_GEMMA4.md). No packed_turing_* kernel is touched
  or measured.
- Any parameter that changes arithmetic order or values: matvec
  split-K across warps (reorders the FP accumulation chain),
  reassociating unrolls, fast-math flags — all out of the space.
- DP4A / MMVQ approximate paths (Q8-activation classes): their own
  gates own them; not census space.
- Clock/governor changes: skipped (root prompt), conditions
  identical across compared runs, per the brief.

## Discipline (the AES-QNT-011 autotuner pattern)
- Evolutionary rounds: seed = shipped default + its one-axis
  neighbours; each round mutates the current per-shape best by one
  axis step; winners are kept only if (a) outputs BITWISE IDENTICAL
  to the shipped default's outputs on the bench shape (uint32
  compare of every output element — divergence-rejection, no
  tolerance) and (b) faster on the median.
- Timing: M-0 method — K=12 fresh buffer sets, back-to-back
  launches, one sync per round, 5 rounds, MEDIAN round rate.
- Transactional winners: a per-shape winner is written to the
  results cache (winners.json) only after an independent
  confirmation re-measure in a fresh process reproduces both the
  bitwise identity and a faster median.
- The FULL evaluated-config table is recorded, not just winners.

## Budget (stated up front)
- Matvec: <= 40 configs per shape x 7 shapes = <= 280 evals
  (seed 8/shape + <= 3 evolutionary rounds).
- Flash: 8 splits x 7 (width,count) shapes = 56 evals + shipped-
  split references + serial references.
- Stop at budget OR at convergence (a full round with no
  improvement on any shape), whichever first.
