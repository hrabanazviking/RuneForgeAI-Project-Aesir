# F16-011 — Long-generation correctness probe (512 greedy tokens)

- Slice: F16-011, Gufo F16 speed + robustness campaign. Date: 2026-12-02.
- Machine: purpleraider (homelink-775910, gfx1151). Binary: `~/src/gufo-f16-verify/build/gpu-test/gufo` @ 1266de51b99779c2f704b1b94837a34a268aa0e8 (rev-parse verified on device).
- Resident safety: Gufo supervisor pid 3666125 verified alive before the run; re-verified after (see Verdicts). GPU work serialized under `flock ~/src/.gufo-sr-gpu.lock`; MemAvailable 113,816,400 kB at start.
- Probe code: `~/src/gufo-f16-bench/longgen/probe_longgen.py` (sha256 23948e75…) + runner `run_longgen.sh` (sha256 36603039…) on purpleraider — bench tooling, kept with the raw outputs like the F16-007 precision probe, not banked into the engine tree.
- Raw outputs + logs: `~/src/gufo-f16-bench/longgen/raw/` and `.../logs/` on purpleraider (full 512-token greedy outputs archived there for later-phase diffs).

## Substitution (stated plainly)

No true F16 fixture loads on the current tree (FIXTURES.md: stories260K F16 load-refused; housetuned E4B ladder PLE-blocked until Phase 1 / F16-017). Per coordinator ground truth, the probe runs on the loadable Gemma-shape set: the Zen 4B family (IQ3_XXS control + IQ1_S / IQ2_S / IQ2_XS / IQ2_M rungs), with the Zen F32 file (`~/src/t3-fixtures/refs/zen.F32ref.gguf`, sha256 68c0c721…) run on **CPU** (`--cpu`) as the oracle continuation of the same prompt. **The true F16 Gemma verdict waits for Phase 1**; probe, prompt, and scoring are frozen so the identical probe re-runs unchanged the day PLE lands. Note (K12, from FIXTURES.md headers): the file named IQ2_S contains zero IQ2_S tensors (IQ2_XS×176+IQ3_S×40) and the file named IQ2_M contains zero IQ2_M tensors (IQ2_S×176+IQ3_S×40) — verdicts name files, not filename-claimed types.

## Method

- Prompt (raw, no chat template, identical for every fixture and the oracle): `The old lighthouse keeper climbed the stairs each evening and`
- Sampling: greedy — `-t 0 --top-k 0 --top-p 1.0 --min-p 0 --repeat-penalty 1.0 --frequency-penalty 0 --presence-penalty 0 -s 42 -n 512`. Depth stated (F16-004 protocol): generation starts at prompt depth d10 (10 prompt tokens) and decodes to depth ~522; warm state = fresh process per fixture, model load outside generation.
- Numerics band: PRECISION_BOUNDS_GPU.md (F16-007) — F32-accumulate filed bounds are the reference frame; this probe is the behavioural (long-horizon) complement: degeneration that per-op bounds cannot see.

## Metrics (defined here, implemented in probe_longgen.py)

- **garbage_ratio**: fraction of whitespace-split words containing U+FFFD or a C0/C1 control char, or consisting solely of non-letter symbols (>2 chars, excluding ordinary numeric/punctuation tokens). nonprint_ratio (control chars / all chars) reported alongside.
- **Repetition class** (word-level n-grams): distinct_4gram_ratio = unique word-4grams / total word-4grams (1.0 = no 4-word phrase ever repeats); loop_coverage = (count of the most frequent word-8gram × 8) / total words — the share of the stream one repeated 8-word cycle can explain; late_repeat_ratio = fraction of second-half 4grams already present in the first half.
- **Oracle comparison**: oracle_first_divergence_word = first word index where the fixture continuation differs from the CPU F32 oracle's; oracle_4gram_overlap = fraction of the fixture's 4grams present in the oracle's 4gram set.
- **Verdict thresholds**: DEGENERATED if garbage_ratio > 0.05, or loop_coverage > 0.50, or distinct_4gram_ratio < 0.30. DEGRADED if garbage_ratio > 0.01, or loop_coverage > 0.25, or distinct_4gram_ratio < 0.60, or late_repeat_ratio > 0.50. Otherwise CLEAN. (Oracle divergence alone never degenerates a verdict — greedy continuations legitimately diverge; it is reported as evidence.)


## Scorer v2 — bugs found in the probe itself and fixed (house law 5)

Scorer v1 (sha256 23948e75…) misjudged two outputs, caught by reading the raw text against its scores: (1) its loop_coverage (top-8gram count × 8 / words) returned 2.04 for IQ1_S — impossible for a coverage; (2) it scored the F32 oracle CLEAN although the oracle text is word-salad from the first token, because n-gram novelty is maximal for incoherent text. Fixes in v2 (sha256 7df15de9…, the version of record): period-based loop_coverage (longest suffix explained by a repeating period-p word pattern, p ∈ 1..32); lexical_ratio (fraction of Latin words ≥3 chars found in `/usr/share/dict/words`; CJK excluded, cjk_ratio reported); whitespace_ratio (whitespace chars / total chars). Verdict thresholds extended: DEGENERATED also if lexical < 0.50 or whitespace > 0.45; DEGRADED also if lexical < 0.80 or whitespace > 0.30 (lexical gate skipped when < 20 Latin words). All verdicts below are v2. Full scores: `scores_v2.jsonl` + `run_meta.json` in the bench dir.

## Per-fixture verdicts (512 greedy tokens requested; source: run_meta.json + scores_v2.jsonl in ~/src/gufo-f16-bench/longgen/)

| Fixture (file) | Tokens | tok/s | Verdict | Numbers behind it |
|---|---|---|---|---|
| Zen F32 oracle — CPU (`zen.F32ref.gguf`, --cpu) | 512 (full) | 4.22 | **DEGENERATED** | lexical 0.385, garbage 0.0096, d4 1.000 (maximally novel = word salad), cjk 0.260. Incoherent mixed-script fragments from the first generated token. Trace: see logs/oracle_f32_cpu.verbose.log. |
| Zen F32 oracle — GPU (cross-check) | 512 (full) | 20.39 | **DEGENERATED** | whitespace 0.770, only 12 words in 512 tokens — punctuation/blank-line collapse. TokenTrace a251066f512a67e3c1904afa9e92017c2cf80abfd22d2e9b6d831612732dfc15 (identical across two independent runs — greedy path is deterministic). |
| Zen IQ3_XXS control (`zen-4b.i1-IQ3_XXS.gguf`) | 144 (EOS) | 42.75 | **CLEAN** | d4 0.875, lexical 1.000, garbage 0, late_repeat 0.267. Caveat: coherent but off-task — it completes one English sentence, then writes a Chinese grammar analysis of it and stops. No degeneration in the tokens produced; the 512-token horizon was not reached (EOS). Trace 0f2b37eb1f9cd434bc60d8625420109c1339b008328306445ba7e769e4746f08. |
| Zen IQ1_S (`zen-4b.i1-IQ1_S.gguf`) | 512 (full) | 56.79 | **DEGENERATED** | d4 0.074 (92.6% of 4-word phrases repeat), lexical 1.000, garbage 0. Tail collapses into an exact "the same!?" two-word loop for the majority of the stream. Trace 209c3c85ce8c6a7981d1d2289baa71954b50b94868f45f825db76338a9c9f26f. |
| Zen IQ2_S file (`zen-4b.i1-IQ2_S.gguf`; header: IQ2_XS×176+IQ3_S×40) | 142 (EOS) | 45.27 | **CLEAN** | d4 0.899, lexical 1.000, garbage 0, late_repeat 0.063. Coherent, complete short answer (drifts into a worked arithmetic answer, but well-formed throughout). 512-token horizon not reached (EOS). Trace 7df7ea72a9d4ae441e269824f04b8c58860e6a748831d8e9dcf5318be469927e. |
| Zen IQ2_XS (`zen-4b.i1-IQ2_XS.gguf`) | 512 (full) | 46.52 | **DEGENERATED** | d4 0.051, loop_coverage 0.498 (period 16), late_repeat 0.813, lexical 1.000. Coherent opening decays into a 16-word narrative cycle ("climbed the stairs each evening and descended the stairs to the morning…") repeated to the end. Trace 9b9e1423915faba8058b4d593f4a7609e65ba971fd9d581b39b6350f32b96eea. |
| Zen IQ2_M file (`zen-4b.i1-IQ2_M.gguf`; header: IQ2_S×176+IQ3_S×40) | 512 (full) | 44.73 | **DEGENERATED** | d4 0.065, loop_coverage 0.936 (period 20), late_repeat 1.000, lexical 1.000. 93.6% of the stream is one 20-word sentence cycle repeated verbatim. Trace 3c5326ef1062311bef57865295e63f6bb39bdb9e3ef9eca600e8f1d6c7110df9. |

## The oracle finding (load-bearing)

Every fixture's oracle_first_divergence_word is 0 and oracle_4gram_overlap is 0.0 — **because the oracle continuation itself is degenerate from its first token on both executors**, not because the fixtures diverge from a healthy reference. The Zen F32 file is a tensor-parity reference from the T3 campaign (FIXTURES.md §2.2: "oracle, not a bench fixture"); as a generation reference it fails on CPU and GPU alike, in two different failure shapes (word salad vs whitespace collapse — the two executors do not even agree with each other; their TokenTraces and texts differ completely). Consequences: (1) fixture verdicts above rest on the intrinsic metrics (garbage / repetition / lexical / whitespace), which need no oracle; (2) **no CPU-vs-GPU or quant-vs-F32 continuation agreement can be claimed from this oracle** — a generation-validated F32 reference is a named gap for a later phase; (3) the degeneration pattern in the quants (lexically perfect, syntactically looping) is a *repetition-class* failure, invisible to per-op precision bounds (F16-007) and to first-token gates — exactly the failure class this probe exists to catch. Whether the quant loops are model-inherent (greedy decoding of a small model on an open-ended fragment) or engine-induced cannot be separated with a broken oracle; that separation is the first job when a valid F32 reference or the Phase-1 F16 Gemma fixture lands, and this probe re-runs unchanged for it.

## Gate statement

Probe runs end-to-end (runner + verbose provenance pass + v2 scorer, all on purpleraider under the GPU flock, resident pid 3666125 verified alive before, between, and after every run). Verdict filed per fixture, including four honest DEGENERATED verdicts (both oracle runs, IQ1_S, IQ2_XS, IQ2_M file) and two CLEAN verdicts with EOS caveats. Archived: full greedy outputs `~/src/gufo-f16-bench/longgen/raw/*.txt`, verbose provenance `vraw/` + `logs/`, scores `scores_v2.jsonl`, run metadata `run_meta.json`. F16-011: COMPLETE.
