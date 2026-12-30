# Stage card 488: The landing smoke runs in three groups

## Metadata

- **Authored:** 2026-12-28
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/488-landing-smoke-runs-in-groups
- **Source:** Weekly review, 28 December 2026. Operator, asked whether to approve the fourteen proposals listed by id: "yes approve those 14".
- **Proposal:** P-20261228-5ef1
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Scope:** scripts/ready-siblings-landing-contract-smoke.sh, scripts/landing-smoke-runs-in-groups-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), so Astra 6.3 takes a narrow change to one test runner at medium effort. Opus 5.6 judges from the other family that no row is lost.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 28 December 2026, at 37a40af8; findings folded in

## Surfacing concern

`scripts/ready-siblings-landing-contract-smoke.sh` (card 194) runs 37 rows in one go. For card 472 it took 464 seconds alone for the worker and 531 for the verifier, and `scripts/run-checks.sh` stops a Check at 600. On a busy host it timed out once and cost a rerun. No row holds a fixed wait worth shortening: the time is spent in real fires, spread over the rows. So the rows are split.

The frozen block cannot take the change. Cards 206 and 364 pin its digest in their own frozen tests, and card 404 pins card 206's. The split therefore goes in front of the block, and the digest stays.

## Objective

A card can list the landing smoke as three Checks, each about a third of the whole, that together run every row.

## Inputs (read these in your own context)

- `scripts/landing-smoke-runs-in-groups-contract-smoke.sh` (frozen). Read it first.
- `scripts/ready-siblings-landing-contract-smoke.sh`: the lines before the BEGIN marker, and from `rows=(` to the end.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/ready-siblings-landing-contract-smoke.sh` takes one optional argument, the name of a group:

| Argument | Rows, in this order |
| --- | --- |
| `formation` | A1 to A12, F1 to F10 |
| `landing-1` | L1 L2 L3 L4 L8 L9 L10 |
| `landing-2` | L11 L12 L13 L14 L15 L16 L17 L18 |
| none | all 37, as today |
| any other name, an empty name, or two or more arguments | none: it exits non-zero |

   - A group runs the rows of the frozen block in this same file, not a second copy of them, and reports a failing row as the whole run does.
   - If the block's own list holds a row that no group names, every group run exits non-zero and names that row. A run with no group still runs it.
   - The comment at the top of the file gives the usage.
2. `scripts/landing-smoke-runs-in-groups-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- Nothing between the BEGIN and END markers of card 194's smoke changes, and its digest stays `sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e`.
- The new lines do not hold either marker's literal text: `scripts/check-contract-test-gate.sh` would count a second block.
- No other file changes. The 600 second limit stays.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/landing-smoke-runs-in-groups-contract-smoke.sh
- red: bash scripts/landing-smoke-runs-in-groups-contract-smoke.sh run formation
- red: bash scripts/landing-smoke-runs-in-groups-contract-smoke.sh run landing-1
- red: bash scripts/landing-smoke-runs-in-groups-contract-smoke.sh run landing-2
- green: bash scripts/landing-smoke-runs-in-groups-contract-smoke.sh whole
- green: bash scripts/landing-smoke-runs-in-groups-contract-smoke.sh frozen
- green: bash scripts/stacked-start-contract-smoke.sh frozen-others
- green: bash scripts/requeue-keeps-unpinned-work-contract-smoke.sh owners
- green: bash scripts/stacked-start-pin-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **Every row still runs (P-20261228-5ef1).** `groups`: each name runs the rows of the table, once each and in order. `whole`: no name runs all 37. Checks 2 to 4 run the real rows of each group.
2. **Nothing is lost in silence.** `refused`: a wrong name, an empty name and two names run nothing and fail. `row-fails`: a failing row fails its group and is named. `unlisted-row`: a row in no group fails every group run and is named.
3. **The frozen block stands.** `frozen`, and Checks 7 to 9, which hold the pins of its digest.
4. **Balance.** From the `seconds` in the receipt of the verifier's own `scripts/run-checks.sh` run, none of Checks 2, 3 and 4 takes more than half of the three together. The verifier gives the three figures.
5. **By reading.** The verifier cites the lines that show a group runs the block in the file itself.
6. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD` and `git status --short --untracked-files=all`. Outside `state/`, only the Scope paths changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/landing-smoke-runs-in-groups-contract-smoke.sh`
- **Assertions digest:** `sha256:564a3286c453aed2e530ac0846a826165c7c433398ef8e9e2808cc780f28b03c`
- **Oracle proof:** At `c9a50f9c` Check 1 exits 1 at `groups: formation ran [all 37 rows]`, because the argument is ignored. `refused`, `row-fails` and `unlisted-row` fail there for the same reason, and `run` stops at the same assertion before it starts a real row. `whole` and `frozen` are controls and pass on the base. All six cases, the three `run` Checks and Checks 7 to 9 pass on a disposable stand-in of about 25 lines in front of the block. Seven single changes to it (a row in two groups, an unknown name accepted, two names accepted, no comparison with the block's list, a failure swallowed, a run with no name cut short, a line changed in the block) each turned the case for their rule red. Author scratch, not committed.
- **Residual risk:** The groups are balanced on today's timings. A slower row can unbalance them later; the limit is still far off.
- **Neighbours left out:** Strict lint names five smokes that shared card 364 with this file. None of them runs or reads it.
- **Timings:** Checks 2 to 4 whole, with the copy and the stub assertions: 94, 125 and 134 seconds, one after another on 28 December 2026 on a shared 12-core host at a load of 15 to 25. The slowest is 38 per cent of the three together.
- **Preparation receipt:** Harness card. Every pin of card 194's digest searched for, base red, stand-in, mutants, real groups and the smokes that pin the digest run. Usage recorded by the parent.

## Out of scope

- Any change to a row, an assertion or a wait in card 194's test, and to the Checks of cards that have landed.
- `scripts/batch-baseline.sh`, which still runs the smoke whole under its own limit.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker/verifier pair. Comparable: 465-budget-smoke-names-its-seats, a small change to one smoke, measured 2,023,647 tokens. First attempt and up to nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the run worktree, and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit, seconds and the printed result line for each. A Check that times out on a busy host is run again alone, and both runs are recorded. Leave the change uncommitted. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash, Git, jq, yq and a Python with `jsonschema` and `yaml`, which the smoke finds itself. Everything runs offline in throwaway repositories. No Check reads the process table or opens a socket.
