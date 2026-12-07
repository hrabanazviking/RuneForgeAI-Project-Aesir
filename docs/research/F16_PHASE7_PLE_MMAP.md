# F16-123 — mmap / page-cache strategy for the PLE table

**Verdict: keep the PLE table explicit-resident. Do NOT adopt the
mmap-resident strategy on UMA.** Warm, the two are indistinguishable;
under memory pressure with a cold page cache the mmap path collapses
(159x slower gathers, 651,512 major faults for 200k gathers) while the
explicit-resident path pays one sequential load and then gathers at
full speed with zero faults. On UMA the device-resident copy is also
not extra memory in any meaningful sense: the file pages and the
resident copy draw on the same 128 GB pool, so mmap "saving" the
5.64 GB copy buys nothing and rents it back as fault risk.

## What was measured (purpleraider, gfx1151, 2026-12-07)

The engine has no mmap PLE path: `DeviceModel::Upload` copies
`per_layer_token_embd` out of the GGUF reader's mapping into a
device-resident allocation (`up.Copy`), and both PLE consumers
(`PleGatherPerLayerEmbeddings`, the F16-096 fused projection) read
device pointers. Implementing a device-side mmap path was judged out
of slice scope (it needs a host-pointer gather kernel plus a fallback
for every non-UMA build), so per the slice rule the verdict comes
from a real measured prototype: `extensions/gemma4/tools/ple_mmap_probe.cpp`
performs the engine's exact access pattern — one F16 row gather
(10,752 cols x 2 B = 21,504 B) per token, token stream a fixed LCG
over the 262,144-row vocab — against (a) an explicit-resident buffer
(pread of the whole tensor, the host mirror of `up.Copy`) and (b) an
`mmap(MAP_SHARED)` of the GGUF left in the page cache. Evidence:
`~/src/gufo-f16-bench/mmap123/logs/` on purpleraider.

Table: `per_layer_token_embd.weight`, F16, [10752, 262144],
5,637,144,576 B at file offset 1,357,998,976 in
gemma4-e4b-heretic-housetuned.F16.gguf.

### No pressure (MemAvailable ~121 GB)

| path | load | gather pass 0 | gather pass 1 (warm) | faults |
|---|---|---|---|---|
| resident | 0.99 s (5.30 GiB/s) | 17.64 GiB/s | 17.76 GiB/s | 0 maj |
| mmap | none | 11.72 GiB/s | 18.32 GiB/s | 53,206 min / 0 maj pass 0, then 0 |

Warm parity: mmap 18.32 vs resident 17.76 GiB/s — the UMA trade the
literature warns about does not exist while the pages are cached.

### Under pressure (88 GiB anonymous hog held hot + resident supervisor alive; MemAvailable 121 -> 28.7 GB)

- mmap, cache still warm: 11.78 / 18.46 GiB/s, 0 major faults — the
  hog alone did not evict the GGUF pages.
- mmap, page cache dropped (`posix_fadvise DONTNEED` on the GGUF,
  hog still up): **53.90 s for 200k gathers (0.07 GiB/s),
  651,512 major faults** — every gather faulted pages back from the
  vault NVMe at random offsets, with readahead windows evicted
  before use. Two repeats after partial re-warm: 3.36 / 3.34 s,
  1,954 major faults each — still 10-15x off warm pace. (The
  fadvise drop after the first run was only partial: the kernel
  kept most re-faulted pages, which is itself the point — cache
  residency under pressure is the kernel's choice, not the engine's.)
- resident, cache dropped, hog up: load 1.85 s sequential at
  2.84 GiB/s (vault streaming ceiling, cf. F16-122), then gathers
  17.21 / 17.47 GiB/s, **0 major faults, 0 minor faults**.
- Engine end-to-end (production resident path, F16-122 build,
  `gufo bench -p 128 -n 128 -r 2`, GPU flock): tg128 **21.29 ± 0.22**
  under the hog vs **21.88 ± 0.01** without — a stable -2.7%;
  pp128 1122.31 vs 1142.39 (-1.8%). Model load under pressure 7.21 s
  (cold cache + contention) vs ~0.9-1.0 s warm.

## Fidelity

Probe mode `both` memcmp'd every gathered row between the two
storages: **0 mismatches over 400,000 gathers** (200k x 2 passes
unpressured + 200k under pressure). The strided FNV checksum was
identical in every mode and pass (`24a7f4fc56c4de30`). Identical
gathered bytes feed identical math, so engine outputs are identical
both ways; the production-path greedy sanity check ("The capital of
France is", t 0) answered "Paris" as in the F16-122 record.

## Gate

PASS with verdict filed: fault counts and tg stability under
pressure measured above. Recommendation stands as the verdict;
re-open only if a future platform separates device memory from the
page-cache pool (discrete GPU), where the mmap trade is real.

## Named remainders

- No device-side mmap gather kernel was built; if a discrete-GPU
  port ever wants this strategy, the probe + this file are the
  starting evidence, and the kernel is its own slice.
- The first cold-cache mmap run's 651,512 major faults include
  kernel readahead waste; the exact split between row pages and
  readahead pages was not instrumented.
