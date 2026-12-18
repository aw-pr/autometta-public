# Stage card 269: An idle tick fire writes nothing to the object store

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/269-tick-stops-leaving-loose-objects
- **Proposal:** P-20261128-90ad
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. The change is one function in the tick's state-snapshot path and a short docs paragraph; the cases are exact, so medium worker effort and no frontier tier.
- **Open decisions:** none
- **Cold read:** GPT-6.2 Sol (Codex, read-only) on 11 December 2026, pooled with batch 262 to 271. Known-red verdicts made "same kind of first failure", with `tick-cost-smoke.sh` timing never deciding the stage (Constraints, criterion 2). Partial capture failure ruled unchanged from today (Constraints). The minor evidence gaps (envelope content, docs placement and safety condition) assigned to criterion 2.

## Surfacing concern

On 11 December the autometta checkout held 484,308 loose objects (4.3 GiB) against 6,753 packed, and every subscriber gains about 1,000 a day. The source is `commit_state_branch` in `scripts/tick.sh`. On every fire it force-adds the raw `state/state.yaml` and `state/budget.json` to its throwaway index and runs `git write-tree` before the card 114 short-circuit decides there is nothing to commit. An idle fire therefore leaves four unreachable objects behind: the raw state.yaml blob (about 200 KB in this checkout), the raw budget.json blob, the `state/` tree and the root tree. Plumbing never triggers git's auto maintenance, so nothing in the tick ever packs or prunes them.

Diagnosis, read-only on 11 December:

- In the live checkout, 90 loose objects were written in the two hours before 07:35 UTC, all by tick fires about six minutes apart. Each fire wrote exactly the four objects above; the only extras were two state-branch commits. A sample of 299 objects older than 30 days gave the same mix (280 were the same four shapes). There is no second writer.
- `scripts/tick-profile-smoke.sh`'s fleet fixture, driven by the real `tick.sh` on `08131bb`, shows the same thing: the first fire commits, the next adds 8 object files and every later idle fire adds 4, with no new commit.
- All 14 enabled subscriber repos gain 1,019 to 1,374 loose objects a day. Nine of them hold 25,000 to 484,000 loose objects, because each has a stale, empty `.git/objects/maintenance.lock` (the autometta checkout's dates from 24 August). While that file exists, `git maintenance run --auto`, which `git commit`, `merge` and `fetch` run, exits silently without doing anything. This was proven in a scratch repo on git 2.56.1: with the lock present, 8,000 loose objects stayed; once it was removed, the same command packed them. In the six subscriber repos without the lock (one of them disabled), git's own maintenance keeps the loose count between 900 and 17,000.

Stopping the idle-fire writes removes the growth in every subscriber. The stale locks are an operator clean-up (Out of scope).

## Objective

A `commit_state_branch` call that decides not to commit, because nothing changed or only the odometer fields (`tick_count`, `last_tick_at`, `idle_ticks_used`) changed, adds no object to the repo's object store. A call that does commit writes the same commit as today.

## Inputs (read these in your own context)

- `scripts/tick.sh`: `commit_state_branch` and `state_branch_stage_normalized`, with the comment block above them (cards 39 and 114)
- `scripts/state-branch-smoke.sh` sections 3 and 4, and the card 114 block in `scripts/tick-profile-smoke.sh` (the behaviour that must not change)
- `docs/setup.md`, section 3
- `scripts/tick-stops-leaving-loose-objects-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/tick.sh`, `commit_state_branch`: decide whether to commit without writing to the repo's object store. Write objects only once a commit has been decided on. How is the worker's choice. One way that works: run the existing comparison with `GIT_OBJECT_DIRECTORY` pointed at a temporary directory and `GIT_ALTERNATE_OBJECT_DIRECTORIES` at the repo's object directory, discard that directory, and repeat the capture against the real store only when committing. Another is `git hash-object` without `-w` and `git update-index --info-only`, with no `write-tree` on the no-commit path. Keep the change inside `commit_state_branch` and `state_branch_stage_normalized`, plus at most one new helper beside them.
2. `docs/setup.md`: add a short `### Object store` subsection at the end of section 3, just before `## 4. Scheduling`. It must say two things. First, make a scratch tree with `git worktree add`, not a clone, because a worktree shares the object store. Second, git's own auto maintenance skips silently while a stale `objects/maintenance.lock` exists, so the operator removes that file only when no git process is running in the repo.

## Constraints

Path claims: `scripts/tick.sh`, `docs/setup.md`.

- What a commit holds does not change: the raw `state/state.yaml` and `state/budget.json`, odometer fields included, `state/facts-pending.jsonl` when present, the non-ignored parts of `state/verifiers`, `state/envelopes` and `state/handoffs`, the `captured:` body line, the `Phat Controller` author and the compare-and-swap `update-ref`. The decision to commit does not change either: a change confined to the odometer fields still skips, and any other change still commits.
- No housekeeping in the tick. The tick never runs `git gc`, `repack`, `prune`, `prune-packed`, `pack-objects` or `git maintenance`, whether the fire is idle or commits, and it never deletes anything under `.git/objects`. Removing objects after writing them is not a fix. This keeps the tick inside its time budget, so no pack can run while an agent works in a linked run worktree, and so nothing a `wip/<stage>-attempt-N` ref, a stash, a reflog or the state branch still needs can be pruned.
- A snapshot that fails, including one that cannot write to the object store, returns 0 and leaves the state ref where it was, and still logs `commit_state_branch: state snapshot failed for <repo> (non-fatal)`. Here "fails" means the commit itself cannot be built or the ref cannot be moved. When one path cannot be added but the rest can, the snapshot skips that path and commits the rest, as it does today; this card does not change that.
- repo_root's HEAD, index, working tree and reflog stay untouched, as `state-branch-smoke.sh` section 3 asserts.
- Cron + tick, no daemon. Add no scheduled job, no background process and no change to any repo's git config.
- Docs placement: the new subsection must not use the phrases `launchagent-fleet-smoke.sh` forbids in `docs/setup.md` ("per-repo LaunchAgent", "once for each subscribed repo").
- British English, no em dashes, none of the repo's banned words.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). Five of them run `scripts/tick.sh` with the real `commit_state_branch` and were rehearsed against a stand-in with the same first failure as the base: `tick-cost-smoke.sh` ("candidate tick exceeded the 6.0s budget", host timing), `commit-run-summary-contract-smoke.sh` ("halted run has no private summary commit"), `retry-after-reap-smoke.sh` ("(a) a preserved and reaped attempt was not retried"), `ready-siblings-contract-smoke.sh` ("head 02-head records no dispatch base tip") and `superseded-status-smoke.sh` (no `jsonschema` module). None is a Check. Each is judged unchanged from base when its first failure is of the same kind as named here; the exact figures need not match. `tick-cost-smoke.sh` depends on host timing: a pass, or a timing failure at any figure, is unchanged from base, and when in doubt a serial rerun decides. Only a non-timing failure in it counts against this stage. Three more read `tick.sh` but stub `commit_state_branch` (`budget-fail-closed-smoke.sh`, `landing-dispatch-smoke.sh`, `dependency-graph-smoke.sh`), so this card cannot change them.

## Checks

- red: bash scripts/tick-stops-leaving-loose-objects-contract-smoke.sh
- green: bash scripts/state-branch-smoke.sh
- green: bash scripts/tick-profile-smoke.sh
- green: bash scripts/small-dispatch-fixes-smoke.sh
- green: bash scripts/idle-tick-smoke.sh
- green: bash scripts/preserve-failed-work-smoke.sh
- green: bash scripts/preserve-stays-inside-smoke.sh
- green: bash scripts/limit-refusal-reset-contract-smoke.sh
- green: bash scripts/run-worktree-state-symlink-smoke.sh
- green: bash scripts/state-writable-smoke.sh
- green: bash scripts/landing-rebase-smoke.sh
- green: bash scripts/auto-retry-smoke.sh
- green: bash scripts/gate-smoke.sh
- green: bash scripts/launchagent-fleet-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's eight cases are the whole of its coverage.
   - `idle_fires`: in a one-repo fleet driven by the real `tick.sh`, fires 2, 3 and 4 each run a tick (`tick_count` advances) and add no file under the repo's `.git/objects`, and no state snapshot commit.
   - `no_housekeeping`: under `GIT_TRACE`, two real fires, plus an idle and a committing `commit_state_branch` call, run no `gc`, `repack`, `prune`, `prune-packed`, `maintenance` or `pack-objects`.
   - `real_change`: a changed stage list adds exactly one commit, whose `state/state.yaml` and `state/budget.json` are the files on disk, odometer fields included, and whose body names what was captured.
   - `other_paths`: a change only under `state/envelopes`, then one only in `state/facts-pending.jsonl`, each add one commit holding the new content.
   - `first_and_unchanged`: the first snapshot commits; an identical second call adds no commit and no object file, and the snapshot stays readable.
   - `history_kept`: after idle and committing calls, a seeded unreachable blob, a `wip/01-real-attempt-1` ref and its tree, a stash and the state snapshot's tree all still resolve.
   - `nonfatal`: with the object store unwritable, and outside any git repository, `commit_state_branch` returns 0 and the state ref does not move.
   - `docs`: `docs/setup.md` contains `git worktree add` and `objects/maintenance.lock`.
2. The independent verifier confirms from the diff against the recorded dispatch base that no file outside the Path claims changed. It also confirms that the `scripts/tick.sh` change stays within `commit_state_branch`, `state_branch_stage_normalized` and at most one new helper, adds no housekeeping command and deletes nothing under the object store. It reads the new docs subsection against the code and fails the stage on a statement the code contradicts. It confirms that a failed snapshot still logs the non-fatal line named in Constraints. It confirms that the commit path still captures envelope content unchanged. It also confirms that the new docs subsection sits at the end of section 3, before `## 4. Scheduling`, and that it states the condition for removing the lock (no git process running in the repo). It runs `bash scripts/tick-cost-smoke.sh`, `bash scripts/commit-run-summary-contract-smoke.sh`, `bash scripts/retry-after-reap-smoke.sh`, `bash scripts/ready-siblings-contract-smoke.sh` and `bash scripts/superseded-status-smoke.sh` and judges each against the rule in Constraints: unchanged from base when its first failure is of the same kind. For `tick-cost-smoke.sh`, a pass or any timing figure is unchanged. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/tick-stops-leaving-loose-objects-contract-smoke.sh`
- **Assertions digest:** `sha256:f02718970497c1a9d463fa89e7ea655d3f140ddf366756da352a61fca33bec7a`
- **Oracle proof:** On `08131bb`, each case run alone with `AUTOMETTA_HOME` exported to a temporary directory: `idle_fires` exits 1 at "idle fire 2 added 8 object files to the repo's object store (want 0)" (witness: fire 1 wrote the first snapshot and fire 2 advanced `tick_count` to 2 before the count was taken); `docs` exits 1 at "docs/setup.md: missing [git worktree add]". `no_housekeeping`, `real_change`, `other_paths`, `first_and_unchanged`, `history_kept` and `nonfatal` pass, as regression guards should (witness for `nonfatal`: the base logs "state snapshot failed" for both the unwritable store and the non-repository). Positive control: a stand-in of about 25 lines in a scratch worktree outside the repo runs the existing comparison under a temporary `GIT_OBJECT_DIRECTORY`, with the real store as an alternate, and repeats the capture in the real store only when committing. It also adds a docs subsection. It passes all eight cases in about 30 seconds. Mutants of the stand-in: an inline `git gc --auto` fails `no_housekeeping`; an inline `git prune --expire=now` fails `no_housekeeping` and `history_kept`; never committing fails `idle_fires`, `real_change`, `other_paths` and `first_and_unchanged`; committing inside the discarded directory fails the same four and `history_kept`; returning the failure code fails `nonfatal`. Regression rehearsal: 57 smokes that run `tick.sh` without stubbing `commit_state_branch` were run on the base and on the stand-in, ten at a time. 51 pass on both. The other five are known reds with the same first failure on both (`commit-run-summary-contract-smoke.sh`, `ready-siblings-contract-smoke.sh`, `retry-after-reap-smoke.sh`, `superseded-status-smoke.sh`, `tick-cost-smoke.sh`). The 57th is this oracle. The thirteen green Checks and the oracle were then run serially, exactly as written with only `AUTOMETTA_HOME` exported: every Check exits 0 on both trees, and the oracle is red on the base and green on the stand-in.

## Out of scope

- The one-time clean-up of loose objects already in each subscriber. This is an operator step, not a worker deliverable. Run it per repo once this card has landed, with no dispatch in flight in that repo. Remove the stale lock with `rm .git/objects/maintenance.lock`, then run `git gc --auto --no-detach`. The fleet tick fires every few minutes and its snapshot writes to the same store, so whether to pause the fleet job for the run is the operator's call. What was tested: on 11 December, on a static copy-on-write copy of the autometta checkout's `.git` with the lock still present and no tick firing, that command took 2 minutes 40 seconds and left 13,480 loose objects, all unreachable ones younger than two weeks, which git prunes later. All 79 refs and the stash still resolved, and `git fsck --connectivity-only` reported only the existing dangling `refs/remotes/origin/HEAD` symref. Nine of the fifteen subscribers have the stale lock; the coordinator has the list.
- Finding or preventing whatever leaves `objects/maintenance.lock` behind, and any doctor or heartbeat check for it.
- Scheduled packing, `gc` settings in any repo's config, and any change to how often the state branch commits when state really changes.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 35 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and use temporary directories. The oracle sources `scripts/tick.sh` for the function cases and drives two small fleets through the real `tick.sh` from a copy of the checkout, with only `check-installed-build.sh` stubbed. The full file takes about 30 seconds. The `nonfatal` case makes a fixture's `.git/objects` read-only, so a seat running as root would not see it fail to write. Neither seat runs as root.
