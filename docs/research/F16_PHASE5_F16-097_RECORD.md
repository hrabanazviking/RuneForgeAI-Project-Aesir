# F16-097 RECORD — Vision-prefill interaction (26B-A4B)

**Slice:** F16-097 — bench the vision prompt path before/after Phase 5's prefill changes (slices 085–096). Gate: no vision-path regression beyond noise; numbers filed. Fidelity: vision outputs byte-identical on the fixed image set.
**Verdict: PASS — banked as a pure measurement slice (no repo code changes).**

## Bases (stated explicitly)
- **Before:** Ugla main @ `a2e6d4d8ea3d0ad222c1d4af6a65788be391626d` (F16-092 tip — Phase 5 prefill state before slices 093–096: long-prefill battery, BF16-expansion cache, chunked-prefill 512→256, PLE-gather fusion). Worktree `~/src/gufo-f16-p5-097-before` (detached).
- **After:** `fe71fccb5c7c143826475991b0cd30bd4b13d72f` (branch `yrsa/f16-096-ple-prefill` tip). Worktree `~/src/gufo-f16-p5-097`, branch `yrsa/f16-097-vision-prefill`, created from fe71fccb.
- Both sides: full fresh builds on purpleraider (Nix dev shell, HIP, `GUFO_EXTENSIONS=*`, gemma4 extension dir) — configure_exit=0 and build_exit=0 on both (`~/src/gufo-f16-bench/visprefill97/build-before.log`, `build-after.log`).

## Method
- Profile = the resident's production vision profile: `gemma-4-26B-A4B-it-heretic.Q8_0.gguf` (`~/models/gufo/`) + mmproj `mmproj-gemma-4-26B-A4B-it.BF16.gguf` + MTP `--speculative mtp --mtp-model mtp-gemma-4-26B-A4B-it.gguf` (`~/models/gufo-speed/`), `GUFO_KV_CACHE_TYPE=f16`, `--cache-ram-bytes off`, served on 127.0.0.1:18747 under flock `~/src/.gufo-sr-gpu.lock` (one GPU job at a time; MemAvailable ~77.7 GiB at start, machine up 20 days). The resident itself was never restarted or benched against.
- Clients: campaign's own `ext-parity/client.py` (vision mode) and `ext-vis45c/describe.py`; greedy temperature 0, seed 42. One warmup per serve (excluded), then **n=6 measured reps per image per side** (two serve rounds of 3).
- **Fixed image set** (copied into `~/src/gufo-f16-bench/visprefill97/images/`; originals never moved/deleted — Law 9):
  - `red.png` — sha256 `5503ff8fef5a4d87e1fe0bdc07254b11153a86debfa97500641c7abbf93357ef` (source `~/src/gufo-f16-bench/ext-parity/red.png`), prompt "What colour is this image? Answer in one word." → 282 prompt tokens.
  - `IMG_0884.JPG` — sha256 `7b44349865591e4f080df3831a1d7c892a869692d306e408e1e87f868de7df43` (source `~/aesir-forge/IMG_0884.JPG`), prompt "Describe this photo in two or three sentences." → 280 prompt tokens.
- Metric: server-reported `usage.gufo.prefill_ms` from each response JSON (vision-encode + image-token prefill included; prompt-token counts identical on both sides: 282 / 280; prefill_chunks=2, max chunk 275/273 on both sides).

## Numbers (prefill_ms, n=6 per cell)
| Case | Before (a2e6d4d8) median / mean / range | After (fe71fccb) median / mean / range | Δ median |
|---|---|---|---|
| red.png, 282 tok | 333.25 / 336.06 / 330.01–346.36 | 342.76 / 355.67 / 339.16–401.17 | +2.9% |
| IMG_0884.JPG, 280 tok | 336.51 / 347.30 / 331.44–402.07 | 342.83 / 348.59 / 338.75–378.52 | +1.9% |

Per-rep values — before red: 346.36, 334.55, 331.95, 343.35, 330.01, 330.12; after red: 401.17, 342.11, 366.79, 339.16, 341.37, 343.42; before photo: 402.07, 337.78, 335.25, 344.25, 333.00, 331.44; after photo: 342.74, 338.75, 378.52, 342.92, 342.04, 346.57. (Full JSONs: `~/src/gufo-f16-bench/visprefill97/{before,after}_{red,photo}N.txt.json`.)

## Gate verdict vs noise
**No vision-path regression beyond noise.** Median deltas are +2.9% (red) and +1.9% (photo); photo means are effectively identical (+0.4%). Single-rep outliers of ~+20% occur on *both* sides (before photo rep 1 = 402.07 ms; after red rep 1 = 401.17 ms — the after red mean is skewed by that one rep; its other five reps cluster 339–367 ms), and the before/after ranges overlap broadly. Phase 5's prefill changes (093–096) do not regress the vision door.

## Fidelity (byte-identical)
All 24 measured outputs (12 per side) are byte-identical across bases and across reps within each side:
- red outputs (×12): sha256 `5285cbaaf57dd769e5c3a4986f25616f335ff241ed3477c471fb73c4e235fd64` — content `OK: Red`
- photo outputs (×12): sha256 `4fef09144cf88377b0642dd249177105d55da8a487848fd859684b05fcdbd93b` — the DeepSeek-robot description, identical wording on both bases.

## Battery
- Both comparison builds green end-to-end (configure + full `gufo` target, exit 0 each).
- Vision end-to-end proof itself ran green on both binaries (serve http=200, all vision + describe calls completed, no errors in `bench.log` / `bench2.log`).
- Neighbour battery for the after tree: F16-096's battery on the identical fe71fccb code — `~/src/gufo-f16-bench/ple96/battery2.log`: **100% tests passed, 13/13** (an earlier battery run's 4 failures were superseded by that rerun in the 096 record).

## Banking
- **Pure measurement slice — no repo changes.** Worktree `~/src/gufo-f16-p5-097` is clean (`git status --porcelain` empty); branch `yrsa/f16-097-vision-prefill` sits at base fe71fccb with no commits, so there is nothing to push and no ls-remote change to verify (fork main `a2e6d4d8` and `yrsa/f16-096-ple-prefill` `fe71fccb` were ls-remote-verified unchanged at tick start). Nothing was pushed to origin/upstream or to the archived gemma4-gufo-extension repo.
- Evidence banked on-device under **`~/src/gufo-f16-bench/visprefill97/`**: `SUMMARY.txt`, `bench.log`, `bench2.log`, `build-before.log`, `build-after.log`, `configure-*.log`, `serve_*.log`, `serve2_*.log`, all output `.txt` + `.txt.json` pairs, the fixed `images/` set, and the driver scripts (`build_one.sh`, `run_bench.sh`, `run_bench2.sh`, `driver.sh`).

## Resident safety
Resident Gufo supervisor **pid 3453405 before and after** (elapsed 2-08:49 → 2-09:02 across the slice), untouched; post-bench check: `:18100/v1/models` still answers with `gemma-4-26B-A4B-it-heretic.Q8_0` (image+text modalities). GPU flock free at finish. Transient Ollama :11437 untouched.
