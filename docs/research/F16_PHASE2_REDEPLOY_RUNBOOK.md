# REDEPLOY RUNBOOK — F16-043

**What this book does:** flips the resident Gufo on purpleraider
from its current binary to the crossed F16 build, and — as a
separate, independently reasoned step — makes the F16 rung the
default rung. Written against the F16-042 dress-rehearsal log
(`F16-042_RECORD.md`; evidence `~/src/gufo-f16-bench/ext-rehearsal/`
on purpleraider). Executing this book is slice **F16-045** and
starts only on **Volmarr's explicit word at execution time**.
Nothing in this book authorizes itself.

**Machines/roles:** purpleraider (homelink-775910, ROG Flow Z13,
gfx1151). The resident is the systemd unit `gufo-resident.service`:
a Python supervisor (`~/.local/lib/gufo-resident/gufo_supervisor.py`,
public port 11435) that lazily launches one engine child
(`gufo serve llm`, child port 18100). The flip changes what the
supervisor launches; the supervisor itself is not replaced.

## 0. The two changes — kept separate on purpose

This redeploy carries **two independent changes**. Either can be
done, deferred, or rolled back without the other. Do not merge
them in your head while operating:

- **Change A — the binary flip.** The engine binary the supervisor
  launches changes from the current build to the crossed build.
  The served model does **not** change. This change was rehearsed
  end-to-end in F16-042, including rollback.
- **Change B — the default-rung change.** The housetuned E4B
  model's default rung becomes the **F16 rung** (Volmarr's decided
  word, 2026-12-02 ~06:28 EST: "yes F16 can be the default").
  This change was **not** rehearsed in F16-042 (the rehearsal
  deliberately served the resident's current model). It has its
  own steps (§5), its own verification (§6.3), and its own
  rollback (§7.3). If Volmarr's F16-045 word covers only one
  change, do only that one and record which.

## 1. Pinned facts (re-verify every one in §3 before touching anything)

| Item | Value |
|---|---|
| Resident supervisor pid (at book writing) | 3666125 — will change at the flip; that is expected, see §4 |
| Current engine binary | `~/.local/lib/gufo-resident/gufo-wired-4938016` |
| Current binary sha256 | `66291eb5a6ec5114e3f891d1a85e97f3ee67f6c29fffe1d838f07722e3509549` |
| Crossed binary (rehearsal/soak build) | `~/src/gufo-f16-bench/ext-integ/build-gpu/gufo` |
| Crossed binary sha256 | `c839c400df61b2de72db9957a85d913d6848bfd2dc817bc5fc6f8e44be616a99` |
| Crossed build identity | core `gufo-dev @ e4a8857b` (API 0.3.56) + extension `yrsa/f16-041-integration @ 487b3c98` |
| Resident model (Change A serves this) | `/home/volmarr/models/gufo/gemma-4-26B-A4B-it-heretic.Q8_0.gguf`, sha256 `1f2e89b8382fd2182ef3a7e15a5cf272722f767a8a08a58dd69ae36c52edbf1c` |
| MTP drafter | `/home/volmarr/models/gufo-speed/mtp-gemma-4-26B-A4B-it.gguf` |
| F16 rung file (Change B) | `/mnt/vault/finetune-master/gguf-ladder/gemma4-e4b-heretic-housetuned.F16.gguf`, sha256 `b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3` |
| Fixed prompt set | F16-008 set, sha256 `54b3e11bdc029ca1c07f7e89b1cb3a916f93ad6427466772fb9a08c0f830783d` |
| Rehearsal expected outputs (crossed, MTP on) | prose sha256 `d7fe379207027e43…`, decode 57.04 t/s · code `3390f08517788f77…`, 98.21 t/s · long `b1edd48da11c1bef…`, 99.38 t/s |
| GPU flock | `~/src/.gufo-sr-gpu.lock` — one heavy GPU job at a time |
| Unit + drop-ins | `/etc/systemd/system/gufo-resident.service` + `.d/20-context-trim.conf`, `.d/30-vision.conf`, `.d/40-speculative.conf` |

If the crossed binary's sha256 at flip time differs from the
pinned value above, **STOP**. A different sha means a different
build than the one rehearsed (F16-042) and soaked (F16-044);
that build needs its own rehearsal, not this book.

## 2. Who owns what — the layer table (from the F16-042 rehearsal)

At the flip, each behaviour below stays with its owning layer.
Misattributing a layer is how flips go wrong.

**Engine-child config** (the supervisor launches exactly this;
the flip's Change A alters only the binary path in it):

```
gufo serve llm --host 127.0.0.1 --port 18100
  --model <resident GGUF> --served-model-name <base filename>
  --cache-ram-bytes off --speculative mtp --mtp-model <drafter>
  env GUFO_KV_CACHE_TYPE=f16
```

- `--cache-ram-bytes off`, `--speculative mtp` + the resident
  drafter, `GUFO_KV_CACHE_TYPE=f16`: engine config, set by the
  supervisor from its environment (drop-in 40 + supervisor code).
- **No draft limit is passed, ever.** The supervisor passes none;
  on the crossed build `-d` is deprecated/ignored and each model
  sets its own draft length. Do not "helpfully" add one.
- **No serve-side temperature or seed.** The supervisor passes
  none. Greedy / seed 42 are request-side settings, set by the
  verification client (§6), exactly as a resident client would.
- No explicit context length: the model's native context stands.

**Supervisor behaviours** (live in `gufo_supervisor.py` and its
environment; the flip does not touch the supervisor, so these
carry across unchanged — verify they are still in force, do not
re-implement them in the engine):

- Context trim `GUFO_CONTEXT_TRIM=oldest` (drop-in 20).
- Idle unload 1200 s (`GUFO_IDLE_UNLOAD`), keep-alive ceiling
  1800 s (`GUFO_KEEP_ALIVE`).
- System prompt from `GUFO_SYSTEM_PROMPT_FILE`
  (`/home/volmarr/.config/gufo/system-prompt.txt`).
- Public port 11435, child port 18100, models dir
  `/home/volmarr/models/gufo`, memory strain floor
  `GUFO_MEM_MIN_AVAILABLE_MB` (default 12288 MB).

** systemd/drop-in layer:** `GUFO_BIN` is currently set by
drop-in 40 (`gufo-wired-4938016`), which superseded drop-in 30's
value — the house-proven precedence pattern Change A reuses (§4).

**Known gap, stated so nobody "fixes" it mid-flip:**
GAP-F16-040-1 — core API 0.3.56 removed serve-side prompt-lookup
speculation (`TextSpeculativeBackend::kLookup`). The crossed
build rejects `--speculative lookup` at startup. **The resident
runs MTP, not lookup, so this is not a flip blocker.** The small
`lookup_n` counters inside MTP cycles (7/15 in the rehearsal) are
the in-MTP-cycle lookup, a different thing, audited present in
F16-036. Restoration is a Gufo core change, outside this flip.
If anyone proposes fixing it during F16-045: stop them; the flip
proceeds as written or not at all.

## 3. Pre-checks — all must pass, in order, before any change

Run on purpleraider. Record every output in the F16-045 record
file as you go. Any FAIL = do not proceed; record and report.

1. **The word.** Volmarr's explicit F16-045 word is on record for
   this execution, naming which of Change A / Change B it covers.
   No word, no flip — this book never self-authorizes.
2. **Soak gate.** F16-044 (crossed-build soak, side instance) is
   banked with verdict **STABLE** for the pinned crossed sha256.
   If F16-044 is not banked, or banked for a different sha, STOP.
3. **Machine calm.** `uptime` shows the machine up ≥ 1 hour (no
   massive work on a just-booted machine) and Volmarr is not
   actively using purpleraider for something the flip would
   disrupt. If he is, wait.
4. **Resident alive, untouched so far.**
   `ps -p 3666125 -o pid,etime,cmd` (or the supervisor pid
   recorded most recently in CAMPAIGN_STATE.md) shows
   `gufo_supervisor.py` alive. Record the pid. If the resident
   is down or the pid is a different process, STOP and report —
   that is a campaign-external event, not a flip step.
5. **MemAvailable floor.** `grep MemAvailable /proc/meminfo`
   must read **≥ 60,000,000 kB (~57 GiB)**. Reference points:
   rehearsal start was 121,100,528 kB; the resident model's peak
   footprint is ~29 GiB (F16-002). Below the floor: wait for
   whatever holds memory to finish; do not evict anything.
6. **GPU flock free.** `fuser ~/src/.gufo-sr-gpu.lock` returns
   nothing (no holder). If a campaign bench or Yrsa's Skein rig
   (transient Ollama :11437 — never touch it) holds the GPU,
   wait. The flip's verification battery (§6) runs under the
   flock, one heavy job at a time.
7. **Hashes.** `sha256sum` re-verified, byte-for-byte against §1:
   current binary `66291eb5…`, crossed binary `c839c400…`,
   resident model `1f2e89b8…`, and (only if Change B is in scope)
   the F16 rung `b1945ca2…`. Any mismatch = STOP.
8. **Config read-back.** `cat` the unit and drop-ins 20/30/40.
   Expected: drop-in 40 sets `GUFO_BIN=…/gufo-wired-4938016`,
   `GUFO_SPECULATIVE=mtp`, `GUFO_MTP_MODEL=…/mtp-gemma-4-26B-A4B-it.gguf`;
   drop-in 20 sets `GUFO_CONTEXT_TRIM=oldest`; the base unit sets
   `GUFO_DEFAULT_MODEL=gemma-4-26B-A4B-it-heretic.Q8_0.gguf`,
   ports 11435/18100, idle 1200, keep-alive 1800. Any drift from
   this = STOP and reconcile against CAMPAIGN_STATE.md first —
   the rehearsal replicated this config, not some other one.
9. **Disk room for the backup.** The current binary is
   287,379,864 B; the backup in step 10 needs < 1 GiB.
   `df -h ~` must show ≥ 5 GiB free on the home filesystem.

10. **BACKUP — the live build + config, hash-verified.**
    Create a timestamped backup directory and copy (never move)
    everything the rollback needs:

    ```
    TS=$(date +%Y%m%d-%H%M%S)
    BK=~/.local/lib/gufo-resident/backup-f16-045-$TS
    mkdir -p "$BK/config"
    cp -a ~/.local/lib/gufo-resident/gufo-wired-4938016 "$BK/"
    cp -a ~/.local/lib/gufo-resident/gufo_supervisor.py "$BK/"
    cp -a /etc/systemd/system/gufo-resident.service "$BK/config/"
    cp -a /etc/systemd/system/gufo-resident.service.d/*.conf "$BK/config/"
    cp -a /home/volmarr/.config/gufo/system-prompt.txt "$BK/config/" 2>/dev/null || true
    (cd "$BK" && sha256sum gufo-wired-4938016 gufo_supervisor.py config/* > SHA256SUMS)
    (cd "$BK" && sha256sum -c SHA256SUMS)   # every line must say OK
    ```

    The backup binary's sha256 in the manifest must read
    `66291eb5…`. Record `$BK` in the F16-045 record. The backup
    is retained after the flip (§8); it is deleted only on
    Volmarr's word.

## 4. Change A — the binary flip

Precondition: §3 all-pass, and Volmarr's word covers Change A.

1. **Install the crossed binary alongside the current one**
   (the current binary is never overwritten — rollback §7.1
   points back at it):

   ```
   cp -a ~/src/gufo-f16-bench/ext-integ/build-gpu/gufo \
         ~/.local/lib/gufo-resident/gufo-crossed-c839c400
   chmod +x ~/.local/lib/gufo-resident/gufo-crossed-c839c400
   sha256sum ~/.local/lib/gufo-resident/gufo-crossed-c839c400
   # must read c839c400df61b2de72db9957a85d913d6848bfd2dc817bc5fc6f8e44be616a99
   ```

2. **Point the supervisor at it with a new drop-in** (the same
   precedence pattern by which drop-in 40 superseded drop-in 30;
   drop-ins 20/30/40 are not edited):

   ```
   # /etc/systemd/system/gufo-resident.service.d/50-f16-crossed.conf
   [Service]
   Environment=GUFO_BIN=/home/volmarr/.local/lib/gufo-resident/gufo-crossed-c839c400
   ```

   Then `sudo systemctl daemon-reload` and confirm the effective
   value before restarting:
   `systemctl show gufo-resident.service -p Environment` must
   resolve `GUFO_BIN` to the crossed path, with
   `GUFO_SPECULATIVE=mtp` and `GUFO_MTP_MODEL` unchanged from
   drop-in 40. If it does not, STOP before the restart.

3. **Restart the resident** (this is the flip moment; the old
   supervisor pid ends and a new one starts — expected, record
   both):

   ```
   sudo systemctl restart gufo-resident.service
   systemctl show gufo-resident.service -p MainPID   # record the NEW pid
   ```

4. **First breath.** The supervisor is lazy-loading: it answers
   `/api/version` without loading the model. Check
   `curl -s http://127.0.0.1:11435/api/version` — it must return
   200 and its version string must be the crossed build's
   (`<crossed binary> --version` output, probed by the supervisor
   from `GUFO_BIN`). A version string naming the old build =
   the drop-in did not take = rollback trigger T1 (§7).
5. Proceed immediately to the verification battery (§6.1–6.2).
   The rollback window (§8) is open from this moment.

## 5. Change B — the default-rung change to F16 (separate step)

Precondition: §3 all-pass, and Volmarr's word covers Change B.
Change B may be executed with Change A, after it, or not at all;
it is recorded as its own line in the F16-045 record either way.

**What it actually does — read this before doing it.** The
resident's default model today is a *different model* (Gemma 4
26B-A4B Q8_0). The F16 rung is the housetuned **E4B** model's
full-precision rung. So for the resident, "default rung = F16"
concretely means: the E4B F16 file becomes the supervisor's
default model. That is a served-model change, not a mere
quantization tweak, and F16-042 did **not** rehearse it — the
rehearsal served the 26B-A4B control precisely because it was a
redeploy rehearsal. Execute Change B only with that understanding
on record, and give it the full §6.3 verification.

Mechanism (the supervisor resolves the default only inside
`GUFO_MODELS_DIR`, and refuses paths outside it):

1. **Reference the rung into the models dir — never move or copy
   over the original** (the vault file stays where it is):

   ```
   ln -s /mnt/vault/finetune-master/gguf-ladder/gemma4-e4b-heretic-housetuned.F16.gguf \
         /home/volmarr/models/gufo/gemma4-e4b-heretic-housetuned.F16.gguf
   sha256sum /home/volmarr/models/gufo/gemma4-e4b-heretic-housetuned.F16.gguf
   # must read b1945ca2bf4b1855059ddf761e435379b165463edc0028d529674132e18bf8f3 (through the link)
   ```

2. **Set the default in a drop-in** (base unit not edited):

   ```
   # /etc/systemd/system/gufo-resident.service.d/60-default-rung-f16.conf
   [Service]
   Environment=GUFO_DEFAULT_MODEL=gemma4-e4b-heretic-housetuned.F16.gguf
   ```

   `sudo systemctl daemon-reload`; confirm via
   `systemctl show gufo-resident.service -p Environment`.

3. **Restart** as in §4 step 3 (record the new supervisor pid),
   then run §6.3. Note: the E4B model carries no MTP drafter of
   its own in the resident config — drop-in 40's drafter belongs
   to the 26B-A4B model. If the E4B load or its MTP pairing
   errors by name in the child log (`/tmp/gufo-resident-child.log`),
   that is rollback trigger T7 (§7): roll back **Change B only**
   (§7.3) and report; do not improvise a drafter pairing mid-flip.

## 6. Post-flip verification battery

Run under the GPU flock (`exec 9>~/src/.gufo-sr-gpu.lock; flock 9`,
as the rehearsal scripts do), one warm-up request discarded
before measuring, greedy + seed 42 set **request-side**. All
requests go to the resident's public face (supervisor :11435)
unless a step names the engine child (:18100) directly — the
resident-config way, as rehearsed.

### 6.1 Liveness + version (Change A and B)

- `curl -s http://127.0.0.1:11435/api/version` → 200; version
  string = crossed build (Change A) — see §4 step 4.
- `curl -s http://127.0.0.1:11435/api/tags` → 200; the resident
  model is listed (and, after Change B, the E4B F16 rung is
  listed and is the default).
- Supervisor log shows no `model load FAILED` for the first
  load; child log `/tmp/gufo-resident-child.log` shows the
  engine child up on :18100 with the §2 command line (check it
  reads `--cache-ram-bytes off --speculative mtp`, KV f16 env,
  **no draft limit**).

### 6.2 Fixed prompt set + vision door (Change A)

Serve the F16-008 fixed set (sha `54b3e11b…`) against the
resident model, exactly as the rehearsal client did
(`~/src/gufo-f16-bench/ext-rehearsal/client.py` is the reference
implementation), and compare to the rehearsal's crossed outputs:

| Row | Expected content sha256 | Expected decode (rehearsal) | Pass band |
|---|---|---|---|
| prose | `d7fe379207027e43…` | 57.04 t/s | bytes identical; ≥ 51 t/s |
| code | `3390f08517788f77…` | 98.21 t/s | bytes identical; ≥ 88 t/s |
| long | `b1edd48da11c1bef…` | 99.38 t/s | bytes identical; ≥ 89 t/s |

- **Bytes are the gate, speed is the band.** Any content-sha
  mismatch = rollback trigger T3. Speed below band on any row
  (after the discarded warm-up) = trigger T4. Judge speed
  against the **MTP-leg** numbers above — the F16-008 harness's
  ~41 t/s rows are speculation-off numbers and are *not* a
  parity signal for the resident (rehearsal finding).
- **MTP really engaged:** each row's usage block must show
  `draft_tokens > 0` and `draft_tokens_accepted > 0`
  (rehearsal: prose 241/126, code 275/207, long 58/38).
  Zero accepted drafts = trigger T5.
- **Vision door, the resident-config way:** POST the F16-040
  red 16×16 PNG request (`image_url` data-URI part) to
  `/v1/chat/completions` on the engine child :18100, under the
  resident's exact config as launched. Expected: **ACCEPTED,
  answer "Red"** (rehearsal: `OK: Red`, byte-identical on both
  builds). Do **not** judge the vision door from any other serve
  invocation: F16-040's 400 "model does not support image input"
  responses were an artefact of that slice's invocation, proven
  in F16-042 — a 400 produced the resident-config way is a real
  failure (trigger T6); a 400 produced any other way proves
  nothing and must be re-run this way before anyone concludes
  anything.
- **Memory:** after the battery, `grep MemAvailable /proc/meminfo`.
  Do not expect an instant return to the pre-flip value — the
  rehearsal's own manifest ended at 90,437,600 kB against a
  121,100,528 kB start, with all rehearsal serves stopped
  (stand-down release lags). The pass condition is: MemAvailable
  stays above the supervisor's strain floor (12288 MB) at all
  times, the resident stays responsive, and the value trends
  back up over the following minutes rather than continuing to
  fall. A continuing fall = trigger T8.

### 6.3 Default-rung verification (Change B only)

- First default request (no model named) loads the E4B F16 rung:
  `/api/ps` / supervisor log names
  `gemma4-e4b-heretic-housetuned.F16`; footprint ≈ 15.94 GiB
  class (F16-028), not the 26B's ~29 GiB.
- A greedy, seed-42 generation is coherent and ends cleanly
  (the rung's F16-027 first-light behaviour: coherent prose/code,
  EOS-terminated; the F16-011 probe verdict for this rung is
  CLEAN).
- The 26B-A4B model remains listed in `/api/tags` and loadable
  by name — Change B changes the *default*, it removes nothing.
- Any failure here rolls back Change B only (§7.3); Change A
  stands or falls on §6.1–6.2 alone.

## 7. Rollback

Rollback was **proven by doing it** in F16-042 Leg 3: the current
binary took the same port, the same config, and the same prompt
set and served byte-identical output. Rollback here is therefore
a re-run of a proven procedure, not a hope.

### 7.1 Rollback triggers — named and measurable

Any ONE of these fires rollback of the implicated change.
Do not wait for a second opinion inside the window; fire first,
report immediately after.

| # | Trigger (measurable) | Implicates |
|---|---|---|
| T1 | `/api/version` after restart names the old build, or returns non-200 for > 3 min after restart | A (drop-in did not take) |
| T2 | Supervisor logs `model load FAILED`, or the engine child exits during load, twice in a row | A (or B if the failing model is the E4B rung → T7) |
| T3 | Any fixed-set row's content sha256 differs from §6.2's expected values | A |
| T4 | Any fixed-set row's decode speed below its §6.2 pass band after warm-up | A |
| T5 | Any fixed-set row with `draft_tokens_accepted == 0` (MTP silently not engaging) | A |
| T6 | Vision request, run the resident-config way (§6.2), returns 400 or an answer other than "Red" | A |
| T7 | After Change B: the E4B rung fails to load by name in the child log, the default request does not resolve to the E4B F16 rung, or §6.3 coherence fails | B only |
| T8 | MemAvailable falls below 12,288 MB (the supervisor strain floor) at any point, or falls continuously for 10 min after the battery | A (B too, if it was executed) |
| T9 | The resident restarts uncommanded (supervisor pid changes without an operator restart) at any point in the window | A (B too, if it was executed) |

### 7.2 Roll back Change A (the binary flip)

1. Remove the flip drop-in: `rm /etc/systemd/system/gufo-resident.service.d/50-f16-crossed.conf`
2. `sudo systemctl daemon-reload`; confirm
   `systemctl show gufo-resident.service -p Environment` resolves
   `GUFO_BIN` back to `…/gufo-wired-4938016` (drop-in 40).
3. `sudo systemctl restart gufo-resident.service`; record the
   new supervisor pid.
4. Verify the rollback the rehearsal way: `/api/version` names
   the old build; re-run the §6.2 fixed set — all three rows
   must be **byte-identical to the same expected shas** (the old
   build produced those same bytes in rehearsal Leg 3, decode
   56.98 / 97.78 / 98.44 t/s) and the vision request must again
   answer "Red". If the rolled-back resident does not reproduce
   the rehearsal Leg-3 result, escalate to Volmarr immediately —
   the machine state, not the binary, is now the suspect, and
   the §3 backup (`$BK`, hash manifest included) is the restore
   source for supervisor + config.
5. Leave `gufo-crossed-c839c400` on disk. Deleting binaries is
   not part of rollback.

### 7.3 Roll back Change B (the default rung) — independent of A

1. Remove the rung drop-in: `rm /etc/systemd/system/gufo-resident.service.d/60-default-rung-f16.conf`
2. `sudo systemctl daemon-reload`; `sudo systemctl restart gufo-resident.service`; record the new pid.
3. Verify: a default (unnamed-model) request resolves to
   `gemma-4-26B-A4B-it-heretic.Q8_0` again; `/api/tags` unchanged.
4. The models-dir symlink may stay (it only makes the rung
   listable by name) or be removed; record which. The vault
   original is never touched either way.

## 8. The rollback window and close-out

- **Window:** from the §4 restart until **72 hours** after the
  flip **or** Volmarr explicitly closes the window, whichever
  comes **later**. Inside the window: the §3 backup, the old
  binary, and drop-ins 20/30/40 stay exactly as backed up; no
  other resident config change is made; any T1–T9 event fires
  §7 without discussion.
- **Monitoring inside the window:** the keeper's normal ticks
  note the resident's (new) supervisor pid and MemAvailable;
  a pid change not caused by an operator is T9.
- **Close-out (after the window):** the F16-045 record states
  the final supervisor pid, which changes (A/B) are in force,
  the battery's measured numbers against §6.2, and the backup
  path `$BK`. The backup is retained until Volmarr orders its
  removal. CAMPAIGN_STATE.md is updated the same session
  (F16-045 banked; the resident's new pid becomes the recorded
  resident pid from then on).
- **Standing prohibitions, whole procedure:** no Docker; no
  hardcoded IPs (all addresses above are the machine's own
  loopback config, read from the unit on disk); no new permanent
  services (this book changes one drop-in of an existing,
  already-approved service and creates nothing); the transient
  Ollama on :11437 is never touched; README.md files are never
  overwritten by anything in this book.

*Book written by the F16-043 slice, 2026-12-02. Sources:
F16-042_RECORD.md (rehearsal), F16-041_RECORD.md (crossed build),
PARITY.md / F16-040_RECORD.md (GAP-F16-040-1, vision history),
CAMPAIGN_STATE.md (Volmarr's default-rung word), and the live
unit/drop-in/supervisor files read on purpleraider at writing
time. The resident was not touched by the writing of this book.*
