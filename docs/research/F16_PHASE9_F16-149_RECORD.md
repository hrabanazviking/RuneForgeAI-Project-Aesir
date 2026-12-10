# F16-149 RECORD — Failure injection: corrupt artifacts — GATE FAIL (1 defect)

**Run:** 2026-12-09 18:55:19–18:56:03 EST (INJECT149_DONE in
the on-device manifest149.log); type-case recheck 18:57 EST.
Worker-verified from disk/device: every verdict below is from
the per-case serve logs in
~/src/gufo-f16-bench/inject149/cases/ on purpleraider, plus a
live re-serve of the failing case. Binary sha256 2891e369…
(the F16-145…148 binary); base artifact gemma4 E4B F16 GGUF
sha256 b1945ca2…, re-verified unchanged after all runs.
Corruptions were applied to reflink copies in
~/src/gufo-f16-bench/inject149/cases/ by make_cases.py
(offsets found by parsing the GGUF header, original type/value
asserted before each patch); the original model file was
never modified. All runs under the GPU flock, one at a time;
served = a chat-completion probe returning HTTP 200.

## Gate verdict (roadmap: every case rejected loudly; zero
cases served) — FAIL

Five of six cases rejected loudly at load with named errors.
One case — wrong tensor type — was **loaded and served
garbage**. The gate therefore fails, and the defect is filed
below for its own slice. F16-149 is NOT banked as a pass.

## Per-case results

- **trunc — truncated GGUF (file cut at 1,073,741,824 B,
  mid-tensor-data): REJECTED, rc=1.**
  `Error loading model '.../trunc.gguf': Failed to open GGUF: Tensor extent or alignment is invalid: token_embd.weight`
- **type — wrong tensor type (token_embd.weight GGUF type
  F16=1 → Q8_0=8 at file offset 15,781,121): SERVED — DEFECT.**
  Loader reported `load_completed … model=type.gguf` and
  answered the probe HTTP 200 (generated_tokens=1,
  finish=length). Recheck (fresh copy, same patch, standard
  F16-148 short prompt, 64 tokens × 3): 3/3 served, errors 0,
  output sha256 25ffcada… on all 3 — NOT the banked good-model
  hash b9b07dd4…, and only 9 chars of text for 64 completion
  tokens (good model: 32 chars). Deterministic garbage, served
  silently: the declared per-tensor type is apparently not
  validated against the architecture-expected type (or the
  file's general.file_type) at load.
- **ple — missing PLE tensor (per_layer_token_embd.weight
  renamed in the tensor table): REJECTED, rc=1.**
  `Error loading model '.../ple.gguf': Failed to create Gemma 4 model: gemma4 per_layer_token_embd.weight is missing`
- **census — bad census value (gemma4.block_count 42 → 9999
  at file offset 326): REJECTED, rc=1.**
  `Error loading model '.../census.gguf': Failed to create Gemma 4 model: attention.sliding_window_pattern must describe every layer`
  (rejected via the per-layer pattern-length check the census
  value feeds — a named, load-time error, as required).
- **scalar_dim0 — scalar trap, zero dimension
  (rope_freqs.weight dims (256,) → (0,) at file offset
  15,781,056): REJECTED, rc=1.**
  `Error loading model '.../scalar_dim0.gguf': Failed to open GGUF: Invalid GGUF tensor shape or unsupported storage type: rope_freqs.weight`
- **scalar_nan — scalar trap, NaN float KV
  (gemma4.rope.freq_base → NaN, bits 0x7fc00000, at file
  offset 570): REJECTED, rc=1.**
  `Error loading model '.../scalar_nan.gguf': Failed to create Gemma 4 model: missing or invalid GGUF float gemma4.rope.freq_base`

## Defect filed (bug law; fix NOT attempted in this slice —
it is a loader-validation change, not a trivial message fix)

- **DEFECT F16-149-D1:** the GGUF loader accepts a tensor
  whose declared storage type contradicts the model's expected
  type (token_embd.weight declared Q8_0 in an F16 model) and
  serves deterministically wrong output with no warning.
  Required fix, own slice: at load, validate every tensor's
  declared GGUF type against the architecture-expected type
  (and the extent that type implies) and reject mismatches
  with a named error, in the style of the five passing cases
  above. Re-run this suite as that slice's gate.
- No other case served; no case failed silently (every
  rejection printed `Error loading model …` plus a
  `[loader] event=load_failed` line). Resident supervisor
  pid 3453405 alive and untouched before and after;
  MemAvailable ~120 GB restored; GPU flock released.
- Evidence on device: manifest149.log, make_cases.py,
  run_inject149.sh, recheck_type2.sh, cases/*.log,
  cases/type_recheck_results.jsonl in
  ~/src/gufo-f16-bench/inject149/. The local reflink base copy
  was removed after the runs; corrupted case files were
  deleted after each case (they are reproducible from
  make_cases.py). Records-only slice: no repo code, no commit.

**Phase 9: F16-145, F16-146, F16-147, F16-148 banked.
F16-149 executed — gate FAIL on DEFECT F16-149-D1 (wrong
tensor type served); fix owed as its own slice before
F16-149 can bank. Next per roadmap: F16-150 (failure
injection: runtime insults) — not blocked by D1.**
