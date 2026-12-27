# Stage card 446: Card 183's smoke for a script that never landed is retired

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/446-parked-run-summary-smoke-is-retired
- **Source:** Operator approval, 23 December 2026, as relayed by the orchestrator: "Take your recondations on those two approved." One of the two recommendations put to them was to retire card 183's smoke, `scripts/commit-run-summary-contract-smoke.sh`. The other was for card 436.
- **Capabilities:** testing
- **Path claims:** scripts/commit-run-summary-contract-smoke.sh, stage-cards/183-commit-run-summary.md, scripts/parked-run-summary-smoke-is-retired-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** medium
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for one deletion and one note. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `851e1fe4`. Findings folded in at the commit titled `card(446): fold in the cold read`: criterion 1 exempts this card's own test, `history` compares every byte above the note, and the note cites the last attempt as the Recovery log records it.

## Surfacing concern

`scripts/commit-run-summary-contract-smoke.sh` is the frozen test of card 183, which was to commit each run's summary on the operator's working branch. Card 183 was parked on 22 November after three failed attempts, and its `scripts/commit-run-summary.sh` never landed. The smoke stops on every revision at `FAIL: halted run has no private summary commit`, so each batch has had to explain it again.

The operator approved another design the same day (P-20261122-7d2c). Commit `e723bf87` records the summaries on a Git ref of their own, `refs/autometta/run-history`, and `scripts/run-history-smoke.sh` tests it.

The smoke also holds 14 of the dead assertions counted in P-20261222-782d. It stops before it reaches eleven of them, so card 436 leaves them out. They go with the file.

## Objective

The test of the parked design is gone, and card 183 says what replaced it.

## Inputs (read these in your own context)

- `scripts/parked-run-summary-smoke-is-retired-contract-smoke.sh` (frozen). Read it first.
- `stage-cards/183-commit-run-summary.md`: Acceptance criteria and Recovery log.
- `stage-cards/223-prep-meter.md`, the last section: the form this repo uses to retire a frozen test.
- `docs/setup.md`, "Private run history", and `scripts/run-history-smoke.sh`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. Delete `scripts/commit-run-summary-contract-smoke.sh`.
2. `stage-cards/183-commit-run-summary.md`: after the last line leave one blank line and add one last section, `## Retired contract test, 23 December 2026`. It says:
   - card 183 was parked after three failed attempts and `scripts/commit-run-summary.sh` never landed; the Recovery log records its last attempt as `63643f8b502d178bf421a5822d10620d8255c876`;
   - the operator approved the retirement, in the words of the Source line above;
   - which test was deleted, `scripts/commit-run-summary-contract-smoke.sh`, by card 446, and that 14 of the dead assertions in P-20261222-782d went with it;
   - what took over: the opt-in history on `refs/autometta/run-history` (P-20261122-7d2c, commit `e723bf87`), tested by `scripts/run-history-smoke.sh`, with the report still made by `182-portable-run-summary`;
   - what nothing took over: the refusals for a protected or publish branch, for an uncovered private path and for an operator's file at the output path. The history writes to no branch and no checkout file, so it has none of these to refuse;
   - the Test file and digest above describe the test as it was written.

## Constraints

- Nothing above the new section of card 183 changes, its Test file and digest included. The card stays parked, and no stage row is edited.
- Dated records that name the test stay as they are: `docs/reviews/`, `HANDOFF.md`, `memory/` and other cards.
- No script, other test or schema changes.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/parked-run-summary-smoke-is-retired-contract-smoke.sh
- green: bash scripts/parked-run-summary-smoke-is-retired-contract-smoke.sh history
- green: bash scripts/parked-run-summary-smoke-is-retired-contract-smoke.sh replaced
- green: bash scripts/run-history-smoke.sh
- green: bash scripts/check-contract-test-gate.sh --verify-card stage-cards/446-parked-run-summary-smoke-is-retired.md

## Acceptance criteria

The worker and the verifier run all five Checks from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The test is gone.** `gone`: the file is deleted, and nothing under `scripts/`, `bin/`, `skills/`, `templates/` or `tests/` names it, except this card's own frozen test, which has to.
2. **The record says what replaced it.** `record`. The verifier reads the note against Deliverable 2, card 183's Recovery log and the "Private run history" section of `docs/setup.md`.
3. **History stands.** Check 2: every byte of card 183 above the note is unchanged, but for the one blank line before it.
4. **What took over is there and works.** Checks 3 and 4.
5. **The gate accepts the deletion.** Check 5 is green, and the verifier also runs it with `--base <dispatch-base-sha>` added, which exits 0.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/parked-run-summary-smoke-is-retired-contract-smoke.sh`
- **Assertions digest:** `sha256:6446cd96dc9155200e9e7fe8fa2c976a6d49b34360c3e30be6e8f3c4c9ee0aee`
- **Oracle proof:** Red was proved at `2e756412` and again at `1e83cb95`, where card 436 is queued and not landed. The test exits 1 there, first at `gone: scripts/commit-run-summary-contract-smoke.sh is still there`. `gone` and `record` are red; the controls `history` and `replaced` pass. The retired smoke exits 1 on the same revision with `FAIL: halted run has no private summary commit`. All four cases pass on a disposable stand-in, on the host and in the Codex workspace sandbox. Thirteen altered stand-ins each turned their named case red. On the stand-in, with the deletion committed, the gate passes with and without the dispatch base. The logs are author scratch, not committed.
- **Regression list:** No test names the retired smoke, apart from this card's own. Six that read the whole set of smokes or the gate, and `scripts/run-history-smoke.sh`, were compared on the base and the stand-in (`reg446.log`, author scratch). `contract-optout-smoke.sh`, `gate-consistency-smoke.sh`, `smokes-isolate-controller-home-contract-smoke.sh`, `spend-authority-dropped-smoke.sh`, `contract-gate-reliable-contract-smoke.sh` and `run-history-smoke.sh` exit 0 on both. `smokes-keep-their-mode-contract-smoke.sh` exits 1 on both with the same failure, because card 429 has not landed; the retired smoke is not among the files it lists. This card gives no full-suite baseline.
- **Residual risk:** The `record` case looks for names and phrases. Whether the note is true is the verifier's reading under criterion 2. `scripts/run-history-smoke.sh` is not frozen, so a later card can change it without an amendment.
- **Preparation receipt:** Harness card. The earlier retirement on card 223 and card 435's draft were read for the form, and the gate was run on a committed deletion. Usage recorded by the parent.

## Out of scope

- Building any part of card 183, or removing its preserved branch.
- The other nine frozen blocks with dead assertions, which card 436 repairs. The two cards share no file and can land in either order.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1M cache-inclusive tokens per worker/verifier pair, for one deletion and one note. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3 on macOS. No network or live credentials.
