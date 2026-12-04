F16-073 AUDIT (base Ugla main 8399adb3, extensions/gemma4)
E4B config (GGUF header parsed on device): sliding_window=512, D_sliding=256, heads=8, kv_heads=2 (G=4), 42 layers, pattern (5 sliding,1 global)x7 = 35 sliding / 7 global.

Window bounding, by path (file:line in the base tree):
1. RowKeys (hip/kernels.hip.cpp:566-577): per-row lo = position+1-window when position+1>window, hi=min(position+1,key_limit). Every attention road derives its key range from RowKeys or the equivalent formula.
2. Split/decode road LaunchSplitAttention (hip/kernels.hip.cpp:1617-1640): min_lo from first_position+1-window; splits = ceil(max_hi/chunk) - floor(min_lo/chunk), chunk=SplitChunk(256)=128. For rows=1 at depth>=512: splits is 4 or 5 (window/chunk=4, +1 when lo is not chunk-aligned). NOT depth-growing: at depth 32768 a full scan would need 256 splits.
3. RowSplitAttentionKernel: begin=max(base,block_lo), end=min(base+C,block_hi) per split block; tile loop runs [begin&~31, end) - at most 31 pre-window slots per split are loaded as zeros and masked (score set -INF when key<lo[r] or key>=hi[r], softmax step). Per-row masking also covers batched rows whose block union range exceeds an individual row window.
4. Single-pass AttentionKernel (hip/kernels.hip.cpp:795-822): AttendKeys over [RowKeys.lo, RowKeys.hi) only.
5. WMMA prefill (hip/attention_wmma.hip.cpp:220-221): same lo formula per row.
6. Ring: executor RingSlots = sliding_window + max_rows, rounded to 256 (hip/executor.cpp:204-207); sliding layers allocate min(ring, max_context) slots (hip/executor.cpp CacheBytes) - storage is window-bounded too, not depth-sized.
7. F16-056 recon holds: RowSplit<256> was filed "flat by window construction"; this audit re-derives it from the current tree (post F16-058 G=4 staging, F16-071 telemetry) - the staged grouped road reads the same [begin,end) range; staging does not widen the scan.

Residual waste found (quantified, not fixed - see record for reasoning):
- Tile alignment: up to 31 zero-masked slots at the start of each split chunk's tile range (begin&~31), i.e. <=31/512 = 6.1% of one window in the worst alignment, and the split count alternates 4/5 by lo alignment (the 5th split is clipped by begin/end to the partial chunk only). Removing it would require unaligned tile starts in a kernel whose staging assumes 32-key tiles - a restructure risk far above the <=6% ceiling, and the masked slots load zeros from registers/LDS staging checks, not extra DRAM reads of out-of-window KV (load() returns zero without a cache read when key<begin or key>=end; in-tile pre-lo keys inside [begin,end) are the only ones actually read, <=127 in the leading chunk when lo is mid-chunk - those are read once and masked).
  Precise bound: keys actually read from cache per (row,head) = up to hi - (base of first split) <= 512 + 127 = 639 worst alignment, typical 512-543. This is chunk-alignment overhead inherent to the split design, bounded and depth-independent.
- Batched (verify/prefill split) rows share block tiles over the union range: excess per row <= (rows-1) keys + alignment, bounded by kSplitRows, depth-independent.
No full-scan waste exists on any sliding road. The slice deliverable is therefore the measured gate proof (timed E4B-shape sweep in attention_ops_test) - no fabricated fix.
