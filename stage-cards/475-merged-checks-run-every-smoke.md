# Stage card 475: The rehearsal before a cutover runs every contract smoke

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/475-merged-checks-run-every-smoke
- **Source:** Weekly review, 27 December 2026.
- **Approval:** the operator, 27 December 2026, asked which weekly-review decisions they approve: "All as recommended (Recommended)". The scope recorded for this proposal: "rehearse every contract smoke before a cutover, reporting new reds against the base".
- **Proposal:** P-20261225-5580
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 474-red-smokes-have-an-owner
- **Scope:** scripts/merged-checks.sh, scripts/merged-checks-run-every-smoke-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Astra 6.3 at medium effort for one added step over two existing runners. The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8). Opus 5.6 checks from the other family that no new red is left out unsaid. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at 927f8023; findings folded in

## Surfacing concern

`scripts/merged-checks.sh` runs the Checks of the cards that landed in the batch. A frozen smoke from an earlier batch that a new card breaks is run by nobody, unless a new card happens to list it. Card 236 broke `scripts/budget-fail-closed-smoke.sh` and `scripts/dependency-graph-smoke.sh`, card 391 broke `scripts/tick-cost-smoke.sh`, and the cutovers went through.

## Objective

`scripts/merged-checks.sh` also runs every frozen contract smoke of the merged tree and reports the ones that are red there and not on LIVE.

## Inputs (read these in your own context)

- `scripts/merged-checks-run-every-smoke-contract-smoke.sh` (frozen). Read it first.
- `scripts/merged-checks.sh`: `run_child`, `measure`, `report_pass` and `merged_pass`.
- `scripts/batch-baseline.sh`: which smokes it selects, its options, its report and its exits.
- `stage-cards/422-merged-checks.md`: what the command does today, which still holds.

## Deliverables

1. `scripts/merged-checks.sh`: after the landed Checks, one more step.

| Step | Behaviour |
| --- | --- |
| Run | `scripts/batch-baseline.sh` on the throwaway merged copy, which selects the smokes with a frozen block and gives each its own checkout and homes. `--timeout` is the limit for each smoke too. A new option `--jobs N`, 4 when absent, says how many run at once. A value that is not a positive integer is refused as other bad options are. |
| Run again | Each red alone on the merged tree, and if it is red again, alone on LIVE. Both in a new checkout with new homes, as the red Checks are now. The clones are not measured. |
| Choose | Newly red: red both times on the merged tree, and either green on LIVE or absent there. Absent means that LIVE's commit has no such file; it is not run and its cell says `absent`. A smoke LIVE has and that exits 127 there is red on LIVE. |
| Report | After the table of red Checks and before the closing sentence, on standard output and in `report.md`, one line and, if any smoke is newly red, one table, as below. |

`347 contract smokes, 1 newly red against live. Left out: 5 also red on live, 2 that passed when run again alone.`

| Smoke | merged | merged again | live |
| --- | --- | --- | --- |
| `bash scripts/earlier-smoke.sh` | exit | exit | exit or `absent` |

`live` stands for LIVE's directory name, as in the first table. The cells hold the plain command, without backticks. A merged tree with no frozen smoke is settled before the baseline is called, which would refuse it: no line, no table, exit 0, and the report is today's.

If the baseline does not complete, the pass exits 1 with its reason on standard error and prints no report. That includes a bad `scripts/known-red-smokes.tsv` on the merged tree.

## Constraints

- Report only. A newly red smoke does not change the exit status: 0 is still a complete pass, with or without reds.
- The landed Checks still run one at a time, and their table and counts stay as they are.
- Do not write a third runner: the sweep is `scripts/batch-baseline.sh` and each second run goes through `scripts/run-checks.sh`. Neither of those two files changes.
- On SIGTERM or SIGINT, during the sweep or a second run, the running smokes and their children end and every throwaway copy is removed.
- LIVE and the clones are only read.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/merged-checks-run-every-smoke-contract-smoke.sh
- green: bash scripts/merged-checks-contract-smoke.sh
- green: bash scripts/run-checks-contract-smoke.sh
- green: bash scripts/batch-preparation-scripts-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the root of the run worktree, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **A smoke an earlier card froze cannot go red unseen (P-20261225-5580).** `only_new_reds`: a smoke broken by the clone, a new smoke that is red, one red on both, one that passes the second time, one that exits 127 on both, one the clone mends and one with no frozen block. `no_new_red` covers the line without a table, `no_frozen_smoke` a tree with none, and `fresh_each_time` the new checkout and home of every run.
2. **It finishes in reasonable time.** `in_parallel`, for the default of 4 and for `--jobs 1`, and `limit`.
3. **An incomplete sweep is not a pass.** `a_failed_sweep_is_no_pass`.
4. **It can be stopped.** `interrupted`: SIGTERM during the sweep and SIGINT during a second run.
5. **What it did before, it still does.** Check 2. Checks 3 and 4 show that both runners are as they were.
6. **Scope.** A scope criterion measures the working tree against the run worktree's `HEAD`, new files included: `git diff --name-only HEAD` with `git status --short --untracked-files=all`. Only files under Scope changed, leaving out the harness's own `state` link and records. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/merged-checks-run-every-smoke-contract-smoke.sh`
- **Assertions digest:** `sha256:b521ce74cdf59eda83fecc04d2bc04ed49842552efbdf92dddb33f441786bfaf`
- **Oracle proof:** red on `8aa16f45`, exit 1, first `FAIL: 475-merged-checks-run-every-smoke: only_new_reds: smoke rows [], expected only the two that are newly red`; seven of the eight cases are red there, and `no_frozen_smoke` alone is green, since it holds today's report. A minimal stand-in on top of card 474's (author scratch, not committed) passes all eight, on the host and in the Codex `workspace` sandbox. All 15 single-rule mutants are red.
- **Residual risk:** the full set was not run, so its time is an estimate: 15 smokes, every 23rd by name, took 642 seconds one at a time at a load of 3 to 11, which makes about 4 hours for all 347 at `8aa16f45` and about an hour at the default of 4 jobs. Two smokes were three quarters of that sample, so the true time may differ a good deal. Reds that only load causes are run again alone, which adds to it.
- **Preparation receipt:** 27 and 28 December 2026, on the stand-in: `merged-checks-contract-smoke.sh` passes. Neither runner changes beyond card 474's, so their own tests were not repeated for this card beyond the Checks.

## Out of scope

- Running the command on the live checkout or a build clone. No criterion asks for a full sweep.
- Smokes without a frozen block. This command never runs them: 63 of the 410 smokes at `8aa16f45`, those marked `AUTOMETTA-CONTRACT-NONE`. A red one is still seen only when a card lists it.
- `skills/autometta-run-design/SKILL.md`. Its passage on when to run the command and what a red means stays true.
- Resuming a stopped pass, and any gate on a red.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair. Comparable: 422-merged-checks, which wrote this script, measured 5.2M, and this is a smaller change to it. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

The worker and the verifier each run the Checks with `scripts/run-checks.sh --out FILE stage-cards/475-merged-checks-run-every-smoke.md` from the root of the run worktree, so that the card is the copy in the tree under test, and repeat the same call while it exits 3. FILE stays outside the deliverables: the worker's in its temporary directory, the verifier's in its evidence directory.

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash 3.2, Git and Python 3. Everything runs offline in temporary repositories, and no Check needs the process table, the network or a browser. A Codex role's directory for FILE is `$TMPDIR`.
