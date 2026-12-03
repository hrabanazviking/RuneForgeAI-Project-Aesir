# F16-060 RECORD — Sampler-path profile + trim

**Slice:** F16-060 (Phase 3). **Verdict: GATE PASS — profile
filed; the one configuration class over the 5% gate line took
the one trim that was real there, proven bit-identical and
banked.** Full profile: SAMPLER_PROFILE.md (same folder,
8,555 B).

**Banking:** core worktree ~/src/gufo-f16-core60 on
purpleraider, branch `yrsa/f16-060-sampler-path`, commit
**5f63032ffd15d6d421875b35896bf849986a22c8** on mainline
gufo-dev base e4a8857b — pushed with explicit refspec
`HEAD:refs/heads/yrsa/f16-060-sampler-path` to fork
(hrabanazviking/gufo-RuneForgeAI-Hacks-and-Experiments)
after `git fetch fork` + remote-diff (the remote branch did
not exist; fork HEAD/yrsa/our-gufo unmoved), and verified by
`git ls-remote fork`: 5f63032f… matches local HEAD exactly.
One file changed: src/core/sampling.cpp, +33/−15.
The extension worktree ~/src/gufo-f16-sampler60 is clean at
the F16-058 base a8562790 — measurement-only there; no commit
was fabricated in it.

**History of the slice:** the original crew landed the
profile and all battery legs on 2026-12-02 (battery.done =
DONE, 21:47 EST) but left the trim uncommitted; the keeper
dispatched this finisher crew (2026-12-02 22:52 EST tick),
which independently re-verified the diff, the bit-identity
argument, and the hash evidence from disk/device, then
committed, pushed, and filed this record. No GPU runs were
re-done — the landed evidence is complete and
self-consistent.

## Profile headlines (from SAMPLER_PROFILE.md)

Fixture: E4B F16 rung on the F16-058-line binary, purpleraider
(gfx1151), all GPU runs under ~/src/.gufo-sr-gpu.lock.
Evidence: ~/src/gufo-f16-bench/sampler60/ on purpleraider.

- **Greedy (default):** device argmax 7.45 µs/token; sampler
  share ≈0.02% of per-token wall.
- **Sampled, bounded top-k (the model's own preset class,**
  temp 1.0 / top_k 64 / top_p 0.95): host leg 0.94 µs/call;
  e2e +0.07 ms/token bench (0.15%), +0.26 ms serve (0.55%);
  share ≈0.2–0.6%.
- **Sampled, full-row (top_k = 0), no penalties:** host
  0.55–0.65 ms (linear) / 0.117 ms (top-p 0.95, peaked row);
  e2e +1.35–1.71 ms bench (2.9–3.7%), share 1.0–3.7%. Filed
  honestly: on a flat stress row the top-p host leg alone is
  12.51 ms — the keep set explodes on genuinely flat
  distributions.
- **Sampled, full-row + penalties — the only pocket over the
  gate:** pre-trim host Sample+Accept 1.58 ms (peaked) /
  1.98 ms (flat); e2e +3.57 ms @d0 / +4.16 ms @d2048 bench,
  +3.2 ms serve; **7.2% of the penalized mode's own per-token
  time — over the 5% gate line.** Cause: the full-row scans
  called `AdjustedLogit` per token, binary-searching the
  penalty table for every one of the 262,144 vocabulary
  entries although only the ≤ few-hundred history tokens are
  penalized.
- **Logprobs (on request only):** 0.90 ms (1.9%).
  **Detokenization:** 0.027 µs/token — share ≈0.00006%,
  nothing.
- **A-037 comparison:** A-037's 2.56% / "not the pocket"
  verdict holds, strengthened — greedy and the preset sampled
  class are ≤0.6% combined at F16 GPU scale. The exception
  A-037's CPU-era census could not see is the full-row +
  penalties class above: a host-CPU pocket, invisible to
  kernel traces.

## The trim

In src/core/sampling.cpp, the two remaining per-token
binary-search scans — `SampleLinearRow` (the top_k=0 /
top_p=1 linear path) and `SamplerState::LinearDistribution`
— now walk the sparse, token-sorted penalty list in lockstep
with the vocabulary row, the `SampleGreedy` pattern already
in the same file. `SampleLinearRow`'s signature changes from
a generic `Adjust` callable to the penalty span + config
directly; its sole caller (`SamplerState::Sample`) passes
`penalty_counts_` + `config_`.

**Bit-identity basis (finisher-verified in the full diff):**
`AdjustedLogit(token, logit)` is exactly: lower_bound the
sorted `penalty_counts_`; if no entry matches, return
`static_cast<double>(logit)`; else return
`Penalize(logit, config_, *found)`. Penalty entries are
unique per token (insertion goes through the same
lower_bound check; the list is kept sorted). The lockstep
walk advances while `penalty->token < i`, so at every index
`i` it points at precisely the entry lower_bound would find:
a match yields the same `Penalize(logits[i], config,
*penalty)` call on the same operands; no match yields the
same plain widening. No other behaviour changes — the
non-penalized branch, the threaded exp pass, the threshold,
the draw, and all other sampler paths are untouched.

**Hash evidence (finisher-verified on device):**
trim_check.cpp (seeded penalized full-row sampler over the
262,144-entry row: 2,000 Sample draws + Accept, the
LinearDistribution entry hash, top-p and greedy sanity legs)
was built against pre-trim and post-trim sampling.cpp.
`trim_old.txt` and `trim_new.txt` are byte-identical —
**sha256 7948a0ccd95d0f54ae2528c0b3b88072ba732abb3604639b8f8546bfd7390344
for both** (sample_seq_hash=3657a984f1bb348e,
dist hash=9b0c3c28f80fb7cd). The old/new serve prompt bodies
in the same bench dir generate identical text (they differ
only in their timestamped log prefixes). Host-bench A/B:
penalized Sample+Accept 1,981.5 → 1,068.6 µs (flat) and
1,583.0 → 1,087.1 µs (peaked), all other legs unchanged
within noise.

## Measured gain — filed honestly

The gain is **real, not a wash**: host penalized
Sample+Accept **−46% (flat) / −31% (peaked)**; end-to-end
**−0.56 ms/token @d0, −0.51 ms @d2048** vs the pre-trim
binary (alternating A/B, medians). **Named remainder:** the
penalized full-row mode's residual share is still **≈6.1%**
— over 5% — but the residual is the full-row machinery
itself (threaded exp pass, the 1 MiB/token ReadLogits
transfer + sync, the serial penalized maximum pass,
~0.44–0.51 ms of remaining penalty-attributable host work,
~1.3 ms of e2e delta unattributed between
transfer/sync/cycle machinery). Cutting it further means
changing how the distribution is constructed or routing
penalized top_k=0 requests through the tail-truncating
candidates path — both change sampling semantics, so
neither was taken under this slice's fidelity rule.

## Battery (landed 2026-12-02 21:47 EST, sampler60/)

- CPU ctest (extension label set): **18/18** (ctest_cpu.log,
  exit 0; gemma4.artifact skipped).
- GPU ctest, no-model: **36/36** (gpu_battery.log, exit 0;
  model-backed tests skipped).
- GPU ctest, model-backed: **35/36** (gpu_model.log) — sole
  failure gemma4.artifact ("FAIL: 31B dimensions"), the
  documented pre-existing failure; not a regression of this
  slice (the trim is core sampling code; the artifact test
  does not exercise it, and it fails identically as recorded
  in prior slices).
- Core sampling tests: **8/8 passed** 21:36 EST
  (core_sampling_tests.log: sampling_test,
  logit_sampler_test, minimax_h3_sampling_test,
  minimax_h3_sampling_hip_test, qwen_sampling_hip_test,
  ds4.sampling, qwen38_flash_next.mtp_sampling,
  qwen38_flash_next.verification_sampling).

## Resident

Resident Gufo supervisor pid **3666125** verified alive on
purpleraider before and after banking, never touched.
MemAvailable ~115 GiB at banking; machine up 18 days; GPU
flock free throughout (no GPU run was needed this tick).
F16-045 (resident redeploy) not approached — it remains
Volmarr's word alone.
