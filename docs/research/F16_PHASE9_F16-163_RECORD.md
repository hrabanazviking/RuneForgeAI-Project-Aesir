# F16-163 RECORD — Rollback rehearsal, full stack — GATE PASS

**Slice:** F16-163, Phase 9 (Robustness). **Run:** 2026-12-10
06:32:23–06:32:39 EST on purpleraider (side instance :18763
only). Evidence on device: `~/src/gufo-f16-bench/rollback163/`
(manifest.log, results.json, kit/SHA256SUMS, out/ — 9 output
files, serve_A/B/C logs, rollback163.py sha256 a6c4a107…).
Procedure banked in-repo: `docs/internal/ROLLBACK.md` on
branch `yrsa/f16-163-rollback-rehearsal` @ a0f354fc
(ls-remote verified; base fork/main 484d97ea, main unmoved).

## The two trees (repo terms, evidence)

- **Campaign-start tree:** `1266de51b99779c2f704b1b94837a34a268aa0e8`
  — the build base seated 2026-12-01 (Step A integration head
  on yrsa/our-gufo). Verified live this run: it is a **direct
  ancestor** of the current tree in the Ugla repo
  (`git merge-base --is-ancestor 1266de51 484d97ea` = true);
  the current tree is 559 commits ahead. The rollback is
  therefore one backward move along a single history.
- **Current integrated tree:** Ugla main
  `484d97ea5b45e6a3b7199db4bdac1e209d24f794` (ls-remote
  verified at run time and again after the push).
- Binaries (verified builds of exactly those commits, staged
  alongside in the kit, never overwritten — F16-045
  discipline): start `gufo-start-1266de51` sha256 8f9df1bf…
  (build of ~/src/gufo-f16-verify @ 1266de51); current
  `gufo-current-484d97ea` sha256 bb3dab64… (build of
  ~/src/gufo-f16-integrate-main @ 484d97ea). Kit manifest
  `sha256sum -c` OK before the run and re-verified at swap
  time inside the timed procedure (rc=0).

## Filed bound (stated BEFORE the run)

**300 s** for the complete rollback procedure (stop current
serve → manifest verify → swap binary pointer → rolled-back
serve ready → probe-set verification complete). Basis logged
in manifest.log at 06:32:23, before leg A: side-instance cold
start ~8 s (F16-155), 1.7 B model load, 3×96-token probes at
~100 tok/s — the bound is >10× the expected wall.

## Probe set (fixed, greedy)

Model SmolLM2-1.7B-Instruct-heretic.i1-IQ2_M.gguf, sha256
71b43b8b… (core-native llama fixture both trees serve; the
E4B gemma4 rungs cannot be the common probe — the start tree
predates PLE support). `POST /v1/completions`, temperature 0,
seed 42, max_tokens 96, ignore_eos, cache_prompt false.
Prompts: prose "The old lighthouse keeper climbed the stairs
at dawn, carrying" · code "def fibonacci(n):…" · fact "The
capital of France is Paris. The capital of Germany is".
Reference outputs captured from the start tree itself
(leg A), never assumed.

## Rehearsal legs + timings

- **Leg A (start-tree reference):** serve ready 2.0 s;
  probes prose 42480a7b… (117.0 t/s), code f07634b3…
  (124.3 t/s), fact e4e69426… (123.1 t/s).
- **Leg B (current tree):** serve ready 2.0 s; all three
  outputs byte-identical to leg A on this probe set
  (127.5 / 125.4 / 124.9 t/s) — recorded as an observation,
  not a gate.
- **Leg C (THE ROLLBACK, timed from the leg-B serving
  state):** stop current serve 0.2 s → kit manifest verify
  rc=0 → swap `active-gufo` → staged start binary (0.4 s
  for verify+swap) → rolled-back serve ready 2.0 s →
  probe set re-run (prose 116.2, code 115.6, fact 115.8
  t/s). **TOTAL 5.9 s vs the filed 300 s bound — inside
  the bound, 98% headroom.**

## Gate verdict — PASS

- Rollback completed inside the filed bound: 5.9 s ≤ 300 s.
- **Byte identity: PASS.** Every rolled-back output is
  `cmp`-identical to the start tree's own reference output
  (independently re-verified after the run: sha256sum of
  all 9 output files + `cmp` on all 3 pairs — IDENTICAL).
- Discipline: resident supervisor pid 3453405 alive and
  untouched before (06:32:23 manifest) and after (re-checked
  06:34, etime 7d04h34m); GPU flock held only by the
  harness and free at close; MemAvailable 121,127,668 kB at
  close; no side serves left running; :18763 released.
  Transient Ollama never touched; no permanent services;
  no Docker; README untouched.

**Phase 9: F16-145–163 banked (163 on its branch, awaiting
main integration at F16-164 phase close-out). Next:
F16-164. F16-045 gate unchanged.**
