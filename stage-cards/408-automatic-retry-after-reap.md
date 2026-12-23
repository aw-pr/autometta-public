# Stage card 408: The automatic retry of a dead worker survives the reaper

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/408-automatic-retry-after-reap
- **Source:** Weekly backlog, 23 December 2026. Taken up under the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261222-8ac5
- **Supersedes:** 163-a-retry-survives-the-reaper
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 407-fix-loop-waits-for-pipeline-tail
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Scope:** scripts/tick.sh, docs/tick-loop.md, scripts/automatic-retry-after-reap-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at medium effort for one condition, one time bound and two sentences. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

A worker that dies without an envelope is meant to be retried once. It never is (P-20261222-8ac5). The fire that marks the stage stalled pins its work, and at the end of the same fire the reaper removes the run worktree, because it is pinned or clean. The next fire's `auto_retry_dead_workers` starts with `preserve_failed_work`, which fails without a worktree, so the retry is skipped, and again in every fire after that. The controller's launchd error logs hold about 7,980 such lines.

Card 163 diagnosed this in October and was never built. Its other half, the kill record, has since landed in another form with card 360, so this card replaces 163 and takes only the retry.

Once the retry works, a second fault shows. A Claude worker is stalled when its transcript holds five API errors in ten minutes. Transcripts are kept by run worktree path, and the retry runs in the same path, so its predecessor's errors would end it at the next fire and use up the only retry. The frozen test of card 360 (`api-error-worker-charged`) goes red with the retry alone for this reason.

## Objective

A worker that died without an envelope is retried once, whether or not the reaper has already removed its run worktree, and is not ended for the errors of the worker before it.

## Inputs (read these in your own context)

- `scripts/automatic-retry-after-reap-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: `auto_retry_dead_workers`, `preserve_failed_work`, `worktree_path_for_stage`, `claude_api_error_stall_count` and its caller in `_process_repo_locked`.
- `scripts/requeue-stage.sh`: the header, for what a full requeue refuses.
- `scripts/reap-worktrees.sh`: the header, for what the reaper will remove.
- `docs/tick-loop.md`: the "Automatic retry" and "Worker stall" paragraphs.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/tick.sh`, `auto_retry_dead_workers`: when the stage's run worktree does not exist, go on to the requeue without preserving. When it does exist, preserve first, and stop there if that fails, as today.
2. `scripts/tick.sh`, the API-error stall rule: count only errors written since the current worker started, inside the same window. An unreadable start leaves the window as it is.
3. `docs/tick-loop.md`: "Automatic retry" says what happens once the worktree has been reaped, and "Worker stall" says whose errors count.

## Constraints

- The requeue stays `requeue-stage.sh --keep-budget`, without `--discard`. It refuses when the run branch holds commits that no other ref keeps, and the stage then stays stalled.
- The pinned commit and its `wip/` branch do not change, no second pin is made, and the retry's log line names the pinned commit, or says there is none.
- Every other rule of the retry stands: once per stage, terminal stall markers, the card's recovery allowance, a halt, a live process, an envelope.
- Five errors, ten minutes and no tool call remain the rule for a worker's own errors. `claude_api_error_stall_count` keeps its first three arguments, which `scripts/stall-kill-smoke.sh` uses.
- `preserve_failed_work`, the reaper and the requeue do not change.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/automatic-retry-after-reap-contract-smoke.sh
- green: bash scripts/automatic-retry-after-reap-contract-smoke.sh held
- green: bash scripts/automatic-retry-after-reap-contract-smoke.sh standing
- green: bash scripts/auto-retry-smoke.sh
- green: bash scripts/killed-and-refused-roles-are-accounted-contract-smoke.sh
- green: bash scripts/preserve-failed-work-smoke.sh

## Acceptance criteria

The worker and the verifier run all six Checks from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **A reaped attempt is retried once (P-20261222-8ac5).** `pinned` and `clean`: one worker starts from the base, the pin and the failure count stand, and the log names the commit. `once`: a second death is not retried.
2. **Nothing unpinned is lost, and no fault is retried.** Check 2: commits left on the run branch, and a spend kill.
3. **A standing worktree is treated as before.** Check 3: its work is preserved before the retry, and a failure to preserve stops it.
4. **The retry is judged on its own errors.** `api_errors`: a retried Claude worker outlives its predecessor's API errors, and is still stalled for its own.
5. **Guidance.** `docs` finds the retry sentence. The verifier reads both sentences against Deliverables 1 and 2.
6. **Nothing else moves.** Checks 4 to 6 are green. Check 5 includes card 360's `api-error-worker-charged`. The verifier alone also runs `bash scripts/stall-kill-smoke.sh`, which exits 0: it needs the process table, which the worker's sandbox does not give.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/automatic-retry-after-reap-contract-smoke.sh`
- **Assertions digest:** `sha256:ce46a31592f70d3ffeebd626aa613787d393958cd8eeae88bc42baec1fe9855c`
- **Oracle proof:** Red was proved on `5994a536`, which does not hold this card's prerequisites 363, 390 and 407. The test exits 1 there. First failure: `pinned: a pinned and reaped attempt: not retried (status stalled)`, with the tick's own line `automatic retry skipped: preservation failed (worker_envelope_missing_after_exit)`. The five cases for new behaviour are red, and the controls `held` and `standing` pass (`both408.log`). All seven pass on a disposable stand-in, on the host (`both408.log`) and in the Codex workspace sandbox (`sb-standin408.log`). Fourteen altered stand-ins each turned their named case red (`mut408.log`). Fifteen existing smokes on retries, preservation, stalls and requeues exit 0 on the stand-in; `retry-after-reap-smoke.sh`, the test of card 163, exits 1 on the base and on the stand-in and is not a Check (`regbase408.log`, `reg408.log`, `regbase408b.log`, `reg408b.log`). The logs are author scratch, not committed.
- **Residual risk:** The spawn is a stand-in. A stage that is already stalled with a reaped worktree when this lands gets its one retry at the next fire; no enabled subscriber had one on 23 December. A requeue that refuses is tried and logged again at every fire, as before. The escalation written when the stage stalls stays pending after a retry succeeds.
- **Preparation receipt:** Harness card. The skip was reproduced with whole fires and the real reaper before the test was frozen. Base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

`scripts/retry-after-reap-smoke.sh`, the frozen test of card 163. It is red before and after this card, because it expects a kill record of another shape than the one card 360 landed. Retiring it needs the operator's word.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker/verifier pair, for one condition, one time bound and two sentences. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. Repositories and agents are disposable stand-ins. No network or live credentials.
