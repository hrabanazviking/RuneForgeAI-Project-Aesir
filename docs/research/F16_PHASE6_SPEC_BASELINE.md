# SPEC_BASELINE.md — F16-101 F16 speculation baseline (GATE ARTIFACT)

**Slice:** F16-101 (Phase 6 opener). **Date:** 2026-12-05 ~14:17–14:32 EST.
**Machine:** purpleraider (homelink-775910, ROG Flow Z13, gfx1151).
**Build:** Ugla main `026964ac6f6eff4f8c0a1c9b9cdf5cb536c82183`
(worktree `~/src/gufo-f16-spec101`, branch `yrsa/f16-101-spec-baseline`,
clean — measurement-only, no commit), binary
`~/src/gufo-f16-spec101/build-gpu/gufo` sha256
`dd69b203ed656790daa8c30ba24c0da13c5c9db3b4f2ac2a58e53ff9e00b1b74`
(build_exit=0). **Evidence:** `~/src/gufo-f16-bench/spec101/` on
purpleraider (`results.json`, `state.txt`, `run101.py`, `run101b.py`,
`logs/`, `raw/` incl. draft traces). All GPU legs under the flock
`~/src/.gufo-sr-gpu.lock`, serialized. Resident supervisor pid
3453405 alive before/after every leg, never touched. MemAvailable
~121,024,284 kB at start, ~120,982,876 kB after session A.

**Protocol:** F16-004 depth-stated protocol — every number below
carries prompt depth, construction, generation length, warm/cold
state. Serve rows: resident-exact engine config (F16-042
replication: `serve llm --cache-ram-bytes off`, KV f16 via
`GUFO_KV_CACHE_TYPE=f16`, side port 18747 only), F16-008 fixed
prompt set (set sha256 `54b3e11b…`), greedy, seed 42 request-side,
one warm-up discarded per leg. Bench rows: `--depth-curve -r 3`
(qwen driver) or the F16-012 llama method (`-p 512 -n 128
-d <depth>`, median of 3, warm per-process).

## 1. Headline — AR vs MTP, 26B-A4B Q8_0 (the MTP-capable fixture)

Target: resident model `/home/volmarr/models/gufo/
gemma-4-26B-A4B-it-heretic.Q8_0.gguf` (sha256 `1f2e89b8…`, the
F16-002 pin). Drafter: resident's own
`/home/volmarr/models/gufo-speed/mtp-gemma-4-26B-A4B-it.gguf`.
Server-reported timings (usage block), chat door:

| Row | Depth (prompt tok) | Gen | AR decode t/s | MTP decode t/s | MTP Δ | Draft proposed/accepted | Accept rate |
|---|---|---|---|---|---|---|---|
| prose | 61 | 256 | 41.00 | 56.89 | **+38.8%** | 241 / 126 | 52.3% |
| code | 49 | 256 | 40.96 | 98.29 | **+140.0%** | 275 / 207 | 75.3% |
| long | 3,473 | 45 (EOS) | 39.87 | 97.96 | **+145.7%** | 58 / 38 | 65.5% |

Prefill (server-reported, context only): prose 611.9 → 589.5 t/s,
code 532.8 → 552.7, long 2,687.7 → 2,730.1 (AR → MTP; prefill is
not a speculation surface — deltas are run noise class).
Cross-check vs F16-042 (crossed build, same set/config): MTP
decode 57.04 / 98.21 / 99.38 then vs 56.89 / 98.29 / 97.96 now —
the MTP path on current main performs at the crossed build's
level on every row.

## 2. Acceptance by position (draft trace, `--draft-trace`)

Source: `raw/trace_mtp.jsonl` — 170 verify cycles across the
three MTP rows; `row_acceptance[i]` is the accept bit for draft
position i within a cycle. The repeat leg (`trace_mtp2.jsonl`,
fresh process) produced identical aggregates (170 cycles, same
totals) — the trace is deterministic on this set.

| Draft position | Proposed | Accepted | Rate |
|---|---|---|---|
| 0 | 168 | 119 | 70.8% |
| 1 | 130 | 94 | 72.3% |
| 2 | 78 | 62 | 79.5% |
| 3 | 56 | 49 | 87.5% |
| 4 | 41 | 39 | 95.1% |
| 5 | 34 | 30 | 88.2% |
| 6 | 30 | 26 | 86.7% |
| 7 | 23 | 20 | 87.0% |
| 8 | 19 | 15 | 78.9% |
| 9 | 2 | 2 | 100% (n=2) |
| 10 | 2 | 1 | 50.0% (n=2) |
| 11 | 2 | 1 | 50.0% (n=2) |
| 12 | 2 | 2 | 100% (n=2) |
| 13 | 2 | 2 | 100% (n=2) |
| 14 | 1 | 1 | 100% (n=1) |
| **Total** | **590** | **463** | **78.5%** |

Reading: acceptance does NOT collapse with position on this
implementation — positions 0–1 are the *lowest* (70.8% / 72.3%)
and mid positions run 79–95%. Positions ≥9 rest on n≤2 cycles
(the adaptive drafter rarely drafts that deep on this set) and
carry no statistical weight; they are printed, not hidden.
Trace side-counters (per 170 cycles, both traces identical):
in-cycle lookup copies (`copied`) 22, sibling proposals 77,
sibling-accepted cycles 18. Per-row acceptance (§1) is the
usage-block count (`draft_tokens` / `draft_tokens_accepted`);
the trace's own `accepted` field sums to 382 because it excludes
sibling/bonus accounting — the two counters are different
instruments and are not mixed in any table here.

## 3. AR baseline — bench decode by depth (Phase 0 protocol)

Construction: raw synthetic token ids, tg128, warm, load excluded.

### 3a. Zen 4B IQ1_S (qwen driver, `--depth-curve -r 3`)

| Depth | tg128 t/s (this build) | F16-004 curve (1266de51-era build) |
|---|---|---|
| d0 | 69.27 ± 0.69 | 69.23 |
| d512 | 62.73 ± 0.47 | 48.51 |
| d2048 | 57.46 ± 0.24 | 27.24 |
| d8192 | 43.69 ± 0.13 | 10.01 |
| d24576 | 27.46 ± 0.01 | 3.72 |

The d0 anchor reproduces exactly; the deep-depth collapse of
the Phase 0 curve is gone on current main (Phases 3–5 decode
work) — stated as measured, both curves named.

### 3b. Llama-family fixtures (F16-012 method, median of 3)

| Fixture | d0 | d512 | d2048 | d8192 | d24576 |
|---|---|---|---|---|---|
| SmolLM2 IQ2_M | 92.98 | 80.82 | 59.10 | NOT RUNNABLE (native ctx 8192 — F16-012 naming stands) | NOT RUNNABLE (ctx) |
| Ministral-3-3B Q4_K_M | 54.04 | 49.67 | 39.53 | 22.48 | not re-run (F16-012: TIMEOUT in depth pre-fill at 900 s on the as-is tree; not re-fought) |

Cross-check vs F16-012 (as-is tree): SmolLM2 91.21 / 79.51 /
59.22 and Ministral 54.03 / 49.54 / 39.51 / 22.66 — agreement
within ~2% on every comparable cell; the AR decode baseline is
unchanged in character on current main.

### 3c. NAMED GAP — `--depth-curve` silently empty on llama drivers

On this build, `bench --depth-curve -r 3` on SmolLM2 IQ2_M and
Ministral Q4_K_M prints the protocol header + `[Model Load]`
and exits **rc=0 with zero table rows** (logs
`logs/dc_smol_iq2m.log`, `logs/dc_ministral_q4km.log`). The mode
produces rows only on the qwen driver. This is why §3b used the
F16-012 per-depth method instead. A silent rc=0 with no rows is
recorded here as a bench-harness finding for the driver line —
not worked around invisibly, and no depth-curve number for a
llama fixture is claimed anywhere in this artifact.

## 4. Prompt-lookup — NAMED ROWS on every surface (no number exists)

GAP-F16-040-1 stands and is re-verified on current main
(026964ac) with fresh exact errors:

| Surface | Attempt | Result (exact) |
|---|---|---|
| serve | `serve llm --speculative lookup` (26B) | rc=1 at load: `Error loading model '…gemma-4-26B-A4B-it-heretic.Q8_0.gguf': Gemma 4 HTTP models support only MTP speculative decoding on this API (--speculative mtp --mtp-model); lookup speculation is served by the bench/prompt/chat drivers` (log `logs/probe_serve_lookup.log`) |
| bench | `bench --speculative lookup` (SmolLM2) | rc=2: `Error: speculative backend 'lookup' is not supported` (log `logs/probe_bench_lookup.log`) |
| prompt | `prompt --speculative lookup` (SmolLM2) | rc=2: `Error: speculative backend 'lookup' is not supported` (log `logs/probe_prompt_lookup.log`) |

**Contradiction named:** the serve error claims lookup "is
served by the bench/prompt/chat drivers", but the bench and
prompt drivers reject the same backend name at parse time
(`SpeculativeConfigFor` admits only mtp/dflash2/dspark). No
surface of this build can select prompt-lookup, so **no
prompt-lookup tok/s or acceptance number exists to report** —
any figure would be fabricated. The only lookup activity
measurable today is inside the MTP cycle (§2: 22 copied tokens
per 170 cycles, trace `copied` counter). F16-106 (prompt-lookup
at F16) inherits this gap as its first problem; the re-open
criterion from GAP-F16-040-1 (a core slice restoring a lookup
backend, or Volmarr directing lookup's return) is unchanged.

## 5. Method × fixture coverage matrix

| Fixture | AR | MTP | Prompt-lookup |
|---|---|---|---|
| 26B-A4B Q8_0 (PLE-free, drafter exists) | §1 measured | §1 + §2 measured | §4 named (serve rejection) |
| Zen 4B IQ1_S | §3a measured | NAMED: no Zen drafter exists (`~/models/gufo-speed/` holds gemma4 drafters only); `bench --speculative mtp` without `--mtp-model` → rc=2 `Error: MTP requires --mtp-model` | §4 named (same CLI rejection) |
| SmolLM2 IQ2_M | §3b measured | NAMED: no drafter (as above) | §4 named |
| Ministral-3-3B Q4_K_M | §3b measured | NAMED: no drafter (as above) | §4 named |
| stories260K F16 | LOAD FAIL (below) | n/a (no load) | n/a (no load) |
| synth512 F32 | LOAD FAIL (below) | n/a (no load) | n/a (no load) |
| E4B F16 rung | EXCLUDED by slice definition (PLE fixture; its speculation baseline belongs to F16-105) | — | — |

Blocked-fixture re-probes on this build (exact, unchanged from
F16-003): stories260K F16 → rc=1 `Error: unsupported model
architecture for prompt`; synth512 F32 → `llama: tokenizer
refused this file: llama tokenizer: unsupported tokenizer.ggml.model
'llama' (gpt2 only)`.

## 6. Fidelity verdict — ONE DIVERGENCE, named and reproduced

Greedy, seed 42, same prompt set, AR vs MTP content bytes
(cmp-equivalent sha256), each leg run twice in fresh processes:

| Row | AR sha256 | MTP sha256 | Verdict |
|---|---|---|---|
| prose | `d7fe379207027e43…` | `d7fe379207027e43…` | IDENTICAL (×2 runs each) |
| code | `3660cae20e40c8fb…` | `3390f08517788f77…` | **DIFFER — reproduced ×2 runs each** |
| long | `b1edd48da11c1bef…` | `b1edd48da11c1bef…` | IDENTICAL (×2 runs each) |

**FIDELITY FINDING F16-101-1:** on current main, MTP output on
the code row is NOT byte-identical to AR. Both outputs are
individually deterministic (AR stable at `3660cae2…` across two
fresh serves; MTP stable at `3390f085…` across two fresh
serves), so this is a method divergence, not run noise. First
divergence at character 531 of ~1,000: a comment-placement
token flip (`# Check if the current element continues…` before
the `if` in AR vs `# Continue the current increasing sequence`
inside it in MTP) — a near-tie greedy flip class divergence,
after which the bodies continue differently. Two facts bound
it: (1) MTP's code body `3390f085…` is byte-identical to the
F16-042 crossed build's MTP code body — the MTP path's output
did not move; the divergence opened between the crossed build
and current main on one side of the comparison. (2) On the
crossed build, F16-040/F16-042 proved off/MTP byte-identity —
so the house proof standard held there and does not hold on
this row on this build. **The slice gate's fidelity clause
therefore FAILS on 1 of 3 rows** and is reported as such, not
rounded to a pass. Root-causing (AR-side decode numerics vs
MTP verify path) belongs to the Phase 6 line — F16-102's
telemetry/assertion work and the F16-112 byte-identity battery
are the named homes; this baseline slice measured and named
it, and did not improvise a fix mid-measurement.

## 7. Gate verdict

**SPEC_BASELINE.md banked — baseline MEASURED, with two named
defects carried forward:** (1) FIDELITY FINDING F16-101-1
(§6 — MTP code row diverges from AR, reproducibly); (2)
GAP-F16-040-1 re-verified with a newly named serve-vs-CLI
contradiction (§4), plus the §3c silent-empty depth-curve
finding on llama drivers. Per-method tok/s: AR + MTP in §1/§3;
acceptance-by-position curve in §2; prompt-lookup has no
runnable surface and therefore no number — named, never
fabricated. Next in roadmap order: F16-102.
