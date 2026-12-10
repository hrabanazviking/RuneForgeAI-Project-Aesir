# F16-146 RECORD — F16 soak at 65536

**Date:** 2026-12-08 ~15:54–16:15 EST, purpleraider (homelink-775910).
**Verdict: STABLE at 65536** — the Phase 4 cap stands; it is NOT
lowered. Ugla main 98097c7c sustains repeated generation at a
65536-token context cap with greedy byte-determinism across fresh
processes and inside a long-lived instance, at both soak depths
(49,362-token and 64,721-token prompts), correct deep recall on
the natural door, flat memory after warm-up, and no latency drift.
Evidence: ~/src/gufo-f16-bench/soak146/ on purpleraider
(run_soak146.sh sha256 646f69e3…, soak_client146.py 3453e34e…,
manifest.log, results.jsonl sha256 82a0bb37… — 23 legs,
drift.tsv, serve_*.log, raw/ — 46 output files). **Records-only
soak: no code changed, no commit, nothing pushed** (the
F16-044/076/145 pattern). Worktree ~/src/gufo-f16-soak146,
branch yrsa/f16-146-soak-65536, verified clean at base
98097c7c605b0b6148cfdf7fded519ed42e6f689 at close.
**Resident:** supervisor pid 3453405 verified alive before
(etime 5-13:54:33, manifest.log) and after (etime 5-14:16:42);
never touched. Side instance only, port 18746, free afterwards;
no stray serve processes; GPU flock free at close. All GPU legs
under the flock ~/src/.gufo-sr-gpu.lock, serialized.
MemAvailable 121,061,268 kB at start, 121,100,144 kB at end;
machine up 23d 19h (not just-booted). The transient Ollama on
:11437 was never touched.

## Build and fixtures

- Binary: the F16-145 build, reused — built from Ugla main
  98097c7c, soak145 worktree build-gpu/gufo, sha256
  2891e36938345e8b8d0d75c8bf3217253e4dc0e684a074a3e0cee8385c511fc8
  (byte-identical to the binary F16-145 soaked; same commit, so
  no rebuild was needed).
- Fixture: the E4B F16 ladder rung,
  gemma4-e4b-heretic-housetuned.F16.gguf, sha256 b1945ca2…
  (same fixture as F16-145). Served on a side instance only
  with **--context 65536** (serve log: context_tokens=65536),
  GUFO_KV_CACHE_TYPE=f16, --cache-ram-bytes off, speculative
  off, port 18746.
- Prompts: survey-archive prompts generated for this slice
  with the item-8 generator's exact record format (Record 7's
  marker is HARROW-1007 in every file; the tail question asks
  for Record 7's marker):
  - prompt49k.txt (920 records, sha256 9c8bdbbe…) —
    server-reported **49,362 prompt tokens** (battery door).
  - prompt64k.txt (1,198 records, sha256 3c682cc0…) —
    server-reported **64,721 prompt tokens**; with the full
    512-token battery generation that is 65,233 positions,
    inside the 65,536 cap — the highest full-length leg that
    fits the cap.
  - mid12 + short prompts byte-reused from ~/src/gufo-sr8-soak/
    (12,110 / 35 battery prompt tokens), as in F16-145.

## Protocol (item-8 via F16-145, with stated adaptations)

Byte-identical repeats at depth, a long-lived-instance
endurance sequence, memory-drift watch (RSS + MemAvailable
after every leg), oracle-class recall check. Greedy, seed 1234.
Each leg ran on BOTH doors: natural /v1/chat/completions
(greedy, stops at EOS); battery /v1/completions with
ignore_eos=true, cache_prompt=false, forcing full-length
decode at depth.

Adaptations, stated plainly:
1. **Depths:** F16-145's single deep depth (24k in a 32768
   cap) becomes the roadmap's two: ~49k and ~64k prompts in a
   65536 cap. Deep repeat counts follow F16-145's gate shape:
   ×5 per deep depth (3 fresh processes + 2 in the long-lived
   sequence), plus a 128-token oracle leg at 49k.
2. **Endurance sequence is 17 positions, not 21:** the deep
   legs at 49k/64k cost ~3–4× F16-145's 24k legs, so the
   filler counts are reduced (short ×9, mid12 ×3) while both
   deep depths keep their full ×5. Sequence: short, deep49,
   short, deep64, short, mid12, short, deep49, short, mid12,
   short, deep64, short, oracle49@128, short, mid12, short.

## Repeatability — byte-identical everywhere (both doors)

| Leg | Repeats | sha256 | Result |
|---|---|---|---|
| deep49 battery, 512 tok @ 49,362 prompt | ×5 (3 fresh + LL01/07) | e92103e26cc051da… | IDENTICAL all five |
| deep49 natural (chat) | ×5 | 75cd6c784333465a… | IDENTICAL all five |
| deep64 battery, 512 tok @ 64,721 prompt | ×5 (3 fresh + LL03/11) | 10c851c9200106c0… | IDENTICAL all five |
| deep64 natural (chat) | ×5 | 75cd6c784333465a… | IDENTICAL all five (same body as deep49 natural — same marker answer) |
| deep49 oracle battery, 128 tok (LL13) | ×1 | 62c4a482904bdd93… | exact prefix of the 512-tok deep49 battery body (verified byte-wise) |
| mid12 battery, 256 tok @ 12,110 prompt | ×3 (LL05/09/15) | 7f8dff9807864566… | IDENTICAL all three |
| mid12 natural | ×3 | 678e55a41af848fc… | IDENTICAL all three |
| short battery, 64 tok | ×9 (LL00…LL16 even) | b9b07dd4e7718454… | IDENTICAL all nine, first == last |
| short natural | ×9 | e8ee3fa2f39d455d… | IDENTICAL all nine, first == last |

Every battery leg finished `length` at the full requested
token count; zero `<unk>` tokens in any of the 23 battery
outputs; zero errors in any of the 46 door-legs.

**Cross-check against F16-145 (same binary, same fixture):**
mid12 battery 7f8dff98…, mid12 natural 678e55a4…, short
battery b9b07dd4…, short natural e8ee3fa2… — all four hashes
are byte-identical to F16-145's banked rows. The 65536 cap
reproduces the 32768 cap's outputs exactly on the shared legs.

## Recall — natural (chat) door (oracle cross-check)

- deep49 (×5 incl. oracle LL13) and deep64 (×5): 99-token EOS
  bodies, ending "…The survey marker is
  HARROW-1007.<channel|>HARROW-1007" — the final answer is
  HARROW-1007, correct, every time, at both depths; one
  distinct body across all ten requests.
- mid12 (×3): marker HARROW-1007 present as the final answer —
  correct, every time.
- short (×9): 64-token cap reached inside the model's
  reasoning preamble (byte-identical every time) — the named
  F16-027 template-surface remainder, exactly as F16-044/145
  filed it for this fixture at this budget; not an engine
  finding.

## Endurance / drift (long-lived instance, 17 positions, 34 door-legs)

- RSS: 387,692 KB at LL00 → 393,856 KB at LL11 (+6.2 MB across
  the deep warm-up legs), then FLAT at 393,856 KB (±0 KB)
  through LL16 (drift.tsv, 23 samples incl. the fresh legs).
- MemAvailable during the endurance instance: 102,712,572 →
  102,781,556 kB across LL00…LL16 (band ±~45 MB, no trend).
- Latency: battery decode tg — deep49 18.99–19.02 t/s across
  all five runs spread over the whole soak; deep64
  18.32–18.33 t/s across all five; mid12 20.87 t/s; short
  21.48–21.52 t/s. No drift beyond noise. (Decode at 64,721
  prompt tokens costs only ~3.5% vs 49,362 — the depth slope
  is nearly flat at the top of the cap on this fixture.)
- The final short request (LL16) is byte-identical to the
  first (LL00) on both doors (verified byte-wise).

## Gate verdict

**STABLE at 65536 — the cap is NOT lowered.** Against the
roadmap gate ("STABLE at the highest proven depth or the cap
is lowered to the depth that soaks clean — the record states
which"): the highest proven depth soaks clean. Byte-identical
repeats at 49,362 ×5 and 64,721 ×5 (the latter at 65,233
total positions with full-length generation), on both doors,
across fresh processes and within the long-lived instance;
the 17-position endurance sequence completed with flat RSS
after warm-up and no latency drift; the oracle cross-check
passes (LL13 battery output is an exact prefix of the deep49
body; LL13 natural output is identical to the deep49 natural
body); deep recall correct at 49k and 64k on the natural
door; and the shared legs match F16-145's banked hashes
byte-for-byte. No defect named; no fix slice owed from this
gate. F16-045 (resident redeploy) remains Volmarr's word
alone and was NOT crossed.

**Phase 9: F16-145, F16-146 banked; next F16-147 (24-hour
endurance run).**
