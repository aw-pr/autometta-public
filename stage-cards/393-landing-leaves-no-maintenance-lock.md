# Stage card 393: A landing leaves no stale maintenance lock

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/393-landing-leaves-no-maintenance-lock
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261211-d2da
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 388-landing-subject-from-card
- **Scope:** scripts/tick.sh, scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium for one git option at six named call sites. Opus 5.6 independently checks that no other git command in the tick moves.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at 323edcfa; findings folded in at d5e95105: the packing promise is limited to landings that merge, the `git update-ref` landing is a residual risk, and `landing_lock` is no longer called race-free. The prerequisite was named at be389b0b.

## Surfacing concern

A stale, empty `.git/objects/maintenance.lock` makes git's automatic maintenance skip a repository silently, for good. Eleven checkouts on this machine gained one between August and December 2026, and the live checkout reached 484,308 loose objects.

The tick causes it. `git commit` starts `git maintenance run --auto --detach` in the directory it runs in. On a PASS the tick commits in the run worktree, fast-forwards the base and removes the worktree within about a second. When the store holds enough loose objects, the detached repack is still running. Its next child process fails with `Unable to read current working directory`. In a process with no locale, which is how launchd runs the fleet tick, the maintenance process then dies without releasing its lock. With a locale set it reports the error and releases the lock, so the fault does not show in an operator's shell.

Evidence at `dd62d7bc` with git 2.56.1 on macOS:

- Ten of the eleven locks were created within about a second of a tick landing in the same repository. Each has a new pack beside it and a pack index that was never updated, which is what the reproduction leaves.
- On a copy of a real clone's `.git`, with no locale, the sequence left the lock in 2 of 2 runs. With maintenance off for the commit it left none in 2 of 2, and the merge's own maintenance took 11,677 loose objects to 0.

## Objective

A landing leaves no `objects/maintenance.lock` behind. Where it moves the base with `git merge`, because the base is checked out in the main checkout or another worktree, that merge still lets git pack the repository.

## Inputs (read these in your own context)

- `scripts/tick.sh`: `_process_verifier_artefact`, `commit_stage_work`, `rebase_disjoint_run_branch`, `pipeline_prepare_tail_rebase` and `finalize_run_worktree`
- `scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/tick.sh`: these six git commands, all run inside a run worktree, start no automatic maintenance. `git -c maintenance.auto=false` on each command is enough.

   | Function | Command |
   |---|---|
   | `_process_verifier_artefact` | the `git commit` of accepted worker output |
   | `commit_stage_work` | the `git commit` that preserves work |
   | `rebase_disjoint_run_branch` | `git rebase` onto the base tip |
   | `rebase_disjoint_run_branch` | `git rebase --abort` |
   | `pipeline_prepare_tail_rebase` | `git rebase` onto the base branch |
   | `pipeline_prepare_tail_rebase` | `git rebase --abort` |

## Constraints

- Both `git merge --ff-only` commands in `finalize_run_worktree` stay as they are. They run in a checkout that outlives the landing, and after this change their maintenance is the only packing a landing starts. The `git update-ref` branch of the same function also stays as it is.
- The setting reaches only the six commands. Do not export it, write it to any repository's git config, or set it for the whole tick.
- The tick runs no `gc`, `repack`, `prune` or `maintenance` command of its own, and neither removes nor waits for a lock.
- Commit authors, messages, trailers, hooks and exit handling at the six call sites do not change.
- No documentation changes. `docs/setup.md`, "Object store", stays true.
- British English, no em dashes.

## Checks

- red: bash scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh
- green: bash scripts/landing-rebase-smoke.sh
- green: bash scripts/tail-rebase-stash-smoke.sh
- green: bash scripts/preserve-failed-work-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/ready-siblings-landing-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/tail-liveness-contract-smoke.sh
- green: bash scripts/enqueue-tick-smoke.sh
- green: bash scripts/tick-stops-leaving-loose-objects-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0 on the candidate. The frozen cases are:
   - `landing_lock`: one real fire of `scripts/tick.sh` lands a stage in a repository holding 12,000 loose objects, with no locale set. Afterwards the worktree is gone, no `objects/maintenance.lock` remains and the loose object count has more than halved.
   - `pass_commit`: a real landing fire starts no automatic maintenance from the run worktree and at least one from the main checkout.
   - `preserve_commit`, `landing_rebase`, `landing_rebase_abort`, `tail_rebase`, `tail_rebase_abort`: the named call site starts none from the run worktree.
2. The verifier reads `git diff` against the recorded dispatch base. It confirms that `scripts/tick.sh` changes only at the six commands in Deliverable 1, that `finalize_run_worktree` is unchanged, and that every other Constraint holds, citing the line for each. The listed cases are the whole of criterion 1. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or a Constraint.

## Contract test

- **Test file:** `scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh`
- **Assertions digest:** `sha256:21333f68f8eee6f303694ed741eebb91a9e284f41f211b398863df75d999f76f`
- **Oracle proof:** On `dd62d7bc` the smoke exits 1 at `landing_lock: objects/maintenance.lock is still there after the landing`, on the host in 10 of 10 runs and in the Codex sandbox. The fixture makes the repack slow but does not synchronise it with the worktree's removal: in one traced run on this host the worktree went 0.7 seconds after the commit and the repack next needed its directory at 16 seconds. The other six cases are the deterministic proof. Run alone, each of them exits 1 at `git started automatic maintenance 1 time(s) from the run worktree (want 0)`. Every case first asserts that its landing, preservation, rebase or abort really ran. A stand-in of six one-option edits passes all seven cases on the host and in the sandbox. Restoring any one of the six edits turns only that call site's case red among the six, and switching maintenance off for the merge as well turns `pass_commit` red at `the merge in the main checkout started no maintenance`. Author scratch, not committed.
- **Residual risk:** `landing_lock` was seen red on the base only on this macOS host. A green `landing_lock` on the base on another host, or at another speed, does not clear the card: judge the candidate on all seven cases. When the base is checked out nowhere, `finalize_run_worktree` lands through `git update-ref`, which starts no maintenance, so this card does not pack a repository that only the tick touches and that lands that way. Before this card the only maintenance such a landing started was the PASS commit's, in the run worktree. That packed the store only if it finished before the worktree was removed, and otherwise it could leave the lock. The other six cases count maintenance starts in git's own trace, so they do not depend on host, speed or locale. The merge into a base checked out in a second worktree is covered by criterion 2 alone. With git 2.56.1 a rebase that replays commits starts no maintenance; one that finds the branch up to date, or an abort, does. The two rebase cases therefore use an up-to-date branch.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, stand-in and mutants ran. The regression rehearsal ran 22 existing smokes one at a time on the base and the stand-in: 21 exit 0 on both, and `retry-after-reap-smoke.sh` exits 1 on both at `(a) a preserved and reaped attempt was not retried`, so it is not a Check. Usage is the parent's.

## Out of scope

- Clearing locks that already exist. That is an operator step: `docs/setup.md`, "Object store".
- The locale in `templates/launchagent.plist.tpl`. Setting one would release the lock but the repack would still fail.
- A worker's or fixer's own commits in a run worktree.
- The `promo-flow` lock of 14 August 2026. It predates run worktrees and is unexplained.
- `scripts/phat-controller.sh`, and any doctor or heartbeat check for a stale lock.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2.5M cache-inclusive tokens for one worker and verifier attempt combined. Six one-option edits with a ready oracle. Up to nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and last line. The verifier also records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

The Checks are offline and use temporary directories. The Codex sandbox can run git's detached maintenance, so no seat gap is declared. The new smoke takes about 40 seconds when it passes.
