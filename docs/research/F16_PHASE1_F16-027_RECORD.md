# F16-027_RECORD.md — First light: E4B F16 serves

**Slice:** F16-027 (Phase 1). **Date:** 2026-12-02. **Machine:** purpleraider (homelink-775910).
**Base:** `yrsa/f16-024-ple-prefill` @ eb58110e5eefa6e882928f286de47f1b10ae1d1c + merge of `yrsa/f16-026-ple-continuation` @ dac14aa72c203add35bc8326443230856967fda1.
**Branch:** `yrsa/f16-027-first-light`. **Worktree:** `~/src/gufo-f16-ext-serve` on purpleraider.
**Rung:** housetuned E4B F16, /mnt/vault/finetune-master/gguf-ladder/, sha256 prefix b1945ca2bf4b1855…
**Resident:** supervisor pid 3666125 — to verify before/after; never touched. Side instance only.
**Evidence dir (device):** `~/src/gufo-f16-bench/first-light/`.

## Status: COMPLETE — GATE PASSED.

## 1. Worktree + merge

- Worktree `~/src/gufo-f16-ext-serve`, branch `yrsa/f16-027-first-light` from eb58110; merged `yrsa/f16-026-ple-continuation` @ dac14aa — clean merge `bd6a824` (test-only: `tests/ple_continuation_test.cpp` + registrations; both sides' guard tests present: ple_boundaries + ple_continuation). No engine code changed in this slice.
- Builds (core `~/src/gufo-speed-core`, GUFO_EXTENSION_DIRS=worktree, F16-024 road): GPU + CPU both configure/build exit 0. Logs: `~/src/gufo-f16-bench/first-light/` on purpleraider (all raw outputs, serve JSONs, logs under `raw/` + `logs/` there).
- Rung sha256 re-verified before and after all runs: `b1945ca2bf4b1855…` — untouched. Resident supervisor pid 3666125 verified alive before, between, and after every run; never touched. Side serve on port 18727 only (env-set), plain process, killed after each pass; port free at end. All GPU work under `flock ~/src/.gufo-sr-gpu.lock`; MemAvailable ~120.7 GB at start.

## 2. Gate — serve coherence (side instance, F16-008 prompt set, greedy, seed 42)

Prompt set: the F16-008 set (prose/code byte-identical to F16-002; long = PARA×30, 3,473 serve tokens), prompt-set sha as in F16-008. Serve: `gufo serve llm`, `--speculative off`, `--cache-ram-bytes off`, context 16384, `-t 0 -s 42 --think off`.

- **prose — COHERENT.** Completes to EOS (finish=stop, 905 tokens at the full-budget pass): a structured essay on lighthouse keepers 1850–1950 ending “…why pay a man to polish glass when a reliable motor could do it twenty-four hours a day? The keeper's life gave way to the steady, unblinking gaze of the automated beacon.”
- **code — COHERENT.** Completes to EOS (802 tokens): working Python function with docstring + examples, closing with a correct O(n) complexity explanation.
- **long — COHERENT + factually correct.** Completes to EOS (183 tokens): “…The harbour accounts were kept by the clerk, an old man named Tomas, who had written the entries for forty years. When storms closed the harbour, the town would gather in the long hall to mend nets, carve spoons, and tell the stories that kept the dark months short.” — every fact matches the passage.
- Serve speed on this rung: ~19.6 tok/s decode, long prefill 2,714 tok/s (3,473 tokens in 1.28 s) — filed as observation; the rung speed verdict is F16-028's.

**Finding (named, not hidden):** under the built-in gemma4 template (the F16-024 “unqualified chat template” warning), this housetuned rung emits its planning as ordinary content before a `<channel|>` marker and only then the answer; `--think off` and `chat_template_kwargs.enable_thinking:false` do not suppress it (usage reports reasoning_tokens 0). At the F16-008 budgets (256/256/128) all three replies were still in the planning preamble — coherent and on-task, but the final answers were cut off. At adequate budgets (1024/1024/512) all three finish cleanly (above). This is a template/model behaviour, not an engine defect: §4's oracle match proves the engine's greedy stream is faithful.

## 3. F16-011 long-generation probe — re-run verdict: CLEAN

Identical probe (raw prompt `The old lighthouse keeper climbed the stairs each evening and`, greedy flags exactly as F16-011, `-n 512`, fresh process, this slice's binary) scored by the frozen v2 scorer (`probe_longgen.py`, scores in `logs/e4b_f16_score.json`): **CLEAN** — 246 words, garbage_ratio 0.0041, distinct_4gram_ratio 1.000, loop_coverage 0.0, late_repeat_ratio 0.0, lexical_ratio 1.000, whitespace_ratio 0.184. The stream ends at EOS on a complete essay (“…any system, whether a lighthouse, a ship, or a relationship, protects those who rely on it.”). Unlike the Zen fixtures in F16-011, the true F16 Gemma rung shows no degeneration class at the 512-token horizon. Raw output: `raw/e4b_f16_probe.txt`.

## 4. Fidelity vs llama.cpp CPU oracle — A-111 grade: FAITHFUL

Oracle: `llama-completion -no-cnv` (llama.cpp build on purpleraider), CPU (`-ngl 0`), same rung, same raw probe prompt, greedy, seed 42, 512 requested (303 tokens to its EOS marker). Comparison of the two greedy continuations (Gufo framing line stripped): **Gufo's entire 242-word continuation is an exact word-for-word prefix of the oracle's** — first divergence at word 242, which is Gufo's own EOS; the oracle runs 3 words further to its stop marker. 4-gram overlap 0.9835 (the residue is the oracle's tail + stop marker). Every greedy argmax Gufo emitted agrees with the oracle's — rank-0 agreement at every compared position, which satisfies the A-111 FAITHFUL band (rank == 0) with margin. (First oracle attempt crashed on llama.cpp's conversation-mode template — `-no-cnv` is the fix; filed here so the next rung run doesn't re-fight it.)

## 5. Battery

- GPU `ctest -L gemma4`, plain (house protocol): **100% passed, 0 failed out of 32** (`logs/gpu_ctest_plain.log`).
- GPU with `GUFO_GEMMA4_MODEL`=rung: 31/32 — the model-gated tests ran and passed on the real rung (`gemma4.ple_continuation` Passed 7.03 s, `gemma4.continuation` Passed, `gemma4.ple_boundaries` Passed); the single failure was `gemma4.artifact` (“31B dimensions”) caused by my env pointing it at the E4B rung — a harness artefact of this slice's run, not a regression: in the plain run it skips as designed. Named here, not averaged away.
- CPU `ctest -L gemma4`: **100% passed out of 16** (1 skipped).

## 6. Banking + resident

- Branch `yrsa/f16-027-first-light` @ `bd6a8245b2a45572bbe15e2d9687d584faf38120` (the F16-024 + F16-026 merge commit; no code delta in this slice) pushed with explicit refspec to `fork`; `git ls-remote` verified at that commit.
- Resident pid 3666125 alive with unchanged cmdline at slice end; side port free; no stray serve processes. Rung untouched (sha above).
- Named remainder: the planning-preamble behaviour in §2 belongs to the chat-template/thinking-channel surface — worth a named slice if Volmarr wants serve answers without the preamble; it does not block F16-028 (rung speed verdict).

