# L-1 LUT dequant — standalone bench results (2026-12-05, purplelongship, sm_75)

Method: M-0 (K fresh buffer sets, back-to-back launches, one sync;
set-0 output compared BITWISE vs the FP kernel in the same binary).
Full record: campaign LUT_DEQUANT_SLICE.md.

| shape | FP us | LUT us | bitwise |
|---|---|---|---|
| attn_q 1536x2048 Q4_K shfl | 33.44 | 40.52 | identical |
| attn_output 2048x1536 Q4_K shfl | 33.35 | 39.98 | identical |
| ffn_gate 1536x6144 Q4_K shfl | 88.04 | 108.80 | identical |
| ffn_down 6144x1536 Q4_K shfl | 92.46 | 111.97 | identical |
| ffn_down 12288x1536 Q4_K shfl | 182.21 | 175.18 | identical |
| attn_k 1536x256 Q4_K heap | 9.32 | 8.77 | identical |
| attn_v 1536x256 Q6_K coef | 9.25 | 7.61 | identical |

Max err 0.0 on every shape. Integrated: chat greedy 512/1024
byte-identical ON vs OFF; pack ON 26/29, 632 entities, failure
set {1994, 3188, 3785} = Checkpoint 3; decode marginal ON
32.6 vs OFF 35.6 tok/s. Verdict: bit-exact, no material gain ->
banked flag-OFF (default OFF), the DP4A-FD pattern.
