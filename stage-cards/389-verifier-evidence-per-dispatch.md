# Stage card 389: Each verifier dispatch keeps its own evidence

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/389-verifier-evidence-per-dispatch
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261220-8c2f
- **Also closes:** P-20261115-b3cd
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 388-landing-subject-from-card, 393-landing-leaves-no-maintenance-lock
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Scope:** scripts/spawn-verifier.sh, scripts/tick.sh, templates/stage-card.md, docs/verification.md, scripts/verifier-evidence-per-dispatch-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 for one move in the launcher and one copy in the tick. Opus 5.6 independently checks that no evidence is lost and that neither step can stop a verdict.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at 95de3568; findings folded in at b6ede8cc: an archive number follows the highest one there and may be used again; an incoming FAIL is kept before its failure classes; contract and route refusals and a dry run of a panel are frozen, the other refusals are read in criterion 4; best effort is stated in the Objective; an unused test line is gone.

## Surfacing concern

**P-20261220-8c2f.** Card 265 gave each stage one evidence directory, `state/uat/<stage>/verifier/`, and left two follow-ups. A stage that is verified twice (a fix round, a requeue, a reassessment, a host sleep) starts its second verifier in the first one's files, which it may overwrite or cite as its own. And an SDK seat writes no files: its evidence is in the report, which the next dispatch replaces, so the orchestration chat copies it out by hand. At `dd62d7bc` both still hold: nothing in `scripts/` moves or clears that directory, and nothing copies the report into it.

**P-20261115-b3cd.** Fin-ops stage 08 failed because its Check `pytest -q` also collected `state/uat/07-local-session-usage/verifier/test_independent.py`, which stage 07's verifier had kept and which pinned four charts where stage 08 required five. The run worktree reaches it through the shared `state` link. Fin-ops fixed itself with `testpaths = tests`; the card template still says nothing. Keeping more evidence makes this more likely, so the two belong together.

## Objective

What a verifier leaves behind, its report included, survives every later dispatch of the stage, and no suite collects it by accident. Keeping it is best effort, because verification never waits on it. If a move or a copy fails, the log says so and the dispatch and the verdict go ahead. The next verifier can then start in the old files, and its report can go uncopied.

## Inputs (read these in your own context)

- `scripts/verifier-evidence-per-dispatch-contract-smoke.sh` (frozen). Read it first.
- `scripts/spawn-verifier.sh`: `main`, from the panel branch to the launch.
- `scripts/tick.sh`: `consume_verifier_artefact`.
- `templates/stage-card.md`: the comment above `## Checks`.
- `docs/verification.md`: "Intake by the tick".

Read only: `stage-cards/265-verifier-writes-card-named-evidence.md` (decisions 2 and 3) and `scripts/verifier-evidence-writes-contract-smoke.sh`, which pins the directory that the prompt names.

## Deliverables

1. `scripts/spawn-verifier.sh`: before a verifier starts, single or panel, move a non-empty `state/uat/<stage>/verifier/` to `state/uat/<stage>/verifier-archive/<n>/`, by the archive table.
2. `scripts/tick.sh`: `consume_verifier_artefact` copies the report to `state/uat/<stage>/verifier/verifier-report.json`, by the report table.
3. `templates/stage-card.md`: in the comment directly above `## Checks`, say in at most three sentences that a run worktree shares the subscriber's `state/`, that verifier evidence kept under `state/uat/` can hold test files for an earlier stage, and that a Check which runs a suite by discovery names the directory of maintained tests or relies on a committed setting that does, such as `testpaths` in `pytest.ini`.
4. `docs/verification.md`, "Intake by the tick": one or two sentences on the report copy and on where earlier evidence goes.

### Archive

| When | Result |
| --- | --- |
| A verifier or a panel is about to start and the directory holds anything, hidden files included | The whole directory moves to `verifier-archive/<n>/`. The next verifier starts with none of it. |
| The directory is missing or empty | Nothing moves and no archive is made |
| Which `<n>` | One more than the highest number there, starting at 1, so nothing that is still there is written to. Gaps are not filled. If the highest archive is removed by hand, its number is used again; keep no counter. |
| A dry run of a single verifier or a panel, or `--classify` | Nothing moves |
| A single dispatch refused by the template check, the contract check or the route | Nothing moves |
| A panel that its own script refuses after the hand-over, or a local Codex model that fails its preflight | The move may already have been made |
| The move fails | The files stay, one log line names the stage and `verifier-archive`, and the verifier starts |

### Report

| When | Result |
| --- | --- |
| The tick consumes a report, from any seat, PASS or FAIL | A byte copy of the file as the verifier wrote it, made before the tick adds failure classes or corrects the verdict |
| A copy is already there, as when a paused repo reads the report twice | The first copy stands |
| The copy fails | One log line names the stage and `verifier-report.json`, and the verdict settles as it would have |

The report is copied whole, not only `additional_findings`. An SDK seat also puts evidence in each criterion's `evidence`, and a rule that picked parts out of free text would lose some. No transport test is needed: beside a CLI verifier's files the copy records what those files were cited for.

## Constraints

- The prompt still names `state/uat/<stage>/verifier/`, and `scripts/verifier-evidence-writes-contract-smoke.sh` stays green and unedited.
- Neither step deletes evidence, changes a verdict, a status or an exit code, or stops a dispatch.
- `schemas/`, the verifier prompt, the SDK scripts and `scripts/spawn-verifier-panel.sh` do not change.
- In `scripts/tick.sh` only `consume_verifier_artefact` and at most one new helper beside it change.

## Checks

- red: bash scripts/verifier-evidence-per-dispatch-contract-smoke.sh
- green: bash scripts/verifier-evidence-per-dispatch-contract-smoke.sh not_started
- green: bash scripts/verifier-evidence-writes-contract-smoke.sh
- green: bash scripts/verifier-leaves-the-tree-unchanged-contract-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/verifier-host-access-contract-smoke.sh
- green: bash scripts/verifier-template-skew-contract-smoke.sh
- green: bash scripts/collect-missing-failure-class-contract-smoke.sh
- green: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh
- red/green after 388-landing-subject-from-card: bash scripts/landing-subject-from-card-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all eleven Checks from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **Evidence survives the next dispatch (P-20261220-8c2f).** `archive` and `panel`: each dispatch's files are found whole in an archive of their own, and the next verifier starts without them. `not_started` and `blocked`: the rest of the archive table. No case runs its row for late refusals, where either result is accepted.
2. **The report is kept with it (P-20261220-8c2f).** `report`, `rewritten`, `failing`, `kept` and `unwritable`: the report table, for a seat that wrote no files among others.
3. **Retained evidence stays out of discovery (P-20261115-b3cd).** `template` finds the rule in the comment directly above `## Checks`. The verifier reads it for the three points in Deliverable 3.
4. **Nothing else moves.** Checks 2 to 11 are green. The verifier reads the diff and confirms three things. On the single path the archive step stands after the whole of `prepare_verifier_route`, whose other refusals (a transport that fails closed, a Codex home that does not validate, no `op-fetch`) no case causes. The copy stands before every statement in `consume_verifier_artefact` that can rewrite the report. Deliverable 4 says what the code does.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/verifier-evidence-per-dispatch-contract-smoke.sh`
- **Assertions digest:** `sha256:c71a83668786a1afe9db7b9b518e1ec2183f240536f95094ad677b8378ffc144`
- **Oracle proof:** At `dd62d7bc` Check 1 exits 1. First failure, `archive: after a second dispatch: state/uat/20-check/verifier-archive/1/run.log does not hold 'first'`. `panel`, `blocked`, `report`, `rewritten`, `failing`, `kept`, `unwritable` and `template` are red too, each at its first missing piece. `not_started` is a control and passes on the base. All ten pass on a disposable stand-in on top of a stand-in of card 388, on the host and in the Codex sandbox (`sb389.log`). Thirty-two altered stand-ins each turned their named case red (`mut389.log`). On a stand-in of this card and card 397 together, 88 existing smokes that dispatch a verifier or settle a verdict exit 0 (`regU.log`, `regV.log`, `regW.log`); the seven nearest the final stand-in's last change, a panel's dry run, were run again (`reg389b.log`). `budget-fail-closed`, `card-check-contract`, `commit-run-summary-contract`, `dependency-graph` and `panel-receipts-contract` exit 1 there and on the base with the same first failure, and are not Checks (`regbase.log`). The logs are author scratch, not committed.
- **Residual risk:** A report's citations name `verifier/`, so after the next dispatch the files they mean are in the highest archive made since. A process that a killed verifier left running can still write to the path after the move. If the move itself fails, the next report is not copied either, because an older copy stands in its place; the log says why. Archives are not pruned.
- **Preparation receipt:** Harness card. Seats checked, every reader and writer of the directory searched for, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

Pruning archives. `autometta panel` run by hand, which goes straight to `scripts/spawn-verifier-panel.sh` and names no evidence directory. Evidence of workers, fixers and referees. A test-discovery setting in any subscriber. `docs/cost-log.md` and `docs/tick-loop.md`.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair, for one move, one copy and two short passages. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. Homes, repositories and agents are disposable stand-ins. No network or live credentials.
