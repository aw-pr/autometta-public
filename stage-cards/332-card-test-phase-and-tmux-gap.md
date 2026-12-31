# Stage card 332: Card-test names the failing replay phase and accepts an exact tmux socket refusal

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/332-card-test-phase-and-tmux-gap
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261216-145f
- **Also closes:** P-20261218-b212
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** scripts/card-test.sh, scripts/card-test-phase-and-tmux-gap-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 implements a bounded change to one Python-in-bash script. Opus 5.5 verifies the evidence grammar and the diff from the other family and can run the real Codex sandbox launcher from its host seat. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 18 December 2026, pool-a.review, read-only without execution. Resolved the conflict between criterion 4 and the tmux GAP by naming the two refusal forms as its only exception.

## Surfacing concern

Two receipts show card-test failing in a way the operator cannot act on.

1. At two explainer-batch admissions (stages 74 and 78, 16 December) `sandbox-check-3` recorded only `FAIL [Errno 1] Operation not permitted`. The same revision passed on retry. At the base, `replay` in `scripts/card-test.sh` ends with `except (ReplayError, OSError) as exc: record("FAIL", check, str(exc))`, so nothing says whether the error came from the clone, dependency preparation, the `bash -n` pre-check, the launch, the wait or the teardown, or which program was involved. Both cards declare `Worktree dependencies: local-copy`, and a sandbox launch refusal would have been a WARN that stopped the later sandbox rows, which did run. The error therefore came from a host-side step around that row, most likely dependency preparation or teardown, but the receipt cannot say which.
2. A green Check that starts a private tmux server passes on the host and exits 1 in the Codex sandbox at `tmux new-session`. `matches_gap` accepts `no tmux socket in the Codex sandbox` only for the probe command `test -z "$SEAT"`, so cat-herdr cards 79 and 80 had to move their tmux regressions out of Checks into criterion prose. Stage 318 tightened what counts as a gap after a wrong assertion passed as GAP under an unrelated limitation. This card keeps that rule: only the exact socket refusal earns GAP.

The refusal text comes from real card-test replays, not from memory. On 18 December 2026 (codex-cli 0.179.0, tmux 3.8, macOS 27.4) a scratch subscriber card with three green tmux Checks ran under `scripts/card-test.sh` at the base. All passed on the host. In the sandbox the private-socket Check left exactly `error creating /tmp/ac-7r6qpxye/s (Operation not permitted)` after the launch marker, and a `-L` named-socket Check left exactly `error connecting to /private/tmp/tmux-501/cardtest (Operation not permitted)`. Cat-herdr's own `contracts/70-save-tmux-layout.py` printed the `error creating ... (Operation not permitted)` line followed by a Python traceback, about 1600 bytes in all, beyond the 1000-byte evidence boundary. The stored cat-herdr receipts for 79 and 80 hold no sandbox witness, because those cards had already moved the tmux Checks out. One card covers both changes: they share the replay failure path in one function and one receipt row, and each has its own criterion. The operator confirmed on 18 December 2026 that both refusal forms count ("accept both tmux forms").

## Objective

Every replay failure row in a card-test receipt names the phase and the program that failed and keeps the original error text. A declared tmux socket gap earns GAP only on the exact refusal witness. Any sandbox row whose red is that refusal says so, and a red with any other witness stays FAIL.

## Inputs (read these in your own context)

- `scripts/card-test.sh` (`run`, `checkout`, `short_tmpdir`, `prepare_dependencies`, `matches_gap`, `replay`)
- `scripts/card-test-phase-and-tmux-gap-contract-smoke.sh`
- `scripts/declared-seat-gaps-contract-smoke.sh` (the subscriber fixture the smoke reuses)
- `scripts/card-test-gap-proof-contract-smoke.sh`
- `stage-cards/318-card-test-gap-proof.md` (the evidence grammar this card extends)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/card-test.sh`: name the phase and executable on every replay failure row, per the phase table below.
2. `scripts/card-test.sh`: accept the declared tmux cause on the exact refusal witness and add the socket note, per the tmux table below.

`scripts/card-test-phase-and-tmux-gap-contract-smoke.sh` is the frozen contract test. It is in Path claims only so that it lands with the card. Do not edit it.

## Constraints

### Phase names

A FAIL row recorded by `replay` (rows `frozen-test`, `check-N` and `sandbox-check-N`) from an error raised while card-test was preparing, running or cleaning up a process or temporary directory for that row has the reason

    <phase> phase, executable <executable>: <original reason>

The original reason is the text the base records for the same error, unchanged. The row stays FAIL and the receipt exit stays non-zero.

| Phase | What it covers | Executable |
|---|---|---|
| clone | creating the short temporary directory and the disposable checkout directories, and the git clone, checkout and remote removal | `card-test` for directory work, `git` for a git command |
| dependencies | reading the dependency mode and copying dependencies for the row, including starting, waiting for and killing those helper processes | `bash` |
| syntax check | the `bash -n` pre-check of a Check or of a frozen `.sh` test, including the invalid-syntax report | `bash` |
| launch | starting the row's own process | the first argument card-test passes when starting it: `bash` for a host Check, the frozen test's runner, or the configured Codex launcher exactly as configured |
| wait | the row's own process timing out, or ending with exit 126, exit 127 not proved to be an absent executable, or a signal | as for launch |
| teardown | killing the row's process group after it ends, and removing the row's temporary directories. The sandbox exception below wins over this row. | as for launch for the process group, `card-test` for directories |

These stay exactly as on the base:

- Validation failures that start no process: `invalid frozen test path: PATH` and `invalid frozen Python test: ...`.
- Every WARN row, including the implicit dependency WARN and the `WARN sandbox` row. As on the base, a `FileNotFoundError` or `PermissionError` raised anywhere in the sandbox launcher's run, including its process-group kill, still records `WARN sandbox` and stops the remaining sandbox rows; it is never turned into a phase FAIL.
- PASS, GAP and colour-mismatch rows. A mismatch is not a replay error and carries no phase.
- The `lint`, `contract-gate` and `inputs` rows need not change. If they do, they use the same grammar.

### Tmux socket gap

Stage 318's grammar is unchanged except for this addition. Eligibility is still a declared green Check, host PASS, sandbox command started and exit 1. The evidence boundary is still the complete combined output within the 1000-byte tail, with only the launcher's own first marker line removed.

| Element | Required match |
|---|---|
| Cause | The row's declared cause is exactly `no tmux socket in the Codex sandbox`, compared literally. Any other text, including a longer cause that contains it, is not this cause. |
| Witness | After marker removal, exactly one line, optionally ending in one newline: `error creating P (Operation not permitted)` or `error connecting to P (Operation not permitted)`. P starts with `/` and holds no NUL, CR or LF. Nothing before or after the line. |
| Legacy probe | `test -z "$SEAT"` with no output keeps its stage 248 and 318 behaviour. |
| Other causes | ps and Ollama causes are unchanged. A tmux witness never satisfies them, and a ps or Ollama witness never satisfies the tmux cause. |
| Socket note | A `sandbox-check-N` row whose colour mismatched, which exited 1 and whose complete witness is the exact refusal line carries ` (sandbox red is the tmux socket refusal, not the assertion)` in its reason, whether it is GAP or FAIL, whatever its declaration and host result. No other row carries the note. |

Do not widen the evidence boundary, search inside unrelated output or accept a traceback after the refusal line. Never run a cause as a pattern, add probes, rerun a command or widen sandbox access. Use only standard library Python, as the base does. Only the two Path claims may change.

## Checks

- red: bash scripts/card-test-phase-and-tmux-gap-contract-smoke.sh
- green: bash scripts/card-test-gap-proof-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/card-test-unavailable-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-test-dependency-baselines-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh

## Acceptance criteria

The verifier checks each criterion except those declared in `Operator criteria`. Failure of any criterion assigned to the verifier is a failure of the stage.

1. Both seats run Check 1 and observe exit 0 and `PASS: 332-card-test-phase-and-tmux-gap` on the candidate (red on the base). Its four cases are the whole of this criterion. `tmux`: 26 Checks under stage 248's offline seat launcher; the two refusal forms earn GAP with cause, witness and note; the legacy probe and a ps gap stay GAP; a passing Check stays PASS; an added assertion line, `Permission denied`, `No such file or directory`, `no server running`, a bare `Operation not permitted`, a ps witness, a relative path, a trailing or leading space, a repeated line, a lookalike marker, output past 1000 bytes, exit 2 and a host failure all stay FAIL; an undeclared row and rows declaring a ps cause, an Ollama cause, a longer cause, `tmux socket` or `.*` stay FAIL but carry the note because their witness is the refusal. `phases`: syntax check (`bash`), wait on a timeout and on exit 126 (`bash` on the host, the configured launcher in the sandbox) and teardown of a temporary directory that cannot be removed (`card-test`), each keeping its original text, plus a PASS row and a plain mismatch that are unchanged. `clone`: a git that refuses the row's clone gives `clone phase, executable git`. `dependencies`: a missing `local-copy` source gives `dependencies phase, executable bash`.
2. Both seats run Checks 2 to 7 and observe exit 0 on each (all exit 0 on the base). These hold stage 318's grammar, stage 248's declarations, stage 287's absent executable rule, stage 226's exact `invalid frozen test path` reason and timeout row, stage 243's dependency rows and stage 222's receipt format.
3. The verifier, on its host seat with the real Codex launcher, builds a disposable Git subscriber whose card has a Codex worker, no frozen test, and these two green Checks with `- **Seat gap:** check 1: no tmux socket in the Codex sandbox` and no declaration for check 2:
   - `tmux -S "$TMPDIR/s" -f /dev/null new-session -d -s probe && tmux -S "$TMPDIR/s" kill-server`
   - the same command
   
   It runs `scripts/card-test.sh SUBSCRIBER CARD` from the candidate and records the codex-cli, tmux and macOS versions. Expect `check-1` and `check-2` PASS, `sandbox-check-1` GAP and `sandbox-check-2` FAIL, both carrying `error creating` and the socket note. If the sandbox now prints a different refusal, record the exact bytes and fail this criterion, so that the operator decides the grammar. If the launcher cannot start, that is an environment gap and does not earn PASS.
4. The verifier runs `git diff <dispatch-base-sha> -- scripts/card-test.sh` with the recorded SHA and `nl -ba scripts/card-test.sh`. It cites the lines that tag each phase in the table, including launch, which no frozen case triggers. It confirms that a `FileNotFoundError` or `PermissionError` anywhere in the sandbox launcher's run, its process-group kill included, still becomes `WARN sandbox`, that the tmux branch compares the cause literally and fullmatches one line, and that the 1000-byte boundary and marker removal are untouched. It rejects any change that turns a FAIL into PASS or WARN, any change that turns a FAIL into GAP other than the two exact tmux refusal forms under the declared cause that criterion 1 freezes, any widened evidence boundary, and any change outside the two Path claims. Anything else the verifier finds goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/card-test-phase-and-tmux-gap-contract-smoke.sh`
- **Assertions digest:** `sha256:67a12b1070005f3b4a043c0e661285b0530b5cb476bf5002ea920e7253a71a44`
- **Oracle proof:** At `69c2a725` the smoke exits 1 at `FAIL: 332-card-test-phase-and-tmux-gap: tmux: sandbox check 1: wanted GAP, got ... FAIL ... error creating /tmp/ac-7r6qpxye/s (Operation not permitted)`. Run alone, the other cases fail at their first phase assertion on the base: `phases` at check-1 (`invalid shell command` with no phase), `clone` at check-1 (`fatal: could not create work tree dir: Operation not permitted` with no phase), `dependencies` at check-1 (`Restore a readable node_modules directory ...` with no phase). Each red reaches the measured path: the base receipt rows carry the original error text the case then requires behind the phase prefix.
- **Residual risk:** The frozen cases print the refusal lines through stage 248's offline launcher, so criterion 3 is the only live sandbox evidence. The launch phase and a process-group kill error have no deterministic offline trigger and are judged by criterion 4. The clone case fails the third and later clones, so it depends on the lint and contract-gate rows cloning first, as at the base. A scratch stand-in (not committed) passed every case on the host and under `codex sandbox -P :workspace`, where the base gave the same reds, and 21 mutants of it were each caught. Under the real launcher the stand-in turned the scratch tmux Checks into GAP with the note and left the cat-herdr contract Check FAIL.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check against mutants of a scratch stand-in, regression rehearsal of the eight frozen card-test smokes against that stand-in, strict lint and card-test ran. Cross-family cold read by the parent.

## Out of scope

Any card-time check in `skills/` or `templates/`. Accepting the cat-herdr Python contracts' refusal line followed by a traceback, or any output past the 1000-byte boundary. Accepting `error connecting to P (No such file or directory)` after a cleanup command. Retrying or suppressing the explainer-batch `[Errno 1]` error, and changing which errors are WARN. Changes to `card-lint.sh`, the receipt shape or admission.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit and the last output line. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, skipped criteria, an altered frozen block or changes outside Path claims fail acceptance. Record unrelated findings in `additional_findings`.

## Family-specific notes

The Codex worker runs the Checks under workspace-write. They use stage 248's offline seat launcher, disposable homes and `/tmp` replay directories, and need no network or real tmux. Only the Claude verifier runs the real Codex launcher, for criterion 3.

## Amendment, 31 December 2026

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. A green that does not pass there runs in the sandbox, on the host and in the sandbox again. In `scripts/card-test-phase-and-tmux-gap-contract-smoke.sh` these expectations move:

- `phases`, check 5 (`true`): the same PASS row on both seats; now that exact row on the sandbox and no `check-5` row.

The assertions digest moves from `sha256:2484e1184664bcd0844ea17a2fdd199fbc1c5b8b974e41daaa6545fbf4b08662` to `sha256:67a12b1070005f3b4a043c0e661285b0530b5cb476bf5002ea920e7253a71a44`.
