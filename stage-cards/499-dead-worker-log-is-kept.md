# Stage card 499: A dead worker's log survives the automatic retry, and the retry is told where the work is

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/499-dead-worker-log-is-kept
- **Source:** Harness review. Operator, 31 December 2026, shown the plan for this batch with a recommendation for each decision: "Yes to all please and take your recomednations".
- **Proposal:** P-20261230-4b9a
- **Depends on:** 498-interrupted-landing-finishes
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Scope:** scripts/tick.sh, scripts/requeue-stage.sh, scripts/spawn-worker.sh, schemas/state.yaml.json, docs/tick-loop.md, scripts/dead-worker-log-is-kept-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The change sits in the tick's retry path, where a slip deletes the only evidence or stops the retry. Astra 6.3 at medium effort, because the rules are settled below. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, read-only at 2deaafc1, no blockers. Three gaps and a misleading pointer, all closed

## Surfacing concern

When a worker dies without an envelope, the tick preserves its work and requeues the stage once. The requeue deletes `state/logs/<stage>-worker.log`, so nobody can tell afterwards whether the worker met a limit, a crash or its context ceiling. The retry's prompt is the first worker's prompt: it says nothing about the preserved commit, which held most of the build. A worker of 3.2M tokens was lost this way in cat-herdr on 30 December.

## Objective

After an automatic retry the dead worker's log is on disk under that attempt, and the new worker's prompt names the commit that holds the dead worker's work.

## Inputs (read these in your own context)

- `scripts/dead-worker-log-is-kept-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: `auto_retry_dead_workers`, `preserve_failed_work`.
- `scripts/requeue-stage.sh`: the purge, and the fields a requeue clears.
- `scripts/spawn-worker.sh`: where `main` adds lessons to the prompt.
- `scripts/lib/attempt_ledger.py`: `read`, and how `append` counts `worker_started`. `total` counts rows of the cost log, which is another number.
- `docs/tick-loop.md`: the paragraph "**Automatic retry.**".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/tick.sh`: before the automatic retry requeues the stage, copy the dead worker's log to `state/uat/<stage>/attempt-N/worker.log`. N is the number of `worker_started` events in the stage's attempt ledger, and 1 when it has none or cannot be opened. A half-written line in it is passed over.

| When the retry is due | Result |
| --- | --- |
| The log is there | copied whole, then the requeue runs. The retry's line in the tick log names the kept file and the preserved commit |
| There is no log | the retry goes ahead and nothing is made up |
| The copy fails | the stage stays `stalled`, its live log stays, no part-written file is left, and the tick log names the log that could not be kept. The next fire tries again. No retry is spent |
| That name is taken by a different file | `worker-2.log`, then `worker-3.log` and so on. Earlier evidence is never overwritten |
| The same log is already there, because an earlier fire kept it and the requeue refused | no second copy |
| A second death, which is not retried | the live log stays where it is |

2. The commit in the retry's prompt. The tick records it in a new stage field, `retry_commit`, and `scripts/spawn-worker.sh` adds it to the prompt. Declare the field in `schemas/state.yaml.json`.

| What was preserved | The retry's prompt |
| --- | --- |
| This worker's changes | the first prompt with one line added, set off by blank lines or not. The line names the full commit once and says, in the words "previous worker" and "unverified", what it holds |
| Nothing: a clean tree | the first prompt, unchanged |
| Nothing, but an older attempt's commit is still on record | the first prompt, unchanged |
| The retry waits at a dispatch gate for some fires | names the commit when it starts |
| An operator requeued the stage | names nothing. `scripts/requeue-stage.sh` clears the field |

3. `docs/tick-loop.md`: the "Automatic retry" paragraph says where the log goes, what a failed copy does and when the prompt names a commit.
4. `scripts/dead-worker-log-is-kept-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- One automatic retry, as today. The failure count, the budget and the conditions for a retry do not change.
- An operator's requeue purges what it purges today.
- The prompt states the commit; it does not apply it. The retry's worktree still starts from the base.
- A dead verifier's log is not touched.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/dead-worker-log-is-kept-contract-smoke.sh
- green: bash scripts/dead-worker-log-is-kept-contract-smoke.sh controls
- green: bash scripts/interrupted-landing-finishes-contract-smoke.sh
- green: bash scripts/auto-retry-smoke.sh
- green: bash scripts/automatic-retry-after-reap-contract-smoke.sh
- green: bash scripts/preserve-failed-work-smoke.sh
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/limit-refusal-keeps-work-smoke.sh
- green: bash scripts/limit-resume-contract-smoke.sh
- green: bash scripts/requeue-reset-smoke.sh
- green: bash scripts/requeue-finish-contract-smoke.sh
- green: bash scripts/requeue-keeps-unpinned-work-contract-smoke.sh
- green: bash scripts/worker-prompt-guidance-contract-smoke.sh
- green: bash scripts/prompt-scratch-and-scope-contract-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh
- green: bash scripts/fixer-role-contract-smoke.sh
- green: bash scripts/failure-cap-counts-a-stage-once-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The log is kept (P-20261230-4b9a).** `preserved`, `codex`, `later-attempts` (N is 3, with an emptied cost log and a half-written ledger line), `no-starts-on-record` and `unreadable-ledger` (N is 1), `no-log`, `copy-fails`, `copy-cut-short`, `earlier-evidence`, `two-earlier` and `refused-requeue`: the rows of the first table.
2. **The retry knows where the work is.** `preserved`, `codex`, `clean-tree`, `older-commit`, `held-dispatch` and `later-attempts`: the rows of the second table.
3. **Nothing else moves.** `preserved` finds the failure count as it was, `later-attempts` finds a second death left alone, and `state-is-valid` finds every stage field in the schema. The remaining Checks are green.
4. **By reading.** The verifier compares the paragraph in `docs/tick-loop.md` with the tables and confirms that no path deletes the live log before the copy is complete, that an operator's requeue purges what it did before, and that a dead verifier's log is left where it was.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/dead-worker-log-is-kept-contract-smoke.sh`
- **Assertions digest:** `sha256:8b71afd2435805cc77843e638a28e4ab96541a7fd3da2900461ae311a9cf2b49`
- **Oracle proof:** On the base, which is `a0b780d3` with 498's stand-in, Check 1 exits 1 with 14 of 15 cases red, the first at `preserved: worker 1's log is not at state/uat/01-work/attempt-1/worker.log`. `state-is-valid` is the control and passes there. All 15 pass on a disposable stand-in of about 50 lines. The results of single changes to it are kept in the ready note. Author scratch, not committed.
- **Residual risk:** A copy fails in the test because its folder cannot be written or because a file-size limit cuts it short. The second case needs a real copy, as the card asks, and not a hard link.
- **Neighbours left out:** Lint names about a hundred, most because they run the tick. The Checks take the ones that retry a dead worker, preserve its work, requeue a stage, build a worker prompt or read the attempt ledger, and 498's test. `scripts/state-schema-smoke.sh` is out because it needs `jsonschema`, which the host `python3` may lack. The parent runs the full suite on the merged result.
- **Preparation receipt:** Harness card. Base red, stand-in green and every Check green on it. The altered stand-ins are recorded in the ready note. This card amends no frozen test. Usage recorded by the parent.

## Out of scope

- More than one automatic retry, or applying the preserved commit to the retry's worktree.
- The logs a requeue purges when a chat runs it. `skills/autometta-requeue` has the chat archive them first.
- A dead verifier, and a worker the provider refused. Card 500 settles which exits those are.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair. 486 and 485, changes of this size in the same script, took 1.7M and 1.5M; this one touches five files. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the run worktree, and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. A Check that times out on a busy host is run again alone, and both runs are recorded. Leave the change uncommitted. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash 3.2, Git, jq, yq and Python 3. Everything runs offline in throwaway repositories with a disposable home; `claude`, `codex` and `op-fetch` are stubs on `PATH`. Run one case by naming it, for example `preserved`. No Check reads the process table or opens a socket.
