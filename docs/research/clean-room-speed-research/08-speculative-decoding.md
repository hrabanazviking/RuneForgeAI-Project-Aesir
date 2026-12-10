# 08 — Speculative Decoding Across the Three Engines

*Cross-cutting volume. Sources: ninfer at `dc60e8e9…`, Strata at
`7db50583…`, vLLM at `974bded8…` (full hashes in volume 00).*

## 1. The shared bet

Autoregressive decode produces one token per full forward pass, yet most
forward passes are bandwidth-bound: the GPU spends its time reading
weights, not computing. Speculative decoding exploits the headroom — a
cheap drafter proposes *k* future tokens; the target verifies all *k* in
one pass that costs barely more than a single token's (weight reads
dominate); accepted tokens are kept, the first mismatch is corrected
from the target's own distribution, and the step yields between 1 and
*k+1* tokens. With correct rejection sampling, the output distribution
is *identical* to non-speculative sampling: this is a pure speed
technique with no quality trade, whose profitability is a sharp function
of acceptance rate × draft cost versus target cost. All three engines
bet on it; they differ in draft sources, in how verification is
organised, and — most interestingly — in how the draft length is
governed.

## 2. Draft sources compared

**Model-internal heads (MTP).** All three engines support multi-token
prediction heads built into the target model. ninfer: MTP with K = 1..5,
the heads shipped as versioned, hashed components of the artifact, plus a
`ProposalHead {Full, Optimized}` choice — a cheaper proposal path versus
a higher-fidelity one, priced into the cost model. Strata: the MTP head
drafts up to 3 tokens (`--spec 4 --spec-min-p 0.5` defaults: depth and
confidence threshold for extending a draft), with its forward
CUDA-graph-captured per step count (`prefill_exec_`, `round_exec_`,
`step_exec_` in `mtp.cpp`), per-stream hidden norm option, and a
script-restricted draft vocabulary (`--draft-vocab` en/cyrillic/fr/latin
— worth +10–26% on matching languages per the project's table, ~110 MiB
VRAM saved, because the draft head's output projection shrinks);
measured 2.4–3.2 tokens accepted per verify pass, 1.6–1.8× wall-clock.
vLLM: native MTP heads reused as the drafter (model-side support e.g. in
`vllm/models/deepseek_v4/common/spec_decode.py`).

**Block-diffusion drafters (DFlash / DFlash2 / DSpark).** Instead of
drafting autoregressively, a small block-diffusion model denoises a whole
block of future tokens in parallel, conditioned on hidden states tapped
from the target's forward. ninfer: DFlash/DFlash2 as companion draft
weights in the artifact, K = 1..15; DSpark for Inkling-2-Mini, K = 1..7
with query width K+1. Strata: DFlash2 (`engine/src/core/dflash2.cpp`,
kernels `dflash2.cu`; weights by Inco AI/z-lab, Apache-2.0; two kernels
adapted from tjm8874's MIT implementation), conditioned on **taps**
harvested from selected layers (the Metal window exposes `taps_enable` /
`tap_deliver`), graph-captured per block size (`exec_`, `exec_tree_` —
including a tree mode that verifies branching drafts), and used by the
Inkling engine as its primary drafter. vLLM: a research frontier of
draft architectures in the tree — `dflash/`, `dflash2/`, `dfly/`,
`dspark/`, `dspine/`, `gemma4/` speculators, each with its own config and
CUDA-graph utilities — speculation treated as a pluggable draft-policy
slot.

**Hidden-state heads (EAGLE / EAGLE-3).** vLLM's headline learned drafter:
`spec_decode/eagle/speculator.py` — a small draft head consuming the
target's hidden states (EAGLE-3 uses multi-layer features) and predicting
future tokens autoregressively at a fraction of target cost. Expected
tokens per step is a geometric function of per-token acceptance
probability, so EAGLE's entire design effort goes into acceptance rate.
ninfer's DFlash family and Strata's DFlash2 are the same bet placed on
block diffusion instead of autoregression.

**Separate draft models.** vLLM's `autoregressive/speculator.py`: a small
model (same tokenizer family) drafts, the target verifies — simple,
general, costs draft-weight memory. Neither ninfer nor Strata carries an
external draft *server*; ninfer's drafts all live in the artifact.

**Lookup drafters (n-gram, suffix, prompt-lookup).** Zero-model-cost
drafting by matching the recent sequence against context and proposing
the continuation that followed last time. Strata is the most developed
here: the suffix drafter (`engine/src/spec/suffix_drafter.cpp`, up to 5
tokens, `--lookup-chain-min` default 3) is *gated by measurement* — the
controller tracks acceptance and cost per source and only offers lookup
drafts where they pay (project docs: code edits 6–11% faster, other text
unchanged) — and the PLE n-gram machinery doubles as a statistical
drafter (`coupled_draft.hpp`), with Hy4's engram in the same role. vLLM
carries n-gram/prompt-lookup and suffix decoding as named methods.
ninfer, checked: **no n-gram/prompt-lookup drafting** — its framework's
bet is depth of cost-model control over breadth of draft sources.

## 3. Verification mechanics

The verify pass is one target forward over the drafted window, producing
logits at every position. **Greedy verification** accepts the longest
prefix matching the target's argmax and appends the target's next token.
**Sampling verification** uses the classic rejection rule — accept draft
token *x* with probability min(1, p_target(x)/p_draft(x)); on rejection
sample from the normalised positive difference — preserving the target
distribution exactly. Engine specifics:

- **ninfer** implements acceptance *inside the device sampling path*: the
  RNG purposes `SpeculativeAccept`, `SpeculativeCorrection`,
  `SpeculativeBonus` are distinct counter-based subkeys (reproducible
  regardless of batch composition; no RNG state to checkpoint), and the
  vocabulary-candidate op takes a `drafts` operand whose occurrences feed
  the penalty overlay per column — a token drafted twice is penalised as
  if already generated twice, exactly matching sequential semantics. The
  controller tracks per-position confidences (`accepts_` over
  `kMaxSpeculativeDrafts`, `observe_speculative_round(attempted_extent,
  accepted_drafts, …)`); for DFlash2 it "finalizes each row in prefix
  order before choosing the physical route" — the next round's graph
  bucket/kernel shape is chosen after acceptance is known, per row.
- **Strata** verifies a whole *window* in one pass over all layers
  (`engine/src/core/verify.cpp`): `row_top_prob` and its split variant
  (8 blocks/row, bitwise-identical reduction order — the header insists
  the split kernel is *bitwise* `row_top_prob`) supply the probabilities
  the acceptance test needs without a second pass. Tree verification
  (`tree_verify_kernels.cu`) handles branching draft sets from DFlash2's
  tree mode. Admission control (`gated_proposal.hpp`) decides whether a
  proposal is worth a window slot at all.
- **vLLM** runs verification on-GPU in the worker
  (`vllm/v1/worker/gpu/spec_decode/`, sharing the sampler machinery); the
  scheduler sees only accepted-token counts and adjusts
  `num_computed_tokens`, freeing KV blocks written for rejected drafts —
  draft KV is written into the request's blocks speculatively and rolled
  back by token count, not by copying. Draft and verify passes have their
  own CUDA-graph capture utilities so speculation does not forfeit
  graph-mode decode.

**State rollback** is the hidden cost centre, and each engine pays it in
its own currency: ninfer keeps KV appends for unverified positions
speculative until acceptance fixes the frontier (the paged layout's
per-row valid-column discipline) and gives recurrent layers a true
rollback — GDN replay records bind a round's transitions to the
pre-round state, so rejection discards records rather than unscrambling
state; vLLM truncates by token count over block addressing; Strata
commits only accepted rows at window end (`commit` in the Metal Window's
API is the same idea). A determinism caveat from Strata's docs deserves
quoting in any honest treatment: drafting changes which kernel shapes
run, and for i-quant CPU experts one-token and multi-token groups round
differently, so temperature-0 output can legitimately differ between
draft configurations; `STRATA_IQ_MT_MIN=1` removes the dependence at
1–3% decode cost.
## 4. Governing the draft length: the three philosophies

Fixed draft length is optimal almost nowhere: acceptance varies with
content, and the cost balance varies with batch size and context length.
The engines govern length three ways.

**ninfer — a fitted, online-updated cost model.** The most elaborate
governance in the set. `SpeculativeCostModel` predicts a round's
milliseconds from a 16-feature description (`CostQuery`: physical batch
shape, logical rows, width, MTP steps, head columns, active target
tokens, proposal rows, target/proposal context buckets, expert counts,
hybrid token counts). Calibration happens at startup on the real
hardware (timed anchors, `fit(anchors, elapsed_ms)`), and the model
updates online — "one coordinator owns the fit and updates it once per
retired step"; `observe_retired_step` folds each real round's measured
time into per-cell corrections (`OnlineCell` keyed by
rows/width/steps/head-columns/buckets/residency). The growth policy
(`growth.*` + `SpeculativeController`) grows the attempted extent when
recent acceptance is high and the model says the marginal draft is
profitable, and shrinks it otherwise. K itself is startup-fixed (the
graphs and buffers are built once); what adapts is how much of K each
round uses. `SpeculativeLengthPolicy {Adaptive, Fixed}` exposes the
choice, Adaptive the default (pinned by a `static_assert`). Published
evidence it works: Qwen4 on Spark under DFlash2 K=7 sustains 80.1%–86.9%
acceptance and 1.34×–2.93× decode over MTP0 across context lengths at
C=1..32 (`docs/performance/qwen4-35b-a3b.md`).

**vLLM — dynamic schedule lookup + acceptance estimation.**
`vllm/v1/spec_decode/dynamic/` adapts the number of draft tokens to
observed conditions via a schedule lookup
(`build_dynamic_sd_schedule_lookup`, imported by the scheduler), because
speculation that wins at batch 1 (latency-bound) can *lose* at batch 256
(compute-bound — verification tokens crowd out real work).
`acceptance_estimator.py` and `adaptive_verification.py` close the loop
by estimating acceptance online; `SpecDecodingStats` exposes acceptance
length to operators and to the controller.

**Strata — per-source policy with admission control.** The controller
(`engine/src/spec/controller.cpp`, `draft_policy.cpp`, `draft_source.cpp`)
tracks acceptance and cost *per draft source* and sizes each source's
contribution under caps (`draft_cap.hpp`); admission control
(`gated_proposal.hpp`) decides whether a proposal is worth a window slot.
The MTP confidence threshold (`--spec-min-p`) extends a draft only while
the head is confident — a local, per-token version of the same
governance. Strata's governance is the least model-based and the most
portfolio-based: with four competing sources, the scheduling problem is
which source fills the window, not merely how long the window is.

## 5. Why the verify window changes the economics (Strata's lesson)

Strata's design exposes a point the other two engines also exploit but
state less plainly: **verification cost is dominated by weight bytes,
which are shared across window rows.** A resident expert is read once for
the whole window; a dense layer's weights are read once for all rows.
Drafting therefore converts spare arithmetic into tokens at near-zero
marginal bandwidth — the exact opposite trade from naive decoding — and
acceptance rate, not draft cost, is the metric that matters. This is why
ninfer's decode widths run W=1..16 rather than W=1 (verification is a
small prefill-shaped pass, bucketed accordingly), why Strata compiles
`STRATA_WINDOW_MAX_T` to 64 on Blackwell, and why vLLM's dynamic
speculation *shrinks* drafts as batch grows: at batch 256 the rows are
real requests, the weights are already amortised, and the spare
arithmetic the bet depends on no longer exists.

## 6. Comparison table

| Dimension | ninfer | Strata | vLLM |
|---|---|---|---|
| Draft sources | MTP, DFlash, DFlash2, DSpark | MTP, DFlash2, suffix lookup, n-gram/PLE | EAGLE/3, MTP, draft model, n-gram, suffix, DFlash family |
| Max K | 5 (MTP) / 15 (DFlash2) / 7 (DSpark) | 3 (MTP) / block (DFlash2) / 5 (lookup) | Config per method; dynamic |
| Verification | In-sampler rejection sampling, counter RNG | One window pass; bitwise `row_top_prob`; tree verify | On-GPU in worker; scheduler sees counts |
| Rollback | Valid-columns + GDN replay records | Commit accepted rows only | Truncate by token count over blocks |
| Length governance | Fitted cost model, online-updated | Per-source policy + admission + confidence threshold | Dynamic schedule lookup + acceptance estimator |
| Graph interplay | K startup-fixed; graphs built for the round | MTP/DFlash2 graph-captured per shape | Own cudagraph utilities per speculator |
| Published evidence | 80.1–86.9% acceptance; 1.34–2.93× (Qwen4/Spark) | 2.4–3.2 tok/pass; 1.6–1.8× wall-clock | Design rationale; per-method config |

## 7. Failure modes, stated plainly

Speculation loses when acceptance is low (the verify pass costs more
than the tokens it buys), when the batch is compute-saturated (no spare
arithmetic), when draft state pollutes persistent state (engines without
a rollback discipline pay copies), and when the draft path forfeits graph
capture (launch overhead returns through the side door). All three
engines treat these as governance problems — measure acceptance, model
cost, adapt length, keep drafts out of committed state — rather than as
reasons to fix K and hope. The transferable lesson for any engine adding
speculation: **build the measurement and the governor first; the drafter
is the easy part.**

## 8. Deepening: proposal heads, taps, and the physical route

**The proposal head is a cost dial (ninfer).** ninfer's
`ProposalHead {Full, Optimized}` choice is easy to skim past and worth
pausing on: the draft head itself has a cost/quality curve, and the
engine exposes *two points* on it as a startup choice priced into the
cost model. A cheaper head proposes worse tokens more cheaply; the
fitted model decides whether the trade pays at the deployment's batch
and context regime. Strata's draft-vocab restriction is the same dial on
a different axis (shrink the head's output projection to a script subset:
+10–26% on matching languages, ~110 MiB saved), and its MTP confidence
threshold (`--spec-min-p`) is the per-token version — extend the draft
only while the head is confident. The general principle: **every
component of the draft path — head size, vocab, depth, source — is a
dial with a measurable price, and a mature speculative system exposes
the dials to its governor rather than hard-coding them.**

**Taps: the draft model's eyes (Strata/DFlash2).** Block-diffusion
drafters do not read the prompt; they read the *target's hidden states*.
Strata's tap machinery (exposed on Metal as `taps_enable` / `tap_deliver`,
and in the CUDA DFlash2 path) harvests hidden states from selected
target layers during the target's forward and conditions the drafter's
denoising on them. This is why DFlash2's drafts can be good despite the
drafter being small: the target has already done the understanding; the
drafter is extrapolating from rich features, not re-deriving them.
EAGLE's design (vLLM) rests on the identical insight — its head consumes
target hidden states, with EAGLE-3 widening the tap to multi-layer
features. Two independent lineages converging on "draft from features,
not from tokens" is strong evidence it is the right shape for learned
drafters.

**Choosing the physical route after acceptance (ninfer/DFlash2).** The
controller note — DFlash2 "finalizes each row in prefix order before
choosing the physical route" — describes a scheduling subtlety with
real consequences: after a speculative round, different rows have
different accepted lengths, hence different frontiers, hence different
context buckets and state shapes for the *next* round. Choosing each
row's next graph bucket/kernel shape *after* acceptance, in prefix
order, keeps the next round's physical plan exact instead of padded to
the worst case. It is the speculative echo of the set's recurring theme:
metadata decisions belong as late as the information allows, and on the
device side of the host boundary wherever possible.

## 9. Deepening: speculative state in the KV cache

Draft tokens must write KV before they are verified — the verify pass
attends over them — so every speculative engine temporarily lets
*uncommitted* tokens occupy its most precious resource. The three
disciplines compared in §3 (ninfer's valid-column frontier, vLLM's
truncate-by-count over blocks, Strata's commit-at-window-end) share one
invariant worth stating as a rule: **rejected drafts must cost no
copies.** Rollback is always an adjustment of lengths, frontiers or
validity — never a data movement — because a copy-priced rollback would
tax exactly the rounds where acceptance was worst. The invariant has a
corollary for hybrid models: recurrent state cannot be "truncated by
count", which is why ninfer's GDN replay records (transitions bound to
a pre-round state, discarded on rejection) exist, and why Strata's
checkpoints snapshot recurrent state at window boundaries. An engine
adding speculation to a hybrid model should design its recurrent
rollback *before* its drafter; the drafter is interchangeable, the
rollback is architecture.
