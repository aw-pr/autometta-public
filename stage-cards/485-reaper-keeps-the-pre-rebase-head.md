# Stage card 485: The reaper keeps the head from before the rebase

## Metadata

- **Authored:** 2026-12-28
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/485-reaper-keeps-the-pre-rebase-head
- **Source:** Weekly review, 28 December 2026. Operator, asked whether to approve the fourteen proposals listed by id: "yes approve those 14".
- **Proposal:** P-20261227-5a53
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 488-landing-smoke-runs-in-groups
- **Scope:** scripts/reap-worktrees.sh, docs/tick-loop.md, scripts/reaper-keeps-the-pre-rebase-head-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), so Astra 6.3 takes one record in one script at medium effort. Opus 5.6 judges from the other family that no other record moves.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 28 December 2026, at 37a40af8; findings folded in

## Surfacing concern

When dev has moved, the tick rebases a verified stage and records two commits: `integration.head`, the head from before the rebase, and `integration.rebased_tip`. If dev cannot be moved, the record is left `awaiting`. When a person then merges the run branch by hand, the next sweep of `scripts/reap-worktrees.sh` closes the record to `merged` with a new one. That record gives the run tip as `head` and null for `rebased` and `rebased_tip`, so the head from before the rebase is lost and the rebase is no longer on record. Card 472 fixed the records the tick writes and left this one out of scope.

Reproduced at `c9a50f9c` with a real fire that parked the landing, a merge by hand and the real reaper.

## Objective

A rebased stage whose record the reaper closes still names the head from before the rebase and the rebased tip.

## Inputs (read these in your own context)

- `scripts/reaper-keeps-the-pre-rebase-head-contract-smoke.sh` (frozen). Read it first.
- `scripts/reap-worktrees.sh`: `consider`, from `run_branch=` to "integration closed out".
- `scripts/tick.sh`: only `integration_record` and `record_stage_integration`.
- `docs/tick-loop.md`: the paragraph that begins "**Reaping.**".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/reap-worktrees.sh`: the record written when an `awaiting` stage is found contained in its base.

| The `awaiting` record | The run branch | `head` in the closed record | `rebased`, `rebased_tip` |
| --- | --- | --- | --- |
| has a `rebased_tip` | is at that tip | the recorded `head` | as recorded |
| has a `rebased_tip` | has moved since | the run tip, as today | null, as today |
| has none | any | the run tip, as today | null, as today |

   The other fields are written as today.
2. `docs/tick-loop.md`: one sentence in the "Reaping" paragraph that says what the closed record keeps, and when.
3. `scripts/reaper-keeps-the-pre-rebase-head-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- What the reaper removes, leaves standing or prints does not change, and neither does a stage's `commit`.
- `--dry-run` still writes no integration record and no other state.
- No change to `scripts/tick.sh`, `scripts/phat-controller.sh`, the schema or any other frozen test. Rows already written are not migrated.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/reaper-keeps-the-pre-rebase-head-contract-smoke.sh
- green: bash scripts/reaper-keeps-the-pre-rebase-head-contract-smoke.sh not-rebased
- green: bash scripts/reaper-keeps-the-pre-rebase-head-contract-smoke.sh branch-moved
- green: bash scripts/rebased-stage-names-its-landed-commit-contract-smoke.sh
- green: bash scripts/failed-stage-not-awaiting-contract-smoke.sh
- green: bash scripts/stale-awaiting-without-worktree-contract-smoke.sh
- green: bash scripts/reap-fix-loop-contract-smoke.sh
- green: bash scripts/preserve-failed-work-smoke.sh
- green: bash scripts/state-branch-smoke.sh
- green: bash scripts/reassessment-smoke.sh
- green: bash scripts/merge-awaiting-recovery-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **Both commits are kept (P-20261227-5a53).** `fast-forward` and `merge-commit`: after a merge by hand, the reaper's record has the `head`, `rebased` and `rebased_tip` of the `awaiting` record.
2. **What stays.** `not-rebased` and `branch-moved`: the second and third rows of the table. `rebased` and `rebased_tip` are JSON null there, not false or missing. Every case finds `state.yaml` unchanged after a dry run, the stage's `commit` unchanged and the worktree collected. Checks 4 to 11 pass.
3. **By reading.** The verifier compares the sentence in `docs/tick-loop.md` with the table.
4. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD` and `git status --short --untracked-files=all`. Outside `state/`, only the Scope paths changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/reaper-keeps-the-pre-rebase-head-contract-smoke.sh`
- **Assertions digest:** `sha256:58c62c5b7421aafc3e29b782282035709e59e66bd206d2cfabaad09bfc2ee873`
- **Oracle proof:** At `c9a50f9c` Check 1 exits 1 at `fast-forward: integration.head`, which is the run tip and not the recorded head. `merge-commit` alone fails at the same assertion. `not-rebased` and `branch-moved` are controls and pass on the base. All four pass on a disposable stand-in of five lines. Eleven single changes to it, among them `rebased: false`, missing fields and a dry run that writes the record, each turned the case for their rule red. Author scratch, not committed.
- **Residual risk:** A person who adds a commit to the run branch before merging it still loses the earlier head, as today.
- **Neighbours left out:** Checks 4 to 11 are the smokes that run this script or read the record it closes. `scripts/automatic-retry-after-reap-contract-smoke.sh` and `scripts/stacked-start-contract-smoke.sh` also reach it and exit 0 on the stand-in; they stay out to keep a run of the Checks short. The others strict lint names share only a landed card with one of these files.
- **Preparation receipt:** Harness card. The fault was reproduced first. Base red, stand-in, mutants and regression rehearsal done. Usage recorded by the parent.

## Out of scope

- P-20261228-8a25, a tick that dies between the rebase and the record. A real fire does not reach the record the proposal describes: the verifier-tree guard stalls the stage first, as `verifier_changed_tree`. That is a different fault and needs its own decision.
- An index flag the reaper clears in a run worktree before it looks at `--dry-run`. That is existing behaviour.
- A stage the reaper records as `awaiting` for the first time, which has no earlier record to keep.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair. Comparable: 288-stale-awaiting-without-worktree, a change of the same size to the same script, measured 3,134,919 tokens. First attempt and up to nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the run worktree, and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit and the printed result line for each. A Check that times out on a busy host is run again alone, and both runs are recorded. Leave the change uncommitted. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash, Git, jq, yq and Python 3. Everything runs offline in throwaway repositories. No Check reads the process table or opens a socket.
