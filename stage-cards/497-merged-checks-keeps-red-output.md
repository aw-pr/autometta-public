# Stage card 497: The merged rehearsal keeps the output of a red smoke

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/497-merged-checks-keeps-red-output
- **Source:** Harness review, 29 December 2026, P-20261228-4dc2. Operator, 31 December 2026, shown the plan of this batch: "Yes to all please and take your recomednations".
- **Proposal:** P-20261228-4dc2
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** scripts/merged-checks.sh, scripts/merged-checks-keeps-red-output-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at medium effort for one copy step and a few report lines in one script. Opus 5.6 judges it from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, at 0544a016; findings folded in

## Surfacing concern

`scripts/batch-baseline.sh` keeps the output of each red smoke in a temporary directory (card 487). `scripts/merged-checks.sh` runs it with a temporary directory of its own and deletes that at the end, so after a rehearsal before a cutover the reason for a red smoke is gone and the smoke has to be run again.

## Objective

After `scripts/merged-checks.sh --out DIR`, DIR holds what every smoke that was red in the sweep printed, and the report says which file is which.

## Inputs (read these in your own context)

- `scripts/merged-checks-keeps-red-output-contract-smoke.sh` (frozen). Read it first.
- `scripts/merged-checks.sh`: `isolated_environment`, `smoke_baseline`, `smoke_report`, `merged_pass` and `main`.
- `scripts/batch-baseline.sh`: `run_smoke` and `main`, for where the logs are and how they are named.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/merged-checks.sh`, by this table.

| Subject | Rule |
| --- | --- |
| Which logs | The first run of every smoke that was red in the sweep: newly red, also red on LIVE, and passed when run again alone. The last kind cannot be reproduced at will, so its output matters most. The second runs are not kept |
| Where | `DIR/smoke-logs/NAME-smoke.log`, the name the baseline gives it. Bytes unchanged, an empty log included |
| When | As soon as the sweep ends, before any second run |
| No red smoke in the sweep, or no frozen smoke | No folder and no new line in the report |
| Interrupted during a second run | The logs stay in DIR. There is no `report.md`, as today |
| Interrupted during the sweep, or a sweep that did not complete | DIR is empty, as today |
| A log that cannot be copied | The pass goes on and its exit status does not change. The report names the smoke as not kept |

The report gains one short introductory line, which ends in a colon, and up to four lines. They stand after the smoke table and directly before the closing sentence, with one blank line before the introduction, after it and after the names. A line with nothing to name is left out. Each holds its names in backticks, separated by a comma and a space, in the order of the sweep:

```text
- newly red: `smoke-logs/added-smoke.log`, `smoke-logs/earlier-smoke.log`
- also red on live: `smoke-logs/always-smoke.log`
- passed when run again alone: `smoke-logs/flaky-smoke.log`
- not kept: `scripts/lost-smoke.sh`
```

`live` stands for LIVE's directory name, as in the tables.

## Constraints

- The report names files relative to DIR. It holds no absolute path, as today. A log holds what the smoke printed, unedited.
- The tables, the counts, the exit statuses and the options do not change.
- LIVE and the clones are only read. Every throwaway copy is still removed.
- `scripts/batch-baseline.sh` and `scripts/run-checks.sh` do not change.
- A removal is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script. Claude Code prompts for a removal it cannot inspect, and no rule can allow it.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/merged-checks-keeps-red-output-contract-smoke.sh
- green: bash scripts/merged-checks-keeps-red-output-contract-smoke.sh no_red
- green: bash scripts/merged-checks-keeps-red-output-contract-smoke.sh stopped_in_the_sweep
- green: bash scripts/merged-checks-run-every-smoke-contract-smoke.sh
- green: bash scripts/merged-checks-contract-smoke.sh
- green: bash scripts/baseline-keeps-red-output-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **Every red smoke's output is kept and named (P-20261228-4dc2).** `kept`: three kinds of red, byte for byte, each named in its group, the added lines in their place and form, no absolute path in the report, and the sources untouched. `groups`: two smokes in each other group, and a LIVE by another name.
2. **A pass with no red smoke is as it was.** `no_red` and `no_frozen_smoke`.
3. **A lost log is said, and costs nothing else.** `lost_log`.
4. **An interrupted pass leaves what the table says.** `stopped_later`; `stopped_in_the_sweep`, with one red smoke already finished; and `failed_sweep`, where every smoke has run and the sweep then exits non-zero or leaves a row out.
5. **Nothing else moves.** Checks 4 to 6 are green, and the verifier confirms from the diff that the table, count and exit code paths are unchanged.
6. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/merged-checks-keeps-red-output-contract-smoke.sh`
- **Assertions digest:** `sha256:c0b346a3cd266643dba2584b0ded9c6bd646ad614d92af3179f19c4286afb0d0`
- **Oracle proof:** Red on `a0b780d3`, exit 1, first at `kept: the report directory holds {}`. `groups`, `lost_log` and `stopped_later` are red there too; `no_red`, `no_frozen_smoke`, `failed_sweep` and `stopped_in_the_sweep` pass on it. A disposable stand-in passes every case. Seventeen altered stand-ins each fail the case meant for them: only newly red logs, a copy decoded as text, absolute names, a folder on every pass, a lost log that ends the pass, a lost log not mentioned, a hard-coded `live`, names out of order, empty groups shown, a copy made after the second runs, logs saved from a failed sweep, logs copied while the sweep runs, a folder made before the sweep, no introductory line, names before the table, and names of the first and of the last group separated otherwise
- **Residual risk:** An interruption while the logs are being copied can leave some of them. A log can hold temporary paths the smoke printed; DIR is already refused inside a checkout, so it is not committed by accident.
- **Preparation receipt:** On the stand-in every Check exits 0. Checks 1 to 3 were run again on the final text of the test; the files Checks 4 to 6 read have not changed since their run. So do `scripts/run-checks-contract-smoke.sh` and `scripts/batch-preparation-scripts-contract-smoke.sh`, which are left out of Checks because they cover the other two scripts. The guidance smokes that lint names read skills and documents this card does not change. The parent runs card-test on the commit it queues

## Out of scope

The output of the landed Checks, which `scripts/run-checks.sh` runs. The output of second runs. Pruning old report directories.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 1.4M cache-inclusive tokens per worker/verifier pair. 475-merged-checks-run-every-smoke, a larger change to the same script, took 1,364,814. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Use Bash 3.2, Git and Python 3. Repos and homes are disposable stand-ins. No network or live credentials.
