# F16-125 — Fragmentation endurance (Phase 7)

Hours of mixed loads/unloads fragment arenas; F16's big blocks fragment worst.
This slice churns real load/unload cycles across the E4B ladder and measures
whether the footprint returns to baseline afterwards. Gate: footprint returns
to baseline ±2% after churn; any leak found is a bug-law fix.

## Method (evidence: ~/src/gufo-f16-bench/frag125/ on purpleraider)

- Leg A — process churn: 210 fresh-process `gufo bench -p 128 -n 32 -r 1`
  cycles, round-robin over the five engine-supported ladder rungs
  (F16, Q8_0, Q6_K, Q5_K_M, Q4_K_M — 42 cycles each). Each cycle is a full
  model load, generation, and process exit (arena destroyed). A sampler
  thread recorded GTT used (`mem_info_gtt_used`) and MemAvailable every
  0.5 s; idle footprint was sampled 10 s before cycle 1 and 20 s after the
  last cycle. Per-cycle idle GTT/MemAvailable were also recorded in the gaps.
- Leg B — in-process churn: one side serve (F16, 2 sessions, ctx 32768)
  served 60 mixed greedy requests (short prose / long repeated prompt /
  short list, 20 each). GTT was recorded after load, after the 60 requests,
  and after 10 s idle.
- Ladder note: Q3_K_M and Q2_K rungs are deterministically refused at load
  by the gemma4 extension (`tensor blk.0.attn_q.weight has unsupported
  format Q3_K`; Q2_K likewise) — they cannot churn, so the churn ladder is
  the five supported rungs. An initial 7-rung attempt confirmed this on
  every Q3_K_M/Q2_K cycle and was discarded (kept as cycles_attempt1_7rung).

## Results — gate PASS, no leak, no fragmentation retention

Leg A: 210/210 cycles exit 0 with a tg32 result.

| footprint (idle) | before | after churn | change |
|---|---|---|---|
| GTT used | 90,054,656 B | 87,957,504 B | −2,097,152 B (−2 MiB, a decrease) |
| MemAvailable | 121,040,492 kB | 121,144,192 kB | +103,700 kB (+0.09%) |
| Used memory (MemTotal − MemAvailable) | 6,356,040 kB | 6,252,340 kB | −1.63% |

Per-cycle idle GTT showed no upward drift: first-10 mean 90,059,162 B,
last-10 mean 87,957,504 B. Final idle state (after Leg B) was identical:
GTT 87,957,504 B, MemAvailable 121,179,220 kB. Per-rung tg32 first-5 vs
last-5 means moved ≤1.3% on every rung (F16 22.38→22.30, Q8_0 34.75→34.49,
Q6_K 43.38→42.99, Q5_K_M 44.87→44.77, Q4_K_M 47.75→47.12) — no degradation
accumulates across the churn.

Leg B: GTT after load 18,638,565,376 B → after 60 requests 18,648,428,544 B
(+9,863,168 B, +0.053%, a one-time first-use arena growth), unchanged after
10 s idle and flat between requests 20 and 40 (18,648,551,424 →
18,648,428,544 B). 60/60 requests succeeded; greedy outputs were
deterministic — exactly 1 distinct output per request kind across its
20 repeats. No defect found; nothing to fix under the bug law.

## Verdict

PASS. After 210 mixed load/unload cycles plus 60 in-process serve requests,
every footprint measure sits at or below its baseline (used memory −1.63%,
within the ±2% gate; idle GTT lower than baseline, not higher). F16's big
blocks do not retain fragmented footprint across churn on this tree.
