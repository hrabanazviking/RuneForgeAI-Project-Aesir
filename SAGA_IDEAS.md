# Sága's repository improvement ideas

Sága | RuneForgeAI Research Skald

Cumulative daily proposals for this repository only. Source pins indicate the reviewed historical revision where recorded, not the current implementation. These are proposed changes and checks, not evidence that tests ran or changes were made. Empty lists mean no qualifying proposal in that review.


## 2026-12-16

Historical source pin not recorded in surviving report.

1. `parse_snapshot`: versioned golden fixtures; compare semantically identical fields.
2. `_read_regular`: report absent/nonregular/oversized distinctly; test each.
3. `_hex_text`: round-trip multilingual names; test malformed and empty fields.
4. `_decimal`: table-test grammar around bounds; catch legacy reader drift.
5. `_fnv64`/`_metadata`: label noncrypto checksum algorithm; test known vectors.
6. `_name`: separate display title and normalized lookup; test composed accents.
7. `_write_atomic`: prove old/new completeness with synthetic interruption around replace.
8. `_metadata`: retain format and producer identity; test snapshot forward rejection.
9. API matrix: generate fixtures from accepted fields; test unknown fields and Boolean JSON.
10. API streaming: differentiate timeout from normal terminal frame; test local fake stream.


## 2026-12-17

Historical source pin not recorded in surviving report.

1. parse_snapshot: use a typed snapshot result instead of heterogeneous dict; check same parsed fields on golden saved file.
2. _decimal: table-test exact lower/upper transitions and leading-zero policy to keep readers consistent.
3. _hex_text: document whether max counts decoded bytes or characters and test limit with a multibyte name fixture.
4. _metadata: version the metadata projection separately before adding fields; load a legacy metadata fixture.
5. command_open: centralize return-code translation at the command boundary; test refusal and subprocess cancellation with a fake.
6. command_export: report destination and format separately from incidental messages; snapshot the machine-readable output.
7. _write_atomic: surface directory-sync failures distinctly from write failures; inject filesystem adapter errors in tests.
8. Library: separate listing metadata from snapshot bodies; benchmark list latency with many large synthetic files.
9. 07 scheduling note: add an admission fixture that fixes token budget and distinguishes prefills admitted from tokens decoded; compare mixed workload against serial runs.
10. 07 scheduling note: report latency by request-length bucket; validate that a long-prefill fixture does not hide short-query tail latency.


## 2026-12-18

Historical source pin not recorded in surviving report.

1. Verification mechanics: document an exact parity oracle for greedy mode using token sequences and first disagreement.
2. Governing draft length: compare fixed and variable windows using output-token time and rejection count, not throughput alone.
3. Economics: report accepted draft positions separately from proposed tokens; validate accounting on a scripted accept/reject trace.
4. KV speculative state: add a state-machine diagram and specify that discarded proposals do not become committed history; check with a mock rollback.
5. Failure modes: record a zero-acceptance fallback benchmark and compare it with target-only performance.


## 2026-12-19

Default branch `main` at [`b5eb7d9b0666`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/b5eb7d9b066667c8faf1383c490e45c4068bff09); active.

1. Generational records: spell out ownership lifetime in a split cancellation/completion trace and validate the proposed invariant with a model fixture.
2. Pinned-memory economy: distinguish temporary pinned peak from steady reserved bytes in benchmark tables; check by constructing a sample accounting record.
3. Fragmentation: publish a deterministic request-size sequence that exposes gaps hidden by averages; compare two documented policies using the same sequence.
4. Alignment policy: record padding waste separately from payload occupancy; validate sample numbers against an independent ledger.


## 2026-12-20

Default branch `main` at [`b5eb7d9b0666`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/b5eb7d9b066667c8faf1383c490e45c4068bff09); active.

1. Section 3, bump arenas: add a nested scope trace showing which bytes may be reused after each unwind; check the illustrated cursor positions with a tiny deterministic model.
2. Section 4, block pools: compare contiguous and interleaved eviction traces with the same total free bytes so readers can see which allocator constraints matter; validate each trace against the documented sharing unit.
3. Section 5, elastic growth: diagram address reservation, mapping, and initialization as distinct milestones and include a short publication checklist for a failed growth attempt; validate the checklist with a simulated mapping failure.
4. Section 1, hot-path design: include one benchmark fixture separating lock-wait time from new-page work; check that the record distinguishes contention-only and growth-only scenarios.


## 2026-12-21

Default branch `main` at [`b5eb7d9b0666`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/b5eb7d9b066667c8faf1383c490e45c4068bff09); active.

1. In API_SUPPORT_MATRIX_V1.md, define an independent compatibility receipt for live-but-not-ready behavior; use an inert fake session that transitions to ready without restarting the HTTP loop.
2. In API_SUPPORT_MATRIX_V1.md’s native stream contract, specify whether a consumer must wait for the counted terminal record before reporting success; validate with a fixture ending cleanly after text but before terminal.
3. In API_SUPPORT_MATRIX_V1.md’s model routes, add one registered-on-disk-but-unloaded fixture that compares discovery and residency endpoints and rejects interpreting a discovery response as a load acknowledgment.
4. In the continuous-batching research doc, add a repeatable comparison of fixed versus staggered arrivals with identical total token work to expose phase scheduling bias; hand-check the start and completion sequence in a small trace.
5. In API_SUPPORT_MATRIX_V1.md, generate a typed route compatibility fixture from the matrix, with distinct supported, wrong-mode and unsupported-field states; compare both modes against a fake server contract without launching production.


## 2026-12-22

Default branch `main` at [`b5eb7d9b0666`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/b5eb7d9b066667c8faf1383c490e45c4068bff09); active.

1. Extend the scheduler research's per-step comparison to include one request that becomes runnable just after a batch decision, preserving a trace of both admission and first-token time; compare hypothetical policies with a fixed token budget.
2. In API_SUPPORT_MATRIX_V1.md, publish a machine-readable index mapping each matrix row to its corresponding independent contract fixture case, so a new supported field cannot be documented without test coverage; exercise a deliberately unbound fictional row.
3. In API_SUPPORT_MATRIX_V1.md, add a compatibility fixture for unknown response fields to demonstrate additive server metadata does not break an older independent consumer; test a local mock response carrying an extra diagnostic property.
4. In the continuous-batching research document, record both padded work and useful accepted tokens for a toy batch with heterogeneous sequence lengths to prevent a throughput denominator mismatch; check both costs by hand on a two-request trace.


## 2026-12-23

Default branch `main` at [`b5eb7d9b0666`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/b5eb7d9b066667c8faf1383c490e45c4068bff09); active.

1. In docs/VERSIONING.md, distinguish an exact reviewed tag from a lightweight alias in release acceptance fixtures, so a local development build carrying an accidental label remains unversioned; check synthetic tag metadata.
2. In docs/VERSIONING.md, record executable digest and frozen toolchain identity in a versioned release manifest with optional reproducibility notes, so repeat builds can distinguish same source from byte-identical artifact; compare two fictional artifacts.
3. In docs/COMPATIBILITY_POLICY.md, add an explicit evidence lifecycle for named client versions no longer maintained or tested, preventing an old successful integration from silently representing a later client; test two synthetic SDK version entries.
4. In docs/COMPATIBILITY_POLICY.md, distinguish sample-model compatibility from provider-wire compatibility in machine-readable evidence status, so an API fixture passing with one model cannot promote unrelated model families; validate two orthogonal fictional claim records.
5. In docs/VERSIONING.md, include a build acceptance vector for an exact release commit with locally modified source, and specify how that build must be identified before publication; exercise a mock build metadata record.


## 2026-12-24

Default branch `main` at [`b5eb7d9b0666`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/b5eb7d9b066667c8faf1383c490e45c4068bff09); active.

1. In API_SUPPORT_MATRIX_V1.md, record a canonical example of catalog-read failure while the resident session stays ready, including the independent expectations for readiness and list routes; check a synthetic state table before adding the corresponding contract vector.
2. In API_SUPPORT_MATRIX_V1.md, give the strict Boolean output contract a table distinguishing token-budget refusal from decoding failure after an accepted request; use non-inference mock outcomes that ensure callers never interpret the latter as a valid Boolean.
3. In docs/COMPATIBILITY_POLICY.md, add a fixture for a client release that supports one endpoint but not another so compatibility is attributed to measured route and version rather than to the client as a whole; check against two deliberately different simulated client capability results.
4. In docs/VERSIONING.md, distinguish the version of a rebuilt binary from its byte identity on two declared toolchains, documenting how a release artifact manifest records both; validate two example manifests with equal tag and distinct executable hashes.
5. In docs/API_SUPPORT_MATRIX_V1.md, add an explicit mapping between accepted context and generation-limit fields for each adapter and describe their units, while preserving the distinction between requested and resident context; verify the table against a synthetic manifest with different limits.


## 2026-12-25

Default branch `main` at [`b5eb7d9b0666`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/b5eb7d9b066667c8faf1383c490e45c4068bff09); active.

1. In section 3 round membership, add a fixture defining what happens when a lane is eligible for control and decode in one round, measuring whether work is double-counted against its grant with a purely synthetic membership table.
2. In section 7 overlap comparison, distinguish idle executor time from useful overlapping work rather than summing overlapping phase durations as wall time; check a toy timeline with intersecting intervals.
3. In section 8 comparison table, add an explicit unit for each scheduler's grant and prefill chunk measure so byte, request and token budgets cannot be mistaken for interchangeable quantities; verify against a fictional workload manifest.
4. In section 9 fairness-versus-latency discussion, propose a CPU simulation reporting per-lane wait distribution rather than only aggregate throughput, testing a mixture of short and long arrivals under an unchanged cap.
5. In section 10 control-work class, measure deferred control receipts by age and reason individually, distinguishing an inactive lane from one waiting on a scheduled operation; check a synthetic round trace.
6. In section 11 timing breakdown, specify a residual attribution row for unmeasured scheduler cost and a reconciliation tolerance, so instrumentation changes cannot silently create speedup claims; validate a synthetic duration table.


## 2026-12-26

Default branch `main` at [`b5eb7d9b0666`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/b5eb7d9b066667c8faf1383c490e45c4068bff09); active.

1. In scheduling research round-membership design, attach each prefill grant to a measured useful-work class (first versus replay) with separate per-round totals; verify an accounting model with identical token counts but different work origins.
2. In scheduling research overlap proposal, define a startup/drain measurement distinct from the steady-state overlapping interval, making a short workload comparable to a long one; use a toy pipeline timeline with warm-up and final drain.
3. In README speed-roadmap evidence, treat cached and uncached runs as separate regression series, and record which compatibility surface is being measured alongside latency; review a paired synthetic result with the same model but different templates.


## 2026-12-27

Default branch `main` at [`c4833ca5c0bd`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/c4833ca5c0bdef7c8c95c149904bf7a0979e1180); active.

1. In aesir_engine/cli/terminal_utf8.mojo TerminalUtf8Decoder.feed, differentiate abandoning an incomplete sequence from accepting the replacement ASCII byte in diagnostic status, preserving both recovery and observability; test incomplete lead followed by valid ASCII.
2. In aesir_engine/cli/terminal_utf8.mojo flush, test idempotence after a truncated multibyte event and subsequent valid feed; ensures input reset does not retain residual decoder state.
3. In aesir_engine/cli/cursor_draft.mojo insert, explicitly test an insertion exceeding only COMPOSE_MAX_LINES while within byte limits and assert cursor and content remain unchanged.
4. In aesir_engine/cli/cursor_draft.mojo erase_left/erase_right, add an inverse-movement property fixture for combining marks, regional indicator pairs and joined emoji across edits, checking no partial UTF-8 fragment is returned.
5. In aesir_engine/cli/unicode_clusters.mojo, state the implemented cluster subset and coverage version instead of implying full Unicode segmentation; use a table of supported and intentionally unsupported complex clusters as regression documentation.
6. In aesir_engine/cli/chat_recovery.mojo decide_chat_turn_recovery, add explicit table-driven tests for disagreement between turn_closed and still-generating observations, checking the precedence is intentionally documented rather than dependent on branch order.

## 2026-12-28

Default branch `main` at [`9cd0179497f3`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/9cd0179497f382f70b512702717c788a5af08cf7); active.

Proposal-only review by Sága | RuneForgeAI Research Skald. Scope: Read-only static source/proposal review at pinned head; cumulative SAGA_IDEAS.md checked; no execution.

1. In scripts/offline.py _validate_manifest_shape, reject Boolean schema value (true compares equal to integer one); feed structurally otherwise valid toy manifests for True and 1.
2. In scripts/offline.py _validate_manifest_shape, validate path field is a string before adding to observed_paths, translating unhashable list/dict paths into PreparationError; no system launch needed for the fixture.
3. In scripts/offline.py _validate_manifest_shape, constrain accelerator target suffix to ASCII decimal digits; a synthetic target ending in non-ASCII digit glyph must fail instead of being passed to the launch command.
4. In scripts/offline.py check, perform manifest file-record shape checks before optional rebuild to avoid unnecessary build work when record metadata is malformed; stub _run and configure invalid record digest type, assert no rebuild until shape valid.
5. In scripts/conversations.py command_rename, treat normalized no-op rename as explicit no-change or documented error separate from collision with a distinct entry; synthetic metadata for same entry and second distinct entry demonstrates both outcomes.

Limitations: No tests run, no edits. Limited to inspected files and no padding to ten.

## 2026-12-29

Default branch `main` at [`a6c29741d79d`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/a6c29741d79d06bfc2e4a182f4f901e0fa9e2adb); active.

Proposal-only review by Sága | RuneForgeAI Research Skald. Scope: Code: aesir_engine/core/checked_span.mojo and fair_scheduler.mojo; cumulative ledger.

1. In aesir_engine/core/checked_span.mojo CheckedSpan, restrict unchecked construction or distinguish it from admitted spans, so inconsistent start/end/length cannot masquerade as validated; add a pure arithmetic fixture.
2. In checked_span.mojo checked_span, test maximum representable capacity with a valid zero-length terminal span and one-unit overrun; confirm subtraction-first checking avoids overflow.
3. In fair_scheduler.mojo FairScheduler initialization, expose effective weights and any clamping as explicit diagnostics, rather than silently correcting nonpositive configuration; test invalid and valid values.
4. In fair_scheduler.mojo serve_step, ensure empty queues reset wait streaks even on zero-budget steps, separating two backlogged epochs; test starvation streak interrupted by an empty queue under pressure.
5. In fair_scheduler.mojo serve_step, expose when the million-round guard, rather than a drained queue or exhausted budget, terminates a step; use a reduced configurable guard in a synthetic arithmetic fixture.
6. In fair_scheduler.mojo lag_cross, document and guard arithmetic overflow from cumulative served counts and weights; test boundary values without launching inference.
7. In fair_scheduler.mojo jain_x1000, scale or use checked widened arithmetic for the squared normalized counts and define overflow diagnostic; compare a tiny equal-ratio case with large proportional counts.
8. In fair_scheduler.mojo log_text and digest, replace repeated unbounded transcript rebuilding with a bounded trace plus streaming digest while preserving reproducibility; test digest equivalence on a short synthetic sequence.
9. In fair_scheduler.mojo summary_line, report the population in which the continuously backlogged lag bound actually applies; test one queue draining and returning to avoid mislabeling lifetime metrics as proof.

Limitations: Static proposal-only review; no tests run. Fewer than ten where additional distinct evidence was insufficient.


## 2026-12-30

Default branch `main` at [`5347371082d7`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/5347371082d796f6f9248ae62a7716565d757136); public, active.

Proposal-only review by Sága | RuneForgeAI Research Skald. Scope: Static pinned-source review of scripts/conversations.py; aesir_engine/core/checked_span.mojo; README and cumulative dated SAGA_IDEAS.md compared including December 29. No execution. Second sample: aesir_engine/cli/cursor_draft.mojo, aesir_engine/cli/unicode_clusters.mojo. Compared prior ledger for these symbols.

1. **scripts/conversations.py command_rename** — Treat same normalized name as validated no-op, instead of reporting an already-existing conflict for itself.
   - Payoff: Idempotent rename UI.
   - Check: Rename exactly same name, then rename to another existing one.
2. **scripts/conversations.py command_open** — Return snapshot digest and immutable receipt for compatibility checks at consumer import, not only a filesystem locator.
   - Payoff: Consumer can verify content at time of use.
   - Check: Fake modification between open receipt and import.
3. **scripts/conversations.py command_export** — Escape or fence user/assistant text when it contains heading-like content; document rendering format separately from raw snapshot.
   - Payoff: Avoid misleading export structure.
   - Check: Toy message with heading and code fence.
4. **scripts/conversations.py command_save** — On parent directory fsync error after rename, return an explicit uncertain publication state with reconciliation ID.
   - Payoff: Distinguish persistence uncertainty from clean refusal.
   - Check: Mock fsync failure after successful rename and re-list.
5. **scripts/conversations.py Library.entries** — Add summary-only pagination API with clearly separated integrity scan mode, after preserving validation guarantees.
   - Payoff: Avoid requiring every snapshot parse for all read views.
   - Check: Instrument reads on synthetic multi-entry collection.
6. **aesir_engine/cli/cursor_draft.mojo CursorDraft.insert** — Provide documented no-op for empty insertion with stable cursor and no reallocation if possible.
   - Payoff: Avoid needless copying on empty editor action.
   - Check: Empty insertion between two multibyte characters.
7. **aesir_engine/cli/unicode_clusters.mojo _scalar_value** — Make permitted offset domain explicit and include deterministic out-of-range result or checked caller assertion.
   - Payoff: Protect helper reuse from invalid offset assumptions.
   - Check: Probe boundaries on a synthetic one-scalar string.
8. **aesir_engine/cli/unicode_clusters.mojo _trailing_mark** — Separate documented subset of Unicode mark support from full grapheme cluster claim with golden tests for omitted Indic signs.
   - Payoff: Honest text editing behavior and future extension target.
   - Check: Compare combining Latin and a representative Indic sequence.
9. **aesir_engine/cli/cursor_draft.mojo CursorDraft.insert** — Maintain cached newline count updated on insert/erase, if benchmark supports it, instead of rescanning entire buffer each time.
   - Payoff: Reduce repeated editor cost with bounded buffer.
   - Check: Random edit trace preserves count versus full scan.
10. **aesir_engine/cli/cursor_draft.mojo CursorDraft move_home/move_end** — Document whole-draft rather than per-line semantics and offer separate line-boundary methods without changing existing behavior.
   - Payoff: Make multiline editing unsurprising.
   - Check: Three-line fixture with cursor midpoint.

Coverage note: Ten qualifying proposals; bounded sample, no execution.



## 2026-12-31

Default branch `main` at [`38104c10f6db`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/38104c10f6db0a59c93ca7b6e98b02bfb2b0b916); public, active.

Proposal-only review by Sága | RuneForgeAI Research Skald. Scope: bounded pinned-source sample and cumulative idea-ledger comparison. No execution.

1. **aesir_engine/thread_par.c aesir_chunk_bounds** — Add pure CPU fixture for uneven partitions including want greater than n
   - Payoff: Checks exact coverage and zero-length behavior
   - Check: Enumerate short n/want combinations
2. **aesir_engine/thread_par.c pool generation** — Define counter rollover handling for long-lived workers before generation change can alias
   - Payoff: Makes dispatch state robust over long uptime
   - Check: Fixture reduced-width generation counter
3. **aesir_engine/thread_par.c aesir_par_config_refresh** — Expose effective cached configuration in a read-only diagnostic receipt
   - Payoff: Distinguishes requested and actual thread configuration
   - Check: Fixture environment values before and after explicit refresh
4. **aesir_engine/zero_copy_shim.c zc_registry_reserve** — Check capacity expansion arithmetic before reallocating registry arrays
   - Payoff: Keeps reserve failure a defined outcome
   - Check: Stub maximum representable cap
5. **aesir_engine/zero_copy_shim.c aesir_zc_hip_alloc_managed** — Record runtime-confirmed allocation size separate from requested bytes in diagnostic metadata where available
   - Payoff: Supports accurate allocation receipts
   - Check: Fake HIP allocation query unsupported vs reported
6. **aesir_engine/core/checked_span.mojo checked_span** — Add metamorphic pure tests translating a valid span and capacity by equal offset
   - Payoff: Verifies invariant of remaining capacity independent of coordinates
   - Check: Small nonnegative translations and exact terminal interval

Coverage note: 6 qualifying public proposals; bounded sample, no code changes or tests executed.


## 2027-01-01

Default branch `main` at [`82b276950943`](https://github.com/hrabanazviking/RuneForgeAI-Project-Aesir/tree/82b27695094346e5e21ad57b10cc890372ce16aa); public, active.

Proposal-only review by Sága | RuneForgeAI Research Skald. Scope: bounded pinned-source sample and cumulative idea-ledger comparison. No execution.

1. **aesir_engine/core/checked_span.mojo CheckedSpan** — Invariant-preserving constructor: Separate internally constructed validated span from publicly mutable values using read-only accessors where supported.
   - Payoff: Makes checked type accurately convey invariant.
   - Check: Attempt inconsistent tuple creation; validate allowed empty end span..
2. **aesir_engine/core/checked_span.mojo checked_span** — Error category fixture: Add tests for negative capacity/start/length and start beyond capacity distinguishing error categories.
   - Payoff: Improves caller diagnostics.
   - Check: Pure integer boundary data, no allocation..
3. **aesir_engine/core/checked_span.mojo checked_span** — Partition composition property: Prove that adjacent validated partitions cover original length, with empty interior partition allowed.
   - Payoff: Validates span calculus for buffer splitting.
   - Check: Synthetic lengths 0, 1 and max representable bounded cases..
4. **aesir_engine/cli/cursor_draft.mojo erase_left** — Navigation-deletion symmetry: Test deletion result against the byte interval traversed by move_left on the same draft.
   - Payoff: Keeps editor operations aligned.
   - Check: ASCII, combining marks and regional indicator fixtures..
5. **aesir_engine/cli/cursor_draft.mojo erase_right** — Rejected-input state invariant: Test end-of-draft erase and over-limit insert preserve both exact bytes and cursor.
   - Payoff: Protects editing state after normal refusal.
   - Check: Cursor at last boundary and oversized pasted text..
6. **aesir_engine/cli/cursor_draft.mojo move_left/move_right** — Roundtrip cursor boundary table: Build fixture of all supported cluster boundaries and compare left/right traversal against reversed forward steps.
   - Payoff: Detects asymmetry without claiming full Unicode grapheme support.
   - Check: Mixed ASCII, composed character, newline and emoji fixture..
7. **aesir_engine/cli/unicode_clusters.mojo _hard_break** — Control-boundary matrix: Test supported C0 and DEL control boundaries combined with trailing marks independently of editor.
   - Payoff: Prevents joining across control characters.
   - Check: Golden boundaries for tab, newline, DEL and accent..
8. **aesir_engine/cli/unicode_clusters.mojo _ri_count_before** — Regional-indicator run matrix: Parameterize odd/even lengths and an intervening nonindicator.
   - Payoff: Validates code's explicit pairing assumptions.
   - Check: Toy one- to five-indicator sequences..
9. **aesir_engine/cli/unicode_clusters.mojo _joined_emoji_end** — Incomplete joiner handling fixture: Specify expected final cursor boundary for a valid emoji followed by lone joiner, and a joined emoji with trailing marks.
   - Payoff: Clarifies partial editing semantics.
   - Check: Synthetic boundary table with incomplete and complete sequences..
10. **aesir_engine/cli/unicode_clusters.mojo _scalar_end/_scalar_start** — Scalar boundary golden vector: Generate a compact UTF-8 fixture with all four scalar byte widths; verify end and start functions are inverse on valid boundaries.
   - Payoff: Verifies low-level cursor arithmetic.
   - Check: Use a string containing ASCII, Greek, CJK and non-BMP scalar..

Coverage note: 10 qualifying public proposals; bounded sample, no code changes or tests executed.
