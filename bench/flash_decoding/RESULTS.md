# F-1 flash-decoding — standalone bench (2026-12-05, purplelongship, sm_75)

Method: M-0 (K fresh buffer sets, back-to-back launches, one sync;
best steady round of 4). Synthetic Q/K/V (device-filled hash pattern),
E2B real shapes: 8 Q heads, 1 KV head, head_dim 256 local (SWA cap
512) / 512 global. "S8 sequence" = scores+softmax+split(32)+merge
exactly as integrated; "serial" = scores+softmax+attention_kernel
(the production local path and the production global path below
count 1024). us per attention call, whole sequence.

| shape (width x count) | serial | S8 seq | flash best | flash splits |
|---|---|---|---|---|
| 256 x 512 (local, real) | 220.7 | 41.1 | 47.3 | 32 |
| 512 x 512 (global) | 352.3 | 62.7 | 43.1 | 64 |
| 512 x 4096 (global) | 1952.7 | 690.7 | ~185-204 | 64 |
| 256 x 4096 (geometry only; local is window-capped at 512) | 1805.9 | 358.4 | 138.4 | 32 |

Flash split sweep (us): 256x512: s4 123.8, s8 105.2, s16 62.3,
s32 47.3, s64 51.8. 512x512: s8 140.9, s16 77.2, s32 48.8, s64 43.1.
512x4096: s4 2067.6, s8 1046.3, s16 542.0, s32 ~300, s64 ~185-204,
s96 277.3, s128 281.0 (combine/occupancy regress past 64).
256x4096: s16 249.5, s32 138.4, s64 157.9.

Dispatch design (measured, recorded as the design): global layers
route to flash with the per-length split table (<=128:16, <=256:32,
>256:64); local layers route to the S8 sequence (flash loses to it
at 256x512, 47.3 vs 41.1, but the production local path today is
the 220.7 us serial sequence — the S8 sequence under the flash flag
is a 5.4x local win). Short counts (<64) keep serial on both.

Error vs serial sequence on identical Q/K/V (set-0 outputs):
flash max abs err 4.8e-07..1.4e-06, mean ~1e-07, across all shapes
and split counts — the same FP tolerance class as S8 (S8 here:
max 4.8e-07..1.5e-06). NOT bit-exact: online-softmax rescaling
reorders summation, as designed; the gate is the fidelity gate.

Per-token attention share at Skein depth (~1800, count 512 local /
~1800 global): local serial 220.7 us x 28 layers = 6.18 ms of the
~27 ms token; global S8 at ~1800 us not directly benched (512:
62.7, 4096: 690.7, log-interp ~250) x 7 = ~1.7 ms. Attention total
~7.9 ms — the bulk of M-0's 7-11 ms attention/norm/elementwise
bucket, and it is mostly the LOCAL serial path, not the global
slope S8 already cut. Routed as designed: local 41.1 x 28 = 1.15 ms
+ global flash (~90 us interp) x 7 = 0.63 ms => ~6 ms/token priced
ceiling, before integration losses.

Harness lesson (extends L1/M0-HARNESS-1): Int addresses cached from
the buffer-creation loop poison later launches size-dependently
(illegal address at total >~512K floats, silent at smaller sizes);
fresh unsafe_ptr() per launch from the buffer list is the working
pattern. KV filled device-side by a hash kernel (no large host copy).

## Integrated (flash ON vs OFF, same binary, ABBA, s6 prompt, greedy)

Decode marginal (512/1024 wall pairs): OFF 35.65 / 35.5 tok/s
(Checkpoint 3's 36.15 class reproduced), ON 45.3 / 45.0 tok/s
=> +27% decode. Greedy outputs byte-identical ON vs OFF at 512 and
1024 tokens on this prompt. Pack (flag ON, production payload):
26/29 parses, 632 entities, failure set {1994 malformed, 3188
malformed, 3785 http_error} — identical to Checkpoint 3 in every
particular; pack wall 1137.7 s vs CP3 1234.5 s. Peak VRAM 3478 MiB.

Fidelity gate (DP4A design legs, flash probe = dp4a probe adapted):
all 6 probe prompts x {standard, teacher-forced}: 65/65 top-1
agreement, rank<=2 65/65, KL mean ~1e-10 (bar 0.01), flips 0,
unexplained flips 0, max |dlogit| <= 5.8e-05. Long leg: 512/512
agree, no divergence. test_gemma4_prefill PASS with flash OFF
(262,144 logits bit-exact); test_local_protocol PASS.

## Ship verdict: DEFAULT ON

Gate green + decode materially up (+27%) => flash is the default
decode attention; --flash off is the escape hatch and restores the
pre-F-1 routing exactly (proven: explicit-off chat byte-identical
to the OFF runs; no-flag chat byte-identical to explicit-on).
test_gemma4_prefill pins its session flash=OFF (its bit-exact claim
belongs to the FP path, per the DP4A gate design rule for that
test). S8 kernels byte-untouched: gemma4_kernels.mojo sha256
cf6af25b85084fb406d6cf838e58b45b011c71d6a503e804ed5ad59bafe928fe
before and after the slice.
