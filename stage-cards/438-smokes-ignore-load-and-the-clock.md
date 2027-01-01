# Stage card 438: A busy host and the time of day do not decide three smokes

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/438-smokes-ignore-load-and-the-clock
- **Source:** Weekly backlog, 23 December 2026. Approved in the operator's words of 23 December 2026, as relayed by the orchestrator: "yes to the ten frozen blocks and 391 and approced all you list".
- **Proposal:** P-20261223-5577, P-20261223-1526
- **Capabilities:** testing
- **Path claims:** scripts/limit-refusal-keeps-work-smoke.sh, scripts/mcp-isolation-smoke.sh, scripts/claude-chrome-smoke.sh, scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh, stage-cards/168-a-limit-refusal-keeps-the-work.md
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for given text in three smokes. Opus 5.6 independently checks that no assertion was weakened.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `355a35c6`. Findings folded in at the commit titled `card(438): fold in the cold read`: Check 1 names its case, criterion 5 says what to do when card 292's test stops early, the note on card 168 corrects its older statement about the clock, and the faults left in three other smokes are stated as uncarded.

## Surfacing concern

**The clock (P-20261223-5577).** `scripts/limit-refusal-keeps-work-smoke.sh` writes a Codex refusal that says `try again at 3:49 PM`. The tick reads a reset up to 15 minutes old as already open. From 15:49 to 16:04 local time the smoke therefore fails on any revision with `(4) an instant codex refusal did not pause dispatch`.

**The host (P-20261223-1526).** `scripts/smoke-isolation-contract-smoke.sh`, card 292's test, failed two of four runs in its `mcp-isolation` case with `worker dispatch carries --strict-mcp-config (no)`. It shares no file or home with a live dispatch. What it shares is a busy processor. `scripts/mcp-isolation-smoke.sh` runs `printf '%s\n' "$argv" | grep -qxF` under `pipefail`, where `$argv` holds the whole 18 KB prompt. `grep -q` stops at its match. If `printf` is still writing, it dies of SIGPIPE, the pipeline returns 141 and the smoke reads a match as a miss. With eight copies running at a load of about 74, that one line missed 867 of 12,000 times, and the last miss in every copy returned 141. With one copy at about the same load it missed none of 300.

A second fault in the same helper gives the same message. The stub writes its capture one argument at a time and the reader takes the file as soon as it is not empty. A slow stub reproduces it. No failed run left enough to say which of the two it was, so both go.

`scripts/claude-chrome-smoke.sh`, which card 292's test also runs, has both faults.

## Objective

The three smokes give the same result on a busy host, on an idle one and at any time of day, and still fail when the behaviour they cover is gone.

## Inputs (read these in your own context)

- `scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh` (frozen). Read it first.
- `scripts/mcp-isolation-smoke.sh`: the `op-fetch` stub, `capture_dispatch` and the frozen block of card 120, which does not change.
- `scripts/claude-chrome-smoke.sh`: the same stub, `dispatched`, `has_token` and `has_chrome`.
- `scripts/limit-refusal-keeps-work-smoke.sh`: `refusal_log`.
- `stage-cards/206-stacked-start.md`: its last section shows how an amendment is recorded.

## Deliverables

1. `scripts/mcp-isolation-smoke.sh` and `scripts/claude-chrome-smoke.sh`: in the `op-fetch` stub, the two lines that empty and then append to the capture become:

   ```sh
   # The reader waits for the capture to be non-empty, so it appears whole or not at all.
   for a in "$@"; do printf '%s\n' "$a"; done >"$AUTOMETTA_SMOKE_CAPTURE.part"
   mv "$AUTOMETTA_SMOKE_CAPTURE.part" "$AUTOMETTA_SMOKE_CAPTURE"
   ```

2. `scripts/mcp-isolation-smoke.sh`: `set -euo pipefail` becomes `set -eu`, with a comment that says why. The pipelines are in card 120's frozen block, so they stay. Each one starts with a `printf` of text already captured, and its answer is the exit status or output of the last `grep` or `tail`, so no failure is hidden.
3. `scripts/claude-chrome-smoke.sh`: `dispatched`, `has_token` and `has_chrome` give `grep` its text with `<<<"$1"` in place of the `printf` pipe, with a comment that says why. Patterns and answers stay.
4. `scripts/limit-refusal-keeps-work-smoke.sh`: this card authorises one amendment to card 168's frozen block, in `refusal_log`, exactly as follows. It changes the reset time in the fixture, with its comment, and no assertion. The test keeps its meaning: an instant Codex refusal must still pause dispatch. Old expectation: an instant Codex refusal naming a fixed 3:49 PM pauses dispatch. New expectation: one naming a reset three hours ahead pauses dispatch. Every assertion in the block is carried forward unchanged.
   - The comment lines `# Neither names a reset clock, so every pause is the one-hour fallback and` and `# no assertion depends on the time of day.` become `# The codex line names a reset three hours after the run's own clock. The tick` and `# reads a reset up to 15 minutes old as already open, so a fixed time fails daily.`
   - `local dir="$1" shape="$2" i` becomes `local dir="$1" shape="$2" i reset`.
   - The `printf` of the `ERROR:` line becomes these two lines:

   ```sh
         reset="$(python3 -c 'import datetime as d; print((d.datetime.now() + d.timedelta(hours=3)).strftime("%I:%M %p").lstrip("0"))')"
         printf "ERROR: You've hit your usage limit. Visit the usage settings to purchase more credits or try again at %s.\n" "$reset"
   ```

   Digest before `sha256:cc319b2d9266f7ee641145c543fb126b33b8e1d1eab178ae729899af5d5e66eb`. Digest after `sha256:3e6b5ed16b2490878313f7d91cdcaa45c16be706b3e7038eb042d8483a783dda`.
5. `stage-cards/168-a-limit-refusal-keeps-the-work.md`: the `Assertions digest` line takes the digest after. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line and a note. The note names card 438, P-20261223-5577, the operator's words "approced all you list", the smoke, the fixed 3:49 PM and why it failed, and both digests. It contains the sentences `No assertion changes.` and `This supersedes the statement in the Oracle proof above that the refusal lines carry no reset clock.` It ends the card.

## Constraints

- No assertion, pattern or message in the three smokes changes, and no retry or longer wait is added.
- Card 120's and card 292's frozen blocks do not change. No other script changes.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh pipe
- red: bash scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh slow
- red: bash scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh clock
- red: bash scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh amended
- green: bash scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh bites
- green: bash scripts/limit-refusal-reset-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all six Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **Load does not decide (P-20261223-1526).** Check 1, `pipe`: both dispatch smokes pass when the captured prompt is larger than any pipe, so the writer is always cut off. Check 2, `slow`: both pass when the stub is slow.
2. **The clock does not decide (P-20261223-5577).** Check 3, `clock`: the limit smoke passes at 15:50 local time, and at 23:30, when its reset falls on the next day.
3. **The amendment is recorded.** Check 4, `amended`: card 168's block has the digest after, and its card declares it, ends with a dated note and is otherwise unchanged. The verifier compares the diff of the smoke with Deliverable 4 and runs `bash scripts/check-contract-test-gate.sh --verify-card <card> --base <dispatch-base-sha>` for cards 168 and 120. Each exits 0.
4. **They still bite.** Check 5, `bites`: each smoke fails without the flag, the manifest key or the pause it covers.
5. **They run as they are.** Both seats run `bash scripts/mcp-isolation-smoke.sh`, `bash scripts/claude-chrome-smoke.sh` and `bash scripts/limit-refusal-keeps-work-smoke.sh`, and each exits 0. They are not green Checks because each can fail on the base for the reasons above. The verifier also runs `bash scripts/smoke-isolation-contract-smoke.sh`. It runs four smokes in order and stops at the first failure, so a run that names `effort-flags` or `state-writable` proves nothing about the two changed here. The verifier records such a run in `additional_findings` and runs it again, three runs at most. One run must exit 0. A run that names `mcp-isolation` or `claude-chrome` fails this criterion at once.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh`
- **Assertions digest:** `sha256:4e327f9be1edc12593b4b02112e04a5b40aa235ddfa3122b7df55646dcb47981`
- **Oracle proof:** At `b14ff905` Check 1 exits 1 at `pipe: mcp-isolation-smoke.sh exits 1 with a prompt larger than a pipe: FAIL: worker dispatch carries --strict-mcp-config (no)`, which is the reported failure. `slow` fails with the same message, `clock` at 15:50 with `(4) an instant codex refusal did not pause dispatch`, and `amended` with `limit-refusal-keeps-work-smoke.sh is not amended`. `bites` is a control and passes on the base. All five cases pass on a stand-in, on the host and in the Codex worker sandbox. Twelve altered stand-ins each turned red the case they should: `pipefail` or a `printf` pipe put back, a capture not written whole in either smoke, a reset ten minutes old, a fixed late reset, four hours for three, no note, a note without its correction, an edited history, and two smokes made unable to fail. The logs are author scratch, not committed.
- **Regression list:** Base and stand-in were compared (`reg438.log`, author scratch). `limit-refusal-reset-contract-smoke.sh`, `limit-refusal-keeps-work-smoke.sh`, `mcp-isolation-smoke.sh`, `claude-chrome-smoke.sh` and `smoke-isolation-contract-smoke.sh` exit 0 on both. The last is the only test that runs two of the changed smokes. This card gives no full-suite baseline.
- **Residual risk:** `amended` pins today's digest, so a later authorised amendment of card 168's block turns it red. `effort-flags-smoke.sh`, `state-writable-smoke.sh` and `local-route-smoke.sh` keep the slow-stub fault, and `local-route-smoke.sh` the pipe fault as well. Card 415 claims all three for another purpose and keeps their stubs as they are, so no card repairs these faults yet.
- **Preparation receipt:** Harness card. Seats checked, both faults reproduced, the old digest searched for in the whole tree, base red and stand-in green recorded, mutants run. Usage recorded by the parent.

## Out of scope

- The three smokes card 415 claims. The faults left in them need a later card, once card 415 has landed. Card 415 also gives `scripts/effort-flags-smoke.sh` a private quota snapshot, so its reading of the live Codex quota is settled there and not here.
- The tick's 15-minute grace, and any script these smokes test.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair, for given text in three smokes and one note. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check and for criterion 5. The verifier checks the frozen digest and the diff independently. Missing evidence, a frozen block changed beyond Deliverable 4, or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. Every home, quota snapshot and repo is disposable, and no agent or network is used. Check 3 sets `TZ` to make the time of day.

## Amendment, 1 January 2027

Card 500 amends `scripts/smokes-ignore-load-and-the-clock-contract-smoke.sh`. On 31 December 2026 the operator approved the recommendations with "yes lets do all those" and the frozen test changes with "okay take you recoendation and run yolo".
The amended case now checks the chain of dated digest changes from card 438 to the current block. This lets card 168 change its fixture while preserving the original history check.
Digest before `sha256:84ed3b3766359ec6251c03f3fd8de80ae75e57c3a28abcd2928ec601e9524294`. Digest after `sha256:4e327f9be1edc12593b4b02112e04a5b40aa235ddfa3122b7df55646dcb47981`.
