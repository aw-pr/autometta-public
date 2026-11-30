# Stage card 199a: A stage that failed verification is never awaiting integration

## Metadata

- **Authored:** 2026-11-30
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/199a-failed-stage-not-awaiting
- **Proposal:** P-20261130-f645
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 1
- **Depends on:** 199-contract-check-fails-attempt
- **Dispatch:** serial
- **Pairing rationale:** The reaper, `merge-awaiting` and the reassessment check are harness core on the landing path, so the worker sits at the frontier-reasoning tier. GPT Sol workers under a Claude verifier have the best first-pass record in the fleet's cost logs (GPT-6.1 Sol with an Opus 5.5 verifier passed 32 of 39 stages first time), and the change is three narrow guards, so medium effort is enough. Opus 5.5 at high because the verifier has to satisfy itself that no path merges an unverified tree.
- **Open decisions:**
  1. The frozen test is not yet authored or digested (`autometta-oracle`, before queueing).
  2. Baselines, the seat check and the cold read by the other family are pending (`autometta-card-review`).
  3. How a stage that already carries a stale record is repaired. Recommended: `reassess` accepts it and deletes the record as it arms the stage, so no one-off clean-up is needed and the record cannot be merged meanwhile.

## Surfacing concern

P-20261130-f645, from emergence-lab stage 171 in run run-20261130-002430: after a reassessed candidate got a verifier FAIL, the reap logged that the run branch was not on `dev`, recorded it as awaiting integration, and so set `integration.state` to `awaiting` on a `verifier_failed` stage. The next `reassess` refused with "resolve the prior integration first", and a further repair had no verifier-only route.

The cause is in the code. `scripts/reap-worktrees.sh` (lines 175 to 187) treats a run tip as safely preserved only when it equals the stage's `wip_commit`. A reassessed candidate is a child of that commit, so the reaper records `awaiting` for it whatever the stage's status. `scripts/lib/reassessment.py` (lines 285 and 286) then refuses any stage whose integration reads `awaiting` or `merged`.

A second consequence matters more. `pc_merge_awaiting` (`scripts/phat-controller.sh`, line 1271) selects every stage whose integration reads `awaiting`, and `pc_merge_awaiting_candidate` (line 1170) does not look at the stage's status. A stale record on a failed stage is therefore a way to merge a candidate that failed verification, through a verb `skills/yolo/SKILL.md` lets an attending chat run alone on a conflict-free awaiting integration. This was found by reading the code on 30 November 2026 and has not been reproduced. On that date no subscriber's state held an `awaiting` record on a stage that was not `completed`. Both places where a PASS records `awaiting` (a held pipeline tail and a base that moved, in `_process_verifier_artefact` in `scripts/tick.sh`) are followed by the transition to `completed`, so a stage that is legitimately awaiting is always `completed`.

The fix loop in `docs/proposals/fix-loop.md` reassesses one stage several times, so it meets this on its second round. This card is split out of card 200 because it stands alone and is worth having whether or not the loop is built.

## Objective

A stage that has not passed verification never carries an awaiting integration. The reaper does not record one for it, `merge-awaiting` refuses any stage that is not `completed`, and `reassess` accepts a failed stage that already carries a stale record and clears it.

## Inputs (read these in your own context)

- `scripts/reap-worktrees.sh`
- `scripts/phat-controller.sh` (`pc_merge_awaiting`, `pc_merge_awaiting_candidate`, `pc_reassessment`)
- `scripts/lib/reassessment.py`
- `scripts/tick.sh` (`finalize_run_worktree`, `push_awaiting_run_branch`, `pipeline_tail_landing_hold_reason`, and where the tick calls the reaper)
- `docs/tick-loop.md` (Pipeline pairs, and the lifecycle notices list)
- `docs/dependency-graph.md` (Head-first landing)
- `scripts/reassessment-smoke.sh`
- `scripts/retry-after-reap-smoke.sh`
- `scripts/landing-rebase-smoke.sh`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/reap-worktrees.sh`: `integration.state` is recorded as `awaiting` only for a stage whose status is `completed`. For a `verifier_failed` or `stalled` stage whose run tip is not on the base and is not the pinned `wip_commit`, the reaper leaves the worktree and branch standing, says so, and records nothing.
2. `scripts/phat-controller.sh`: `pc_merge_awaiting_candidate`, and the selection in `pc_merge_awaiting`, refuse any stage whose status is not `completed`, by name and in the scan, with a log line that names the stage and its status. Nothing is merged, pushed or journalled as acted for such a stage.
3. `scripts/lib/reassessment.py` and `pc_reassessment`: an `awaiting` record on a `verifier_failed` or `stalled` stage no longer refuses a reassessment, and arming the stage deletes that record. A `merged` record refuses as today.
4. `docs/tick-loop.md` and `docs/dependency-graph.md`: where an awaiting integration is described, say that only a stage that passed verification can carry one.
5. `scripts/failed-stage-not-awaiting-contract-smoke.sh`: the frozen test, authored by the orchestrator before dispatch. The worker makes it pass and does not edit its frozen block.

## Constraints

A `completed` stage behaves exactly as today everywhere: a PASS whose base has moved still records `awaiting`, a held pipeline tail still records `awaiting`, and `merge-awaiting` still lands it by the head-first rules of cards 194 and 195. Their frozen tests, `scripts/ready-siblings-landing-contract-smoke.sh` and `scripts/tail-liveness-contract-smoke.sh`, stay unchanged and green. The reaper never removes a worktree or branch holding work that is pinned nowhere. No conflict is resolved headlessly. The run worktree's state link is never staged, committed or removed. `scripts/tick.sh` changes only if the tick's own call to the reaper has to pass the stage's status. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/failed-stage-not-awaiting-contract-smoke.sh` and it exits 0. Baseline: pending. The frozen test asserts, against throwaway repos:
   - (a) A reap over a `verifier_failed` stage whose run tip is a reassessed candidate records no integration and leaves the worktree and branch standing.
   - (b) A reap over a `completed` stage whose run tip is not on the base records `awaiting`, as today.
   - (c) `merge-awaiting` refuses a `verifier_failed` stage that carries an `awaiting` record, both when named and in the scan, and the base branch does not move. It lands a `completed` stage as today.
   - (d) `reassess` on a failed stage that carries a stale `awaiting` record is accepted, and the record is gone once the stage is armed. A `merged` record still refuses.
   - (e) After a FAIL on a reassessed candidate, driven through the tick's own reap, a second `reassess` is accepted.
2. Both seats run the regressions and each exits 0. Baseline: pending for each. Run them with `AUTOMETTA_HOME="$(mktemp -d)"`, because not every one isolates the controller home itself (P-20261126-a2e5).
   - `bash scripts/reassessment-smoke.sh`
   - `bash scripts/retry-after-reap-smoke.sh`
   - `bash scripts/landing-dispatch-smoke.sh`
   - `bash scripts/landing-rebase-smoke.sh`
   - `bash scripts/phat-controller-smoke.sh`
   - `bash scripts/pipeline-pair-smoke.sh`
   - `bash scripts/ready-siblings-ordering-smoke.sh`
   - `bash scripts/ready-siblings-landing-contract-smoke.sh`
   - `bash scripts/tail-liveness-contract-smoke.sh`
3. Verifier judgement. Baseline: not applicable. Reading the diff and driving fixtures of its own, the verifier confirms that no path through the reaper, `merge-awaiting` or `reassess` can move the base branch to a tree whose stage is not `completed`.

## Contract test

- **Test file:** `scripts/failed-stage-not-awaiting-contract-smoke.sh`
- **Assertions digest:** `pending (autometta-oracle, before queueing)`
- **Oracle proof:** `pending`

## Out of scope

- The fixer role and its verbs (cards 200 and 200a) and the tick-driven loop (card 201).
- The landing rules for a `completed` stage, pipeline pairs and ready siblings.
- Repairing any subscriber's state by hand. None needs it on 30 November 2026.
- The meaning of the failure cap.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 8M cache-inclusive tokens for one worker and verifier attempt, against a fleet median of 7.8M per landed stage for a Sol worker under an Opus 5.5 verifier.

## Dispatch envelope

Worker writes `state/envelopes/199a-failed-stage-not-awaiting.json`. Verifier writes `state/verifiers/199a-failed-stage-not-awaiting.json`. The worker cites the output of the frozen test, red before the change and green after it, and of each regression in criterion 2, and says whether `scripts/tick.sh` needed an edit and why.

## Family-specific notes

The Codex worker runs under workspace-write, which cannot write git metadata: the frozen test builds its commits and worktrees in throwaway repos under its own temporary directory. The frozen test and the regressions export a temporary `AUTOMETTA_HOME`, start no agent, and need no network and no GUI. The frozen tests named in criterion 2 need a Python with `jsonschema` and `yaml`, which they find themselves.
