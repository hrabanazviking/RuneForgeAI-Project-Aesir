# F16-044 RECORD — Soak the crossed build (side instance)

**Date:** 2026-12-02 ~09:47–09:59 EST, purpleraider (homelink-775910).
**Verdict: STABLE** — matching the item-8 (SR8) standard. The crossed
build sustains repeated deep-context generation with greedy
byte-determinism across fresh processes and inside a long-lived
instance, correct deep recall at 24k and ~31.7k positions, flat
memory, and no latency drift over the 21-position endurance
sequence. Evidence: ~/src/gufo-f16-bench/ext-soak/ on purpleraider
(run_soak2.sh, soak_client2.py, manifest2.log, results2.jsonl,
drift2.tsv, raw/ — 60 output files; run1_harness_bug/ preserved,
see §5). No code changes, no branch — soak/proof slice.
**Resident:** supervisor pid 3666125 verified alive before, during,
and after every leg; never touched. Spare ports 18742/18744 free
afterwards, no stray serve processes, GPU flock free. All GPU legs
under the flock ~/src/.gufo-sr-gpu.lock, serialized. MemAvailable
121,170,084 kB at start, 121,160,616 kB at end.

## Build and fixtures

- Crossed binary: ~/src/gufo-f16-bench/ext-integ/build-gpu/gufo,
  sha256 c839c400df61b2de72db9957a85d913d6848bfd2dc817bc5fc6f8e44be616a99
  (F16-041 combined build: mainline core e4a8857b, API 0.3.56 +
  crossed extension 487b3c98) — identical to the F16-042 rehearsal.
- Primary model: the resident's own 26B-A4B Q8_0 GGUF, sha256
  1f2e89b8382fd2182ef3a7e15a5cf272722f767a8a08a58dd69ae36c52edbf1c,
  served with the resident's exact engine config (F16-042
  replication: serve llm, --cache-ram-bytes off, --speculative mtp
  + resident drafter, GUFO_KV_CACHE_TYPE=f16), side instance only,
  port 18742.
- Supplementary rows (§4): the decided-default E4B F16 rung,
  /mnt/vault/finetune-master/gguf-ladder/gemma4-e4b-heretic-housetuned.F16.gguf,
  sha256 b1945ca2bf4b1855… (head pin; full pin in manifest2.log),
  same crossed binary, port 18744, speculative off (no E4B
  drafter exists), KV f16.
- Prompts: the item-8 survey-archive files, byte-reused from
  ~/src/gufo-sr8-soak/ — prompt24k.txt sha256 5e018aa6…,
  prompt12k.txt 2de6cf89…, prompt31k.txt 2b683cc1…,
  prompt_short.txt b499a9c8…. Server-reported prompt_tokens on
  this tokenizer: 24,221 (24k file), 12,110 (12k), 35 (short);
  the deep31 leg ran 512 generated tokens at ~31.7k total
  positions. Record 7's marker is HARROW-1007 in every archive
  file; the short prompt's expected answer is "Paris".

## Protocol (item-8, with two stated adaptations)

SR8's protocol: byte-identical repeats at 24k ×5, 12k ×6, short
×11; a 21-request endurance sequence on one long-lived instance
(short, deep24, short, deep31, short, mid12, short, deep24, short,
mid12, short, mid12, short, oracle24@128, short, mid12, short,
mid12, short, mid12, short); memory-drift watch (RSS +
MemAvailable after every request); oracle-class recall check
(the tail question asks for Record 7's marker, near the start of
the archive). Greedy, seed 1234 in SR8 — seed 1234 used here too.

Adaptations, stated plainly (door semantics follow the model, as
SR8's own oracle section characterized door differences rather
than hiding them):
1. Each leg ran on BOTH doors. Natural leg: /v1/chat/completions
   (the resident model's natural door — SR8's natural leg used
   the llama /completion door of its model's serve path), greedy,
   stops at EOS. Battery leg: /v1/completions with
   ignore_eos=true, cache_prompt=false (SR8's battery door,
   verbatim), forcing full-length decode at depth.
2. The endurance wall-clock compresses (~7 min for the 21-position
   sequence, ~12 min total run): the crossed build prefills the
   24k archive at ~2,370 t/s and decodes at depth at 106–145 t/s,
   vs SR8's Ministral at ~22/11 t/s (~3 h). The protocol's request
   counts, depths, and repeat counts are unchanged; the drift
   series is sampled per request, exactly as SR8.

A note on the battery door's first token: raw-completion at 24k
opens with a wrong marker (BASALT-1001) and continues
archive-style — a door-semantics property of an instruct model
without its chat template, not a recall failure: the natural
(chat) door answers HARROW-1007 exactly at every depth (below),
and SR8 filed the analogous ignore_eos divergence the same way
(characterized, not dressed as a pass or a defect).

## Repeatability — byte-identical everywhere (battery door)

| Leg | Repeats | sha256 (first 8) | Result |
|---|---|---|---|
| deep24, 512 tok @ 24,221 prompt | ×5 (3 fresh processes + LL01 + LL07 in the long-lived instance) | d16bbeca | IDENTICAL all five |
| deep24 oracle, 128 tok (LL13) | ×1 | fc2249a9 | exact prefix of the 512-tok body |
| mid12, 256 tok @ 12,110 prompt | ×6 (LL05/09/11/15/17/19) | 82f055e0 | IDENTICAL all six |
| short, 64 tok | ×11 (LL00…LL20 even positions) | 09a189ba | IDENTICAL all eleven, first == last |
| deep31, 512 tok (LL03) | ×1 | 6775d035 | full length at ~31.7k positions |

Full sha256 (deep24 battery):
d16bbeca466c06e3d9d95c531470a3c274996416f82ef5f4dec0838653df0706.
Every battery leg finished `length` at the full requested token
count; zero `<unk>` tokens in any of the 30 battery outputs.

## Recall — natural (chat) door

- deep24 (×5 + LL13): "HARROW-1007", 7 tokens, EOS stop — exact,
  every time; one distinct body across all six requests.
- mid12 (×6): "HARROW-1007", 7 tokens, EOS — exact, every time.
- deep31 (LL03): "HARROW-1007", 7 tokens, EOS — attention intact
  at ~31.7k positions after the endurance sequence had begun.
- short (×11): "Paris", 1 token, EOS — exact, every time.
Deep recall is functionally intact at 12k, 24k, and ~31.7k after
the full soak, on the door the resident actually serves.

## Endurance / drift (long-lived 26B instance, 21 positions, 42 requests)

- RSS: 1,630,420 KB after request LL00 → 1,633,452 KB at LL03
  (+3.0 MB, all of it in the first deep legs — warm-up class),
  then FLAT at 1,633,452 KB (±0 KB) through LL20. No leak, no creep.
- MemAvailable during the endurance instance: 87,133,696 →
  87,150,600 kB across LL00…LL20 (band ±~30 MB, no trend).
- Latency: battery decode tg — deep24 106.23–109.14 t/s across
  the five runs spread over the whole soak; mid12 141.93→144.81
  t/s (slight rise, no decay); short 169.85–185.01 t/s (first-run
  warm-up, then a ~170 t/s band). No drift beyond warm-up.
- The final short request (LL20) is byte-identical to the first
  (LL00) on both doors.

## §4 Supplementary rows — E4B F16 rung (the decided default)

Own instance, own rows; not a substitute for the rows above.
- mid12 battery ×3: byte-identical, sha256 7f8dff98… — and the
  same hash as the aborted run-1 attempt's E4B legs, i.e.
  identical across server processes and across runs.
- mid12 natural ×3: byte-identical (sha 678e55a4…), 110 tokens,
  EOS stop; the body carries the F16-027 template preamble
  ("The user wants to know… <channel|>") and ends with the final
  answer HARROW-1007 — recall CORRECT, preamble is the named
  F16-027 template-surface remainder, not an engine finding.
- short battery ×3 byte-identical (b9b07dd4…); short natural ×3
  byte-identical (e8ee3fa2…, 64-token cap reached inside the
  preamble — the same F16-027 remainder at small budgets).
- RSS flat: 388,724 → 388,824 KB (+100 KB) across all six legs;
  decode 18.9 t/s at mid12 depth, consistent with F16-028.

## §5 Run-1 harness failure, preserved

The first attempt (run_soak.sh, artifacts in
ext-soak/run1_harness_bug/) raced its readiness check: /v1/models
returned 200 from a still-shutting-down predecessor (and, on the
long-lived instance, before load completed — the F16-002 harness
bug class), so most legs fired at a dying or loading server
(connection refused / 503). The legs that did land were already
byte-identical (FRESH_B1 == FRESH_B3, E4B_M1 == E4B_M2). Run 2
fixed readiness to a probe chat completion (a real 1-token
generation must return 200) plus a port-free wait after every
shutdown; all 30 legs then landed rc=0. Harness defect only —
no engine finding; recorded here so the run-1 evidence on disk
is never mistaken for a soak result.

## Gate verdict

**STABLE.** Against the item-8 standard: byte-identical repeats
at 24k ×5, 12k ×6, short ×11 (zero divergence in any repeated
configuration, across processes and within the long-lived
instance); the 21-position endurance sequence completed with
flat RSS after warm-up and no latency drift; deep recall exact
at 12k/24k/~31.7k on the natural door; the E4B F16 default rung
byte-identical on every repeated row with correct recall. The
crossed build has earned the trust F16-045's proposal requires.
F16-045 (the actual redeploy) remains Volmarr's word alone and
was NOT crossed. Phase 2's remaining slice is F16-043 (runbook)
in parallel; F16-046 closes the phase.
