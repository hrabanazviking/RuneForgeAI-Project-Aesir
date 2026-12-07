# F16-124 — Memory-pressure behaviour

**Verdict: GATE PASS. At the budget edge the engine degrades loudly
and never corrupts.** Every refusal observed is a named, structured
error; every output that completed under pressure is byte-identical
to its unpressured oracle. No engine code changed in this slice —
the behaviour measured is the behaviour the tree already had.
Evidence: `~/src/gufo-f16-bench/press124/` on purpleraider
(`logs/pressure.log`, `logs/serve.log`, `samples/`, runner
`run_pressure.sh` + `press_client.py`).

## Setup (purpleraider, gfx1151, 2026-12-07)

Side serve instance only (resident supervisor pid 3453405 verified
alive before/after, never touched): this slice's build of
`gufo serve llm`, E4B F16 PLE rung
(`gemma4-e4b-heretic-housetuned.F16.gguf`), 127.0.0.1:18744,
`-j 2 -c 32768 --max-pending 2`, greedy (t 0, seed 42), think off,
speculative off, RAM cache off. Host pressure: the F16-123 hog
method — 72 GiB of hot anonymous memory held by a transient
process — took MemAvailable 102,272,120 kB (serve loaded) down to
27,445,140 kB. The hog was killed and verified gone afterwards;
MemAvailable returned to 120,772,240 kB at the end of the run.

## Observed behaviour at the edge

1. **Oracle under pressure — no corruption.** Three greedy oracle
   prompts run before, during (hog up), and after the pressure leg:
   all nine outputs byte-identical (`cmp` clean on every pair).
2. **Concurrency shed — named 429.** Six concurrent long prompts
   (13,975 prompt tokens each, 128 max tokens) against 2 sessions +
   queue 2: four completed (finish `stop`, 87 tokens each, all four
   outputs byte-identical, md5 c032112f0cf8e315035823f81587a4f0),
   two were shed in 15 ms with HTTP 429
   `{"error":{"message":"text generation pending queue is full","type":"server_error","code":"queue_full"}}`.
   Burst wall 46.89 s; the serve log records the same two 429s with
   `error_code=queue_full` and no other error.
3. **Oversize prompt — named 400.** A prompt of 186,025 tokens
   against the 32,768 context was refused with HTTP 400
   `code:"context_length_exceeded"`, message naming both numbers:
   "prompt has 186025 tokens but the context is 32768; increase
   --context or shorten the conversation".
4. **GTT budget admission — named refusal before allocation.**
   With `GUFO_GTT_BUDGET_BYTES=1000000000`, both `gufo bench` and
   `gufo serve` exit 1 before allocating: "gemma4 GTT budget
   exceeded ... admission requires 15247661056 B (14.20 GiB) =
   weights 14927147008 B + KV cache 320514048 B + scratch 0 B, plus
   GTT already in use ... and reserve 1073741824 B, against an
   effective GTT budget of 1000000000 B ...; refusing the load
   before allocation instead of failing mid-load at the runtime
   cliff". The in-budget control bench immediately after exits 0.

## Fidelity

Refusal semantics only: greedy outputs are deterministic, so any
silent corruption under pressure would appear as a byte difference
against the unpressured oracle. None did — 9/9 oracle samples and
4/4 burst completions byte-identical. Zero corrupted outputs.
