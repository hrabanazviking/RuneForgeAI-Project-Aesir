# F16-040 RECORD — Feature-parity proof

**Slice:** F16-040 (Phase 2). **Deliverable:** PARITY.md in this
folder. **Branch:** `yrsa/f16-040-feature-parity` @ 487b3c98 —
pushed with explicit refspec and ls-remote verified
(`487b3c989a6693c74c49299336bd16dbdbbff689`); the branch carries
**no code changes** (proof/record slice; no parity gap found was
an extension bug — the one gap is core-side, see PARITY.md
GAP-F16-040-1). Worktree `~/src/gufo-f16-ext-parity` on
purpleraider, from `yrsa/f16-039-semantic-deltas` @ 487b3c98.

**Evidence:** `~/src/gufo-f16-bench/ext-parity/` on purpleraider —
`run_parity.sh` + `run_parity2.sh` (all GPU legs flock-held,
sequential), `client.py`, `red.png` (vision probe image),
`logs/manifest.log` + `logs/manifest2.log` (every leg's exit/HTTP
status and cmp verdict), `logs/serve_*.log`, `logs/ctest_continuation_new.log`,
`raw/` (all outputs + MTP draft traces).

**Results (full table in PARITY.md):** MTP PASS (48/46 traced
cycles; outputs byte-identical off/MTP/old/new) · prompt-lookup
FILED GAP (core removed `kLookup`; new build rejects at startup,
exit 2, exact message in PARITY.md) · vision door PASS
(behavioural parity — byte-identical 400 on both builds/fixtures;
acceptance path not exercisable on either line, named in
PARITY.md) · continuation PASS (serve repeats identical;
gemma4.continuation / ple_continuation / continuation_perturbed
all Passed on the crossed build; adapter md5-identical) · KV
PASS (q8_0 serve byte-identical old-vs-new).

**Fidelity remainder from F16-039 — SETTLED:** formal greedy
byte comparison on the control fixture (and the E4B F16 rung):
generated bodies byte-identical old vs new (sha256 4a70af28… /
23e1c0db…); the sole differing bytes are the prompt driver's
`[Model Load]` timing banner.

**Owed items from F16-039 — SETTLED in PARITY.md:** S5 position
stated and evidenced (the crossed line's continuation contract
is the component-cache one, exclusively); S8 decided (formally
ignore model sources, with grounds).

**Rails held:** resident supervisor pid 3666125 alive before and
after (verified in both manifests), never touched; side ports
18740/18741 only, no stray serve processes left; MemAvailable
~115 GiB throughout (121,104,156 kB at close); flock discipline
held; no permanent services, no Docker, no README touched.
