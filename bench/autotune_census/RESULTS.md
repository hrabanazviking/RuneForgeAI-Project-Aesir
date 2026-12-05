# C-1 AUTOTUNING CENSUS — RESULTS (Aesir Speed Commission, 2026-12-05)

Base: unified main @ 28d1922b, branch yrsa/autotune-census, worktree
~/ai/aesir-census-wt, purplelongship (RTX 2060, sm_75). Space +
budget recorded BEFORE searching in bench/autotune_census/SPACE.md.
Evidence: ~/aesir-speed-benchmark/results/autotune-census/ (full
evaluated tables matvec_evals.csv + flash_evals.csv, confirmation
logs, gate logs, pack JSON). Method: M-0 standalone bench (K=12
fresh buffer sets, 5 rounds, median), evolutionary rounds per the
AES-QNT-011 discipline, bitwise divergence-rejection (uint32 compare
of every output element vs the shipped configuration), transactional
winners (paired-interleave confirmation in fresh processes before
winners.json was written).

## 1. Matvec census (50 evals of <=280 budget; converged round 1)

ALL 50 evaluated configurations were BITWISE IDENTICAL to the
shipped default on every shape — zero divergence rejections in the
matvec space (the space was constructed so per-row accumulation
order cannot change; the check verified the construction).

Seed-phase bests vs shipped default (bd128, rpw1, unroll1):
| shape | default us | seed best | seed delta | paired-confirmed delta | verdict |
|---|---|---|---|---|---|
| attn_q 1536x2048 k12 | 29.30 | default | 0 | — | default stands |
| attn_k 1536x256 k12 | 7.65 | default | 0 | — | default stands |
| attn_v 1536x256 k14 | 9.71 | u2 7.68 | -20.9% | **-10.74%** | WINNER |
| attn_output 2048x1536 k12 | 33.64 | u2 31.21 | -7.2% | **-1.43%** | WINNER |
| ffn_gate 1536x6144 k12 | 88.80 | u2 76.51 | -13.8% | **-9.28%** | WINNER |
| ffn_down 6144x1536 k12 | 85.69 | u2 85.42 | -0.3% | **-1.84%** | WINNER |
| ffn_down_big 12288x1536 k12 | 182.48 | bd256 162.36 | -11.0% | **+5.03%** | REJECTED at confirmation |

(u2 = block_matvec_kernel_sched[kind, rpw=1, unroll=2], bd 128.
ffn_up rides ffn_gate's shape entry — identical kind/shape.)
The seed phase overstates gains systematically (sequential evals
drift with GPU clock state); the paired-interleave confirmation is
the number of record. ffn_down_big's bd256 "win" was a seed-phase
drift artifact and is rejected — the default stands on the wide
shape, so LUT row L1-PERF-1's census re-open path does NOT open
from this census (no confirmed wide-shape schedule win).
RPW 2/4 lost everywhere they were tried (S7's hand result,
confirmed systematically). BD 32/64/512 lost on every shape.

## 2. Flash split census (56 evals)

Every non-shipped split count (49 candidates) produced outputs
BITWISE DIFFERENT from the shipped split's output — all rejected
under this slice's divergence rule, as the space record predicted
(a split change re-segments the online-softmax partials). Faster
candidates exist and are recorded as evidence only: width512
count128: 32 splits 36.54 vs shipped-16 40.78 us (-10.4%);
width512 count4096: 96 splits 273.1 vs 64 283.7 (-3.7%); width256
count4096: 64 splits 136.1 vs 32 210.2 (-35.2%). All stay within
the F-1 error class vs the serial reference (max abs err
5.96e-07..2.32e-06). Named row **C1-FLASH-1**: a future slice
under the F-1 fidelity gate (probe + pack, tolerance class) — not
C-1's bitwise rule — may re-propose 512x128->32 and 256x4096->64;
C-1 ships no flash change and the F-1 table stands untouched.

## 3. Integration

CensusConfig (core/census_config.mojo, DP4A/LUT/Flash flag style,
--census on chat + serve CLIs, logged in the session banner).
Gemma4CUDASession.matvec routes the four confirmed shapes to
block_matvec_kernel_sched[kind, 1, 2] at bd128 when census=on;
every other shape keeps the shipped routing byte-for-byte.
Shipped block_matvec_kernel itself is untouched.

## 4. Gate (census ON, flash ON both sides, CP3 method)

- test_gemma4_prefill PASS (262,144 logits bit-exact; session
  census=off — the FP path with the flag OFF is unchanged).
- test_local_protocol PASS.
- Greedy chats (s6 prompt, temp 0): 512 AND 1024 tokens
  BYTE-IDENTICAL census ON vs OFF, two ABBA pairs (4/4 cmp clean).
- Decode marginal (512/1024 wall pairs): OFF 43.5 / 45.4 tok/s,
  ON 44.8 / 44.9 tok/s -> ON ~44.85 vs OFF ~44.4 avg, **+~1.0%,
  inside the run-to-run noise band (flat)**. Standalone per-shape
  wins (~0.7 ms/token arithmetic) do not survive integration at
  material size on this stack.
- 29-doc pack ON: **26/29 parses, 632 entities, failure set
  {1994 malformed, 3188 malformed, 3785 http_error} — identical
  to Checkpoint 3 in every particular**; wall 1,142.9 s (F-1
  1,137.7 s); peak VRAM 3,508 MiB; serve survived in one process.

## 5. Ship verdict — BANKED FLAG-OFF

Gate green but decode flat -> per the slice's ship terms the
dispatch table banks FLAG-OFF (CensusConfig default OFF;
--census on is the opt-in). The winners are real at kernel level
(bitwise-identical, paired-confirmed -1.4%..-10.7% per shape) but
immaterial integrated (+~1.0% +- noise), the same honest class as
L-1's two per-shape wins. Re-open: a stack change that lets the
unroll-2 schedule express more of its standalone delta, or a
future census round over a widened space (e.g. four_matvec tile
geometries) showing an integrated-material winner.

Named rows: **C1-FLASH-1** (above), **C1-DRIFT-1** (sequential
single-process census evals overstate gains under GPU clock drift
— paired-interleave confirmation is mandatory, not decorative:
it killed the ffn_down_big bd256 winner and halved two others),
**C1-WIDE-1** (no confirmed schedule win exists on the
12288-column wide shape in this space; L1-PERF-1 stays closed).

Cleanup: worktree clean; no serves; :11440 free; GPU 1 MiB;
production Ollama (pid 2509) untouched; bifrost.service observed
inactive (state changed during B-1 by another session — not
touched). Clock/governor changes skipped (root prompt).
