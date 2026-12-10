# F16-152 RECORD — Speculation fault behaviour — GATE PASS (every injected fault degrades to AR-identical output or a loud load refusal; degradation visible in telemetry; clean-MTP near-tie divergence re-measured and filed, not hidden)

**Run:** 2026-12-09 19:22:41–19:34:44 EST (SPEC152_DONE in the
on-device manifest152.log). Worker-verified from disk/device:
every verdict below is from ~/src/gufo-f16-bench/spec152/ on
purpleraider (manifest152.log, results152.jsonl — 16 door-legs,
serve_ar.log, serve_mtp_clean.log, serve_mtp_wrong.log,
serve_mtp_corrupt.log, serve_mtp_trunc.log, raw/ outputs +
responses + draft traces). Binary sha256 2891e369… (the
F16-145…151 binary, Ugla main 98097c7c); model gemma4 E4B F16
GGUF sha256 b1945ca2… and drafter sha256 b6a72311…, both
re-verified unchanged after all runs. All GPU legs under the
flock, serialized; flock free of this crew at close (the D1
fix crew held it next, by its own work).

## Engagement — speculation IS engageable on this path, in exactly the Phase 6 configuration

F16-151's note stands for the F16-145…150 serve config: it
runs speculative off because it loads no drafter. But Phase 6
proved an E4B drafter configuration on this model family, and
this slice engaged it on the current soak145 binary:

- **Proven configuration (F16-105/109/112):** target
  gemma4-e4b-heretic-housetuned.F16.gguf + drafter
  `mtp-gemma-4-E4B-it.Q8_0.gguf` (sha256
  b6a723115efa510d3b3215db1e26790dae84cd08c2134a764f3d194f1f0c3376,
  the F16-112 pin, in ~/models/gufo-speed/), serve flags
  `--speculative mtp --mtp-model <drafter>`, GUFO_KV_CACHE_TYPE=f16,
  --context 32768, --cache-ram-bytes off (the F16-145 serve
  shape plus the Phase 6 speculative flags).
- **Engagement proven live:** the clean-MTP serve's usage
  blocks carry nonzero draft counters on every leg (e.g.
  short battery: drafted 72 / accepted 45; mid12 battery:
  drafted 257 / accepted 233; repeat battery: drafted 116 /
  accepted 116), the draft trace holds 108 verify cycles, and
  wall times show the speculative speedup (short battery
  3.28 s AR → 1.17 s MTP; repeat battery 7.28 s → 1.88 s).
  Speculation was really on, not nominal.

## AR baseline (hash-pinned, reproduced)

Greedy, seed 1234, battery door (/v1/completions, ignore_eos)
+ natural door (chat), fresh AR serve:

| Leg | Battery sha256 | Natural sha256 |
|---|---|---|
| short, 64 tok | **b9b07dd4e7718454…** (known-good ✓) | e8ee3fa2f39d455d… (= F16-145 ✓) |
| mid12, 256 tok @ 12,110 prompt | **7f8dff9807864566…** (known-good ✓) | 678e55a41af848fc… (= F16-145 ✓) |
| repeat, 128 tok (this slice's prompt, sha 5068d755…) | c891e1b5b589f555… | 052c38be84c17bb5… |

## Fault cases — gate verdict per case

Gate: *outputs match AR byte-for-byte under every injected
fault; the degradation is visible in telemetry.*

### F-A — Corrupted drafter at runtime (bad draft tensors) — PASS, with total acceptance collapse on the short legs

Fault artifact: a **copy** of the E4B drafter
(spec152/drafter_corrupt.gguf, sha256 4576ce3f…) with 8 KiB
XOR-0xFF flips at 45% / 65% / 85% of the file (tensor-data
region). Originals never modified. The serve **loaded and
ran** with it — this is the true runtime draft-path fault.

| Leg | Output vs AR | Drafted / accepted (usage) |
|---|---|---|
| short natural | **IDENTICAL** (e8ee3fa2…) | 136 / **0** |
| short battery | **IDENTICAL** (b9b07dd4…) | 59 / **0** |
| mid12 natural | **IDENTICAL** (678e55a4…) | 110 / 31 |
| mid12 battery | **IDENTICAL** (7f8dff98…) | 238 / 212 |

4/4 door-rows byte-identical to AR. Acceptance collapsed to
**zero** on both short legs; on mid12 it degraded partially
(natural 31/110 ≈ 28% vs clean 88/162 ≈ 54%; battery
212/238 ≈ 89% vs clean 233/257 ≈ 91% — the flips' effect is
region/prompt-dependent, stated as measured). The gate's
property held at every acceptance level, including 0: the
verify path never emitted a token AR would not. No crash, no
error, all legs HTTP 200 at full token counts. Degradation
visible: the serve log prints `ACCEPTANCE class=mtp …
drafted=14 accepted=0 rate=0.0000` lines and per-request
`draft_accepted=0 draft_proposed=… draft_rounds=…` fields;
the corrupt draft trace holds 226 verify cycles for roughly
the clean run's token count (108 cycles) — more rounds,
fewer tokens per round, exactly the collapse signature.

### F-B — Mismatched drafter artifact (26B MTP drafter on the E4B target) — PASS by loud load refusal

Serve exited at load, rc=1, zero tokens served, with the
exact validation error (serve_mtp_wrong.log):

`Error loading model '…gemma4-e4b-heretic-housetuned.F16.gguf': Failed to create Gemma 4 model: MTP drafter: gemma4-assistant embedding_length_out must match the target`

A draft-path configuration fault is refused loudly at the
door with its cause named — it never reaches generation.

### F-C — Truncated drafter artifact (first 2,000,000 bytes only) — PASS by loud load failure, with a labelling wart (Finding W1)

Serve exited at load, rc=1, zero tokens served
(serve_mtp_trunc.log carries the loader's load_failed
event). The failure is loud; its message is not accurate —
see W1 below.

## Clean-MTP baseline caveat — the pre-existing near-tie divergence, re-measured (not a fault effect)

Clean MTP vs AR on this serve path: byte-identical on 3 of
6 door-rows (short battery, mid12 natural, repeat battery)
and divergent on 3 (short natural, mid12 battery, repeat
natural). This is the known F16-101-1 / F16-105 defect
family — near-tie argmax flips between AR decode and the
batched MTP verify path — reproduced here on the current
main binary, not caused by any injected fault (it appears
with the pristine, hash-pinned drafter). Two consequences,
stated plainly: (1) this slice's gate is judged on the
fault legs' own AR-identity, which is 4/4 plus two loud
refusals — the gate passes on its own terms; (2) anyone
reading this record must not take it as "MTP output is
byte-identical to AR in general" — it is not, per F16-105
and this re-measurement, and that remains the standing
house judgement call filed at F16-105/F16-112. Notably,
the corrupted-drafter mid12 battery leg was AR-identical
on a row where clean MTP diverges: fault degradation to
AR held even there.

## Findings

- **No gate defect found:** no wrong token under any
  injected fault, no silent degradation (every fault leg's
  acceptance is on the telemetry surfaces below), no crash.
- **W1 — truncated-drafter load error mislabels its
  cause.** The serve's fatal line for the truncated
  drafter reads `Failed to create Gemma 4 model:
  unqualified gemma4 chat template (sha256 33204f1a…)` —
  the same string that appears as a benign WARN in every
  successful load. The true cause (the drafter GGUF is
  truncated/unparseable) is nowhere in the message. Filed
  as a minor error-labelling wart in the loader's error
  propagation, not a correctness defect: the load still
  fails loudly and serves nothing. An engine fix is
  flagged, not attempted (not trivially localisable from
  this slice's evidence).
- **Telemetry surfaces for speculation on this path**
  (all verified live this slice): per-request usage
  `draft_tokens` / `draft_tokens_accepted`; serve-log
  per-request `draft_accepted/draft_proposed/draft_rounds`
  fields; serve-log `ACCEPTANCE class=…` aggregate lines;
  `--draft-trace` JSONL (per-cycle accepted/drafter_steps).
  No GRAPH_SPEC lines appear in these serve logs — graph
  capture was off (GUFO_GRAPH_DECODE unset), which is
  F16-151's surface, not this slice's.

## Discipline notes

- Resident supervisor pid 3453405 alive and untouched
  before, during, and after (manifest resident_before_ok /
  resident_after: 3453405). Transient Ollama :11437 never
  touched. Model, drafter, and binary sha256 re-verified
  unchanged at close; MemAvailable restored to
  120,994,500 kB; port 18753 free; no stray serve
  processes. Fault artifacts were copies inside the bench
  dir only; no original model/drafter file was modified.
- The two load-refusal legs each cost ~5 minutes of
  runner wall time in the readiness probe (150 polls
  against a dead serve) — harness behaviour, recorded so
  the wait is not mistaken for a hang in the manifest.
- Evidence on device: manifest152.log, results152.jsonl,
  serve_ar.log, serve_mtp_clean.log, serve_mtp_wrong.log,
  serve_mtp_corrupt.log, serve_mtp_trunc.log,
  client152.py, run152.sh, prompt_repeat.txt,
  drafter_corrupt.gguf, drafter_trunc.gguf, raw/ (16
  output bodies, 16 full responses, mtp_clean_trace.jsonl,
  mtp_corrupt_trace.jsonl) in ~/src/gufo-f16-bench/spec152/.
  Records-only slice (F16-145…151 pattern): no repo code
  changed, no commit.

**Phase 9: F16-145, F16-146, F16-147, F16-148 banked;
F16-149 executed — gate FAIL on DEFECT F16-149-D1 (fix
crew's slice, parallel); F16-150 banked — GATE PASS;
F16-151 executed — GATE PASS with findings. F16-152
executed — GATE PASS (fault legs 4/4 AR-identical, two
loud load refusals, collapse visible in telemetry), with
finding W1 and the clean-MTP near-tie caveat above.**
