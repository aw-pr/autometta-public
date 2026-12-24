# Stage card 450: A fleet fire ends while a slow repo is still working

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/450-fire-ends-without-a-slow-repo
- **Source:** Backlog after the 24 December cutover. The operator, 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens."
- **Proposal:** P-20261224-4025
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 449-operator-hold-is-announced
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 because the change is to locking and process lifetime in the tick, where the failure modes are races; a cheaper tier has the test to follow but not the judgement on what else trusts the old process id. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** 1. May a fire end while a subscriber is still working, so that a later fire works on other repos beside it, on the terms in "What a fire does"? Recommended: yes, after a wait of 60 seconds.
- **Cold read:** pending, parent
- **Scope:** scripts/tick.sh, scripts/subscribers.sh, scripts/budget.sh, docs/tick-loop.md, scripts/fire-ends-without-a-slow-repo-contract-smoke.sh

## Surfacing concern

Card 391 lets a fire work on four subscribers at once, but the fire still ends with its slowest, and launchd starts the next one about five minutes after that. A repo that needs ten minutes therefore keeps every other repo waiting for its next visit. Card 391 left this half of P-20261127-ee53 out, because the repo lock records the fire's process id: a subscriber still at work after the fire would look dead, and the next fire would take its lock.

**What it buys.** The controller's tick logs for 8 to 23 December 2026, replayed. Each gap in the log is charged to the repo named next, so treat this as rough.

| Length of 3,508 fires | Median | Slowest tenth start at | Slowest hundredth start at |
|---|---|---|---|
| Four at once (card 391, today) | 39 seconds | 109 seconds | 306 seconds |
| With this card and a 60 second wait | 39 seconds | 68 seconds | 108 seconds |

About one fire in seven ends sooner, by a median of 110 seconds. On an idle fleet nothing changes: none of the 41 fires after the 24 December cutover would have ended sooner.

## Objective

A fire ends about a minute after its last subscriber has begun. A subscriber still at work finishes on its own, and no other tick can join it.

## Inputs (read these in your own context)

- `scripts/fire-ends-without-a-slow-repo-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: `advance_subscriber_jobs`, `fire_parallel_width`, `process_repo`, and `main` from the subscriber loop to its end.
- `scripts/subscribers.sh`: `acquire_repo_lock`, `release_repo_lock`.
- `scripts/budget.sh`: `budget_drain_lock_acquire`, `budget_drain_lock_release`.
- `docs/tick-loop.md`, section (f).
- `stage-cards/391-fleet-fire-parallel.md`, both tables under Constraints. They still hold, except where this card says otherwise.

Cards 448 and 449 change `scripts/tick.sh` before this one. Find these by name, not by line.

## What a fire does

| Subject | Rule |
|---|---|
| When it ends | When every subscriber has finished, or once `AUTOMETTA_FIRE_LINGER_SECONDS` have passed since the last one began, whichever is first |
| Who must have begun | Every enabled subscriber. One waiting for a place, or for a worktree of the same Git repository, keeps the fire going until it has begun |
| One place (`AUTOMETTA_FIRE_PARALLEL=1` or `AUTOMETTA_TICK_PROFILE=1`) | The fire waits for everyone, as today |
| Wake-ups and card 390's fleet check | Once as the fire ends, as today. A subscriber left working flushes wake-ups once more when it finishes |
| Log | `subscriber PATH is still working; the fire ends without it`, once for each |
| A failure after the fire has ended | Logged with the path and `rc=`, like any other |

| `AUTOMETTA_FIRE_LINGER_SECONDS` | Seconds |
|---|---|
| unset or empty | 60 |
| a whole number from 1 to 86400, leading zeros allowed | that number |
| anything else | 60 |

What a later fire does about a subscriber left working:

| Subject | Rule |
|---|---|
| That subscriber | Skipped, with today's line `tick already in progress for PATH, skipping` |
| Its place | Still taken. The number at once holds across fires, and frees when it finishes |
| Another worktree of its Git repository | Skipped this time: `an earlier fire is still working in the Git repository of PATH, skipping` |

## Deliverables

1. `scripts/tick.sh`: the rules above.
2. `scripts/subscribers.sh` and `scripts/budget.sh`: while a fire works on a subscriber, the repo lock and the drain lock name the process doing that work, not the fire. Every other caller still records its own script's `$$`, including one that takes the lock inside a subshell.
3. `docs/tick-loop.md`, section (f): the setting, what is left working and what a later fire does about it, and that stopping the fleet tick does not stop such a subscriber: its repo lock shows it. Replace the sentence that says a fire waits for every subscriber.

## Constraints

- The process named in the repo lock is the one that runs `process_repo`. Killing it must stop the work, so a wrapper's id is not enough.
- A lock whose process is dead is reclaimed by the next fire, as today.
- `/bin/bash` 3.2: no `wait -n` and no `BASHPID`.
- Call `process_repo` as a function with `errexit` live, never in a condition.
- No resident process, no new launchd job, and no change to `templates/launchagent.plist.tpl`, whose `AbandonProcessGroup` already lets a child outlive the fire.
- No change to a quota, pace, budget or cap rule. Each subscriber gates on the quota reading of the fire that began it.
- No change to another frozen test, a schema or a skill.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/fire-ends-without-a-slow-repo-contract-smoke.sh
- green: bash scripts/fire-ends-without-a-slow-repo-contract-smoke.sh controls
- green: bash scripts/fleet-fire-parallel-contract-smoke.sh
- green: bash scripts/tick-profile-smoke.sh
- green: bash scripts/enqueue-tick-smoke.sh
- green: bash scripts/launchagent-fleet-smoke.sh
- green: bash scripts/unwatched-fleet-escalates-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/add-stage-waits-for-the-lock-contract-smoke.sh
- green: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/repo-halt-reset-contract-smoke.sh
- green: bash scripts/cap-and-hold-verbs-contract-smoke.sh
- green: bash scripts/schedule-a-start-contract-smoke.sh
- green: bash scripts/paused-tick-is-announced-contract-smoke.sh
- green: bash scripts/pause-lifecycle-contract-smoke.sh
- green: bash scripts/verifier-route-recovery-contract-smoke.sh
- green: bash scripts/escalations-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh
- green: bash scripts/idle-tick-smoke.sh
- green: bash scripts/landing-dispatch-smoke.sh
- green: bash scripts/repoint-queued-stage-contract-smoke.sh
- green: bash scripts/phat-controller-smoke.sh
- green: bash scripts/reassessment-waits-for-idle-contract-smoke.sh
- green: bash scripts/dispatch-fault-halts-are-labelled-contract-smoke.sh
- green: bash scripts/stalled-head-hands-over-contract-smoke.sh
- green: bash scripts/facts-ledger-is-no-overlap-contract-smoke.sh
- green: bash scripts/automatic-retry-after-reap-contract-smoke.sh
- green: bash scripts/cache-write-durations-contract-smoke.sh
- green: bash scripts/reserve-schedule-smoke.sh
- green: bash scripts/budget-cap-smoke.sh
- green: bash scripts/vendor-staleness-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The fire ends (P-20261224-4025).** `the-fire-ends-without-it`: the fire ends with a subscriber still at work, which then finishes its tick and flushes wake-ups. `the-wait-follows-the-setting`: every row of the setting's table. Base: red at the first.
2. **No second tick joins it.** `no-second-tick-joins-it`: the lock names a live process, a second fire leaves the subscriber alone, killing the named process stops the work, and only then does a later fire take it. `the-drain-lock-names-a-live-process`: the same for the drain lock.
3. **The limits hold across fires.** `places-hold-across-fires` and `one-git-repo-across-fires`.
4. **A late failure is told.** `a-late-failure-is-logged`.
5. **What stays.** `everyone-begins-first`, `one-place-leaves-nobody` and `a-verb-still-records-its-own-script`, which also pass on the base. The verifier cites, from the diff, the lines that keep `errexit` live inside `process_repo`, the single quota read, and one fleet check per fire.
6. **Told.** `docs-describe-it`, and the verifier compares the new text in `docs/tick-loop.md` with the tables above.
7. **Neighbours stay green.** Every Check after the second.
8. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed, and `scripts/check-contract-test-gate.sh print` on the frozen test prints the digest below.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/fire-ends-without-a-slow-repo-contract-smoke.sh`
- **Assertions digest:** `sha256:3e116af4826a7bd895f69c3968891113f754ce1b866f9e0ce716d333284f68e5`
- **Oracle proof:** Red on `f0ee1f6e`, without this card's prerequisite 449: exit 1, first failing case `the-fire-ends-without-it: the fire waited for slow to finish`. The parent proves it red again at admission, on the base that holds 449. Author scratch, not committed: a stand-in passes all 11 cases on the host and in the Codex workspace sandbox (`chain2.log`, `chain4.log`); the seven timing cases passed ten times each on two different stand-ins, at load averages from 40 to 240 (`loop.log`); 15 mutants, each without one rule, all turn their case red (`mut450.log`, `chain2.log`). In the regression rehearsal (`regboth.log`) 105 of 107 existing smokes passed with the stand-ins of cards 450 and 451 together. The other two, `scripts/budget-fail-closed-smoke.sh` and `scripts/tick-cost-smoke.sh`, fail the same way on the base (`chain3.log`), so they are not Checks. Neighbours that strict lint names and Checks leaves out passed there; they were left out to keep a run of the Checks short.
- **Residual risk:** No case runs under launchd, or runs a real dispatch or landing in a subscriber after its fire has ended. That launchd counts its interval from the end of the fire while a child lives on rests on `AbandonProcessGroup` and on `docs/lessons.md`, gotcha 9, where workers outlive the tick the same way. After the cutover, look for the "still working" line followed by another fire about five minutes later. A process killed outright inside `_process_repo_locked` can leave that inner shell running, as today.
- **Preparation receipt:** Harness card. Seats checked, every caller of both locks read, base red, two stand-ins, mutants and regression rehearsal done. Usage recorded by the parent.

## Out of scope

- The formula under "The effective period" in `docs/tick-loop.md` (P-20261224-0b70, card 447).
- A launchd job for each repo, and the launchd interval.
- A request for a fire that arrives while its repo is still at work: that repo waits for the next fire.
- Stopping a subscriber that never finishes. Today such a repo holds up the whole fleet; after this card it holds one place.

## Budget

- **Worker wall-clock:** 90 minutes
- **Verifier wall-clock:** 90 minutes
- **Spend basis:** 8M cache-inclusive tokens per worker/verifier pair. The nearest landed card, 391-fleet-fire-parallel, took 6.6M tokens with a cheaper worker. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD` from the checkout root and repeat the same call while it exits 3, with FILE outside the deliverables. The contract test takes two to four minutes, and up to eight on the base. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Both seats work on throwaway fleets in temporary homes. Stubs stand in for the provider CLIs, `tmux`, `launchctl` and `op-fetch`.
