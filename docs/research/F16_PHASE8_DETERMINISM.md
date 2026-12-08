# DETERMINISM — F16-138 repeated-run + graph/eager determinism (Phase 8)

**Property:** same input, same output, across runs and across
graph/eager paths. Fidelity: hash-exact is the test — SHA-256 over
the token bytes and over the final frontier logits bytes, backed by
in-process memcmp of tokens and logits against run 0.

**Instrument:** `gemma4.determinism` (extensions/gemma4/tests/
determinism_test.cpp), a standing battery citizen. Fixture: E4B F16
rung, sha256 b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674
132e18bf8f3 (header-pinned in FIXTURES.md §3). Classes: the F16-112
set (prose, code, long, repeat), prompts rendered through the chat
template exactly as in spec_regression. 32 greedy tokens per run via
DecodeStep (one single-token Forward per cycle, no drafter), fresh
session per run. Evidence: ~/src/gufo-f16-bench/determinism138/.

## Results (2026-12-08, this tree @ a3bf17b3 + this slice)

Eager, 10 runs per class — every run hash-identical:

| class | tokens sha256 | final-logits sha256 |
|---|---|---|
| prose | c14fdab56378d6c7cc8e1c941c9024cfe797dfa5391f113533183ad34fbc7cf6 | 74b431e94c93ece73731291f7bc35e55a53ec78e23cb4532130a4150db083ead |
| code | b846c5b829dda5514b07d4dfa10338c956842dd1356520794d9947715da39f06 | 3762d4b78dd10db9aa0cc60c9f984bab9a01185b1c6dc3515544219b1eb27ff1 |
| long | 437790d21a88ef788d738c3de3862a04bf38df45ae372ce840914591e6c50690 | 7f193c7bc36fe300bd0551924465b69585d0ea1e9c5e2d6567947287a46859c9 |
| repeat | 7d0d8d26fbca99d5f54d329b843325e34df572997755b9babc091a78940ac13d | eb480c0e4d3c6d129f3d19e79087f43696456e240d4c4a6cb7bc9e526d874b0c |

Graph path (GUFO_GRAPH_DECODE=1), 3 runs per class: tokens AND
final logits hash-identical to the eager canonical hash on all 4
classes (graph engagement — captures per position, zero fallbacks —
is proven by gemma4.graph_decode, F16-054, Passed in this battery).

Seeded sampled leg (prose, AR Evaluate path, SamplerState T=0.8 /
top_p=0.95 / seed 4242): 10 runs hash-identical, tokens sha256
ad6b203eae6dca051faae54411ca3f27db21a46d2cf27abf3df3c63b52f92d8b.

## Verdict

No nondeterminism found on any leg: 40 eager runs, 12 graph runs,
10 seeded-sampled runs, all hash-exact. Nothing to localize, no
kernel named, no fix owed, no documented-property exception filed.
This closes the F16-112 baseline gap at battery scale (its AR
determinism leg ran 2 runs per class; this slice runs 10 and adds
logits hashing, the graph path, and the seeded sampler). The known
MTP-vs-AR near-tie divergence family (F16-101-1) is a *cross-method*
property, not run-to-run nondeterminism, and is out of this slice's
gate; it remains filed where it lives (F16-112 record, gemma4.target).

## Battery (same run, flock-held)

- determinism direct run: exit 0, DETERMINISM GATE PASS.
- ctest -L gemma4: 57 tests — 53 passed, 2 skipped (vision_encoder,
  vision_session; mmproj env class), 2 failed, both pre-existing on
  base a3bf17b3 and neither touched by this slice:
  gemma4.artifact ("FAIL: 31B dimensions", 0.07 s — the documented
  driver-env artifact, identical in the F16-112 battery) and
  gemma4.target ("greedy MTP differs from AR" on the primes prompt —
  the pre-existing F16-101-1 family, proven on base in F16-116).
  Suite grew 56 -> 57 with gemma4.determinism Passed (99.48 s);
  gemma4.graph_decode and gemma4.spec_regression Passed;
  decode_regression + prefill_regression Passed outright.
- ctest -L speculative: 11/12 — sole failure
  persistent_deltanet_test (documented pre-existing; the first run's
  3 "Not Run" entries were a driver omission — those targets were
  not in the driver's build list — corrected by building them and
  re-running, the F16-111 pattern).
- Build: configure rc=0, build rc=0 (gufo + gemma4_tests). One
  harness fault of this slice's own, recorded: the first configure
  failed because the new test target was not yet declared in
  extension.json; declaration added, re-run green.
