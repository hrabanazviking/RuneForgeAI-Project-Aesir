# Phase 0 baseline re-issued in roofline terms (F16-063)

Source: ~/src/gufo-f16-bench/baseline/results.json (F16-012, bins gufo-f16-verify@1266de51 / gufo-f16-p0@d575e02).
Roofline denominator: 242.2 GB/s pure READ (F16-001). Decode eff. GB/s = GGUF file bytes x tg / 1e9 (upper-bound bytes/token for dense fixtures; see header of make_baseline_roofline.py).

## Decode (tg128) -- effective GB/s and % of roofline

| model | file GB | d0 t/s | d0 GB/s | d0 %roof | d512 GB/s | d2048 GB/s | d8192 GB/s | d24576 GB/s |
|---|---|---|---|---|---|---|---|---|
| zen_iq2_s | 1.42 | 52.12 | 73.9 | 30.5% | 57.7 | 35.9 | 13.8 | 5.2 |
| zen_iq2_xs | 1.35 | 55.61 | 75.3 | 31.1% | 57.3 | 35.0 | 13.3 | 5.0 |
| zen_iq2_m | 1.51 | 52.91 | 80.1 | 33.1% | 61.3 | 38.3 | 14.7 | 5.6 |
| zen_iq3_xxs | 1.67 | 52.4 | 87.5 | 36.1% | 67.1 | 42.5 | 16.2 | 6.1 |
| zen_f32 | 16.10 | 21.46 | 345.4 | 142.6% | 307.8 | 235.5 | 122.5 | 53.8 |
| smol_iq2_m | 0.61 | 91.21 | 56.1 | 23.2% | 48.9 | 36.4 | -- | -- |
| smol_iq1_s | 0.41 | 106.51 | 43.9 | 18.1% | 37.7 | 26.6 | -- | -- |
| ministral_q4km | 2.15 | 54.03 | 116.0 | 47.9% | 106.4 | 84.8 | 48.7 | -- |

## Prefill -- weight-traffic GB/s (lower bound; weights once per pass)

| model | pp512 GB/s | pp2048 GB/s | pp4096 GB/s | pp8192 GB/s |
|---|---|---|---|---|
| zen_iq2_s | 3.59 | 1.18 | 0.48 | 0.17 |
| zen_iq2_xs | 3.26 | 1.10 | 0.45 | 0.16 |
| zen_iq2_m | 3.74 | 1.24 | 0.50 | 0.18 |
| zen_iq3_xxs | 4.12 | 1.36 | 0.55 | 0.20 |
| zen_f32 | 7.74 | 1.93 | 0.93 | 0.43 |
| smol_iq2_m | 0.27 | 0.05 | 0.02 | 0.00 |
| smol_iq1_s | 0.18 | 0.04 | 0.01 | 0.00 |
| ministral_q4km | 0.50 | 0.11 | 0.04 | 0.01 |
| zen_iq1_s | 2.57 | 0.86 | 0.35 | 0.12 |

Reading: on the file-size proxy the quantized dense fixtures sit at 18-48% of roofline at d0 -- they are not bandwidth-saturated at these sizes; the proxy falls with depth because KV/attention traffic is not in the numerator. The zen_f32 row exceeds 100%, which falsifies the proxy for F32: its 16.10 GB file includes the full embedding matrix, of which decode streams only the lm_head side plus one gathered row per token, so file bytes overstate F32 bytes/token. Exact per-kernel bytes require shape attribution, which is what the F16-063 dashboard does for the E4B F16 rung (9.288 GB/token shape-derived vs 14.94 GB file).

*(VM-side copy filed by the keeper 2026-12-03 from the on-device original in ~/src/gufo-f16-bench/dash63/.)*
