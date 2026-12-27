# Stage card 391: A slow repo does not hold up the rest of a fleet fire

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/391-fleet-fire-parallel
- **Source:** Weekly review, 22 December 2026. Approved by the operator on 23 December 2026: "yes to the ten frozen blocks and 391 and approced all you list".
- **Proposal:** P-20261127-ee53
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 409-dead-verifier-exit-is-recorded
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a small change to load-bearing shell. Opus 5.6 verifies it from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `d8b90d5e`. Findings folded in at the commit titled `card(391): fold in the cold read`: the order rule and its exception, the limit of the shared-repository rule to one fire, the timing model, the upper bounds of the setting, and two repos on one family.
- **Scope:** scripts/tick.sh, scripts/quota-window.py, docs/tick-loop.md, scripts/fleet-fire-parallel-contract-smoke.sh

## Surfacing concern

A fleet fire works through its subscribers one after another, so each waits for all those before it. In the controller's tick logs for 8 to 23 December 2026, the median of 3,507 fires took 67 seconds, one in ten took over 249, and 200 took over 300. On 8 and 9 December one subscriber, `emergence-viewer`, accounted for most of a five-minute fire, again and again, while every other repo waited behind it.

**What it buys.** The same logs, replayed with four repos at once, give this estimate. Each gap in the log is charged to the repo named next to it, so treat it as rough.

| Fires | Length now | With this card |
|---|---|---|
| Median of all | 67 seconds | 47 seconds |
| Slowest tenth start at | 249 seconds | 226 seconds |
| Median of the 139 slow fires where one repo took over half | 328 seconds | 310 seconds |

In the same logs, for about 3,000 fires shorter than 150 seconds, the next fire started a median of 302 seconds after the last one ended. launchd therefore counts its interval from the end of a fire, and `docs/tick-loop.md`, "The effective period", is wrong to give `max(plist_interval, fire_duration)`. On that model, after such a slow fire each other repo is visited about every 610 seconds instead of every 628. Slow fires show shorter gaps as well, for a reason not established here, so that figure is rough too. The gain this card is for is inside a fire: a repo no longer waits for the slow one before its own turn.

## Objective

One fire works on up to four subscribers at once, so a slow one delays only itself within that fire.

## Settled decisions

1. **Several subscribers at once inside one fire.** The approved proposal allows this or a launchd job per repo. A job per repo contradicts card 165, whose frozen test requires exactly one tick LaunchAgent, and would read provider quota once per repo instead of once per fire. `templates/launchagent.plist.tpl` therefore does not change.
2. **The fire still ends after its last subscriber.** The repo lock records the fire's process id, so a subscriber left running after the fire exited would look dead and the next fire would take its lock. The cost: launchd starts the next fire only when this one ends, so a slow subscriber still delays the next fire. That is the limit of this card. Letting a fire end sooner is a second card, listed under Out of scope.
3. **The vendored-file comparison stays in every fire.** The proposal also asked to remove it. It measured 0.17 seconds for one repo, and card 136 freezes what it prints.

## Inputs (read these in your own context)

- `scripts/fleet-fire-parallel-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: the subscriber loop at the end of `main`, `process_repo`, `log`, `profile_lap`, `refresh_heartbeat_build_check`.
- `scripts/quota-window.py`: `pace_slot_base`, and `observe_claude_reset` for the lock to copy.
- `scripts/subscribers.sh`: `sort_subscribers`, `acquire_repo_lock`.
- `docs/tick-loop.md`, "The effective period" and section (f).

Cards 390, 407, 408 and 409 change `scripts/tick.sh` before this one. Find these by name, not by line.

## Deliverables

1. `scripts/tick.sh`: `main` runs up to `AUTOMETTA_FIRE_PARALLEL` subscribers at once. A place is filled as soon as one finishes.
2. `scripts/tick.sh`: every tick-log line written while working on a subscriber ends with ` (repo: NAME)`, NAME being the last part of its path. Lines from different repos now interleave, and many name only a stage.
3. `scripts/quota-window.py`: hold an exclusive lock while `pace_slot_base` reads and rewrites `quota-pace.json`, so two repos cannot lose each other's entry or be measured from different bases. This file is in Scope because repos took turns until now, and this card is what lets two of them reach that record together.
4. `scripts/tick.sh`: two subscribers that are worktrees of one Git repository (`git rev-parse --git-common-dir`) are never worked on at once. The later one waits in its own place for the earlier, and with a place free no other subscriber waits for either. This holds within one fire. Two overlapping fires are kept apart by the repo lock alone, as today. `promo-flow` and `promo-flow-review` are registered that way today.
5. `docs/tick-loop.md`: name the setting, and correct the text that says a fire takes one repo at a time.

## Constraints

| `AUTOMETTA_FIRE_PARALLEL` | Subscribers at once |
|---|---|
| unset or empty | 4 |
| a whole number from 1 to 99 | that number |
| anything else | 4 |
| any value, with `AUTOMETTA_TICK_PROFILE=1` | 1, so the phases still add up to the fire's time |

What must not change:

| Rule | Today, and after |
|---|---|
| Order | places are given out in the order `sort_subscribers` gives; at 1 the subscribers run strictly in that order. A worktree waiting for its repository keeps its place, and those after it may begin work first |
| Repo lock | `process_repo` takes and releases it; a repo another fire holds is skipped and logged |
| One transition | each subscriber gets one `process_repo` call per fire, with `errexit` live inside it (see the comment there) |
| Failure | one subscriber's failure is logged with its path and `rc=`, and stops no other |
| Quota | read once per fire, before any subscriber starts; every subscriber gates on that reading |
| Build check | runs once per fire, whichever subscriber needs it |
| Wake-ups | flushed once, after every subscriber has finished |
| Fleet check | card 390's check runs once, after that flush, and its log lines name no subscriber |
| Budget | an idle subscriber is charged one idle tick |

- The tick runs under macOS `/bin/bash` 3.2: no `wait -n` and no `BASHPID`.
- Call `process_repo` as a function in a subshell. `scripts/enqueue-tick-smoke.sh` replaces it and then calls `main`, so a separate `tick.sh` process per repo would miss the replacement.
- Do not change `scripts/subscribers.sh`, `scripts/budget.sh`, any template, any schema or any existing smoke.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/fleet-fire-parallel-contract-smoke.sh
- green: bash scripts/fleet-fire-parallel-contract-smoke.sh controls
- green: bash scripts/tick-profile-smoke.sh
- green: bash scripts/enqueue-tick-smoke.sh
- green: bash scripts/launchagent-fleet-smoke.sh
- green: bash scripts/quota-window-smoke.sh
- green: bash scripts/quota-pace-smoke.sh
- green: bash scripts/vendor-staleness-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/limit-resume-contract-smoke.sh
- green: bash scripts/verifier-evidence-per-dispatch-contract-smoke.sh
- green: bash scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh
- green: bash scripts/landing-subject-from-card-contract-smoke.sh
- green: bash scripts/schedule-a-start-contract-smoke.sh
- green: bash scripts/paused-tick-is-announced-contract-smoke.sh
- green: bash scripts/pipeline-eligibility-is-explained-contract-smoke.sh
- green: bash scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh
- green: bash scripts/quota-follow-ups-contract-smoke.sh
- green: bash scripts/claude-usage-read-contract-smoke.sh
- green: bash scripts/quota-unknown-hold-smoke.sh

## Acceptance criteria

Both seats run every Check. The verifier judges each criterion from its own runs on the candidate.

1. P-20261127-ee53: in `bash scripts/fleet-fire-parallel-contract-smoke.sh`, all six risk cases print PASS: `a-slow-repo-holds-nobody`, `width-is-bounded`, `lines-name-their-repo`, `pace-record-keeps-both-families`, `docs-name-the-setting` and `shared-git-repo-holds-nobody`. Base: red at `a-slow-repo-holds-nobody`.
2. In the same run the controls `one-at-a-time-keeps-weight-order`, `the-fire-ends-last`, `a-held-repo-is-skipped`, `one-git-repo-is-worked-on-once` and `one-failure-stops-nobody` print PASS, the run exits 0 with eleven PASS cases, and `scripts/check-contract-test-gate.sh print` on the file prints the digest below. The remaining Checks exit 0. The first nine cover this change. The other twelve are the tests of the last five cards landed on each file it changes, at `e2eaacf0`: 363, 392, 389, 393 and 388 for `scripts/tick.sh`, 411, 399, 392, 361 and 349 for `docs/tick-loop.md`, and 214, 208 and 174 for `scripts/quota-window.py`, which has only one older card. The verifier also runs the tests of the four cards that land just before this one, each exit 0: `scripts/unwatched-fleet-escalates-contract-smoke.sh`, `scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh`, `scripts/automatic-retry-after-reap-contract-smoke.sh` and `scripts/dead-verifier-exit-is-recorded-contract-smoke.sh`.
3. The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed.
4. From the diff, cite the line that keeps each row of the second table. No case covers live `errexit`, the order in which places are given above 1, the single quota read, the fleet check after a parallel fire, or a subscriber's log lines other than the heartbeat's (Deliverable 2): judge those by reading, and fail this criterion if the code contradicts the card.

These named cases are the whole of criteria 1 and 2. Anything further goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/fleet-fire-parallel-contract-smoke.sh`
- **Assertions digest:** `sha256:ead652bf220d71c20f34be828766506e3f21e6e6884f8dd810d9f2ba25aa48ff`
- **Oracle proof:** At `886715a9`, where cards 390, 407, 408 and 409 have landed, the smoke exits 1: all six risk cases fail and the five controls pass. First failure: `a-slow-repo-holds-nobody: subscriber c waited for the slow one to finish`. A disposable stand-in on that revision passes all eleven on the host (`both391b.log`) and in the Codex workspace sandbox (`sb391b.log`). Nineteen mutants each failed at the intended case before the cold read, on a stand-in over disposable versions of cards 407 to 409: no limit, fixed batches, unchecked or wrong default, a width of 1 ignored, profiling in parallel, name order, no final wait, a build check per repo, no repo lock, no or misplaced repo suffix, no pace lock, no setting in the docs, shared Git repositories run together, compared by worktree instead of repository, or holding up everyone, a failure that ends the fire, and a failure not logged (`mut391.log`). The cold read changed two cases, `width-is-bounded` and `pace-record-keeps-both-families`. Their four mutants were run again on `886715a9` with three new ones, and all seven are red: 99 refused, 100 taken, and a repo measured from its own base instead of the recorded one (`mut391b.log`). On the earlier stand-in every other Check, the tests of cards 390, 407, 408 and 409, and six more smokes on the fleet picture, holds, faults and escalations exit 0 (`reg391.log`). The logs are author scratch, not committed.
- **Residual risk:** `heartbeat.sh` is a stand-in, so no case runs a real heartbeat, dispatch or landing beside another. `scripts/tick-cost-smoke.sh` (over its 6 second limit on a loaded host) and `scripts/budget-fail-closed-smoke.sh` (case h2) are red on the base, so neither is a Check. A run costs about two minutes, more on a loaded host.
- **Preparation receipt:** Harness card. Claims closed, base red, stand-in, mutants and regression rehearsal done. Card-test was run on a scratch clone of clone A's dev at or after `886715a9`. Usage recorded by the parent.

## Out of scope

- Correcting the formula in `docs/tick-loop.md`, "The effective period".
- Keeping worktrees of one repository apart across overlapping fires.
- Letting a fire end while a slow subscriber is still working. It would keep the other repos on their five-minute rhythm, and needs this card first. The repo lock and the budget drain lock would record each repo's own process, wake-ups would flush as each repo ends, and the limit on repos at once would hold across fires.
- The fixed work before the first subscriber, mostly the installed-build check. It is about half of a median fire.
- The launchd interval, `max_per_fire`, and any quota, pace or budget rule.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run every command from the checkout root, in the foreground, one at a time. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. A missing result fails its criterion. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Both seats work on throwaway fleets in temporary homes. Stubs stand in for the provider CLIs, `tmux`, `launchctl` and `op-fetch`. No network or provider access is needed.
