# MEMORY_BASELINE.md — F16-009 memory accounting baseline

**Slice:** F16-009 (Phase 0). Same machine/build/fixtures as the
census records. Method: weights from GGUF file bytes + header tensor
arithmetic; KV B/token from header geometry (layers × KV heads ×
head_dim × 2 (K+V) × dtype bytes), cross-checked against
MemAvailable deltas across a load on purpleraider. Contexts
accounted: 4096 and 32768.

## Results

Sources: FIXTURES.md header censuses (geometry + sha256 pins);
rocprofv3 trace signatures (KV dtype); bench logs at
`~/src/gufo-f16-bench/census-f16-009/` (MemAvailable sampled at
0.3 s intervals across full bench runs, resident pid 3666125
verified alive after).

### Weights (resident, = file bytes; engine cross-check ✓)

| Fixture | Bytes | GiB | Engine's own figure |
|---|---:|---:|---|
| SmolLM2 IQ2_M | 614,815,872 | 0.573 | — |
| Zen IQ3_XXS | 1,670,188,736 | 1.556 | bench header prints **1.56 GiB, 4.02 B/param** ✓ |

### KV cache — B/token arithmetic vs the headline shape

KV B/token = 2 (K+V) × layers × KV heads × head_dim × dtype bytes.
KV dtype from trace signatures: Zen decode attention reads
`__half` KV (**F16, 2 B**); the llama driver's StoreKv/Attention
kernels are all-`float` (**F32, 4 B**).

| Fixture | Layers × KV heads × head_dim × dtype | **B/token** | ctx 4096 | ctx 32768 |
|---|---|---:|---:|---:|
| Zen 4B | 36 × 8 × 128 × 2 B | **147,456** | 576 MiB | 4.50 GiB |
| SmolLM2 | 24 × 32 × 64 × 4 B | **393,216** | 1.50 GiB | 12.0 GiB † |

† SmolLM2's native ctx is 8192 (FIXTURES.md); the 32768 column is
arithmetic accounting only, not a runnable configuration.

**Discrepancy vs the task's headline example (131,072 B/token),
explained:** 131,072 = 2 × 32 layers × 8 KV heads × 128 head_dim ×
2 B — neither fixture has that shape. Zen is close (147,456; it has
36 layers, not 32). SmolLM2 is 3× the headline because it is MHA
(32 KV heads) **and** its driver keeps KV in F32 — the F32 KV is
itself a finding: an F16 KV would halve SmolLM2 to 196,608 B/token.

### Activations + scratch

- Scratch: max `Scratch_Size` in any traced dispatch = **28 B**
  (Zen decode + pp8192 traces) — negligible, no scratch pool of
  consequence.
- Activations (arithmetic estimate, labelled as such): one F32
  hidden-state buffer = pp_len × hidden × 4 B — Zen pp8192:
  80 MiB per buffer; SmolLM2 pp8192: 64 MiB per buffer. Prefill
  holds a small multiple of these; decode holds one row (≤10 KiB).

### MemAvailable cross-check — discrepancy explained

Across full bench runs (d2048, tg256) MemAvailable did **not**
drop: 120,328,624 kB before vs min-during within noise of the same
value (logs in census-f16-009/mem_*). On this gfx1151 APU the
engine's HIP allocations come from a pool that does not register
in MemAvailable, so the delta method measures ~0 and **cannot**
cross-check the accounting here — stated plainly rather than
papered over. The weights figure is instead cross-checked against
the engine's own printed model size (1.56 GiB ✓, above), and the
KV figures are exact header arithmetic with trace-evidenced
dtypes.

### Totals (weights + KV, the resident footprint that matters)

| Fixture | @ ctx 4096 | @ ctx 32768 |
|---|---:|---:|
| Zen 4B | 1.556 + 0.563 = **2.12 GiB** | 1.556 + 4.50 = **6.06 GiB** |
| SmolLM2 | 0.573 + 1.50 = **2.07 GiB** | 0.573 + 12.0 = 12.57 GiB † |

## Gate verdict: F16-009 PASS with stated discrepancies

KV B/token matches header arithmetic for both shapes; the
131,072 B/token headline belongs to neither fixture and the
difference is explained per-shape above; the MemAvailable
cross-check is inapplicable on this APU (HIP pool invisible to
MemAvailable) and is replaced by the engine's own size printout.

