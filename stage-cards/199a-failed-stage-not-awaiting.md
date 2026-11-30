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
- **Open decisions:** none
- **Cold read:** Codex GPT-6.2 Sol, read-only, 30 November 2026, one read of cards 198, 199 and 199a together (179,307 tokens). Its material findings are folded in below. Seat check the same day: a Codex GPT-6.2 Sol session under workspace-write ran every acceptance command of the three cards (63,272 tokens); the results are recorded beside the criteria.

## Surfacing concern

P-20261130-f645, from emergence-lab stage 171 in run run-20261130-002430: after a reassessed candidate got a verifier FAIL, the reap logged that the run branch was not on `dev`, recorded it as awaiting integration, and so set `integration.state` to `awaiting` on a `verifier_failed` stage. The next `reassess` refused with "resolve the prior integration first", and a further repair had no verifier-only route.

The cause is in the code. `scripts/reap-worktrees.sh` (lines 175 to 187) treats a run tip as safely preserved only when it equals the stage's `wip_commit`. A reassessed repair or oracle candidate is a child of that commit, so the reaper records `awaiting` for it whatever the stage's status. (An evidence-route candidate is the pinned commit itself and is reaped as pinned.) `scripts/lib/reassessment.py` (lines 285 and 286) then refuses any stage whose integration reads `awaiting` or `merged`.

A second consequence matters more. `pc_merge_awaiting` (`scripts/phat-controller.sh`, line 1271) selects every stage whose integration reads `awaiting`, and `pc_merge_awaiting_candidate` (line 1170) does not look at the stage's status. Named, it selects the stage by id alone (line 1280) without checking that its integration reads `awaiting`. A stale record on a failed stage is therefore a way to merge a candidate that failed verification, through a verb `skills/yolo/SKILL.md` lets an attending chat run alone on a conflict-free awaiting integration. This was found by reading the code on 30 November 2026 and reproduced the same day by the frozen test at e9b0a7e: `merge-awaiting` named for a `verifier_failed` stage carrying an `awaiting` record merged its repair candidate into `dev` with a two-parent merge commit, journalled the merge as acted, removed the run worktree and closed the record to `merged`; the scan did the same. Case (e) of the test also reproduces the production log line, `autometta/<stage> is not on dev; recorded as awaiting integration`, after a FAIL on a reassessed repair candidate. On that date no subscriber's state held an `awaiting` record on a stage that was not `completed`. Both places where a PASS records `awaiting` (a held pipeline tail and a base that moved, in `_process_verifier_artefact` in `scripts/tick.sh`) are followed by the transition to `completed`, so a stage that is legitimately awaiting is always `completed`.

The fix loop in `docs/proposals/fix-loop.md` reassesses one stage several times, so it meets this on its second round. This card is split out of card 200 because it stands alone and is worth having whether or not the loop is built.

## Objective

A stage that has not passed verification is never recorded as awaiting or merged, and can never be merged. The reaper writes no integration record for it, `merge-awaiting` refuses any stage that is not `completed` with an `awaiting` record, and `reassess` accepts a failed stage that already carries a stale record and clears it.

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

1. `scripts/reap-worktrees.sh`: `integration.state` is recorded as `awaiting` only for a stage whose status is `completed`. For a `verifier_failed` or `stalled` stage whose run tip is not on the base and is not the pinned `wip_commit`, the reaper leaves the worktree and branch standing, says so, and records nothing. The same holds for the reaper's other write: where a failed stage is pinned at its `wip_commit` and carries a stale `awaiting` record, the reaper today closes that record to `merged` ("is now contained in", the branch after line 187) although nothing merged. For a stage that is not `completed` the reaper writes no integration record of any state, and it removes a stale `awaiting` record it finds on one, saying so.
2. `scripts/phat-controller.sh`: `pc_merge_awaiting_candidate`, and the selection in `pc_merge_awaiting`, refuse any stage whose status is not `completed`, by name and in the scan, with a log line that names the stage and its status. Nothing is merged, pushed or journalled as acted for such a stage. Named or scanned, a stage is merged only if, read under the repo lock, it is `completed` and its integration reads `awaiting`. A refusal exits non-zero, leaves the stage's integration record, its worktree and its state link exactly as they were, and pushes nothing.
3. `scripts/lib/reassessment.py` and `pc_reassessment`: an `awaiting` record on a `verifier_failed` or `stalled` stage no longer refuses a reassessment, and arming the stage deletes that record. A `merged` record refuses as today.
4. `docs/tick-loop.md` and `docs/dependency-graph.md`: where an awaiting integration is described, say that only a stage that passed verification can carry one.
5. `scripts/failed-stage-not-awaiting-contract-smoke.sh`: the frozen test, authored by the orchestrator before dispatch. The worker makes it pass and does not edit its frozen block.
6. `scripts/landing-rebase-smoke.sh`: `overlap_parks_and_controller_merges_smoke` leaves its stage `in_progress`, records `awaiting` by hand and expects `merge-awaiting` to land it, so the guard in Deliverable 2 turns it red. Mark that stage `completed`, with `current_stage` cleared, as the PASS path does, before the `merge-awaiting` call. The function sits outside card 111's frozen block, whose digest (`sha256:069a507688be9bb41bbf6c342348d51e3fc32d3359f1f646f01942bdd253bf9d`) stays unchanged.

## Constraints

A `completed` stage behaves exactly as today everywhere: a PASS whose base has moved still records `awaiting`, a held pipeline tail still records `awaiting`, and `merge-awaiting` still lands it by the head-first rules of cards 194 and 195. Their frozen tests, `scripts/ready-siblings-landing-contract-smoke.sh` and `scripts/tail-liveness-contract-smoke.sh`, stay unchanged and green. The reaper never removes a worktree or branch holding work that is pinned nowhere. `merge-awaiting` reads the stage's status under the repo lock, at the point where it decides to merge, and not from the picture it took before taking the lock. No conflict is resolved headlessly. The run worktree's state link is never staged or committed, and is never removed from a worktree that is left standing. `scripts/tick.sh` changes only if the tick's own call to the reaper has to pass the stage's status. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/failed-stage-not-awaiting-contract-smoke.sh` and it exits 0. Baseline: red on 30 November 2026 at e9b0a7e (exit 1 in 15 seconds) with `FAIL: 199a-failed-stage-not-awaiting: a: (a) the reaper recorded integration 'awaiting' on a verifier_failed stage;a-pinned: (a-pinned) the reaper closed a failed stage's stale awaiting record to merged;c-failed-named: merge-awaiting exited 0 when asked to land the verifier_failed stage 03-failed;c-failed-scan: merge-awaiting exited 0 when asked to land the verifier_failed stage 04-failed;d-stale: (d) reassess refused a verifier_failed stage with a stale awaiting record: reassessment refused: resolve the prior integration first;e: (e) the tick's own reap left integration 'awaiting' on the failed stage before the second reassess`. Run alone, cases `b`, `c-completed` and `d-merged` exit 0 on the base. The frozen test asserts, against throwaway repos:
   - (a) A reap over a `verifier_failed` stage whose run tip is a reassessed candidate records no integration and leaves the worktree and branch standing.
   - (a-pinned) A reap over a `verifier_failed` stage whose run tip is its pinned `wip_commit` and which carries a stale `awaiting` record leaves no integration record: neither `merged` nor the stale `awaiting`.
   - (b) A reap over a `completed` stage whose run tip is not on the base records `awaiting`, as today.
   - (c) `merge-awaiting` refuses a `verifier_failed` or `stalled` stage that carries an `awaiting` record, both when named and in the scan: the refusal exits non-zero, the failed candidate does not reach the base branch, and the stage's integration record, worktree and state link are unchanged. A `completed` stage lands as today, including in a scan that also holds a failed one.
   - (d) `reassess` on a failed stage that carries a stale `awaiting` record is accepted, and the record is gone once the stage is armed. A `merged` record still refuses.
   - (e) After a FAIL on a reassessed candidate, driven through the tick's own reap, a second `reassess` is accepted.
2. Both seats run the regressions and each exits 0. Baseline: all eight exit 0 on 30 November 2026 at e9b0a7e, run one at a time (32, 3, 2, 11, 32, 44, 193 and 107 seconds, in the order listed). Run them with `AUTOMETTA_HOME="$(mktemp -d)"`, because not every one isolates the controller home itself (P-20261126-a2e5), and with `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH"` where the default `python3` lacks `jsonschema`. `bash scripts/retry-after-reap-smoke.sh`, card 163's frozen contract, is red on the base for a reason unrelated to this card and is not a criterion: it fails in under a second, twice, with `FAIL: 163-a-retry-survives-the-reaper: (a) a preserved and reaped attempt was not retried (status stalled)`, because `preserve_failed_work` returns 1 when the run worktree is already gone and the automatic retry then skips. It fails the same way in the throwaway reference. The worker leaves that file untouched and the verifier confirms it fails with the same line as on the base.
   - `bash scripts/reassessment-smoke.sh`
   - `bash scripts/landing-dispatch-smoke.sh`
   - `bash scripts/landing-rebase-smoke.sh`
   - `bash scripts/phat-controller-smoke.sh`
   - `bash scripts/pipeline-pair-smoke.sh`
   - `bash scripts/ready-siblings-ordering-smoke.sh`
   - `bash scripts/ready-siblings-landing-contract-smoke.sh`
   - `bash scripts/tail-liveness-contract-smoke.sh`
3. Verifier judgement, with fixtures of its own. Baseline: not applicable. Reading the diff, the verifier confirms that no path through the reaper, `merge-awaiting` or `reassess` can move the base branch to a tree whose stage is not `completed`. The frozen test does not reach the following, so the verifier checks each and fails the stage on any of them: the status and the integration record are read after the repo lock is taken, shown by changing a stage's status between the scan and the lock; a reap over a failed stage pinned at its `wip_commit` with a stale `awaiting` record leaves no `merged` record; a refusal attempts no push, shown against a fixture with a remote; and the two documentation edits say what the code does. If the verifier finds that `merge-awaiting` merges a run tip that has moved since the head recorded in the integration record, it reports that on a `HARNESS:` line and does not fail this card for it. The cases above are the whole of this criterion: the "no path" reading is judged by the diff and these cases. Anything further the verifier finds is recorded in `additional_findings` as a proposed follow-up with its reproduction and does not fail the stage, unless it breaks one of these cases or criteria 1 and 2. (Closed on 30 November 2026 at the operator's direction after card 199 failed seven times on ever narrower cases; P-20261130-b587.)

## Contract test

- **Test file:** `scripts/failed-stage-not-awaiting-contract-smoke.sh`
- **Assertions digest:** `sha256:30312f7a886d3ffdd0f597f26c0dd20a3b29137e14409a5acb7a39afadf49491`
- **Oracle proof:** Proved at e9b0a7e, before card 199 lands; rerun the red proof once after 199 lands, because case (e) drives the tick's FAIL path. Nine cases, one runnable alone with `bash scripts/failed-stage-not-awaiting-contract-smoke.sh <case>`, or every case starting with a letter (a partial run prints a PASS line distinct from the full one). Tightened after the Codex cold read: the failed-stage (c) cases assert that the refusal exits non-zero (the scan case first scans with only the failed and stalled records, then again beside a completed one), that the stage's integration record is unchanged as JSON, and that the worktree and its state link (same target) stand; (e) asserts no integration record straight after the tick's own reap, before the second `reassess`; and the new case `a-pinned` covers the reaper's `merged` write. Red on the base for the card's reasons: (a) the reaper records `awaiting` on a `verifier_failed` stage whose run tip is a repair candidate; (a-pinned) the reaper closes a pinned failed stage's stale `awaiting` record to `merged`; (c) named and in the scan, `merge-awaiting` exits 0 and merges a `verifier_failed` candidate into `dev` (the hazard, reproduced); (d) `reassess` refuses a stale `awaiting` record with "resolve the prior integration first"; (e) the tick's own reap (`sweep_repo_retention`) records `awaiting` after a FAIL on a reassessed repair candidate. Green on the base, proving the fixtures: (b) the reaper records `awaiting` on a completed stage, `c-completed` lands a completed stage by name, and `d-merged` refuses a merged record and arms the same episode once the record is removed. A throwaway reference (21 lines added and 2 removed: `scripts/reap-worktrees.sh` +9, removing a stale `awaiting` record from a stage that is not completed and recording nothing for an unpinned failed candidate; `scripts/phat-controller.sh` +9 -1, the status and record guard read under the repo lock plus `del(.integration)` on arming; `scripts/lib/reassessment.py` +1 -1; `scripts/landing-rebase-smoke.sh` +2) passed all nine cases in 19 seconds, and `reassessment-smoke`, `landing-rebase-smoke` and `phat-controller-smoke` exited 0 there. Reverting each piece alone turned its own case red: the unpinned reaper guard (a), the stale-record removal (a-pinned), the `reassessment.py` change (d-stale), the record deletion on arming (d-stale), the `merge-awaiting` guard (both failed-stage (c) cases), a refusal that exits 0 (both failed-stage (c) cases), and a refusal line that omits the status (both failed-stage (c) cases). In the first reference round `landing-dispatch-smoke`, `pipeline-pair-smoke`, `ready-siblings-ordering-smoke`, `ready-siblings-landing-contract-smoke`, `tail-liveness-contract-smoke` and `preserve-failed-work-smoke` also exited 0; `landing-rebase-smoke` was red until its fixture change (Deliverable 6), with card 111's digest unchanged. The reference was discarded and nothing from it is in the tree.

## Out of scope

- The fixer role and its verbs (cards 200 and 200a) and the tick-driven loop (card 201).
- The landing rules for a `completed` stage, pipeline pairs and ready siblings.
- Repairing any subscriber's state by hand. None needs it on 30 November 2026.
- Clearing a stale integration record when a stage is requeued (P-20261127-6383, P-20261128-f929). This card stops such a record being merged; it does not remove it at requeue.
- Whether `merge-awaiting` should refuse a `completed` stage whose run tip has moved since its recorded head. The cold read raised it; it is not decided here.
- The meaning of the failure cap.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 10M cache-inclusive tokens for one worker and verifier attempt, against a fleet median of 7.8M per landed stage for a Sol worker under an Opus 5.5 verifier. The verifier's clock covers the regressions in criterion 2, which take about seven minutes on their own, and the fixtures criterion 3 asks for.

## Dispatch envelope

Worker writes `state/envelopes/199a-failed-stage-not-awaiting.json`. Verifier writes `state/verifiers/199a-failed-stage-not-awaiting.json`. The worker cites the output of the frozen test, red before the change and green after it, and of each regression in criterion 2, and says whether `scripts/tick.sh` needed an edit and why.

## Family-specific notes

The Codex worker runs under workspace-write, which cannot write git metadata: the frozen test builds its commits and worktrees in throwaway repos under its own temporary directory. The frozen test and the regressions export a temporary `AUTOMETTA_HOME`, start no agent, and need no network and no GUI. The frozen tests named in criterion 2 need a Python with `jsonschema` and `yaml`, which they find themselves.
