# F16-110 RECORD — Speculative state rollback audit

**Verdict: GATE PASS** — audit table filed per family × per mutable
state type; every family that engages speculation in this tree covers
all of its applicable state types; the one unverifiable row (loom,
delegated to a closed package embed) is filed as a named gap, never
counted as covered. The fault-injection gate test is green.
**Banked:** commit `1a3ac52005741843098c6b3614047f23796268c8` on branch
`yrsa/f16-110-rollback-audit` (base `0e9a829e`, F16-109 tip; fetch +
remote-diff before push — the branch had no remote counterpart;
explicit refspec push to remote `fork` = hrabanazviking/RuneForgeAI-Ugla,
ls-remote verified; Ugla main untouched @ b3239bff).
**Change:** 4 files, +343/−0. Worktree `~/src/gufo-f16-rollback110` on
purpleraider; bench tree `~/src/gufo-f16-bench/rollback110/`.

## Roadmap gate

Gate text: *audit table per family; a fault-injection test corrupting
one state type is caught by the audit's checks.* Fidelity: audit +
refusal behaviour.

## Deliverables

- `extensions/gemma4/rollback_audit.hpp` — the audit as code:
  `kRollbackAudit` (the coverage table below), `SpeculationRefusal()`
  (the audit gate: a row with any applicable state type `kMissing` is
  refused speculation, the refusal naming family + state type), and
  `AuditLookupIndex()` (a runtime audit check for the host-side sparse
  index: rebuild-from-committed equivalence).
- `tests/rollback_audit_test.cpp` — new battery test
  `gemma4.rollback_audit` (labels `cpu;speculative`), three legs:
  (1) the filed table passes the gate for every engaging in-tree
  family; llama's row is all-`kRefused`, loom's all-`kDelegated`;
  (2) **fault injection on the table** — corrupting gemma4's sparse
  index cell (and, second point, qwen38's recurrent-state cell) to
  `kMissing` makes the gate refuse loudly, naming family + state type;
  (3) **fault injection on the live sparse index** — a PromptLookup
  index built by correct rollback (only committed tokens indexed)
  passes `AuditLookupIndex`; the same index corrupted by ONE rejected
  draft token (999) wrongly indexed as committed is caught, the report
  naming the uncommitted-token leak.
  Result: **ROLLBACK AUDIT GATE PASS** (also green inside both ctest
  batteries below).

## Audit table (family × state type)

State types: **KV** cache · **REC** recurrent (GDN/SSM + conv) ·
**SPARSE** lookup/ngram/indexer index · **PLE** PLE conv history ·
**FRONT** frontier hidden/logits · **RNG** sampler draws ·
**DRAFT** draft-model state. C = covered, — = no such state, R =
refuses speculation, D = delegated/unverifiable (named gap).

| family | KV | REC | SPARSE | PLE | FRONT | RNG | DRAFT |
|---|---|---|---|---|---|---|---|
| gemma4 | C | — | C | — | C | C | — |
| qwen38_flash_next | C | C | C | C | C | C | C |
| qwen (MTP/DFlash) | C | — | C | — | C | C | C |
| deepseek_v4_flash | C | — | C | — | C | C | C |
| inkling2 | C | C | C | — | C | C | C |
| llama | R | R | R | R | R | R | R |
| loom | D | D | D | D | D | D | D |

Families with no speculative path at all (no backend registered,
grep-verified at base): minimax_h3, qwen3_asr, qwen3_tts,
embedding_gemma2, qwen_image_21.

## Evidence per family (file:line at base 0e9a829e)

**gemma4** (extension; MTP + prompt-lookup + combined engage):
rollback is position-frontier truncation — the verify forward writes
all rows, but only the accepted prefix commits.
- KV: `Session::FinishCycle` inserts only `rows[0, row]`
  (engine.cpp:1772; sibling path :1764) and the next cycle's position
  is `tokens_.size()`, so rejected rows are never attended past the
  frontier and are overwritten by the next forward. An accepted
  sibling's K/V is committed explicitly by `MoveKey`
  (engine.cpp:1766). Snapshot save/restore likewise bounds by the
  committed token count.
- FRONT: `CommitHidden(*cache_, committed_row)` (engine.cpp:1790) +
  CommitLogits keep only the committed row as frontier state; the
  MTP drafter is stateless per chain — `DraftChain` reads the
  target's KV strictly before the frontier and the frontier hidden
  (hip/executor.hpp, DraftChain doc), so DRAFT is n/a.
- SPARSE: the prompt-lookup index indexes committed tokens only —
  `lookup_.Extend(session.tokens_)` (engine.cpp:1009) — and records a
  copy only for the kept part: `lookup_.Observe(cycle.copy_start,
  cycle.copied, copies_kept)` (engine.cpp:1840). The draft-vocab
  table catches up on committed tokens only:
  `draft_vocab_.CatchUp(tokens_, …)` (engine.cpp:1501). Snapshot
  restore clears the index (engine.cpp:2582) — conservative rebuild,
  never stale.
- RNG: a rejected deterministic draw restores the RNG
  (`VerifyDraft`: `sampler.SetRngState(rng)`, mtp_sampling.hpp:138);
  sampled MTP verification is rejection sampling against the
  proposals' own probabilities (exactness argument at
  mtp_sampling.hpp:100-109, asserted by F16-102).
- REC/PLE: none — gemma4 is a pure transformer; PLE is a per-token
  input recomputed by each forward, with no persistent state.

**qwen38_flash_next** (hybrid GDN linear attention + full attention +
PLE; the Aesir-law case): explicit `Executor::Rollback(keep)`
(kernels/rocm/executor.cpp:4666) restores, per kept prefix, every
linear layer's GDN recurrent state and convolution state from
per-row snapshot rows (state_snapshots / conv_snapshots, taken only
for speculative forwards), the PLE convolution history
(executor.cpp:4773-4785), the PLE ngram history from
`ngram_snapshots_[keep-1]` (:4785), the position
(`position_ = spec_base_ + keep`, :4787) and the pooled compressed
block count; continuation hooks are notified before the rewrite.
The draft block is rewound by `MtpRewind(*session_, base)`
(engine.cpp:1599); a sampled correction is preserved exactly via
`sampler.DeferSample` instead of a resample (engine.cpp, DecodeStep
speculative path). Note filed from the audit: the ngram restore sits
inside the `ple_history_ != nullptr` branch — sound today because
the ngram history exists only as part of the PLE forward path that
fills its snapshots (executor.cpp:2983); a future non-PLE ngram
consumer would have to move it out.

**qwen** (core MTP + DFlash backends): the MTP draft backend rewinds
its executor to the proposal checkpoint and replays only the
accepted rows with their true target features
(hip/mtp/backend.cpp:179 `executor_->Rewind(proposal_checkpoint_)`;
the executor's Rewind is a position rewind — "attention only reads
the valid prefix; new rows overwrite stale KV",
hip/mtp/executor.cpp:155-161). DFlash appends target features for
committed rows only (`UpdateTargetHidden` is fed by the verifier per
committed row) and its lookup index observes kept copies only
(hip/dflash/backend.cpp:729).

**deepseek_v4_flash** (DSpark): the frontier save/restore pair
copies the hybrid state that plain KV truncation cannot reach —
per-layer compressed-attention state KV + scores and, for ratio-4
layers, the indexer (sparse) state KV + scores, plus the compressed
counts (runtime/rocm_graph.cpp:4931 `rocm_graph_spec_copy_frontier`,
save :4978, restore :4988; per-prefix commit slots :5006). On a short
commit the session restores the frontier and truncates the context
to the kept prefix (runtime/session.cpp:909-913).

**inkling2** (DSpark): `CommitVerify(keep)` restores the convolution
state to the kept prefix (`fs::CommitVerifyConv`,
engine.cpp:2246), advances the position by keep only (:2258), and
feeds the drafter the kept rows only (`InjectRows` with `n = keep`).

**llama**: engages nothing and says so — the runner refuses any
speculative backend at load, by name, because the artifacts carry no
MTP/nextn or draft tensors (runner.cpp:630-643).

**loom**: refuses speculation when the package has no drafter
(loom_model.hpp:199-208, test-covered). With a package drafter,
drafting and its rollback live inside the closed package embed
(which exposes a checkpoint API at its surface); per-state coverage
cannot be audited from this tree — filed as the named gap below,
`kDelegated` in the table, never counted as covered.

## Battery classification (all under the GPU flock, purpleraider)

- Build: configure + full build (`gufo` + `gemma4_tests`) exit 0.
- Gate test standalone: `gemma4_rollback_audit_test` exit 0,
  "ROLLBACK AUDIT GATE PASS" (log `audit_test.log`).
- `ctest -L gemma4` (48 tests, model env set — battery grew 47 → 48
  with the new test green): **46 passed**, 2 failed, both classified
  non-regressions, identical to the F16-109 battery:
  - `gemma4.artifact` — failed in 0.07 s only because the driver
    exported `GUFO_GEMMA4_MODEL` (the E4B file) into the ctest
    session; re-run without the env in this slice: **Skipped** (77),
    its standard behaviour. Driver-env artifact, as at F16-109.
  - `gemma4.target` — the verify-rows exactness failure documented
    pre-existing at the pristine base by F16-109 (identical failure
    of the base binary, same model env); its home is F16-112.
- `ctest -L speculative` (10 tests, all targets built): **9 passed**,
  sole failure `persistent_deltanet_test` (subprocess aborted) —
  documented pre-existing at base (F16-109), unchanged deltanet code.
  New test `gemma4.rollback_audit` passes inside this battery too.

Resident Gufo supervisor pid 3453405 alive before/during/after,
never touched; transient Ollama untouched; MemAvailable ~114-115 GiB
throughout; up 21 days.

## Named gaps (not papered over)

1. **loom is `kDelegated`, not covered.** With a package drafter,
   loom's speculative rollback is internal to the closed package
   embed and cannot be audited from this tree. The audit gate's
   refusal predicate is proven against `kMissing` rows by fault
   injection, but no in-tree evidence promotes loom's cells to
   covered; promoting or refusing loom speculation on a drafter-
   carrying package is a decision for a loom-surface slice, not
   taken here.
2. **The audit table is code, but only gemma4's sparse-index check
   runs at runtime.** `AuditLookupIndex` is a host-side check the
   gemma4 session could call after a restore; it is proven by the
   battery test but not yet wired into the session path (wiring it
   per-cycle would tax decode; per-restore is the natural seat —
   left as a follow-up, stated plainly).
3. `gemma4.target`'s pre-existing verify exactness failure remains
   F16-112's to answer, as recorded at F16-105/107/109.
