# F16-145 RECORD — F16 soak at 32768 (the item-8 standard, new tree)

**Date:** 2026-12-08 ~13:34–13:50 EST, purpleraider (homelink-775910).
**Verdict: STABLE** — matching the item-8 (SR8) standard, on the
new tree. Ugla main 98097c7c sustains repeated deep-context
generation at a 32768-token context cap with greedy
byte-determinism across fresh processes and inside a long-lived
instance, correct deep recall at 24k and 12k positions on the
natural door, flat memory after warm-up, and no latency drift
over the 21-position endurance sequence. Every repeated output
hash also matches F16-044's E4B supplementary rows byte-for-byte
(cross-tree, cross-day identity — see below).
Evidence: ~/src/gufo-f16-bench/soak145/ on purpleraider
(run_soak145.sh sha256 4b74d817…, soak_client145.py 32bf34a3…,
manifest.log, results.jsonl — 24 legs, drift.tsv, serve_*.log,
raw/ — 48 output files). **Records-only soak: no code changed,
no commit, nothing pushed** (the F16-044/076 pattern). Worktree
~/src/gufo-f16-soak145, branch yrsa/f16-145-soak-32768, verified
clean at base 98097c7c605b0b6148cfdf7fded519ed42e6f689 at close.
**Resident:** supervisor pid 3453405 verified alive before
(etime 5-11:35:31, driver.log) and after (etime 5-11:51:25);
never touched. Side instance only, port 18745, free afterwards;
no stray serve processes; GPU flock free at close. All GPU legs
under the flock ~/src/.gufo-sr-gpu.lock, serialized.
MemAvailable 121,039,104 kB at start, 121,102,088 kB at end;
machine up 23d 17h (not just-booted). The transient Ollama on
:11437 was never touched.

## Build and fixtures

- Binary built this slice from the worktree at Ugla main
  98097c7c (Phase 8 close-out integration): build-gpu/gufo,
  sha256 2891e36938345e8b8d0d75c8bf3217253e4dc0e684a074a3e0cee8385c511fc8
  (configure rc=0, build rc=0, 527 targets, driver.log/build.log).
- Fixture (the F16 fixture of the Phase 6–8 records): the E4B
  F16 ladder rung, gemma4-e4b-heretic-housetuned.F16.gguf,
  sha256 b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3
  (the ~/models/gufo copy; byte-identical to the /mnt/vault
  ladder copy, same sha). Served on a side instance only with
  **--context 32768** (serve log: context_tokens=32768),
  GUFO_KV_CACHE_TYPE=f16, --cache-ram-bytes off, speculative
  off (no E4B drafter in this config — the F16-044 E4B-row
  config), port 18745.
- Prompts: the item-8 survey-archive files, byte-reused from
  ~/src/gufo-sr8-soak/ — prompt24k.txt sha256 5e018aa6…,
  prompt12k.txt 2de6cf89…, prompt_short.txt b499a9c8….
  Server-reported prompt_tokens on this tokenizer: 24,221
  (24k file, battery door) / 24,234 (chat door), 12,110 / 12,123
  (12k), 35 / 48 (short). Deep legs therefore ran at ~24.7k
  total positions inside the 32768 cap. Record 7's marker is
  HARROW-1007 in every archive file; the short prompt's expected
  answer is "Paris".

## Protocol (item-8, with two stated adaptations)

SR8's protocol, as executed by F16-044: byte-identical repeats
at 24k ×5, 12k ×6, short ×11; a 21-request endurance sequence
on one long-lived instance; memory-drift watch (RSS +
MemAvailable after every request); oracle-class recall check
(the tail question asks for Record 7's marker, near the start
of the archive). Greedy, seed 1234. Each leg ran on BOTH doors,
as in F16-044: natural leg /v1/chat/completions (greedy, stops
at EOS); battery leg /v1/completions with ignore_eos=true,
cache_prompt=false, forcing full-length decode at depth.

Adaptations, stated plainly:
1. **Fixture scope:** F16-044's primary rows ran the resident's
   26B model on the crossed (pre-Ugla) build; its E4B F16 rows
   were supplementary (×3). This slice is the F16 tree's own
   soak, so the F16 fixture (E4B F16 rung, PLE) carries the
   full protocol at full repeat counts — the roadmap's "on the
   F16 fixtures".
2. **Endurance position LL03:** F16-044's sequence put a deep31
   leg (31k prompt + 512 gen) at LL03. That leg cannot fit a
   32768 cap (it would exceed it), so LL03 ran deep24 instead.
   The sequence is otherwise position-for-position F16-044's:
   short, deep24, short, deep24(LL03), short, mid12, short,
   deep24, short, mid12, short, mid12, short, oracle24@128,
   short, mid12, short, mid12, short, mid12, short. Deep24
   therefore totals ×6 (3 fresh processes + LL01 + LL03 + LL07),
   one more than the ×5 the gate names.

## Repeatability — byte-identical everywhere (both doors)

| Leg | Repeats | sha256 | Result |
|---|---|---|---|
| deep24 battery, 512 tok @ 24,221 prompt | ×6 (3 fresh + LL01/03/07) | e7bf00b31c061b0e… | IDENTICAL all six |
| deep24 natural (chat) | ×6 | ff13416d85999cf2… | IDENTICAL all six |
| deep24 oracle battery, 128 tok (LL13) | ×1 | 2b9733031218a00e… | exact prefix of the 512-tok body (verified byte-wise) |
| deep24 oracle natural (LL13) | ×1 | ff13416d85999cf2… | identical to the deep24 natural body |
| mid12 battery, 256 tok @ 12,110 prompt | ×6 (LL05/09/11/15/17/19) | 7f8dff9807864566… | IDENTICAL all six |
| mid12 natural | ×6 | 678e55a41af848fc… | IDENTICAL all six |
| short battery, 64 tok | ×11 (LL00…LL20 even) | b9b07dd4e7718454… | IDENTICAL all eleven, first == last |
| short natural | ×11 | e8ee3fa2f39d455d… | IDENTICAL all eleven, first == last |

Full sha256 (deep24 battery):
e7bf00b31c061b0e3055f9661f5c90e4fe82821233e5afa56f91c6f11ef8554b.
Every battery leg finished `length` at the full requested token
count; zero `<unk>` tokens in any of the 24 battery outputs;
zero errors in any of the 48 door-legs.

**Cross-check against F16-044 (2026-12-02, crossed build):**
mid12 battery 7f8dff98…, mid12 natural 678e55a4…, short battery
b9b07dd4…, short natural e8ee3fa2… — all four hashes are
byte-identical to F16-044's E4B supplementary rows. The new
tree reproduces the crossed build's E4B outputs exactly.

## Recall — natural (chat) door (oracle cross-check)

- deep24 (×6 incl. oracle LL13): 99 tokens, EOS stop, body ends
  "…The survey marker is HARROW-1007.<channel|>HARROW-1007" —
  the final answer is HARROW-1007, correct, every time; one
  distinct body across all six requests.
- mid12 (×6): 110 tokens, EOS stop, marker HARROW-1007 present
  as the final answer — correct, every time.
- short (×11): 64-token cap reached inside the model's
  reasoning preamble (byte-identical every time) — the named
  F16-027 template-surface remainder, exactly as F16-044 filed
  it for this fixture at this budget; not an engine finding.
  The battery door's short output is likewise byte-identical
  across all eleven.
As in F16-044 §4, the natural bodies carry the F16-027 template
preamble ("The user wants to know… <channel|>") before the
final answer — a template-surface property of the fixture, not
an engine finding; recall itself is correct at 12k and 24k.

## Endurance / drift (long-lived instance, 21 positions, 42 door-legs)

- RSS: 387,936 KB at LL00 → 389,956 KB at LL05 (+2.0 MB, all of
  it in the first deep legs — warm-up class), then FLAT at
  389,956 KB (±0 KB) through LL20 (drift.tsv, 24 samples incl.
  the fresh legs).
- MemAvailable during the endurance instance: 103,367,220 →
  103,602,400 kB across LL00…LL20 (band ±~120 MB, no trend;
  the lower absolute level vs host MemAvailable is the side
  instance's own GPU/host footprint while it lived).
- Latency: battery decode tg — deep24 20.21–20.23 t/s across
  all six runs spread over the whole soak; mid12 20.86–20.88
  t/s; short 21.48–21.58 t/s. No drift beyond noise.
- The final short request (LL20) is byte-identical to the first
  (LL00) on both doors (verified byte-wise).

## Gate verdict

**STABLE.** Against the item-8 standard, on the new tree at a
32768 cap: byte-identical repeats at 24k ×5 (×6 delivered),
12k ×6, short ×11 — zero divergence in any repeated
configuration, on both doors, across fresh processes and within
the long-lived instance; the 21-position endurance sequence
completed with flat RSS after warm-up and no latency drift;
the oracle cross-check passes (LL13 battery output is an exact
prefix of the deep24 body; LL13 natural output is identical to
the deep24 natural body); deep recall correct at 12k/24k on
the natural door; and the fixture's outputs match F16-044's
banked E4B hashes byte-for-byte. No defect named; no fix slice
owed from this gate. F16-045 (resident redeploy) remains
Volmarr's word alone and was NOT crossed.

**Phase 9: F16-145 banked; next F16-146 (F16 soak at 65536).**
