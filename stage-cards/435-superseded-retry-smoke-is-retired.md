# Stage card 435: Card 163's superseded retry smoke is retired

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/435-superseded-retry-smoke-is-retired
- **Source:** Operator approval, 23 December 2026: "yes to 428 and take your reconmednations". The recommendation put to them was to retire `scripts/retry-after-reap-smoke.sh`, because card 163 was never built, card 408 supersedes it, and the test expects a kill record that card 360 changed.
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 391-fleet-fire-parallel
- **Worker effort:** medium
- **Verifier effort:** medium
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Scope:** scripts/retry-after-reap-smoke.sh, stage-cards/163-a-retry-survives-the-reaper.md, scripts/superseded-retry-smoke-is-retired-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at medium effort for one deletion and one note. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `bf6311c1`. Finding folded in at the commit titled `card(435): fold in the cold read`: card 360 holds spend kills, not every killed dispatch, and the note must say so. The two gaps its twin, card 446, had in its own cold read were closed here before that.

## Surfacing concern

`scripts/retry-after-reap-smoke.sh` is the frozen test of card 163, which was written in October and never built. It has been red in every baseline since, and each batch has had to explain it again. Card 408 delivers the retry it asked for, and lands before this card. The test still fails after that, at `(c) the kill record reason is not token-outlier`, because card 360 landed the kill record in another shape.

## Objective

The superseded test is gone, and card 163 says what replaced it.

## Inputs (read these in your own context)

- `scripts/superseded-retry-smoke-is-retired-contract-smoke.sh` (frozen). Read it first.
- `stage-cards/163-a-retry-survives-the-reaper.md`.
- `stage-cards/223-prep-meter.md`, the last section: the form this repo uses to retire a frozen test.
- `stage-cards/408-automatic-retry-after-reap.md` and `stage-cards/360-killed-and-refused-roles-are-accounted.md`: Objective, Constraints and Out of scope.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. Delete `scripts/retry-after-reap-smoke.sh`.
2. `stage-cards/163-a-retry-survives-the-reaper.md`: after the last line leave one blank line and add one last section, `## Retired contract test, 23 December 2026`. It says:
   - card 163 was never built, and the operator approved the retirement, in the words of the Source line above;
   - which test was deleted, `scripts/retry-after-reap-smoke.sh`, by card 435;
   - what took over, with the full stage id and the test's path for each: card 408 for the retry of a reaped attempt, and card 360 for the kill record and for a heartbeat spend kill (a token outlier, or a Codex run past its weekly run cap) not being retried. Say spend kill: a worker ended for another reason can still be retried;
   - what nothing took over: an escalation that names the kill reason, and a requeue that removes the kill record. Card 360 compares the record's PID, role and time with the dispatch instead, so an old record does no harm;
   - the Test file and digest above describe the test as it was written.

## Constraints

- Nothing above the new section of card 163 changes, its Test file and digest included.
- Dated records that name the test stay as they are: `docs/reviews/`, `HANDOFF.md`, `memory/` and other cards.
- No script, other test or schema changes.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/superseded-retry-smoke-is-retired-contract-smoke.sh
- green: bash scripts/superseded-retry-smoke-is-retired-contract-smoke.sh history
- green: bash scripts/superseded-retry-smoke-is-retired-contract-smoke.sh replaced
- green: bash scripts/check-contract-test-gate.sh --verify-card stage-cards/435-superseded-retry-smoke-is-retired.md

## Acceptance criteria

The worker and the verifier run all four Checks from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The test is gone.** `gone`: the file is deleted, and nothing under `scripts/`, `bin/`, `skills/`, `templates/` or `tests/` names it, except this card's own frozen test, which has to.
2. **The record says what replaced it.** `record`. The verifier reads the note against Deliverable 2 and cards 360 and 408.
3. **History stands.** Check 2: every byte of card 163 above the note is unchanged, but for the one blank line before it.
4. **What took over is there and frozen.** Check 3. Card 408's own test was judged when that card landed.
5. **The gate accepts the deletion.** Check 4 is green, and the verifier also runs it with `--base <dispatch-base-sha>` added, which exits 0.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/superseded-retry-smoke-is-retired-contract-smoke.sh`
- **Assertions digest:** `sha256:d39d33aa9b5fb08c7299ef3829d4c75f60b0ba026d26a1d3cb771983e8e8d0c7`
- **Oracle proof:** Red was proved at `ea21a18e`, where cards 360 and 408 have landed. The test exits 1 there, first at `gone: scripts/retry-after-reap-smoke.sh is still there`. `gone` and `record` are red; the controls `history` and `replaced` pass. All four pass on a disposable stand-in, on the host and in the Codex workspace sandbox (`sb-standin435.log`). Twenty-two altered stand-ins each turned their named case red (`mut435.log`). On the stand-in, with the deletion committed, the gate passes with the dispatch base given, and it still passes for card 408. The logs are author scratch, not committed.
- **Regression list:** No test names the retired smoke, apart from this card's own. This card gives no full-suite baseline.
- **Residual risk:** `replaced` checks that the tests exist and match their cards, not that they pass. Cards 360 and 408 were judged when they landed. The `record` case looks for names and phrases. Whether the note is true is the verifier's reading under criterion 2.
- **Preparation receipt:** Harness card. The two earlier retirements, cards 162 and 255, were read for the form, and the gate was run on a committed deletion. Usage recorded by the parent.

## Out of scope

Building what nothing took over: a kill reason in the escalation, or a requeue that removes the kill record. The status of a stage row: card 163 has none in the batch clone or the main checkout.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1M cache-inclusive tokens per worker/verifier pair, for one deletion and one note. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git, jq and Python 3 on macOS. No network or live credentials.
