---
name: autometta-fleet-run
description: Start or reconnect one Autometta orchestrator per named subscriber, in the agent family, model and reasoning effort the operator names, and make the invoking Codex or Claude chat their fleet watcher. Use for fleet startup and coordinated orchestrator changeovers.
---

# Autometta fleet run

Example invocations:

- `$autometta-fleet-run cat-herdr emergence-lab emergence-viewer` (every orchestrator on Claude Opus at high effort)
- `$autometta-fleet-run codex astra xhigh: emergence-lab, and cat-herdr on fable`

The current conversation owns the fleet watch. Each named repo gets its own interactive primary chat for run control, started detached in tmux by the operator's launchers. A request for setup authorises starting chats and assigning those roles. Carry forward each repo's actual GO, holds, queue and spend limits. New run authority comes from the operator.

## What the operator supplies

| Input | Values | When missing |
| --- | --- | --- |
| Repos | subscriber names | ask |
| Agent family | `claude` or `codex`, for the fleet or per repo | `claude` |
| Model | `opus` `fable` `sonnet` (Claude), `sol` `terra` `luna` `astra` (Codex), or a launcher name | `opus`; `astra` when the family is Codex |
| Reasoning effort | `low` `medium` `high` `xhigh` `max`, Codex also `ultra` | `high` |
| Attendance deadline | a UTC time | no `--lease-until` |

With nothing named, every repo orchestrator is Claude Opus at high effort. Say the family, model and effort back to the operator with the plan, since they decide which subscription the day's orchestration spends. A model name implies its family. A family is fixed per chat, so one repo cannot mix them.

## Establish scope

1. Locate the Autometta checkout and use its `scripts/`. Print the plan, which changes nothing:

   ```sh
   scripts/fleet-spinup.sh --family codex --model astra --effort high \
     cat-herdr emergence-lab emergence-viewer:claude:opus:medium
   ```

   A repo argument is `NAME[:FAMILY[:MODEL[:EFFORT]]]`. Its parts override the fleet-wide flags for that repo. Each row gives the subscription state, the current wake owner, the launcher, the effort, the tmux session name and an action. In the owner column, `+N run` counts the live chats registered for individual runs of that repo. An unknown name, a model that does not belong to the family or a launcher that is not on `PATH` stops the whole plan with exit 2. Take a suggested spelling back to the operator before acting on it.
2. Read `wakeups.sh status`, `wakeups.sh limits`, `fleet-watch.sh`, and `install-escalation-hook.sh --check --family all`. Capture the fleet owner, each named repo's owner, pending batch, last receipt and lease. Check the actual chats for current work, standing authority and any scheduled check-in. A quiet pane or a shared app-server socket alone says little about the health of a particular conversation.
3. Identify the invoking thread from its own harness. Use an explicit fleet scope even when invoked in a subscriber. In that case run fleet reads from the Autometta checkout or a neutral directory and use the fleet picture for cross-repo coverage, since ordinary hook summaries can be cwd-filtered. A chat opened inside a subscriber registers itself for that repo, and one session may hold several scopes. If this thread owns a named repo, arrange its handover to that repo's own chat. If it owns an unnamed repo, surface the conflict before transferring that scope.

## Read the plan

| Action | Meaning | You |
| --- | --- | --- |
| `launch` | No session of that name, and either no live chat at all or work in a run with no live chat of its own | Start it with `--launch`. |
| `keep` | A live repo owner is registered, or live run chats attend the repo (the fleet picture raises no `no-live-owner` signal) | Verify the repo path, session IDs, current runs and ability to answer in those threads, then reuse them. Pass `--replace NAME` only when the operator asked for a replacement or the owner is confirmed gone. For a repo attended by run chats, `--replace NAME` starts a repo chat beside them. |
| `park` | The previous owner has an outstanding wake | That wake belongs to the old owner or the operator to reconcile. Park the transfer, even when the lease lapsed, and let the other repos proceed. `--replace` does not override this. |
| `exists` | The tmux session is already there | Inspect that chat before anything else. Never launch a second one beside it. |

For a stuck or superseded owner, inspect outstanding native delivery and in-flight actions first. Coordinate one handover with the old chat where reachable, retire its supervision timers through their owner and preserve ongoing stage work.

## Start the chats

Register the **calling chat** first. For Codex run the following from that chat, with `scripts` set to the Autometta scripts directory. For Claude use `claude` and the calling session's verified ID. The command enables global wake delivery and replaces whoever held the fleet scope, so the operator must be present. Reuse a correct live registration. Read status back after each transfer.

```sh
"$scripts/wakeups.sh" enable codex --session "${CODEX_THREAD_ID:?}" --fleet
```

Write what each repo must carry forward (the run, prior decisions, holds, stop time) to `<notes dir>/<name>.md`, then launch:

```sh
scripts/fleet-spinup.sh --launch --watcher "<family> chat <this thread's id>" \
  --notes "<notes dir>" [--lease-until <UTC>] <the same flags and repos as the plan>
```

When a stop time is agreed, pass it as `--lease-until` and tell each chat in its carried-forward note to check the repo slot or run slot that names its session. If `lease_until` is missing or differs from the agreed stop time, tell the chat to run `wakeups.sh enable` for its own session with `--lease-until <agreed stop time>`, adding `--run <run id>` for a run slot. The note must say that this instruction overrides step 3 of the brief for that slot.

If the run relies on the host staying awake, read when keep-awake ends, since `SleepDisabled 1` gives no end time. Compare the end time with the run's scheduled start and agreed stop time, and tell the operator about any gap in coverage before they leave.

For every `launch` row the script writes a brief to `$AUTOMETTA_HOME/fleet/briefs/<UTC stamp>-<name>.md` and runs, from the registered repo root:

```sh
<launcher> <name>-orch --no-attach -e <effort> "Read <brief> and follow it. ..."
```

The brief is the launch prompt, so nothing is typed into a pane. It tells the new chat to verify its cwd and own thread ID, read the queue, run, agents, recovery decisions and wake record, register for its repo if status does not already name it, and report back. The script names no session ID in that command: the registration is evaluated **inside the child**, with its own verified ID. A child that auto-registered on startup is left alone only if no stop time was agreed or its `lease_until` already matches the stop time, because re-enabling can overwrite delivery diagnostics.

The sessions are detached. `started` lines give each session name. The operator attaches by hand, with `ta <session>`, `pa <session>` in a pane, or `ags attach` for all of them. `waiting for trust` means the first launch in a repo new to that agent needs the operator's keypress. Pass on the printed attach command to the operator and leave the prompt for them to answer. The new chat attends nothing until it registers. A `failed` or `died` line means that chat is not there: read the reason before any retry, and on an interrupted launch inspect the existing thread first.

The launchers are the operator's own (`tcl`, `tclf`, `tcls`, `tcxs`, `tcxt`, `tcxl`, `tcxa`) and must be on `PATH`. The script relies on one contract: `<launcher> <name> --no-attach -e <effort> <prompt>` starts a durable interactive chat in a detached tmux session, from the current directory, and prints the session name. `AUTOMETTA_FLEET_CLAUDE_LAUNCHER` and `AUTOMETTA_FLEET_CODEX_LAUNCHER` change the family defaults. The Codex launchers are socket-backed, which native delivery needs. A short-lived worker cannot receive overnight wakes.

Treat each child's reply as evidence to verify. On replacement, hold repo actions until the old chat has stood down or is confirmed inactive and the new owner has been verified.

## Take the watch

Run the plan again: every started repo should now read `exists`, with a live repo owner in the family asked for, once registered. A chat that reported `waiting for trust` also reads `exists` with no live repo owner until the operator answers. Give the operator the attach command again, cover the unattended work meanwhile and do not launch another chat. Read status and the subscriber files again. Verify the global switch, the calling thread under `fleet`, a responsive owner of each named repo's own slot or of every run with work, and a reachable registered transport for each owner (connect to the Codex Unix socket). Both repo and run owners may be live at once, as separate chats. Each chat serves only one repo. Compare owner IDs and repo settings to the starting state. Record any unrelated concurrent change for its owner. A setup reply proves chat reachability. A native receipt requires a new `last_received` on the intended session. Report pending or untested delivery explicitly and respect any fresh-receipt condition on unattended GO.

When a stop time is agreed, read back each attending chat's slot and verify that its `lease_until` equals that stop time. Check the repo slot the chat owns, or its run slot if another chat owns the repo. Leave that other chat's repo slot unchanged unless it attends this run.

Reused chats (`keep` or `exists`) receive no launch note. If a stop time was agreed and any attending chat's slot has a missing or mismatched `lease_until`, send that chat the instruction to run `wakeups.sh enable` for its own session with `--lease-until <agreed stop time>`, adding `--run <run id>` for a run slot, or give the operator the same instruction with the attach or reconnect command. Read the slot back and name any slot still unmatched to the operator before they leave.

Continue **in this conversation** with `watch-the-watchers` for the named scope. Reuse its fleet log, registration and any existing backstop for this attendance. Verify that the backstop targets this thread and expires at the agreed stop. A superseded watcher must stand down. Report partial coverage when it cannot be confirmed. Keep one line per repo showing the tmux session to attach, the session to reconnect to, GO/hold, current stage, receipt and next action. After a quota reset, check for a real stage start. At handback distinguish completed stages, failed verification and a deliberately parked run.
