# Stage card 227: The reaper leaves a run worktree alone while its fix loop is open or a fixer or referee is using it

## Metadata

- **Authored:** 2026-12-03
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Original draft:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/227-reaper-spares-fix-loop
- **Proposal:** P-20261202-89d0
- **Also closes:** P-20261201-0576
- **Depends on:** 226-card-test-replay
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 3 December 2026 ("why dont we split model families like normal?"): cross-family pairing, Codex worker on the OpenAI subscription and Claude verifier, run from the autometta-batch clone. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work, and this card reproduces a race between the reaper, the tick and a fixer before it fixes anything. Claude Opus 5.5 verifies because this card changes harness scripts, where the run-design default is a premium Claude verifier: a cheap tier that games a harness smoke games every later run.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, read-only shared review on 3 December 2026.

## Surfacing concern

The reaper (`scripts/reap-worktrees.sh`, run by `sweep_repo_retention` after every tick and by hand with `--dry-run`) has no notion of the fix loop or the referee. It skips an `in_progress` or current stage, a dirty tree and a worktree whose tip equals the reassessment candidate, but a `verifier_failed` stage whose run tip equals its WIP pin takes the "pinned ... safe to reap" branch (about line 188) whatever else is using that checkout. Two incidents are the same mechanism:

1. **P-20261202-89d0 (cat-herdr, stage 22-manage-follows-selection, 2 December 2026).** A finished fixer's fix was lost from the run worktree: `state/uat/22-manage-follows-selection/fix/2/stale-envelope.json` holds round 1's envelope, moved aside when round 2 started, and `fix/1/fixer.log` shows the work, and the proposal records the reaper deleting the run worktree that held the finished fixer's uncommitted fix. The exact interleaving of reap, collection and round start is not established by this card; reproducing it is the worker's first step (closed case 1).
2. **P-20261201-0576 (emergence-lab, stage 177-weights-as-tissue-exhibit, 1 December 2026), merged into the first.** The tick opened the fix loop and started a referee, and the same tick's reap pass removed the preserved worktree two seconds later (`2026-12-01T22:03:51Z tick reap`). The live referee had to find the candidate and the visual evidence through the primary checkout.

Callers, found by search on `dev`: `sweep_repo_retention` in `scripts/tick.sh` calls `scripts/reap-worktrees.sh`; `remove_run_worktree` in `scripts/tick.sh` calls `scripts/requeue-stage.sh --worktree-only` and is used by `teardown_run_worktree` (after a landing), by `ensure_run_worktree` (re-cut of a stale worktree, already guarded by `run_worktree_holds_unpinned_work`) and by the reaper itself; the full `requeue-stage.sh` (automatic retry, `repair_mode`, `autometta requeue`) kills agents and clears the loop on purpose. `scripts/phat-controller.sh` has no reaping call; it only restores a missing worktree through `ensure_run_worktree`. `--worktree-only` and the reaper already share one guard, `repair_worktree_available` in `scripts/tick.sh` (`check-housekeeping`) and the `housekeeping` operation, both in `scripts/lib/repair_activity.py`, which refuse while a repair claim is current. That is the one place to extend.

## Objective

A run worktree is never reaped, and `requeue-stage.sh --worktree-only` never removes it, while its stage's fix loop is open or a fixer or referee for the stage is registered live; and a fixer envelope that the loop never collected is preserved before any reap of a closed loop's worktree.

Definitions this card fixes, so no seat has to infer them:

- **Open loop.** The stage row in `state/state.yaml` has `fix_loop.state` equal to `open`. This covers every phase of an open loop (between fires, fixer running, collection pending, referee running or `referee_next` set), whatever the stage `status` and whether or not the tree is clean and the tip equals the WIP pin.
- **Live fixer or referee.** An entry in `state/active-agents/*.json` whose `role` is `fixer` or `referee`, whose `stage_id` is the stage (or whose `card_path` stem is the stage, the same two tests `scripts/lib/reassessment.py` applies) and whose `pid` answers `kill -0`. An entry whose pid is gone is not live and holds nothing. A stage row with `fixer_pid` or `referee_pid` set to a live pid counts the same, for a fixer or referee dispatched before it registered.
- **Held.** `scripts/lib/repair_activity.py` `check-housekeeping` and `housekeeping` refuse (exit 3, a message on stderr) for an open loop or a live fixer or referee, as they refuse for a current repair claim today, and in the same place: before any claim is read. The reaper prints one line and removes nothing: `<stage>: worktree held for open fix loop`, `<stage>: worktree held for live fixer` or `<stage>: worktree held for live referee`. `requeue-stage.sh --worktree-only` exits non-zero without removing the worktree or the run branch and says the same. The full `requeue-stage.sh` and `autometta requeue` are unchanged.
- **Fresher fixer envelope.** `state/fixers/<stage>.json` exists, its modification time is later than the committer time of the stage's `wip_commit`, and no copy of its bytes sits under `state/uat/<stage>/fix/`. It is the evidence of a fixer round the loop never collected.
- **Pinned before reap.** When the loop is not open, nothing is live and a fresher fixer envelope exists, the reaper first copies the envelope to `state/uat/<stage>/fix/<n>/envelope-before-reap.json` (`<n>` the envelope's `round` field, the directory created when absent, nothing overwritten) and writes `refs/autometta/fixes/<stage>/reaped-<n>` at the run branch tip, then reaps as it does today and prints a line containing `fixer envelope preserved`. If either write fails the reaper reaps nothing for that stage and says why. The reaper never commits or alters the contents of a worktree, as today.
- **Unchanged.** A stage whose loop is closed or absent, with nothing live and no fresher envelope, is reaped exactly as on the base: the same lines, the same removals, the same `--dry-run` output.

## Inputs (read these in your own context)

- `scripts/reap-worktrees.sh` (`consider`, the pinned branch about line 188, the header comment)
- `scripts/lib/repair_activity.py` (`main`, the `housekeeping` and `check-housekeeping` modes, `stage_state`)
- `scripts/requeue-stage.sh` (the `--worktree-only` entry and `remove_worktree_and_branch`)
- `scripts/tick.sh` (`repair_worktree_available`, `remove_run_worktree`, `teardown_run_worktree`, `sweep_repo_retention`, `fix_loop_drive`, `ensure_run_worktree`, `run_worktree_holds_unpinned_work`)
- `scripts/phat-controller.sh` (`pc_fix_locked`, `pc_fix_collect_locked`, `pc_referee_dispatch`: which stage fields and registry entries each writes, and when)
- `scripts/register-agent.sh` (the registry entry's fields)
- `scripts/lib/reassessment.py` (the two live-agent tests near line 580)
- `docs/tick-loop.md` (the **Reaping.** paragraph), `docs/observability.md` (the reaper paragraph near line 529)
- `scripts/reap-fix-loop-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/lib/repair_activity.py`: the open-loop and live-fixer-or-referee refusal in `housekeeping` and `check-housekeeping`, as defined above, before the claim check. `repair_worktree_available` in `scripts/tick.sh` already calls `check-housekeeping`, and `scripts/requeue-stage.sh --worktree-only` already goes through `housekeeping`, so both inherit it.
2. `scripts/reap-worktrees.sh`: the three held lines (told apart by reading why `repair_worktree_available` refused, not by a second implementation of the test), and the pin-before-reap step for a fresher fixer envelope. The header comment's list of what the reaper will not do names the new rule.
3. `scripts/tick.sh`: only if the held lines need a helper that `repair_worktree_available` should return a reason from; no other change to `remove_run_worktree`, `teardown_run_worktree` or `ensure_run_worktree`.
4. `scripts/requeue-stage.sh`: only the usage and comment text for `--worktree-only`, which says it refuses an open loop or a live fixer or referee. The refusal itself lives in `repair_activity.py`.
5. `docs/tick-loop.md`: the **Reaping.** paragraph names the three new keep rules and the pin-before-reap step.
6. `docs/observability.md`: the reaper paragraph names the same.
7. `scripts/reap-fix-loop-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

Callers decided: the reaper (through `sweep_repo_retention`) and `requeue-stage.sh --worktree-only` need the guard and get it from Deliverable 1. The full `requeue-stage.sh`, `autometta requeue`, `repair_mode` and the automatic retry do not: they kill the agents and clear the loop on purpose, and guarding them would make a stuck loop impossible to reset. `scripts/phat-controller.sh` has no reaping call and is not edited.

## Constraints

The reaper keeps every rule it has: `in_progress` and current stages, dirty trees, the reassessment candidate, awaiting integration and unknown stages. The new rules only add reasons to leave a worktree standing, plus one preservation step; nothing new is ever removed. No change to the fix loop, the referee, the fixer collection, the budget or any state field. `repair_activity.py` stays stdlib-only. `state/active-agents` entries are read, never written or deleted. No test or seat runs `scripts/subscribe-repo.sh`, `scripts/install-launchagent.sh` or `autometta subscribe`. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative.

## Checks

- red: bash scripts/reap-fix-loop-contract-smoke.sh
- green: bash scripts/preserve-failed-work-smoke.sh && bash scripts/reassessment-smoke.sh && bash scripts/state-branch-smoke.sh && bash scripts/failed-stage-not-awaiting-contract-smoke.sh
- red: bash scripts/fixer-role-contract-smoke.sh
- red: bash scripts/fix-loop-contract-smoke.sh

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/reap-fix-loop-contract-smoke.sh` and it exits 0. Baseline: red on `dev`, to be recorded by the orchestrator when the oracle is authored. The test runs the real `scripts/reap-worktrees.sh`, `scripts/requeue-stage.sh --worktree-only` and `scripts/lib/repair_activity.py` against fixture subscribers in temporary directories, with live and dead stand-in processes and no agent started. It asserts exactly these five cases: (open-loop) a `verifier_failed` stage with `fix_loop.state: open`, a clean tree and a run tip equal to its WIP pin keeps its worktree and run branch, the reaper prints `worktree held for open fix loop`, and `requeue-stage.sh --worktree-only` exits non-zero and removes neither; (live-agent) with the loop closed, a stage with a live registered `referee` entry (and, as a second fixture, a live registered `fixer` entry, and a third with only a live `referee_pid` on the row) keeps its worktree with the matching `held for live` line, while a registry entry whose pid is dead holds nothing and the worktree is reaped; (fresher-envelope) with the loop closed, nothing live and a `state/fixers/<stage>.json` newer than the WIP commit, the reaper writes `state/uat/<stage>/fix/<n>/envelope-before-reap.json` with the envelope's bytes and `refs/autometta/fixes/<stage>/reaped-<n>` at the run tip, prints `fixer envelope preserved`, then reaps; an envelope older than the WIP commit, or already copied under `state/uat/<stage>/fix/`, is not preserved again and the worktree is reaped as today; (closed-loop) a stage with a closed loop, no live agent and no fresher envelope is reaped with the same output as on the base, in `--dry-run` and for real; (worktree-only) `requeue-stage.sh --worktree-only` removes a closed-loop stage's worktree and branch and the full `requeue-stage.sh` still removes an open-loop stage's. Anything further is recorded in `additional_findings` as a follow-up and does not fail this criterion.
2. Both seats run each listed regression offline and require exit 0: `bash scripts/preserve-failed-work-smoke.sh`, `bash scripts/reassessment-smoke.sh`, `bash scripts/state-branch-smoke.sh`, `bash scripts/failed-stage-not-awaiting-contract-smoke.sh`, `bash scripts/fix-loop-contract-smoke.sh`, `bash scripts/fixer-role-contract-smoke.sh`, `bash scripts/fix-collect-contract-smoke.sh`, `bash scripts/fix-loop-follow-ups-contract-smoke.sh`, `bash scripts/phat-controller-smoke.sh`. For each, use a fresh temporary user home and controller directory, set `PHAT_CONTROLLER_HOME` to that directory, unset `AUTOMETTA_HOME`, and set `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`. Preparation baseline on `584e397` in the offline Codex workspace-write seat: all nine listed regressions exited 0.
3. Verifier judgement, from the Claude verifier seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) Reading the diff: the open-loop and live-agent refusals are in `scripts/lib/repair_activity.py` ahead of the claim check, and `remove_worktree_and_branch` is reachable only through `housekeeping` or the full requeue. (b) The reaper still runs the existing guards in their existing order, and the preservation step runs only for a stage whose loop is not open and which has nothing live. (c) The first fixture of case (open-loop) reproduces the incident's shape (a `verifier_failed` stage, tip equal to the pin, clean tree) and is red on the base for that reason. (d) `docs/tick-loop.md` and `docs/observability.md` say what the Definitions say, with no claim the code does not keep. (e) The diff edits no file outside Deliverables 1 to 7 and adds no em dash, banned word or absolute path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

After the stage 228 amendment, the card 201 regression is red on this preparation base in a-pass and b-default: the old implementation still emits a ceiling of 10. Card 200 and 200a also change to red for a-own-limit, k-readers and c-cap. Compare with the same base and require no additional regression.

## Contract test

- **Test file:** `scripts/reap-fix-loop-contract-smoke.sh`
- **Assertions digest:** `sha256:7bc0ea9b6bd6211488a3f431ab611fa40569a6ff19bb55b22cbb457fde572071`
- **Oracle proof:** Base `584e397` returned exit 1. The open-loop guard returned success, and the reaper removed the clean fixture worktree and run branch while its loop was open. The direct housekeeping call also removed it. Live fixer/referee holds and fresh-envelope preservation failed. The closed-loop, dead-process and full-requeue controls exercised the base behaviour.

**Cold-read disposition.** The open-loop keep rule applies to stale trees as well. A collision with different saved evidence is a failed preservation write. Row-PID and collision fixtures exercise the live-agent and preservation requirements. Verify the PASS close/teardown order and eventual reaping from the tick diff.

## Out of scope

- Any change to what the fix loop, the fixer collection or the referee do, including how the fixer's work reached the worktree on cat-herdr 22. If the worker's reproduction shows a collection fault beyond the reaper, it is a `FOLLOW-UP:` for a later card.
- Guarding the full `requeue-stage.sh`, `repair_mode`, the automatic retry or `ensure_run_worktree`.
- Committing or pinning uncommitted work in a worktree: the reaper still reports a dirty tree and leaves it.
- Refreshing the Homebrew install after landing; that is the operator's routine upgrade.

## Budget

- **Preparation allowance:** 10% of the combined one-attempt estimate, including the shared cold read.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4M cache-inclusive tokens for one worker and verifier attempt: one reproduction of an interleaving, about 60 lines across a Python helper and a bash script, two prose paragraphs, and a verifier that runs the frozen test and nine regressions.

## Dispatch envelope

Worker writes `state/envelopes/227-reaper-spares-fix-loop.json`. Verifier writes `state/verifiers/227-reaper-spares-fix-loop.json`. The worker cites the frozen test red before the change and green after it, the reproduction of the open-loop case on the base, and each regression in criterion 2. The verifier cites, for criterion 3 (a) and (b), the lines of the refusal and of the preservation step.

## Family-specific notes

The Astra worker uses Codex workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`); the Claude verifier runs through `claude -p` outside the worker sandbox, and judges with the same offline commands. The frozen test runs offline without a GUI: temporary directories, fixture Git repositories and stand-in processes only, and no assumption about a `claude -p` or `codex exec` ancestor.
