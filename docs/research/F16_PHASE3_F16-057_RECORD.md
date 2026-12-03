# F16-057 RECORD — KV layout experiment: head-major group-contiguous

**Slice:** F16-057 (Phase 3). **Verdict: SHAPE-DEPENDENT — do
not adopt** (full verdict + numbers in LAYOUT.md, same folder).
**Banking:** measurement-only — no in-tree code changed, so
nothing is pushed; the local branch `yrsa/f16-057-kv-layout`
(worktree ~/src/gufo-f16-kvlayout57 on purpleraider) sits at the
F16-056 base ad1f90b548198bf0d234d5ece7880972e284a151 with a
clean git status, verified from disk. The experiment lives in
the evidence dir ~/src/gufo-f16-bench/kvlayout57/ (source
kvlayout_scan.hip.cpp + compile logs + run1–run5 logs +
resident_before/after). Resident supervisor pid 3666125 alive
before/after, never touched; all GPU runs under the flock
~/src/.gufo-sr-gpu.lock; MemAvailable ~115 GiB throughout.

## What was measured

The current gemma4 KV layout is token-major —
`cache[slot][kvh][dim]`, stride kv_heads × D per token for one
head's scan (hip/kernels.hip.cpp AttendKeys/RowSplit addressing,
verified in the F16-056 tree). The alternative is head-major
group-contiguous — `cache[kvh][slot][dim]`. A standalone HIP
bench implements BOTH layouts behind a compile-time flag on the
one roadmap family (gemma4), replicating the decode scan's
access pattern exactly: blocks per (head, 1024-token split),
4 waves, wave-strided tokens ascending, F16-056 wide lane loads
(uint4 / __half2), online softmax + weighted V accumulation,
fixed-order merges. Only the address formula differs. Shapes:
E4B F16 rung (sha256
b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3,
re-verified on device) — global D=512, sliding D=256,
kv_heads=2. Depths 2048/8192/24576 per the roadmap. hipEvent
timing, 30 reps, medians; five runs incl. one layout-order swap.

## Headline numbers (scan GB/s; roofline 242.2, F16-001)

- D=512 @24576: token-major 217–218 → head-major 229 (**+5.3%**,
  consistent). @8192: both L2-resident, best runs equal
  (~290–328); token-major unstable in two runs — transient
  machine states, separated by the swap/repeat runs, no claim
  filed. @2048: wash (~92 both).
- D=256 @24576: token-major 219–223 vs head-major 197–204
  (token-major +8–11%; out of envelope — the sliding window
  caps real sliding scans). @8192: head-major a steadier ~196,
  token-major variable up to the same. @2048: wash (~49 both).

**Fidelity: byte-identical in all 6 cells × 5 runs** —
per-(head, split) partials memcmp-equal, max diff 0.

## Gate reading

LAYOUT.md verdict per family = **shape-dependent** for gemma4:
adopt for neither family as a tree-wide flip; the global
family's +5.3% at streaming depth is handed to F16-058 (GQA
group-batched decode) to re-measure inside its per-group kernel,
with named reopen criteria (≥10% end-to-end tg at depth 8192+
on the global family). A filed shape-dependent verdict with
numbers passes this slice's gate per its text.

## Battery

No code changed, so the failure set cannot grow; filed for the
record from the clean worktree build: CPU ctest -L gemma4
**18/18** (ctest_cpu.log in the evidence dir; gemma4.artifact
skipped in the CPU build as usual). GPU battery not re-run —
the tree is byte-identical to F16-056's banked build, whose GPU
battery stands at 36/36 no-model and 35/36 model-backed (sole
failure gemma4.artifact, documented pre-existing).

## Notes

- run1.log is a superseded first design (one block per head, no
  depth splits — occupancy-starved at 2 blocks, 46 GB/s); kept
  on disk, not cited. The split design (runs 2–5) is the filed
  method.
- No execution-risk flag fired this run. The campaign and the
  extension repo stand authorized by Volmarr (2026-11-30 /
  2026-12-01), per Household Law 15.
- Named remainder: the head-major question for the global
  family inside F16-058's group-batched kernel (above).
