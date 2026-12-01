# Gufo SR8 long-context soak — Aesir evidence copy

Banked into Project Aesir (knowledge-vault participation; Aesir build
stays PAUSED) from the Gufo SPEED + ROBUSTNESS campaign, item 8.
Source: gufo fork branch yrsa/sr8-longctx-soak @ 07579169, integrated
into yrsa/our-gufo as d88c9dea (2026-12-01). Verdict: STABLE at the
32768 GPU context cap. The record below is verbatim from the fork:
docs/internal/models/ministral3/SR8_LONGCTX_SOAK.md.

# SR8 -- Long-context stability soak at the 32768 GPU context cap

Date: 2026-11-30 (EST evening). Machine: purpleraider (Strix Halo,
gfx1151). Tree: yrsa/sr8-longctx-soak at f3ad1591 (item 1's tiled
online-softmax attention integrated; llama-family GPU context cap
32768). Model: Ministral-3-3B-Instruct-2512-Q4_K_M.gguf from
~/src/gufo-fixtures-models/ministral3/. Side instance only:
`gufo serve llm -c 32768 -p 18541 -t 0`, torn down after; the
resident production instance (pid 3666125, :11435) was verified
answering before and after and never touched. All GPU legs ran
under flock ~/src/.gufo-sr-gpu.lock, one battery leg per hold.

## Method

Prompts are synthetic survey archives: numbered records, each with
a distinct survey marker. Record 7 (near the START of the archive)
holds marker HARROW-1007; the tail instruction asks for Record 7's
marker only, so a correct answer proves attention reaches back
across the whole filled context. Token counts are server-reported
(prompt_tokens). Requests: greedy (temperature 0, seed 1234),
cache_prompt=false. Two configurations:

- natural: /completion, stops at EOS on its own.
- battery: /v1/completions with ignore_eos=true (the llama.cpp-style
  /completion validator rejects the ignore_eos field; the OpenAI
  door accepts it), so decode runs the full requested length at
  depth instead of stopping after the 8-token answer.

## Battery results (battery configuration unless noted)

| Leg | Prompt tok | Gen tok | Wall (s) | Prefill t/s | Decode tg t/s | sha256 (first 8) | Verdict |
|---|---|---|---|---|---|---|---|
| FRESH A1 (natural) | 24017 | 8 (EOS) | 1138.9 | 21.10 | 11.10 (8 tok) | 9355eb2e | answer + EOS stop, matches oracle natural exactly in class |
| FRESH B1 | 24017 | 512 | 1182.1 | 21.17 | 10.72 | 39c194c5 | full length, marker first |
| FRESH B2 | 24017 | 512 | 1135.8 | 22.05 | 10.98 | 39c194c5 | byte-identical to B1 |
| FRESH B3 | 24017 | 512 | 1122.9 | 22.31 | 11.04 | 39c194c5 | byte-identical to B1 |
| LL01 deep24 (long-lived) | 24017 | 512 | 1122.0 | 22.33 | 11.02 | 39c194c5 | byte-identical to fresh runs |
| LL07 deep24 (long-lived) | 24017 | 512 | 1134.9 | 22.08 | 10.88 | 39c194c5 | byte-identical (5th identical deep24) |
| LL03 deep31 (long-lived) | 31011 | 512 | 1784.6 | 17.96 | 8.90 | 6e0f7ac2 | full length at 31523 total positions, marker first |
| LL13 oracle24 (long-lived) | 24017 | 128 | 1098.5 | 22.09 | 11.20 | 6a774e71 | 128-tok output is an exact prefix of the 512-tok B1 output |
| mid12 legs LL05/09/11/15/17/19 | 12007 | 256 | 322.8-328.3 | 38.19-38.87 | 18.44-18.48 | a551fff2 (all six) | byte-identical across all six repeats |
| short legs LL00/02/.../20 (11x) | 33 | 64 | 1.54-1.67 | ~50-52 | 63.57-70.97 | c805ce83 (all eleven) | byte-identical, first == last |

Repeatability verdict: GREEDY DETERMINISM HOLDS at depth. The 24k
512-token generation was produced five times (three fresh server
processes, twice inside the long-lived instance) and is
byte-identical every time (sha256
39c194c5231a41bdebf3eb8de89b098af6016b9dac4fd879588eff50dd83fd85,
2181 chars). No divergence was observed in any repeated
configuration (deep24 x5, mid12 x6, short x11).

Output sanity: every deep/mid output begins with the correct
Record 7 marker (HARROW-1007) -- attention at 12k/24k/31k depth is
functionally intact after the full soak. Zero `<unk>` tokens and
zero NaN/garbage markers across all 25 recorded outputs. Under
ignore_eos the model repeatedly emits its EOS token (rendered
</s>, 4-5 per output) and then continues with archive-like text;
that is the expected shape of EOS-suppressed decoding, bounded and
stable, not a corruption class. In the natural configuration the
same prompt answers and stops cleanly at 8 tokens.

## Endurance / resource drift (long-lived instance, 21 requests)

Sequence: short, deep24, short, deep31, short, mid12, short,
deep24, short, mid12, short, mid12, short, oracle24, short, mid12,
short, mid12, short, mid12, short.

- RSS: 2,340,076 KB after request 0 -> 2,362,696 KB after request
  20. Total +22.6 MB, ALL of it in requests 0-6 (warm-up
  allocations); requests 7-20 are flat within +/-4 KB. No leak,
  no creep.
- Device memory (mem_info_vram_used, includes the resident's
  ~3.03 GB baseline): 3,026,157,568 B after the first deep leg and
  identical after every subsequent leg. Flat.
- Latency: short-request decode tg settles from 70.97 t/s (first)
  to a 63.6-68.5 t/s band and stays there; deep24 tg 10.72-11.04
  t/s across five runs spread over ~3 hours; mid12 tg
  18.44-18.48 t/s across six runs. No drift beyond first-run
  warm-up.
- The final short request (LL20) is byte-identical to the first
  (LL00), sha256 c805ce83....

## Oracle cross-check at ~24k (llama.cpp CPU, ~/ai/llama.cpp)

Same GGUF, same prompt file, greedy, CPU (-ngl 0).

- Natural configuration: EXACT behaviour match. Oracle:
  prompt eval 24020 tokens, generates the answer and stops at EOS
  after 8 tokens ("HARROW-1007"). Gufo FRESH A1: 24017 prompt
  tokens, predicted_n 8, content " HARROW-1007", stop at EOS.
  (The 3-token prompt-count difference is oracle-side accounting:
  llama-completion ran in conversation mode; Gufo's count is its
  own tokenizer's.)
- ignore_eos 128-token leg: the answer span is identical
  ("HARROW-1007"), then the two DIVERGE by design of the flag, not
  by fidelity: llama.cpp's --ignore-eos bans the EOS token, so
  generation continues with the next-best token (". (The question
  refers to Record 7..."); Gufo's ignore_eos suppresses only the
  stop, so the EOS token itself is emitted (rendered </s>)
  repeatedly. Divergence point: the first post-answer token
  (generated token ~3 in detokenized text, the position where EOS
  was the argmax). Characterized, not dressed as a pass: under
  matched semantics (natural) the outputs agree exactly; under
  ignore_eos the flag means different things in the two servers.

## Filed defect (observed, out of this leg's fix scope)

Component-cache capture never succeeds on the llama serve path.
Every request logs, at each snapshot boundary,
`[cache] event=capture_failed reason=ledger reserve requires a
nonzero allocation category` followed by `snapshot_skipped`, and
the response timings report component_cache.captures=0 with
reuse=none -- including for repeated identical prompts with
cache enabled. Effect: prefix/component reuse silently never
happens on this path (correctness unaffected; every soak leg above
ran with cache_prompt=false and full prefill). Reproduction: any
gufo serve llm /completion or /v1/completions request longer than
~2048 tokens against this build; watch the server log. The defect
is in the cache ledger/category wiring, not in the attention
kernel or the llama forward path, and predates this branch (same
lines in the A1 natural run, the first soak leg). Filed here for
the cache owner; not fixed in SR8.

## Neighbour proof

llama_attention_kernel_test built from this tree: PASS, including
pos 24575 (worst err 4.0e-08) and pos 32767 (worst err 3.8e-08).

## Verdict

STABLE. At the new 32768 cap the online-softmax kernel and the
llama serve path sustain repeated deep-context generation with
greedy byte-determinism across processes and within a long-lived
instance, correct deep recall at 31k positions, flat memory, and
no latency drift over a 21-request mixed endurance sequence
(~3 hours of continuous deep serving). The only findings are the
ignore_eos semantics difference vs llama.cpp (documented above)
and the pre-existing component-cache capture defect (filed
above). No code changes were needed on this branch.
