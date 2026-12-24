# Stage card 364: Refuse a requeue that would delete unpinned work

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/364-requeue-keeps-unpinned-work
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261222-b0ee
- **Capabilities:** orchestration
- **Path claims:** scripts/requeue-stage.sh, skills/autometta-requeue/SKILL.md, scripts/requeue-keeps-unpinned-work-contract-smoke.sh, scripts/auto-retry-smoke.sh, stage-cards/161-the-tick-retries-a-dead-worker-once.md, scripts/ready-siblings-landing-contract-smoke.sh, stage-cards/194-ready-siblings-land-in-order.md, scripts/fix-round-ceiling-contract-smoke.sh, stage-cards/228-fix-round-ceiling.md
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 for one guard in one shell script. Opus 5.6 independently checks that nothing is lost and that ordinary requeues still pass.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at b40a03f; one blocker, decided by the orchestrator: a pin is a ref that survives the requeue. Folded in with full SHAs, two unpinned commits, another worktree's HEAD, unreadable history and what a refusal is checked to leave alone.

## Surfacing concern

`scripts/requeue-stage.sh` force-removes the run worktree and deletes the run branch. Its only guard, exit 5, looks at ignored files, and only when no `wip_commit` is recorded. At `bd5202ad` a requeue over an edited tracked file, a staged file, an untracked file or an unpinned commit exits 0 and the work is gone. The tick has its own guard, `run_worktree_holds_unpinned_work` in `scripts/tick.sh`, but calls it only when it cuts a worktree, after a requeue has already removed the old one.

## Objective

A requeue refuses, before it changes anything, while the stage's run worktree or run branch holds work that no surviving ref carries.

## Inputs (read these in your own context)

- `scripts/requeue-keeps-unpinned-work-contract-smoke.sh` (frozen). Read it first.
- `scripts/requeue-stage.sh`.
- `scripts/tick.sh`: `run_worktree_holds_unpinned_work`, `preserve_failed_work` and `auto_retry_dead_workers`, to read only.
- `skills/autometta-requeue/SKILL.md`.

## Deliverables

1. `scripts/requeue-stage.sh`: before the ignored-file check and before any removal, look for unpinned work using the table. If there is any, exit 5, name each file or commit, and name both ways on: `phat-controller.sh preserve`, and `--discard`. Print each unpinned commit's full SHA, because `preserve` declines a missing worktree or a detached head and the operator then pins the commit by hand. With `--discard`, list the same items and go on. Update the header comment.
2. `skills/autometta-requeue/SKILL.md`: extend the exit 5 passage in Procedure to uncommitted, untracked and unpinned committed work. Remove the claim that the WIP inside the worktree is discarded.
3. This card authorises one amendment to each of three frozen blocks. Each block requeues over work that no other ref carries and expects a plain requeue to succeed, which this card refuses.
   - `scripts/auto-retry-smoke.sh` (card 161), case (m): `"$script_dir/requeue-stage.sh" "$a" "$stage"` becomes `"$script_dir/requeue-stage.sh" --discard "$a" "$stage"`. It still proves that an operator requeue resets `auto_retries`.
   - `scripts/ready-siblings-landing-contract-smoke.sh` (card 194), row L14: in the `requeue` helper `--keep-budget "$repo" "$1"` becomes `--keep-budget "${@:2}" "$repo" "$1"`, and L14 calls `requeue 03-tail --discard`. It still proves that a tail dispatched again outside its pair lands without waiting for its old head.
   - `scripts/fix-round-ceiling-contract-smoke.sh` (card 228), `requeue_and_rounds`: `--keep-budget "$repo" "$stage"` becomes `--keep-budget --discard "$repo" "$stage"`. It still proves that a requeue keeps `fixer_round` and clears the live fixer fields.
4. `stage-cards/161-the-tick-retries-a-dead-worker-once.md`, `stage-cards/194-ready-siblings-land-in-order.md` and `stage-cards/228-fix-round-ceiling.md`: set each `Assertions digest` line to the new digest. Append `## Amendment, <day> <month> <year>`, in the form of card 206's, naming card 364, P-20261222-b0ee, the operator's approval on 22 December 2026 ("Approve non-policy, report after"), the case (`(m)`, `L14` or `requeue_and_rounds`) and its change, what it still proves, and both digests. On card 228 the heading is `### Amendment, <day> <month> <year>`, inside `## Orchestrator amendment for stage 359`, because card 359's frozen test looks for the current digest in that section.

| Card | Before | After |
| --- | --- | --- |
| 161 | `sha256:adde7059e0ea9d98c9b53cf207b6c02536778e87b88b38445d9b58ff50a96371` | `sha256:5985c8500831869b9da97ecb977fba195f13c13d0a9f48a7b408108351de599b` |
| 194 | `sha256:80898b9b7af1d00c2e5bb56affb4a9626af612f9fbb656a645fd44e54a19922b` | `sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e` |
| 228 | `sha256:d3d4be60a1c6bcaf8bd6ca89e0d03c15bd4a35c07afc793c89a1b7c22e6687c5` | `sha256:54a824c02e74acab1918a99305dd6328bf79eb6e69e2c0fc068ebd19ba3f503e` |

### What counts as unpinned

| Found | Result |
| --- | --- |
| Modified, staged or untracked files in the run worktree, outside `state`, whether or not a `wip_commit` is recorded | Refuse |
| A commit reachable from the run worktree's HEAD or the run branch, and from no surviving ref | Refuse, naming every such commit by its full SHA |
| The worktree directory exists but git cannot read its status | Refuse, naming the directory |
| Git cannot list the refs or walk the history | Refuse, naming the run branch |
| Ignored files | The existing check, unchanged |
| The same commit on a surviving ref: the base branch, a `wip/` ref, any other ref | Pinned |
| No worktree and no run branch, or a clean worktree on the dispatch base | Nothing to lose |

A surviving ref is one the requeue does not delete. `remove_worktree_and_branch` deletes three things, and none of them is a pin:

- the run worktree, with its HEAD;
- the run branch, `refs/heads/autometta/<stage>`;
- the stage's stacked snapshot, `refs/autometta/stacked/<stage>`. Another stage's snapshot survives and counts.

No worktree's HEAD is a pin either, the main checkout's included: the next checkout there drops the commit. `git rev-list --all` counts HEADs, and `--glob=refs/` does not.

## Constraints

- `--force` and `--keep-budget` do not lift the refusal. Only `--discard` does.
- `--worktree-only` keeps its behaviour: its callers have already settled the work.
- A refusal leaves the state file, every envelope, the bytes of every file in the run worktree, its index and status, all refs and the worktree list as they were. That is what "before it changes anything" means here.
- Refuse, never pin: pinning stays with `preserve`. No change to `scripts/tick.sh` or `scripts/phat-controller.sh`.
- Nothing else in the frozen block of card 161, 194 or 228 changes.

## Checks

- red: bash scripts/requeue-keeps-unpinned-work-contract-smoke.sh
- green: bash scripts/requeue-keeps-unpinned-work-contract-smoke.sh controls
- green: bash scripts/preserve-failed-work-smoke.sh
- green: bash scripts/auto-retry-smoke.sh
- green: bash scripts/ready-siblings-landing-contract-smoke.sh
- green: bash scripts/fix-round-ceiling-contract-smoke.sh
- green: bash scripts/overtaken-smokes-contract-smoke.sh owners
- green: bash scripts/requeue-handoff-guidance-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all eight Checks from the checkout root. Named cases belong to Check 1.

1. **Unpinned work is kept (P-20261222-b0ee).** `tracked`, `staged`, `untracked`, `after_pin`, `commits`, `stacked_ref`, `other_head`, `unwalkable` and `unreadable` exit 5, name what they found and change nothing.
2. **The operator can still drop it.** `discard` requeues and lists what it dropped.
3. **Ordinary requeues pass.** Check 2: `clean`, `absent`, `preserved`, `other_ref`, `landed`, `removal_only` and `ignored`. Checks 3 to 8 stay green.
4. **Guidance.** `guidance` finds the refusal in the skill's Procedure and no claim that the work is discarded.
5. **The amendments are recorded.** `owners` finds each block changed only as Deliverable 3 says, and the digest and dated note on each owning card. `bash scripts/check-contract-test-gate.sh --verify-card <card> --base <dispatch-base-sha>` exits 0 for all three owning cards.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base. Only claimed paths changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/requeue-keeps-unpinned-work-contract-smoke.sh`
- **Assertions digest:** `sha256:9d3c050185a243cbd50a35acb0e2a6e7d4eda5d7f69d4f0b63a7ecd1de320e45`
- **Oracle proof:** At `6d9fa90d`, Check 1 exits 1. First failure, `tracked: requeue exited 0, not 5, over unpinned work`. `staged`, `untracked`, `after_pin`, `commits`, `stacked_ref`, `other_head` and `unwalkable` fail the same way, `unreadable` exits 128 with no message, `discard` lists nothing, `guidance` finds no such passage and `owners` finds case (m) not amended. The other seven cases are controls and pass on the base. All 19 pass on a disposable stand-in. Thirty altered stand-ins each turned their named case red, covering every row of the table, both flags, each ref the requeue deletes, each control and each amendment.
- **Residual risk:** `retry-after-reap-smoke.sh` and `budget-fail-closed-smoke.sh` stop early on the base, so their later requeue calls were read, not run. A file git cannot stage stays in the worktree after `preserve`, so the tick's one automatic retry of that stage is refused, and logged, on each fire until somebody acts. Before, the file was deleted. A run worktree whose `state` is a real directory is not detected.
- **Preparation receipt:** Harness card. Seats checked, claims closed over every caller of the script, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

The tick's own guard, the reaper, bulk repair's log wording, a real `state` directory in the run worktree, and `docs/dispatch-contract.md`, which card 363 owns.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for one guard and one skill passage. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence or a test altered beyond Deliverable 3 fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. Subscribers and homes are disposable. No network or live credentials.

### Amendment, 23 December 2026

Card 436 (P-20261222-782d, approved on 23 December 2026 under the operator's words, "yes to the ten frozen blocks and 391 and approced all you list"). The operator also approved this follow-up on 23 December 2026 with "Take your recondations on those two approved." In `scripts/requeue-keeps-unpinned-work-contract-smoke.sh`, the second digest pinned by `owners` for card 228 moves from `sha256:54a824c02e74acab1918a99305dd6328bf79eb6e69e2c0fc068ebd19ba3f503e` to `sha256:5fa1de6c6ba5879f9b6feff227b4cc5fc59b78c0b636715487d253047c3d4985`, following card 436's four assertion repairs. The comment records that amendment. The `owners` case still proves that card 228's requeue test has the recorded amendments and digest, along with the recorded amendments and digests of cards 161 and 194.

Digest before `sha256:a965abab4b8d64dc0534e24915839228cc2e4910c5f8d5c386f0c116fffd84e6`. Digest after `sha256:9d3c050185a243cbd50a35acb0e2a6e7d4eda5d7f69d4f0b63a7ecd1de320e45`.
