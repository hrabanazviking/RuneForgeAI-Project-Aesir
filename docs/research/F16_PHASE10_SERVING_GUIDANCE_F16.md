# SERVING_GUIDANCE_F16.md — Operator guidance for Ugla / Gufo F16 serving

**Slice:** F16-175 (Phase 10). **Date:** 2026-12-11 EST.
**Machine of record:** purpleraider (ROG Flow Z13, gfx1151, 128 GB
unified memory). **Tree of record:** Ugla main @
`ac80679384066534e8f5b13881eddf94d0321031` (the final tree of
FINAL_TABLE.md, F16-174).

**Rule of this document (the slice gate):** every recommendation
below cites the slice record it comes from, with that record's
actual numbers. Nothing here is folklore, extrapolation, or a
number carried from memory. Where the campaign filed **no**
evidence on a topic, this document names the gap instead of
writing guidance — see §7.

---

## 1. Rung choice per job

### 1.1 The E4B ladder — F16 vs Q8_0 vs Q4_K_M

All three housetuned E4B rungs load, serve, and grade
**FAITHFUL** on the current tree (ITEM11_ANSWER.md addendum,
after F16-029 landed quantized PLE; F16-029_RECORD.md). The
measured trade-off (bench tg128, warm, `-r 3`; footprints from
the serve harness):

| Rung | Weights (file) | tg128 d0 | tg128 d24576 | Peak footprint (serve) | A-111 grade |
|---|---:|---:|---:|---:|---|
| F16 | 14,942,970,048 B (13.92 GiB) | 20.11 ± 0.02 t/s | 18.24 ± 0.02 t/s | ≈15.94 GiB | FAITHFUL |
| Q8_0 | 7,972,724,928 B (7.43 GiB) | 32.25 ± 0.07 t/s | 27.82 ± 0.02 t/s | ≈9.44 GiB | FAITHFUL |
| Q4_K_M | 5,302,272,192 B (4.94 GiB) | 44.00 ± 0.37 t/s | 35.26 ± 0.11 t/s | ≈7.66 GiB | FAITHFUL |

Source: ITEM11_ANSWER.md (F16-028 table + F16-029 addendum);
per-rung gate detail in F16-029_RECORD.md (Q8_0 serve decode
31.39 / 31.13 / 30.36 t/s prose/code/long, long prefill
2216.86 t/s; Q4_K_M serve decode 42.69 / 41.89 / 39.89 t/s,
long prefill 2615.60 t/s; both probes CLEAN).

**Guidance:**

- **Default rung: E4B F16.** This is Volmarr's decided word
  (2026-12-02), carried in the campaign records as "DEFAULT
  RUNG = F16 remains Volmarr's decided word" (F16-042_RECORD.md)
  and "the decided-default E4B F16 rung" (F16-044_RECORD.md).
  F16 is the rung the item-11 answer recommended when it was
  the only rung that loaded (ITEM11_ANSWER.md, F16-028), and
  the F16-029 addendum's revised speed recommendation (Q4_K_M
  as speed candidate) explicitly changed **no** default — the
  decision remained Volmarr's, and his word stands on F16.
- **Choose Q4_K_M when raw decode speed or footprint is the
  job:** 44.00 t/s at d0 and 35.26 t/s at d24576 — the fastest
  rung at every depth — at ≈7.66 GiB peak, roughly half the
  F16 footprint (ITEM11_ANSWER.md addendum; F16-029_RECORD.md).
- **Choose Q8_0 as the middle course:** 32.25 t/s at d0,
  27.82 t/s at d24576, ≈9.44 GiB peak (same sources).
  Caution: the one measured speculation **loss** in the
  campaign is on this rung — see §3.4 before enabling MTP for
  Q8_0 long generations.
- **Depth behaviour favours all three rungs:** the F16 rung's
  decode curve is nearly flat (20.11 → 18.24 t/s, d0 → d24576,
  ITEM11_ANSWER.md), and the quant rungs hold the same shape
  (Q8_0 32.25 → 27.82; Q4_K_M 44.00 → 35.26). No rung needs a
  depth-based exclusion on speed grounds.
- **PLE ladder loadability (final tree):** all three rungs
  load and generate through the gemma4 extension path on the
  final tree (FINAL_TABLE.md §6: F16 rc=0, model load 4.07171 s,
  output ` Paris.`; Q8_0 rc=0, load 2.89728 s; Q4_K_M rc=0,
  load 1.98012 s). The baseline LOAD-BLOCKED state (F16-012 §6)
  is closed.

### 1.2 The resident's model — Gemma-4-26B-A4B Q8_0

The resident does **not** serve the E4B ladder as its default:
its default model is `gemma-4-26B-A4B-it-heretic.Q8_0.gguf`,
unchanged by the F16-045R redeploy (F16-045R_RECORD.md, D4 —
Change B, the default-rung/model change, was **not** executed).
Its serving numbers:

- **Spec-off serve parity (F16-165, integrated tree):** bench
  tg 40.98 / 41.15 / 39.46 t/s vs serve tg 40.86 / 40.72 /
  39.56 t/s (prose / code / long; depths 61 / 49 / 3,473),
  deltas −0.29% / −1.04% / +0.25%, **18/18 rows byte-identical**
  across all fixtures (F16-165_RECORD.md; carried in
  FINAL_TABLE.md §4). Serve and bench are interchangeable for
  this model — quote either.
- **MTP on (the resident's actual configuration):** the
  F16-042 rehearsal measured decode 57.04 / 98.21 / 99.38 t/s
  (prose / code / long) with draft proposed/accepted
  241/126, 275/207, 58/38. The F16-045R post-flip clean rerun
  on the current build measured 56.25 / 99.12 / 93.54 t/s at
  the same depths, all byte-identical to the runbook's
  expected values (F16-045R_RECORD.md §6, T4).
- **Prefill (resident path):** 2,778.9 t/s at depth 3,473 in
  the F16-042 rehearsal (MTP config); the F16-045R annex
  measured serve-path spec-off prefill 1,909.8 t/s @ depth 481,
  2,361.3 @ 2,078, 2,491.8 @ 4,016 (F16-045R_RECORD.md, speed
  annex — different depth/configuration from the rehearsal
  figure; both are stated with their conditions, neither is a
  delta against the other).

**Guidance:** for resident-class work, run the 26B Q8_0 with
MTP on — that is the configuration every resident number above
was measured under, and §3.1 gives its acceptance economics.
For E4B-class work, the ladder guidance in §1.1 applies.

### 1.3 Current resident build (operational note)

The resident currently runs **Ugla main @ ac806793**
(`gufo-main-ac806793`, sha256 `0eefc889…`), flipped
2026-12-10 22:02:56 EST by F16-045R; supervisor pid **3207193**.
The **rollback window is open until 2026-12-13 22:03 EST**
(F16-045R_RECORD.md, close-out). Until that window closes or
Volmarr closes it, treat the resident's build as provisional:
the rollback target is `gufo-fixed-aa84aa2e` via removal of
drop-in 60, per the same record.

---

## 2. Context budgets

### 2.1 KV cost per token (F16-009, header arithmetic)

KV B/token = 2 (K+V) × layers × KV heads × head_dim × dtype
bytes, with trace-evidenced dtypes (MEMORY_BASELINE.md,
F16-009; carried unchanged in FINAL_TABLE.md §5 — model
geometry did not change across the campaign):

| Fixture | Geometry | KV B/token | KV @ ctx 4096 | KV @ ctx 32768 |
|---|---|---:|---:|---:|
| Zen 4B (all rungs) | 36 layers × 8 KV heads × 128 head_dim × 2 B (F16 KV) | **147,456** | 576 MiB | 4.50 GiB |
| SmolLM2 (both rungs) | 24 × 32 × 64 × 4 B (**F32 KV** — a finding in itself) | **393,216** | 1.50 GiB | 12.0 GiB (arithmetic only — native ctx is 8192) |

Weights + KV totals (same source): Zen 4B **2.12 GiB @ ctx
4096, 6.06 GiB @ ctx 32768**; SmolLM2 **2.07 GiB @ ctx 4096**.

**Guidance:**

- Budget KV from the table, not from the weights file: at ctx
  32768 the Zen KV (4.50 GiB) is ~2.9× its IQ3_XXS weights
  (1.556 GiB).
- SmolLM2's F32 KV costs 393,216 B/token — an F16 KV would
  halve it to 196,608 B/token (MEMORY_BASELINE.md). Do not
  plan SmolLM2 contexts above its native 8192: FINAL_TABLE.md
  §2b records d8192/d24576 as **NOT RUNNABLE** for SmolLM2
  (depth + tg128 would exceed the model context).
- Ministral-3-3B Q4_K_M has **no KV B/token figure**: its
  driver's KV dtype was not trace-evidenced in F16-009, and
  FINAL_TABLE.md §5 names the cell NOT MEASURED rather than
  estimating it. Budget Ministral by weights (2.00 GiB) plus
  measured footprint only — see the gap note in §7.
- The E4B ladder's KV B/token was **not re-derived** by
  F16-174 (FINAL_TABLE.md §5, named row). For E4B memory
  planning use the measured serve footprints in §1.1 and the
  measured MemAvailable deltas in §5 — not a per-token formula.

### 2.2 TTFT by prompt length (F16-170)

E4B F16, side serve instance, streamed, cache off (every cell
a full cold prefill), median of 3 (F16-170_RECORD.md; carried
in FINAL_TABLE.md §7):

| Admitted tokens | Client TTFT median | Effective prefill |
|---:|---:|---:|
| 516 | 211.83 ms | 2,447 tok/s |
| 1,034 | 367.34 ms | 2,819 tok/s |
| 2,056 | 765.15 ms | 2,691 tok/s |
| 4,100 | 1,553.09 ms | 2,642 tok/s |
| 8,202 | 3,233.82 ms | 2,538 tok/s |
| 16,392 | 7,053.60 ms | 2,325 tok/s |
| 24,582 | 11,448.94 ms | 2,148 tok/s |
| 32,772 | 16,416.54 ms | 1,997 tok/s |

**Guidance:**

- Plan first-token latency from this table: ~0.21 s at ~0.5k
  tokens, ~1.55 s at ~4k, ~3.23 s at ~8k, ~16.4 s at ~32k.
  No length got slower vs the Phase 0 baseline (−37.5% to
  −61.5% vs the Zen IQ3_XXS control at the four matched
  lengths; F16-170_RECORD.md).
- Effective prefill peaks at 1,034 tokens (2,819 tok/s) and
  declines monotonically to 1,997 tok/s at 32,772 (−29%
  across the range — the long-length attention slope,
  F16-170_RECORD.md). Long-prompt jobs should expect the
  decline, not the peak rate.
- Same-fixture anchor check: against F16-028's Phase-0 serve
  point (E4B F16, 6,323 tok, TTFT 2,498.95 ms,
  ITEM11_ANSWER.md), the current tree is flat (−1.4%
  interpolated, within noise; F16-170_RECORD.md).

### 2.3 Prefix cache (F16-166)

E4B F16, PLE, F16 KV, RAM cache at its default (F16-166_RECORD.md;
carried in FINAL_TABLE.md §7):

- Exact repeat of a 2,476-token prompt: **TTFT 936.0 ms cold →
  2.3 ms warm**; prefill 934.19 ms → **0 ms** (2,476/2,476
  tokens restored from RAM, 100,546,240 bytes in 2.01 ms).
- Shared prefix, new suffix (2,478 tokens): 2,048 tokens
  restored, only the 430-token remainder prefilled —
  205.67 ms vs ~935 ms cold.
- Responses byte-identical across cold / RAM-restored /
  cache-disabled (sha256 `8cc15759b7bb…`); capture health
  clean (zero `capture_failed`, zero `snapshot_skipped`).

**Guidance:** workloads that repeat a long prefix (fixed
system prompts, shared documents) should keep the RAM prefix
cache **on** (its default) and send the shared prefix verbatim
— the repeat cost is ~2 ms of restore instead of a full
prefill. Note the resident's own cache setting as deployed:
`GUFO_CACHE_RAM_BYTES=8589934592` (drop-in 57, carried
unchanged through F16-045R; F16-045R_RECORD.md §3).

### 2.4 Depth-curve behaviour (decode vs depth)

From FINAL_TABLE.md §2 (final tree, tg128):

- **Zen quant rungs:** d0 51–54 t/s class (IQ1_S 71.04) →
  d8192 37.7–44.6 t/s → d24576 25.0–27.6 t/s. The baseline's
  deep-depth collapse is gone: at d8192 the quant rungs gained
  ≈3.8–4.5× over F16-012 (9.7–10.0 → 37.7–44.6 t/s) and at
  d24576 ≈6.8–7.4× (3.7 → 25.0–27.6 t/s). Zen F32 at d24576:
  3.34 → 15.39 t/s (4.6×).
- **Ministral-3-3B Q4_K_M:** 54.17 (d0) → 22.43 (d8192) →
  **10.50 t/s at d24576** — the cell that was TIMEOUT at
  baseline (900 s harness cap) now completes all three
  repetitions at ~667 s wall each (FINAL_TABLE.md §2b).
- **SmolLM2:** flat vs baseline within ±1% at every comparable
  depth (IQ2_M 91.57 / 79.35 / 58.67 t/s at d0 / d512 / d2048).

**Guidance:** deep-context decode on the final tree is a
usable regime, not a cliff — but it is still a slope. Budget
Zen-class decode at ~25 t/s (not ~52 t/s) when contexts run
near 24k, and Ministral at 10.50 t/s near 24k.

---

## 3. Speculation settings per class

### 3.1 MTP on the resident class — 26B-A4B Q8_0 (SPEC_BASELINE)

AR vs MTP, resident-exact serve config, greedy (SPEC_BASELINE.md,
F16-101; carried in FINAL_TABLE.md §8):

| Class | Depth | AR decode | MTP decode | MTP Δ | Proposed / accepted | Accept rate |
|---|---:|---:|---:|---:|---:|---:|
| prose | 61 | 41.00 t/s | 56.89 t/s | +38.8% | 241 / 126 | 52.3% |
| code | 49 | 40.96 t/s | 98.29 t/s | +140.0% | 275 / 207 | 75.3% |
| long | 3,473 | 39.87 t/s | 97.96 t/s | +145.7% | 58 / 38 | 65.5% |

Pooled acceptance by position: 590 proposed / 463 accepted =
**78.5%**, with **no acceptance collapse with position**
(positions 0–1 are the lowest at 70.8% / 72.3%; positions 2–8
run 79–95%). Per-class confirmation (DEPTH_CURVE.md, F16-104):
position 2 acceptance is 70.0–88.9% on every class — the
claimed 82% → 27–33% position-2 collapse is **REFUTED** on
this engine, and **no depth-cap change is warranted**: the
incumbent configuration (provider cap 15 + calibrated policy)
stands (F16-104 §4; draft-length discipline per SPEC_DELTA.md
§3: creative optimal N=2, factual optimal N=4, code monotonic
with cap 15 best — the serve default is best-or-tied on every
class).

**Guidance:** MTP **on** for the 26B class, at the shipped
default (cap 15 + calibrated policy). Expect the gain to be
class-dependent: modest on prose (+38.8%), large on code and
long (+140.0% / +145.7%).

**Fidelity price, stated beside the speed:** MTP output is
**not** byte-identical to AR on every row. SPEC_BASELINE.md
§6 (finding F16-101-1): prose and long identical, the **code
row differs** reproducibly (AR `3660cae2…` vs MTP
`3390f085…`, a near-tie greedy flip at character 531). The
resident's gated canonical body for the MTP code row is the
MTP value `3390f085…` (F16-045R_RECORD.md, speed annex). If a
job requires AR-byte-exact output, run it spec-off and pay
the AR rates in the table above.

### 3.2 MTP on the E4B F16 rung (SPEC_DELTA / F16-105)

Completion tok/s, AR → MTP (SPEC_DELTA.md §2, source
F16-105_RECORD.md):

| Class | AR | MTP | Ratio | Acceptance |
|---|---:|---:|---:|---:|
| prose | 11.68 | 34.67 | **2.97×** | 73.39% (320/436) |
| code | 18.69 | 39.27 | **2.10×** | 76.35% (310/406) |
| long | 7.05 | 13.66 | **1.94×** | 75.22% (173/230) |

SPEC_DELTA.md's ship posture at F16: **MTP/combined ON for
speed** (1.94×–2.97× at the F16 rung, plus +12.8…+20.0% from
batched verify, F16-108 via SPEC_DELTA.md §2), **prompt-lookup
ON** where a lookup surface exists (see §3.3's gap — on the
serve surface it does not). Fidelity: MTP is not
byte-identical to AR on 7 of 9 rung/class pairs (F16-105 via
SPEC_DELTA.md §5); prompt-lookup is byte-identical on 4 of 4
(F16-106 via SPEC_DELTA.md §5).

**Guidance:** on the E4B F16 rung, MTP on for speed-critical
work in all three classes; spec-off when the job's contract
is byte-identity with the AR path.

### 3.3 The PLE-drafter 0-acceptance naming (F16-167) — read carefully

F16-167's continuation matrix found the **E4B (PLE) drafter
accepts 0 drafts** in its spec-on cells: cycles **0/14, 0/15,
0/15, 0/15**, identical after both checkpoint restores —
while the 26B drafter in the same matrix accepts normally
(cycles 3/14, 2/15, 0/15, 5/15). F16-167 names this "the E4B
heretic target's known behaviour with the stock E4B MTP head"
and uses the drafted counts as the fidelity signal (the
restored cycles reproduce them exactly, including the zeros).
FINAL_TABLE.md §8 carries the same naming.

This sits beside §3.2's measured E4B MTP gains (F16-105,
acceptance 73–76%) — the two records measure **different
configurations**: F16-105's sweep is the serve-path MTP leg
of its own protocol; F16-167's cells are fixed-length MTP
chains (`DraftPolicy::kFixed`, `kMaxDraftTokens`) driven
through the ContinuationAdapter harness. This guidance does
not reconcile them beyond stating both, because no filed
record does.

**Guidance:** do not assume E4B speculation gains transfer
across harnesses. Before relying on E4B MTP in a new serving
shape, check the drafted/accepted counters in the serve log
(F16-111 telemetry makes acceptance observable per backend ×
sampling class in serve — SPEC_DELTA.md §5): if acceptance
reads 0, the configuration is in the F16-167 regime and is
paying speculation's cost for no drafts.

### 3.4 The one losing class (SPEC_DELTA §4)

**Q8_0 rung, long class: AR 32.50 → MTP 10.07 t/s = 0.31× —
speculation LOSES** (F16-105 sweep via SPEC_DELTA.md §4).
Acceptance on that leg was 72.44% (163/225), so the loss is
not an acceptance collapse; the source record's caveat stands
unsoftened (the leg was re-run at 18:42 and its AR counterpart
is anomalously fast against its sibling legs' pattern; the
ratio is recorded as measured, not explained away).

**Guidance:** for Q8_0-rung long generations, default to
spec-off until that leg is re-measured on a quiet window —
SPEC_DELTA.md §6 names exactly that re-measurement as the
remainder for any future Q8_0 speculation work.

### 3.5 Prompt-lookup — GAP-F16-040-1 (no serve numbers exist)

**No prompt-lookup tok/s or acceptance number exists for the
serve path, and none is quoted here.** GAP-F16-040-1 stands:
core removed serve-side lookup; SPEC_BASELINE.md §4
re-verified it on current main with exact errors — serve
`--speculative lookup` is refused at load ("Gemma 4 HTTP
models support only MTP speculative decoding on this API"),
and the bench/prompt drivers reject the same backend name at
parse time (`Error: speculative backend 'lookup' is not
supported`, rc=2), contradicting the serve error's own claim
that lookup "is served by the bench/prompt/chat drivers".
The only lookup activity measurable today is inside the MTP
cycle (22 copied tokens per 170 cycles, SPEC_BASELINE.md §2).

What does exist is the bench/prompt-class evidence in
SPEC_DELTA.md §2 (F16-106): lookup beats AR **2.45×** on
repetition-heavy text (52.429 vs 21.385 t/s, 161/161 = 100%
acceptance) and is neutral-positive (+0.24%…+1.87%) on
repetition-free text, byte-identical on all 4 classes.

**Guidance:** do not configure serve-side prompt-lookup —
there is no surface that accepts it. Where lookup is
available (the F16-106 surfaces), it is free on
repetition-free text and worth 2.45× on repetitive text.
Re-open criterion (GAP-F16-040-1, unchanged): a core slice
restoring a lookup backend, or Volmarr directing lookup's
return.

### 3.6 Graph decode — opt-in, default OFF (F16-054)

Graph-captured decode is **byte-identical** to eager (tokens
equal, final logits memcmp-equal; F16-054_RECORD.md) but is a
measured **loss** in the autoregressive pattern: d0 graph
20.16/20.03/20.02 vs eager 21.13/21.13/21.08 t/s (**−5.2%**);
d2048 graph 19.34/19.35 vs eager 20.64/20.64 (**−6.3%**).
Cause, from the same record: autoregressive decode visits a
new position every step, so every step pays capture +
instantiate of a ~535-node graph (≈2.5 ms/token) against a
≤1.6 ms/token launch-overhead prize. It therefore ships
**opt-in, default off** (`GUFO_GRAPH_DECODE=1`); with the flag
unset the binary matches the base within noise (21.10 vs
21.13; 20.64 vs 20.60).

Two composition limits from F16-167: graph decode **never
engages on a continuation session** (dense targets: the
hooks/fences gate refuses per-forward, loudly; expert
targets: the dense-only construction gate,
`GraphDecodeRequested() && !model.config().HasExperts()`) —
a session that can be checkpointed cannot be graph-decoded,
by design.

**Guidance:** leave graph decode **off** for autoregressive
serving. The measured win case is re-evaluated positions
(snapshot restore + re-decode, repeated scoring), where one
capture serves many replays — proven correct in F16-054, but
a replay-only tg at scale was **not measured and is not
claimed** there. Any future graph work should land
device-resident position first (F16-054's named remainder).

### 3.7 Final-tree speculation fidelity (F16-169, via FINAL_TABLE §8)

On the final tree, streamed == non-streamed byte-identically
at all 3 depths × {spec off, MTP on} (F16-169), and
continuation is byte-identical across {PLE, non-PLE} ×
{spec on, off} (F16-167). Streaming is not a fidelity risk
on either speculation setting.

---

## 4. Throttle / multi-tenant notes (F16-171)

Mixed-workload fairness, E4B F16 side instance: 1 × 32k-deep
stream (32,772 admitted prompt tokens, 256-token generation)
+ 4 × short streams, medians over 12 short streams per
condition (F16-171_RECORD.md; in-tree FAIRNESS_F16.md):

| Measure (short streams) | Baseline (4 shorts) | Mixed (+1×32k long) | Inflation |
|---|---:|---:|---:|
| Effective ITL median | 46.373 ms | 46.394 ms | **1.0005×** |
| Chunk-gap ITL median | 46.445 ms | 46.466 ms | **1.0005×** |
| TTFT median | 3,537 ms | 16,515 ms | **4.67×** |

Correctness under contention: **24/24 short streams**
byte-identical to their solo anchors, all complete (48/48);
**3/3 long streams** byte-identical to solo (256/256). The
long stream's own pace is untouched (effective ITL 50.64 ms
solo vs 50.67–50.69 ms mixed).

**What the server actually does (F16-171):** sessions are
served **serially, in arrival order**. Baseline short TTFTs
stagger at ~0.07 / 2.4 / 4.7 / 7.0 s — one full 48-token
decode (~2.2 s) apart. Mixed short TTFTs land at 13.1 / 15.4 /
17.7 / 20.0 s: the remainder of the long stream's decode
(~12.9 s after its first token) plus the same stagger.

**Guidance:**

- **Once admitted, a short stream is never starved:**
  per-token ITL inflation is 1.0005× — there is no per-token
  throttle to tune around. Latency-sensitive short jobs keep
  their full solo decode pace (~46.4 ms/token on this fixture).
- **The cost is admission delay, and it is unbounded by
  anything except the queue:** a short request waits for the
  remainder of the running decode plus every queued stream
  ahead of it. Arrival during a long stream's 16.2 s prefill
  (32,772 tokens, solo TTFT 16,144 ms) waits proportionally
  more. Plan interactive traffic accordingly: separate
  instances for interactive vs batch/long-context work is
  the only filed-evidence-backed isolation — no priority or
  preemption mechanism is measured anywhere in the campaign
  records.
- **The filed scheduling-slice recommendation:** F16-171's
  gate trigger (>2×) is met on the admission axis (4.67×), so
  the scheduling-slice recommendation is cut from this
  evidence and filed in FAIRNESS_F16.md. No slice number is
  assigned (numbering is the roadmap's) and **no scheduling
  change has been implemented** — until such a slice lands,
  the serial-arrival behaviour above is the serving reality.

---

## 5. Memory budgets

### 5.1 MemAvailable is a valid gauge — the F16-009 amendment

The original F16-009 conclusion ("HIP allocations do not
register in MemAvailable") is **REVERSED**
(F16-009_AMENDMENT_RECORD.md; MEMORY_BASELINE.md amendment,
2026-12-02). The original run never loaded a model (its
script passed unexpanded `~/…` paths; both logs show load
failure). Two independent proven-load runs agree:

| Leg (Zen IQ3_XXS) | MemAvailable Δ |
|---|---:|
| Depth 4096, keeper re-run | 11,445,704 kB ≈ **10.92 GiB** (120,537,920 → 109,092,216 kB) |
| Depth 4096, amendment-closure run | 11,316,624 kB ≈ **10.79 GiB** (median ≈ 10.75 GiB) |
| Depth 32000, amendment-closure run | Δ(median) 14,331,098 kB ≈ **13.67 GiB**; Δ(min) 18,984,256 kB ≈ 18.10 GiB |

MemFree fell by the same amounts — the drop is real
allocation, not page-cache accounting; MemAvailable recovered
after every leg.

**Guidance:**

- **Do** watch MemAvailable: HIP allocations register in it
  (and identically in MemFree) on this APU.
- **Do not** validate a footprint by weights + KV arithmetic
  alone: the measured Zen delta at depth 4096 (≈10.8–10.9
  GiB) exceeds the §2.1 arithmetic total (2.12 GiB) several-
  fold. The amendment names the discrepancy as unresolved —
  candidate contributors (full-context KV allocation, wider
  allocated KV dtype, prefill/workspace buffers, HIP pool
  granularity) are **unattributed**. Budget headroom from
  measured deltas and serve footprints (§1.1), not from the
  arithmetic totals.
- Note the contradiction this creates inside FINAL_TABLE.md
  §5, stated there and here plainly: the final table carries
  the F16-009 line "the MemAvailable cross-check remains
  inapplicable on this APU (HIP pool invisible to
  MemAvailable)" — that sentence is the **superseded**
  original conclusion; the amendment above governs.

### 5.2 Soak flatness (F16-044)

Crossed-build soak, resident's 26B Q8_0, 21-position
endurance sequence on one long-lived instance
(F16-044_RECORD.md, verdict STABLE):

- RSS: 1,630,420 KB after the first request → 1,633,452 KB
  (+3.0 MB, all in the first deep legs — warm-up class), then
  **FLAT at 1,633,452 KB (±0 KB)** through the end.
- MemAvailable across the sequence: 87,133,696 → 87,150,600 kB
  (band ±~30 MB, no trend).
- Latency: no drift beyond warm-up (deep24 battery decode
  106.23–109.14 t/s across the whole soak).
- E4B F16 supplementary rows: RSS 388,724 → 388,824 KB
  (+100 KB) across all six legs.

**Guidance:** a healthy Ugla serve instance is **flat after
warm-up**. RSS growth beyond the first deep legs, or a
MemAvailable trend outside a ±~30 MB band over an endurance
sequence, is an anomaly to investigate — not expected
behaviour to budget for.

### 5.3 Pre-flight floor (F16-043 runbook)

The redeploy runbook's pre-check requires **MemAvailable
≥ 60,000,000 kB** before a resident flip (REDEPLOY_RUNBOOK.md
§3, via F16-043_RECORD.md). F16-045R executed it: pre-check
read 119,397,296 kB (PASS), and post-flip memory held at
80,762,960–82,866,248 kB across the verification battery —
~6.6× the 12,288 MB strain floor (F16-045R_RECORD.md §3, T8).

**Guidance:** apply the same floor before starting any
additional heavy serve instance alongside the resident:
below 60,000,000 kB MemAvailable, do not proceed — the
runbook treats it as a STOP, and this guidance keeps that
discipline for operator-started instances.

### 5.4 GTT admission (F16-127, from F16-117)

The memory regression battery (F16-127_RECORD.md) carries
F16-117's admission behaviour as a standing check:

- A load under `GUFO_GTT_BUDGET_BYTES=1000000000` is refused
  (exit 1) with the named, sized error `GTT budget exceeded`
  naming the model (`gemma4-e4b-heretic-housetuned.F16.gguf`);
  the same fixture in-budget loads and generates.
- One E4B F16 load's GTT delta is **16,781,815,808 B**
  (F16-117, via F16-127_RECORD.md §(a)) — size GTT budgets
  against that figure per loaded E4B F16 instance, not
  against the weights file alone.
- Churn behaviour at battery scale: idle GTT byte-identical
  before/after (89,055,232 → 89,055,232 B solo;
  86,958,080 → 86,958,080 B in the full battery); serve GTT
  growth across requests **+0.0536%**, reproducing F16-125's
  +0.053% one-time first-use growth.

**Guidance:** set `GUFO_GTT_BUDGET_BYTES` deliberately on
multi-instance machines — an over-budget load fails loudly
and by name rather than squeezing the machine, which is the
behaviour to rely on. Expect ~+0.05% one-time serve GTT
growth on first use and no growth thereafter; growth beyond
the +2% footprint gate is the regression line the battery
enforces.

---

## 6. Known open item — the vision door (F16-172)

**F16-172 remains GATE FAIL**, carried open awaiting a bisect
per the main-agent ruling of 2026-12-10 22:54 EST
(F16-172_RECORD.md). On the current tree (main ac806793) the
vision door's red case answers **`Red`** where the
campaign-start baseline (F16-097) recorded **`OK: Red`** —
deterministic across all 3 reps, at the first generated
token, with identical prompt token counts (282) and an
identical image file (sha256 `5503ff8f…`). The photo case
(IMG_0884.JPG) is byte-identical to baseline (sha256
`4fef0914…`, PASS). The F16-045R redeploy verification
independently recorded `"Red"` from the resident child on
this same build.

**Guidance:** the vision door **works** — the image is
accepted and the answer is semantically correct ("Red" is
arguably the more compliant one-word answer) — but any
consumer byte-matching against the F16-097 fixed set will
fail the red case until either (a) the gate is re-baselined
to `Red`, or (b) the fe71fccb..ac806793 bisect finds the
commit that flipped the first token. Both roads are
decisions above this document; neither has been taken as of
this writing. Do not treat the flip as a serving outage, and
do not silently re-baseline it in downstream checks.

---

## 7. Gaps — topics with no filed evidence (no guidance written)

Named plainly, per this slice's gate:

1. **Prompt-lookup serve numbers** — GAP-F16-040-1 (§3.5):
   no tok/s or acceptance figure exists for any serve
   surface; none is quoted anywhere in this document.
2. **Ministral KV B/token** — NOT MEASURED in F16-009
   (FINAL_TABLE.md §5): no per-token KV budget exists for
   the mistral3 driver.
3. **E4B ladder KV B/token** — not re-derived by F16-174
   (FINAL_TABLE.md §5 named row); §5.1's measured deltas are
   Zen-fixture numbers and are not presented as E4B figures.
4. **Graph-decode replay-only tg at scale** — proven correct,
   never measured (F16-054_RECORD.md); no replay-workload
   speed claim is made in §3.6.
5. **Q8_0-long speculation re-measurement** — the 0.31× loss
   (§3.4) rests on a leg whose own record flags its AR
   counterpart as anomalous; the quiet-window re-measurement
   SPEC_DELTA.md §6 calls for has not been filed.
6. **Multi-tenant behaviour beyond the F16-171 shape** —
   fairness is measured for exactly one shape (1 × 32k-deep
   + 4 × short, E4B F16, spec off). No filed evidence covers
   other mixes, spec-on contention, or more tenants; §4's
   guidance extends no further than that shape.
7. **Zen F32 KV** — NOT MEASURED in F16-009 (oracle fixture;
   FINAL_TABLE.md §5); weights only (14.99 GiB).

---

## 8. Quick-reference card

| Decision | Guidance | Source |
|---|---|---|
| E4B default rung | **F16** (Volmarr's word, 2026-12-02) | F16-042 / F16-044 records |
| E4B speed / small footprint | Q4_K_M — 44.00 t/s @ d0, ≈7.66 GiB | ITEM11 addendum / F16-029 |
| E4B middle course | Q8_0 — 32.25 t/s @ d0, ≈9.44 GiB | ITEM11 addendum / F16-029 |
| Resident model config | 26B Q8_0 + MTP on, cap 15 default | F16-042 / F16-045R / F16-104 |
| 26B MTP gain | +38.8% prose, +140.0% code, +145.7% long | SPEC_BASELINE |
| E4B F16 MTP gain | 2.97× / 2.10× / 1.94× (prose/code/long) | SPEC_DELTA §2 (F16-105) |
| E4B drafter check | acceptance 0 ⇒ F16-167 regime; verify counters | F16-167 |
| Q8_0 long + MTP | **spec-off** until re-measured (0.31× loss) | SPEC_DELTA §4 |
| Serve prompt-lookup | **does not exist** — GAP-F16-040-1 | SPEC_BASELINE §4 |
| Graph decode | **off** (opt-in only; −5.2% / −6.3% AR) | F16-054 |
| Repeated long prefix | RAM prefix cache on — TTFT 936.0 → 2.3 ms | F16-166 |
| TTFT planning | 211.83 ms @ ~0.5k → 16,416.54 ms @ ~32k tok | F16-170 |
| Zen KV budget | 147,456 B/token; 6.06 GiB weights+KV @ 32768 | F16-009 |
| Memory gauge | MemAvailable **is** valid; Zen load Δ ≈10.8–10.9 GiB @ 4096 | F16-009 amendment |
| Pre-flight floor | MemAvailable ≥ 60,000,000 kB | F16-043 runbook |
| GTT budget | E4B F16 load Δ 16,781,815,808 B; over-budget refused by name | F16-127 (F16-117) |
| Multi-tenant | ITL safe (1.0005×); admission serial (TTFT 4.67×) | F16-171 |
| Vision door | works; red case `Red` ≠ baseline `OK: Red` — F16-172 open | F16-172 |
