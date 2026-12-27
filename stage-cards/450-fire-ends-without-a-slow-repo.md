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
- **Pairing rationale:** Astra 6.3 because the change is to locking and process lifetime in the tick, where the failure modes are races; a cheaper tier has the test to follow but not the judgement on what else trusts the old process id. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network. The contract test signals processes and process groups it started, which the Codex workspace sandbox allows.
- **Approval:** The operator, 25 December 2026, 08:57Z, in a question dialog. Question: "Card 450: may a fleet fire end while a slow repo is still working (after a 60 second wait), accepting that a killed tick's repo stays locked until its work has ended, and that a narrowed fire waits for earlier repos to finish?" Answer: "Yes (Recommended)".
- **Open decisions:** none
- **Cold read:** 25 December 2026, GPT-6.1 Sol, twice: at `a488b988` and at `9e5c2127`; both folded in
- **Scope:** scripts/tick.sh, scripts/subscribers.sh, scripts/budget.sh, scripts/spawn-verifier.sh, scripts/refresh-repo.sh, docs/tick-loop.md, scripts/fire-ends-without-a-slow-repo-contract-smoke.sh

## Surfacing concern

Card 391 lets a fire work on four subscribers at once, but the fire still ends with its slowest, and launchd starts the next one about five minutes after that. A repo that needs ten minutes therefore keeps every other repo waiting for its next visit. Card 391 left this half of P-20261127-ee53 out, because the repo lock records the fire's process id: a subscriber still at work after the fire would look dead, and the next fire would take its lock.

**What it buys.** The controller's tick logs for 8 to 23 December 2026, replayed. Each gap in the log is charged to the repo named next, so treat this as rough.

| Length of 3,508 fires | Median | Slowest tenth start at | Slowest hundredth start at |
|---|---|---|---|
| Four at once (card 391, today) | 39 seconds | 109 seconds | 306 seconds |
| With this card and a 60 second wait | 39 seconds | 68 seconds | 108 seconds |

About one fire in seven ends sooner, by a median of 110 seconds. On an idle fleet nothing changes: none of the 41 fires after the 24 December cutover would have ended sooner.

## Objective

A fire ends about a minute after its last subscriber has begun. A subscriber still at work finishes on its own, and no other tick can join it, even if the process its lock names is killed.

## Inputs (read these in your own context)

- `scripts/fire-ends-without-a-slow-repo-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: `advance_subscriber_jobs`, `fire_parallel_width`, `process_repo`, and `main` from the subscriber loop to its end.
- `scripts/subscribers.sh`: `acquire_repo_lock`, `release_repo_lock`.
- `scripts/budget.sh`: `budget_drain_lock_acquire`, `budget_drain_lock_release`.
- `scripts/spawn-worker.sh`, the `set -m` before a worker is started and the comment above it; `scripts/spawn-verifier.sh`, where it starts one verifier.
- `scripts/refresh-repo.sh`: `autometta_repo_stage_in_flight`.
- `docs/tick-loop.md`, section (f).
- `stage-cards/391-fleet-fire-parallel.md`, both tables under Constraints. They still hold, except where this card says otherwise.

Cards 448 and 449 change `scripts/tick.sh` before this one. Find these by name, not by line.

## What a fire does

| Subject | Rule |
|---|---|
| When it ends | When every subscriber has finished, or once `AUTOMETTA_FIRE_LINGER_SECONDS` have passed since the last one began, whichever is first |
| Who must have begun | Every enabled subscriber that this fire does not skip. One waiting for a place, or for a worktree of the same Git repository, keeps the fire going until it has begun |
| One place (`AUTOMETTA_FIRE_PARALLEL=1` or `AUTOMETTA_TICK_PROFILE=1`) | The fire waits for everyone it began, as today |
| Wake-ups and card 390's fleet check | Once as the fire ends, as today. A subscriber left working flushes wake-ups once more when it finishes |
| Log | When the last subscriber has begun and one is still at work: `every subscriber has begun; the fire ends within N seconds`, once, with N from the table below. Not with one place. For each one left: `subscriber PATH is still working; the fire ends without it`, once |
| A failure after the fire has ended | Logged with the path and `rc=`, like any other |

| `AUTOMETTA_FIRE_LINGER_SECONDS` | Seconds |
|---|---|
| unset or empty | 60 |
| a whole number from 1 to 86400, leading zeros allowed | that number |
| anything else | 60 |

What a later fire does about a subscriber left working. It is left working while its work lasts, as defined in the next section, also when the fire that began it was killed. Only a fire that has ended or died leaves anybody: two fires running at once, one of them started by hand, behave as today, each with its own places.

| Subject | Rule |
|---|---|
| That subscriber | Skipped when its turn comes, before the fire waits for a place, with today's line `tick already in progress for PATH, skipping` |
| Its place | Still taken, until it finishes |
| The limit | A fire begins a subscriber only while those at work, its own and those left by earlier fires, are fewer than its own number of places |
| A fire with fewer places than are taken | It waits. With three left by a fire of four places, a fire of two begins nobody until two have finished |
| A fire with one place | The same rule: it begins nobody until every subscriber left by an earlier fire has finished |
| Another worktree of its Git repository | Skipped this time: `an earlier fire is still working in the Git repository of PATH, skipping` |

## When a lock may be taken over

A tick does most of its work in shells and commands that the process named in its lock has started. If that process alone is killed, they carry on. So its death does not free the lock.

| Subject | Rule |
|---|---|
| A subscriber's process | Leads a process group of its own. Its id is in the repo lock, and in the drain lock while its tick holds that |
| Its work | Every process in that group |
| Taking over either lock | Only when the process it names is dead and no process is left in the group of that number. `kill -0 -- -PID` answers without the process table |
| Agents | Not part of the work. A worker and a verifier panel already lead their own group; a single verifier must too, or a killed tick would keep its repo locked, and the watchdog out, until the verifier ended |
| Until then | The repo is skipped, keeps its place, and counts as in flight for `scripts/refresh-repo.sh`. Killing the whole group frees it for the next fire |

## Deliverables

1. `scripts/tick.sh`: the rules above.
2. `scripts/subscribers.sh` and `scripts/budget.sh`: while a fire works on a subscriber, the repo lock and the drain lock name that subscriber's process, not the fire. Every other caller still records its own script's `$$`, including one that takes the lock inside a subshell. Both locks are taken over by the rule above, whoever asks.
3. `scripts/spawn-verifier.sh`: a dispatched verifier leads its own process group, on the CLI routes and the SDK routes of both families. The exception is `--classify`, which is no dispatch: see Constraints. `scripts/refresh-repo.sh`: a repo whose killed tick still has work running is in flight.
4. `docs/tick-loop.md`, section (f): the setting, what is left working and what a later fire does about it, that stopping the fleet tick does not stop such a subscriber, and that its repo lock names the process group to stop. Replace the sentence that says a fire waits for every subscriber.

## Constraints

- A lock whose process and group are both gone is taken over by the next fire, as today.
- `scripts/spawn-verifier.sh --classify` runs its agent and waits for it. The wrapper that waits, the script and its timeout helper, stays in the tick's group and is part of the tick's work. The agent command itself already runs in a session of its own (`start_new_session=True` in `run_classify_with_timeout`) and stays there. Change neither.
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
- green: bash scripts/verifier-launch-hygiene-contract-smoke.sh
- green: bash scripts/verifier-evidence-per-dispatch-contract-smoke.sh
- green: bash scripts/verifier-host-access-contract-smoke.sh
- green: bash scripts/dispatched-claude-roles-pin-settings-contract-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/verifier-tick-wake-smoke.sh
- green: bash scripts/effort-flags-smoke.sh
- green: bash scripts/refresh-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The fire ends (P-20261224-4025).** `the-fire-ends-without-it`: the fire ends with a subscriber still at work, which then finishes its tick and flushes wake-ups. Base: red.
2. **The wait.** `the-wait-follows-the-setting`: unset, empty, `0`, `two`, `86401`, `08` and `86400`, by the limit the log gives for each, and by the clock for all but `86400`. `the-wait-counts-from-the-last-start`: it is counted from the last start, not from the fire's; of a ten-second wait the case accepts nine, because whole-second clocks can lose one. It measures from the end of the subscriber whose place the last one takes, so the second or so between the two can hide a wait that is short by as much.
3. **No second tick joins the work.** `no-second-tick-joins-it`: the lock names a live process and a second fire leaves the subscriber alone. `a-killed-tick-is-not-joined`: that process is killed while a shell it started is changing the repo; no fire begins the repo and no verb takes its lock until that work is gone, and then a fire does. A tick begins a repo before it dispatches, so no second worker can start either.
4. **The drain lock.** `the-drain-lock-follows-the-work`: the same three things for the drain lock (it names a live process, nobody takes it while a killed tick's work runs, it is taken over once the whole group is dead).
5. **Agents are not the work.** `a-verifier-is-not-the-ticks-work`: a Claude and a Codex verifier each lead their own group, on the CLI route. No case runs an SDK route: the verifier shows by source inspection that each one is started with its own group, and that `--classify` is unchanged.
6. **The limits hold across fires.** `places-hold-across-fires`, `a-narrower-fire-waits` (four places, then two, then one) and `one-git-repo-across-fires`. `a-killed-fire-leaves-its-subscriber`: the fire itself is killed; the subscriber it had begun works on, is not joined, and keeps its place.
7. **A late failure is told.** `a-late-failure-is-logged`.
8. **What stays.** `everyone-begins-first`, `one-place-leaves-nobody` and `a-verb-still-records-its-own-script`, which also pass on the base. The verifier cites, from the diff, the lines that keep `errexit` live inside `process_repo`, the single quota read, and one fleet check per fire.
9. **Told.** `docs-describe-it`, and the verifier compares the new text in `docs/tick-loop.md` with the tables above.
10. **Neighbours stay green.** Every Check after the second.
11. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed, and `scripts/check-contract-test-gate.sh print` on the frozen test prints the digest below.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/fire-ends-without-a-slow-repo-contract-smoke.sh`
- **Assertions digest:** `sha256:1819dad5bc218acf14566dde832b4f6e9ab62d3a129455f7ce297816f63dd72e`
- **Oracle proof:** Red on `f0ee1f6e`, without this card's prerequisites 448 and 449: exit 1, first failing case `the-fire-ends-without-it: the fire waited for slow to finish`. The parent proves it red again at admission, on the base that holds them. A stand-in passes all 16 cases on the host and in the Codex workspace sandbox, and a second one built differently passes them on the host. 30 mutants, each without one rule, all turn their case red, among them a takeover on the named process's death alone, for each lock. In the regression rehearsal 134 of 135 existing smokes passed with the stand-ins of cards 450 and 451 together. The other, `scripts/panel-receipts-contract-smoke.sh`, fails the same way on the base. So do `scripts/budget-fail-closed-smoke.sh` and `scripts/tick-cost-smoke.sh`. None of the three is a Check. Neighbours that strict lint names and Checks leaves out passed in the rehearsal; they were left out to keep a run of the Checks short.
- **Author evidence:** Not committed. It is in `autometta-batch-lanes-447/scratch-tick2/`, in the directory that holds the canonical checkout: from that checkout, `../autometta-batch-lanes-447/scratch-tick2/`. Stand-ins: `p450.py` then `p450c.py`, applied in the tree `s4`; the second adds `p450b.py` between them, in `s4b`. Mutants: `mut4.py`, with results in `m450.log`, `m450b.log`, `m4.log` and `m4b.log`. Runs of this test: `r5.log`, and on the base `base5.log`. Regression: `reg2.log`, `r391.log` and `reg3.log`, each smoke's output under `reg2.log.d/` and `reg3.log.d/`, and the base's in `base2.log` and `chain3.log`.
- **Residual risk:** The SDK verifier routes and the `--classify` exception are covered by source inspection only. No case runs under launchd, or runs a real dispatch or landing in a subscriber after its fire has ended. That launchd counts its interval from the end of the fire while a child lives on rests on `AbandonProcessGroup` and on `docs/lessons.md`, gotcha 9, where workers outlive the tick the same way. After the cutover, look for the "still working" line followed by another fire about five minutes later. A command that puts itself in another process group is outside the rule: in the tick's own scripts those are the agents, the tmux server, the verifier-exit wake-up and the short commands `scripts/spawn-worker.sh` runs under `set -m`, whose parent script stays in the group. Killing that script as well, by hand, could leave such a command running for a moment.
- **Preparation receipt:** Harness card. Seats checked, every caller of both locks read, base red, two stand-ins, mutants and regression rehearsal done. Two cold reads folded in. Usage recorded by the parent.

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

Run the Checks with `scripts/run-checks.sh --out FILE CARD` from the checkout root and repeat the same call while it exits 3, with FILE outside the deliverables. The contract test takes about four minutes on the candidate and seven on the base, longer on a busy host, so run `scripts/card-test.sh` on this card with `--timeout 1200`; the default of 600 seconds in `scripts/run-checks.sh` is enough for the candidate. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Both seats work on throwaway fleets in temporary homes. Stubs stand in for the provider CLIs, `tmux`, `launchctl` and `op-fetch`.

## Recovery log

- Fixer round 1, dispatched 2026-12-25T18:15:07Z on base 93d0ad0dd46353f63ab358998d77d75d1f5a6ae0. Fixed from e96f87725308c57c43072f94fc2a9a92d4356946 (wip/450-fire-ends-without-a-slow-repo-attempt-1) in 6e4cdd8fc36a8c5a9f10218a5979128b0e9f3feb. The subscriber leader's EXIT trap removed the record holding its place and Git common directory while other members of the process group were still working. Only the reaping fire or a subsequent fire now removes it after checking the group.. Evidence in state/uat/450-fire-ends-without-a-slow-repo/fix/1/evidence.md.

## Amendment, 27 December 2026

Under card 473, `a-terminated-tick-keeps-its-place` checks that the tick keeps its place and repo lock until the last process in its group finishes. SIGTERM lets the leader run its exit trap, which once removed the record too soon. SIGKILL skips the trap, so the existing case could not expose that defect.

In `the-fire-ends-without-it`, the wait rose from 3 to 20 seconds and `slow` can hold for 60 seconds. On a busy host, `a` and `b` could outlast the shorter wait and flush wake-ups themselves. The case still expects one flush when the fire ends and one when `slow` finishes.

The operator approved the weekly recommendations with "All as recommended (Recommended)". P-20261227-e6a5 recorded "policy yes: add a SIGTERM case to card 450's frozen test". The operator also authorised the timing change with "yes you can change any frozen tests as you see fir in this run."

The assertions digest changed from `sha256:95743c2a32a94d50aeae49be24a295139d55c4d051a2e35c1a7398723da6a652` to `sha256:1819dad5bc218acf14566dde832b4f6e9ab62d3a129455f7ce297816f63dd72e`.
