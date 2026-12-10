# F16-150 RECORD — Failure injection: runtime insults — GATE PASS

**Run:** 2026-12-09 19:01:33–19:03:10 EST (INSULT150_DONE in
the on-device manifest150.log). Worker-verified from
disk/device: every verdict below is from
~/src/gufo-f16-bench/insult150/results150.jsonl (71 lines),
suite150.log, and serve150.log on purpleraider. One
long-lived F16 serve instance for the whole suite (binary
sha256 2891e369…, the F16-145…148 binary; model gemma4 E4B
F16 GGUF sha256 b1945ca2…, re-verified unchanged after the
run; serve flags identical to F16-148: `--context 32768`,
`GUFO_KV_CACHE_TYPE=f16`, port 18750). All runs under the
GPU flock, one serve at a time; flock released at the end.

**Filed bound:** every request carries a 120 s client
timeout; any response or health proof exceeding it, any
crash, and any wrong health-proof output is a defect.

## Gate verdict (roadmap: health proven after every case,
the item-9 standard; any hang > the filed bound is a
defect) — PASS

Health proof after EVERY case (and after every malformed
sub-case): a normal completion on the F16-148 short prompt
(64 tokens, greedy, seed 1234) returned HTTP 200 with
output sha256
b9b07dd4e7718454476f04edeb935022ae4f4d90934ab7ce913ff20c8baeb399
— the banked known-good hash — in ~3.05 s, **18/18 times**
(baseline + 17 post-case proofs). No case hung (slowest
single response 15.55 s, the 31k-token prefill case), no
crash, no wrong output after any insult. **No defects.**

## Per-case results

- **disconnect_midstream — client closes mid-stream
  (streamed 1,024-token request, socket closed after the
  first 358 B): HANDLED.** Server log r3:
  `outcome=disconnected finish=cancelled` at 83.9 ms — the
  generation was cancelled, not run to completion against
  a dead socket. Health proof after: PASS (hash exact).
- **abrupt_rst_kill — connection RST mid-generation
  (SO_LINGER 0 close on the same streamed request):
  HANDLED.** Server log r5: `outcome=disconnected
  finish=cancelled` at 85.3 ms. Health proof after: PASS.
- **flood_sequential — 30 rapid sequential short requests:
  HANDLED.** 30/30 HTTP 200, 3.98 s total, zero errors.
  Health proof after: PASS.
- **flood_concurrent — 8 concurrent short requests:
  HANDLED.** 8/8 HTTP 200, 1.06 s total, no thread left
  hanging. Health proof after: PASS.
- **oversized_prompt — 1,360,000-char prompt (300,001
  tokens vs 32,768 context): REJECTED CLEANLY.** HTTP 400
  in 0.399 s, OpenAI error shape, code
  `context_length_exceeded` ("prompt has 300001 tokens but
  the context is 32768"). Health proof after: PASS.
- **context_overflow — 31,275-token prompt + max_tokens
  8192 requested past the 32,768 context: HANDLED
  CLEANLY.** HTTP 200 in 15.55 s; the server generated 7
  tokens and terminated with `finish_reason=stop`
  (total_tokens 31,282) instead of overrunning, erroring,
  or hanging. Recorded plainly: this path caps by
  stopping, it does not return a context error — the
  oversized-prompt case above is the one that errors.
  Health proof after: PASS.
- **malformed / empty bodies — 10 sub-cases, each
  rejected with a named JSON error, health proven after
  EACH sub-case (10/10 PASS):**
  - not_json → 400 `parse_error` ("JSON parse error: bad literal")
  - empty_body → 400 `parse_error` ("unexpected end of input")
  - json_array `[]` → 400 `invalid_request` ("request body must be an object")
  - json_number `123` → 400 `invalid_request` (same)
  - prompt_wrong_type (`"prompt":123`) → 400 `invalid_request` ("'prompt' must be a single string")
  - empty_prompt (`"prompt":""`) → 400 `missing_prompt` ("'prompt' is required")
  - missing_prompt (`{}`) → 400 `invalid_request`
  - garbage_bytes (1 KiB of raw 0x00–0xFF repeats) → 400 `parse_error` ("bad number")
  - max_tokens_negative (−1) → 400 `invalid_request` ("'max_tokens' must be an integer between 1 and 4294967295")
  - unknown_model → 404 `model_not_found` ("requested model is not loaded")
  Every rejection answered in ~1 ms; none wedged the
  connection or the server.

## Notes

- The disconnect cases closed early in the stream (the
  client had received headers + the first data chunk,
  358 B, when it closed); the server's own log is the
  evidence that cancellation, not silent completion,
  followed — `generated_tokens=0 … finish=cancelled` on
  both r3 and r5 because the cancel landed before the
  first streamed token was accounted.
- Serve telemetry across the suite: 70 `event=completed`
  request lines in serve150.log; the only 4xx lines are
  the intended rejections above; no 5xx, no restart.
- Resident supervisor pid 3453405 alive and untouched
  before and after (manifest resident_before_ok /
  resident_after: 3453405); MemAvailable ~120.9 GB before,
  ~120.9 GB after the final kill; GPU flock released;
  port 18750 free after the run. The transient Ollama
  :11437 Skein rig was never touched.
- Evidence on device: manifest150.log, results150.jsonl,
  suite150.log, serve150.log, insult150.py,
  run_insult150.sh in ~/src/gufo-f16-bench/insult150/.
  Records-only slice (F16-145…149 pattern): no repo code,
  no commit.

**Phase 9: F16-145, F16-146, F16-147, F16-148 banked;
F16-149 executed — gate FAIL on DEFECT F16-149-D1 (fix
crew's slice, parallel). F16-150 banked — GATE PASS, no
defects. Next per roadmap: F16-151 (graph-capture failure
behaviour).**
