# Stage card 399: A paused fleet tick says who is waiting

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/399-paused-tick-is-announced
- **Source:** Weekly backlog, 23 December 2026. Approved by the operator on 22 December 2026: "Approve non-policy, report after".
- **Proposal:** P-20261220-c4d9
- **Capabilities:** orchestration
- **Path claims:** scripts/subscribers.sh, scripts/add-stage.sh, scripts/requeue-stage.sh, scripts/phat-controller.sh, scripts/uninstall-launchagent.sh, scripts/lib/lifecycle_events.py, bin/autometta, skills/watch-the-watchers/SKILL.md, docs/tick-loop.md, MANUAL.md, scripts/paused-tick-is-announced-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 for one helper, two options and a notice with a fixed contract. Opus 5.6 independently checks that nothing is announced that did not happen and that queueing never depends on launchd.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at 2ff47d93; findings folded in at the commit titled "card(399): fold in the cold read": a plain uninstall that launchctl refuses, a second reading after the unload for stages queued in between, a notice for each unload, exact list lines with several ids, and the difference between a second `add-stage` and a requeue.

## Surfacing concern

On 20 December 2026 a repo chat requeued a stage of its subscriber at 09:59:25Z. At 10:02:54Z the fleet chat, asked by the operator to pause the fleet, unloaded `com.autometta.tick.fleet` with `launchctl bootout` and reported that nothing was pending. It had not looked again. The stage sat pending with no signal, and the repo chat found out by polling and by reading the other chat's transcript.

At `5994a536` the gap stands. The watcher skill has no pause procedure, unloading the tick records nothing, and neither `add-stage.sh` nor `requeue-stage.sh` looks at launchd. The queueing chat was first here, so a warning at queue time alone would not have helped it. The list and the notice at the pause would.

## Objective

Whoever unloads the fleet tick with `autometta uninstall-launchagent` sees the stages that will wait, the chats of those repos get a notice, and a stage queued while the tick is unloaded is queued with a warning.

## Inputs (read these in your own context)

- `scripts/paused-tick-is-announced-contract-smoke.sh` (frozen). Read it first.
- `scripts/uninstall-launchagent.sh`
- `scripts/subscribers.sh`: `sort_subscribers`, `read_subscriber_field`, `enabled_subscriber_for_repo`, `request_fleet_tick`
- `scripts/lib/lifecycle_events.py`: `emit`, `main`
- `scripts/add-stage.sh`: the end of `main`. `scripts/requeue-stage.sh`: the end.
- `scripts/phat-controller.sh`: `pc_requeue`, `pc_queue_card`
- `scripts/status.sh`: `print_loop_status`, which reads the whole launchctl listing for a reason (card 272)
- `skills/watch-the-watchers/SKILL.md`, "Halts" and "Idle seats"
- `docs/tick-loop.md`, "Lifecycle notices", and the `uninstall-launchagent` row of `MANUAL.md`

## Deliverables

1. `scripts/uninstall-launchagent.sh`, and the usage line in `bin/autometta`: the first table in Constraints.
2. `scripts/lib/lifecycle_events.py`: a `fleet_tick_unloaded` notice for one repo. It has the fields `pending` and `in_progress`, each a list of stage ids in queue order, and `wake_action` false. Its summary gives the UTC time to the second, says the tick was unloaded, names the stages and points to `autometta status` for whether it is loaded now.
3. `scripts/subscribers.sh`, `scripts/add-stage.sh`, `scripts/requeue-stage.sh` and `scripts/phat-controller.sh`: the second table.
4. `skills/watch-the-watchers/SKILL.md`: this section between "Halts" and "Idle seats", word for word:

````markdown
## Pausing the fleet

Only when the operator asks, as before an upgrade that needs an idle fleet.

1. Run `autometta uninstall-launchagent --dry-run` immediately before the
   pause. It lists the pending and in-progress stages of every enabled repo
   and changes nothing. Name them to the operator before you go on. An
   earlier picture does not count: a stage can be requeued in between.
2. Run `autometta uninstall-launchagent --keep-plist`. It unloads the tick,
   keeps its settings and leaves a lifecycle notice for each repo with a
   stage on the list. A bare `launchctl bootout` tells no chat.
````

5. `docs/tick-loop.md`: one entry for the notice in the list under "Lifecycle notices". It names `--keep-plist` and says that a bare `launchctl bootout` records nothing. `MANUAL.md`: both options in the `uninstall-launchagent` row, and that `launchctl bootstrap` loads a kept plist again.

## Constraints

`autometta uninstall-launchagent`, on macOS:

| Argument | What it does |
| --- | --- |
| None | Prints the waiting list, unloads the fleet tick, leaves the notices and removes the plist, as now. If launchctl does not unload the tick, because it was not loaded or for any other reason, it still removes the plist and exits 0, as now, and leaves no notice. |
| `--keep-plist` | Prints the waiting list, unloads the fleet tick and leaves the notices. The plist stays as it is, and the output says where. If launchctl does not unload the tick, exit 1 with a line that names the label, and leave no notice. |
| `--dry-run` | Prints the waiting list and exits 0. Calls no `launchctl bootout`, removes nothing, leaves no notice. |
| A repo path | As now, for that repo's legacy agent: no list and no notice. |
| Two arguments or another option | Exit 1 and do nothing. |

The waiting list is a snapshot, read when the command runs and printed before the unload. After a successful unload it is read again and the notices come from that second reading; if it differs from the first, the new list is printed too. A stage is queued before its caller looks at launchd, so one queued in between either is in the second reading or gets the warning. The list has one line for each enabled subscriber with a stage that is `pending` or `in_progress`: `waiting: <repo path>: pending <ids>; in progress <ids>`, ids in queue order joined with a comma and a space, an empty half left out. A repo whose `state.yaml` cannot be read gets `waiting: <repo path>: state unreadable` and no notice. When no line applies it prints one line with `nothing pending or in progress`. Every repo on the second list with readable state gets one notice for each successful unload, even when two unloads fall in the same second. A disabled subscriber is on neither.

A warning at queue time, one line on standard error that contains `warning:`, `com.autometta.tick.fleet`, `not loaded`, the stage id and `ask the operator`:

| Situation after the stage was queued | Warning |
| --- | --- |
| `launchctl list` succeeds and no row has exactly that label | Yes, from `add-stage.sh`, `requeue-stage.sh`, and the `queue-card` and `requeue` verbs. The verbs send the scripts' output to a log, so they warn themselves. |
| A row has the label, however long the listing | No |
| `launchctl` is absent or fails | No: that proves nothing |
| The repo is not an enabled subscriber, or the controller home has no `tick-requests` directory, as before the first `install-launchagent` | No |
| `add-stage.sh` finds the card already queued and changes nothing | No. A requeue of a stage that is already pending does warn. |

- The warning changes no exit status, no standard output and no state. A stage is queued whether or not the tick is loaded.
- The change loads nothing and adds no authority: the operator still decides when the fleet stops and starts.
- No change to `scripts/tick.sh`, `scripts/lib/wakeups.py`, `scripts/install-launchagent.sh` or any other frozen test.

## Checks

- red: bash scripts/paused-tick-is-announced-contract-smoke.sh
- green: bash scripts/enqueue-tick-smoke.sh
- green: bash scripts/launchagent-fleet-smoke.sh
- green: bash scripts/requeue-reset-smoke.sh
- green: bash scripts/card-digest-at-queue-contract-smoke.sh
- green: bash scripts/phat-controller-smoke.sh
- green: bash scripts/pause-lifecycle-contract-smoke.sh
- green: bash scripts/wake-run-owner-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/status-loop-label-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all the Checks from the checkout root, one at a time. Named cases belong to Check 1.

1. **The pause names who waits (P-20261220-c4d9).** `list` covers `--dry-run` over five subscribers, with exact lines and several ids, and an idle fleet. `pause` queues a stage after an earlier look and finds it on the list at the moment of the unload. `remove` does the same without the option.
2. **Their chats are told.** `pause` and `remove` read the notices with the reader the hooks use: one for each waiting repo, none before the unload, none for the others. `late` queues a stage between the list and the unload, and `again` unloads twice in one second. `refused` finds none when nothing was unloaded, with the tick loaded and not loaded.
3. **Queueing during a pause warns.** `queue` and `verbs` cover the two scripts and the two verbs. `silent` has every row that gives no warning.
4. **Other uses are as before.** `repo` covers a legacy agent and bad arguments. The green Checks stay green.
5. **The procedure is where the fleet chat looks.** `guide` finds the steps in order in the skill section, the notice under "Lifecycle notices", and both options in the manual and the usage text.
6. **By reading.** The verifier compares the skill section with Deliverable 4 word for word and cites the line that writes the notice only after a successful unload, and the lines of `scripts/hooks/escalation-context.py` that deliver a lifecycle notice of any kind.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only claimed paths changed.

The named cases and Checks settle criteria 1 to 5. Criteria 6 and 7 are the verifier's own, and this list is the whole of them. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/paused-tick-is-announced-contract-smoke.sh`
- **Assertions digest:** `sha256:31d501fb1c6ca33b54f4fe313af86b2bf6b8ec83052f5eea6f7fd48ad7e226da`
- **Oracle proof:** Red on `5994a536`, exit 1, every case at its own assertion. The first line is `FAIL: 399-paused-tick-is-announced: queue: add-stage: 0 warnings that com.autometta.tick.fleet is not loaded, not 1`. An uncommitted stand-in passes all eleven cases on the host and in the Codex sandbox, and each of 49 mutants of it fails the case for its rule. Logs are author scratch, not committed.
- **Residual risk:** A plain uninstall that launchctl refuses while the tick is loaded still reports the agent removed, as it does today, although the tick runs until the next logout. The list and the notices do not cover a stage that changes after the second reading. No case runs the hook itself. A bare `launchctl bootout` still tells nobody, and only the skill advises against it. The notice wakes no chat for action: an idle chat reads it at its next prompt or through its ordinary routine wake-up. It is delivered for seven days, so a chat opened after the resume can read it late, which is why it carries its time. With `--keep-plist` launchd loads the tick again at the next login. The warning looks at the label only, so a second controller home on the same host is not told apart. Hosts that run the tick from cron have no launchctl and get no warning.
- **Preparation receipt:** Harness card. Seats checked, claims closed over the callers of the changed scripts and the readers of the notices, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

- A notice when the tick is loaded again.
- The start of a pause by the tick or by a chat without the operator.
- Reinstalling with `autometta install-launchagent`, which writes a new plist.
- The `tick-stale` signal of `scripts/fleet-watch.sh`.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for one helper, two options and one notice. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. Colours in Checks describe the base; the candidate must exit 0 on all of them. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered test fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. launchctl is a stub and subscribers and homes are disposable. Never run `uninstall-launchagent` outside the test: it would stop the live fleet.
