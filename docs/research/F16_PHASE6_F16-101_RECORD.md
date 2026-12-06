# F16-101 RECORD — F16 speculation baseline (Phase 6 opener)

**Date:** 2026-12-05 ~14:13–14:35 EST, purpleraider
(homelink-775910). **Gate artifact:** SPEC_BASELINE.md in this
folder. **Verdict: BASELINE BANKED with named defects** — AR vs
MTP measured with acceptance by position; prompt-lookup named
on every surface (no runnable surface exists); fidelity
**FAILS on 1 of 3 rows** (FIDELITY FINDING F16-101-1, §6 of
the gate artifact) and is reported as a fail, not a pass.
**Measurement-only slice: no code changes, no commit, no
push** (precedents F16-052/065/099). Worktree
`~/src/gufo-f16-spec101` on `yrsa/f16-101-spec-baseline` left
clean at main; the branch was never pushed (ls-remote shows
main only).

## Pins (re-verified this session)

- Ugla main (fork, hrabanazviking/RuneForgeAI-Ugla) @
  `026964ac6f6eff4f8c0a1c9b9cdf5cb536c82183` — ls-remote before
  worktree creation (via `git fetch fork` + `fork/main`
  rev-parse on device) and after (ls-remote: main only).
- Binary: `~/src/gufo-f16-spec101/build-gpu/gufo`, sha256
  `dd69b203ed656790daa8c30ba24c0da13c5c9db3b4f2ac2a58e53ff9e00b1b74`,
  build_exit=0 (standard road: nix develop + cmake gpu
  configure, `GUFO_EXTENSIONS=*`, gemma4 extension dir — the
  prefill99 driver.sh recipe verbatim).
- Resident Gufo supervisor pid **3453405**: alive before
  (etime 2-12:13:37 at first check), between legs, and after
  (etime 2-12:30:59 at last check); `state.txt` records
  resident_before/after = 3453405 for both sessions. Never
  touched. Transient Ollama :11437 never touched.
- MemAvailable 121,024,284 kB at session-A start,
  121,092,396 kB at session-B start; machine up 20 days.
- Models: 26B-A4B Q8_0 sha256 `1f2e89b8…` (F16-002 pin, via
  F16-042 record); MTP drafter
  `/home/volmarr/models/gufo-speed/mtp-gemma-4-26B-A4B-it.gguf`
  (the resident's own). Fixture pins per FIXTURES.md.

## Method

Phase 0 protocol (F16-004: depths stated, warm-up discarded,
construction + generation length + warm state on every row).
Serve legs replicate the resident's exact engine config per
F16-042 (serve llm, `--cache-ram-bytes off`, KV f16 env, side
port 18747), driven by the F16-042 rehearsal client (F16-008
prompt set, set sha `54b3e11b…`, greedy, seed 42). MTP leg adds
`--speculative mtp --mtp-model <drafter> --draft-trace`.
Acceptance by position from the trace's `row_acceptance`
arrays (the F16-042 observability road). Determinism: the
full serve set was run twice per method in fresh processes
(run101b) before any fidelity claim was made. Bench legs:
`--depth-curve -r 3` (qwen) + F16-012 llama method
(`-p 512 -n 128 -d <depth>`, median of 3). Lookup probed on
serve + bench + prompt surfaces. Blocked fixtures re-probed.

## Headlines (full tables in SPEC_BASELINE.md)

- **MTP vs AR (26B Q8_0, serve):** prose 41.00 → 56.89 t/s
  (+38.8%, accept 126/241 = 52.3%); code 40.96 → 98.29
  (+140.0%, 207/275 = 75.3%); long (d3473) 39.87 → 97.96
  (+145.7%, 38/58 = 65.5%). MTP decode matches the F16-042
  crossed build's rows (57.04 / 98.21 / 99.38) within ~1.5%.
- **Acceptance by position:** 590 proposed / 463 accepted =
  78.5% over 170 cycles; position 0 = 70.8%, position 1 =
  72.3%, positions 2–8 = 79–95% — no deep-position collapse
  on this implementation (the F16-104 question gets its
  baseline here); positions ≥9 are n≤2 and flagged as such.
- **AR bench:** Zen IQ1_S depth curve 69.27 / 62.73 / 57.46 /
  43.69 / 27.46 t/s at d0/512/2048/8192/24576 — d0 anchor
  exact vs F16-004, deep-depth collapse gone on current main.
  SmolLM2 IQ2_M 92.98 / 80.82 / 59.10 (d0/512/2048);
  Ministral Q4_K_M 54.04 / 49.67 / 39.53 / 22.48
  (d0/512/2048/8192) — both within ~2% of F16-012.
- **Prompt-lookup:** no selectable surface on this build —
  serve rc=1 with an error claiming bench/prompt serve it,
  bench + prompt rc=2 rejecting it (SPEC_BASELINE §4).
  GAP-F16-040-1 re-verified; contradiction newly named.
  In-MTP-cycle lookup copies: 22 per 170 cycles (trace).
- **Fidelity: FAIL on code row** — AR `3660cae2…` vs MTP
  `3390f085…`, each stable across two fresh serves; first
  divergence char 531 (comment-placement flip). Prose + long
  byte-identical. MTP's body equals F16-042's MTP body
  byte-for-byte. See SPEC_BASELINE §6 (FINDING F16-101-1).

## Evidence (purpleraider, `~/src/gufo-f16-bench/spec101/`)

- `results.json` (all legs, machine-readable), `state.txt`
  (resident + MemAvailable + binary pin, both sessions),
  `run101.py` + `run101b.py`, `driver.sh` + `driverb.sh`,
  `build.log` (build_exit=0) + `configure.log`.
- `logs/` — probes (lookup ×3, mtp-nodraft), blocked-fixture
  AR probes, depth-curve logs (incl. the two silent-empty
  llama logs), llama dec_* logs (21), serve + client logs ×6.
- `raw/` — serve outputs + metas ×12 (AR/MTP ×2 runs),
  `trace_mtp.jsonl` + `trace_mtp2.jsonl` (170 cycles each,
  identical aggregates).

## Named remainders

1. **FIDELITY FINDING F16-101-1** — MTP code-row divergence
   (SPEC_BASELINE §6). Root-cause belongs to the Phase 6
   line (F16-102 telemetry/assertions; F16-112 battery).
   Not fixed here: a measurement slice does not improvise
   a numerics fix mid-baseline.
2. **GAP-F16-040-1 stands**, now with the serve-vs-CLI
   contradiction named (SPEC_BASELINE §4). F16-106 inherits
   it as its first problem.
3. **`--depth-curve` silent-empty on llama drivers** (§3c):
   rc=0, header only, zero rows. Bench-harness finding for
   the driver line; the F16-012 method supplied the rows.
4. **No drafters exist for Zen/SmolLM2/Ministral** — their
   MTP rows are named, not measured (only gemma4 drafters
   exist in `~/models/gufo-speed/`).
5. **E4B F16 rung excluded by slice definition** (PLE);
   its speculation baseline is F16-105's work.
6. Ministral d24576 AR cell not re-run (F16-012 TIMEOUT
   stands as the named cell).

## Rails held

Resident pid 3453405 liveness-checked only, never touched;
Ollama :11437 untouched; one heavy GPU job at a time under
the flock; MemAvailable checked; no services, no Docker, no
README touched, no file deleted; no code changed anywhere
(worktree clean); CAMPAIGN_STATE.md NOT updated by this crew
— the keeper updates it from this record.

F16-101: COMPLETE (baseline banked, defects named).
Next: F16-102 (MTP head precision assertion). F16-045 gate
unchanged.
