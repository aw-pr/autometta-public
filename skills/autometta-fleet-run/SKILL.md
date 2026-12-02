---
name: autometta-fleet-run
description: Start or reconnect one Autometta orchestrator per named subscriber and make the invoking Codex or Claude chat their fleet watcher. Use for fleet startup and coordinated orchestrator changeovers.
---

# Autometta fleet run

Example invocation: `$autometta-fleet-run cat-herdr emergence-lab emergence-viewer`. The current conversation owns the fleet watch. Each named repo gets its own interactive primary chat for run control. A request for setup authorises starting chats and assigning those roles. Carry forward each repo's actual GO, holds, queue and spend limits. New run authority comes from the operator.

## Establish scope

1. Locate the Autometta checkout and use its `scripts/`. Resolve each requested name against the subscriber registry, including disabled subscriptions. In Bash, source `scripts/subscribers.sh`, enumerate `sort_subscribers`, and read `repo_path` and `enabled` with `read_subscriber_field`. Deduplicate physical paths. Ask for missing names or ambiguous matches before acting on those entries.
2. Read `wakeups.sh status`, `wakeups.sh limits`, `fleet-watch.sh`, and `install-escalation-hook.sh --check --family all`. Capture the fleet owner, each named repo's owner, pending batch, last receipt and lease. Check the actual chats for current work, standing authority and any scheduled check-in. A quiet pane or a shared app-server socket alone says little about the health of a particular conversation.
3. Identify the invoking thread from its own harness. Use an explicit fleet scope even when invoked in a subscriber. In that case run fleet reads from the Autometta checkout or a neutral directory and use the fleet picture for cross-repo coverage, since ordinary hook summaries can be cwd-filtered. Inspect whether this thread already owns a repo. Arrange its handover to that repo's own chat if named. If it also owns an unnamed repo, surface the conflict before transferring that scope.

## Assign owners

Register the **calling chat** first. For Codex run the following from that chat, with `scripts` set to the Autometta scripts directory. For Claude use `claude` and the calling session's verified ID. The command enables global wake delivery. Reuse a correct live registration. Read status back after each transfer.

```sh
"$scripts/wakeups.sh" enable codex --session "${CODEX_THREAD_ID:?}" --fleet
```

For each named repo:

- **Responsive owner:** verify the repo path, session ID, current run and ability to answer in that thread. Reuse it unless the operator requested a replacement.
- **Stuck or superseded owner:** inspect outstanding native delivery and in-flight actions. Coordinate one handover with the old chat where reachable. Retire its supervision timers through their owner and preserve ongoing stage work. A pending batch or latched delivery error belongs to the old owner/operator for reconciliation. Park that transfer until reconciled, including when its lease lapsed. Leave the other repos free to proceed.
- **Missing or replaceable owner:** start one durable interactive chat in the registered repo root. Recheck the owner and existing sessions immediately before launch. On the managed Mac, use the existing named tmux launcher from that directory, for example `(cd "$repo" && tcxa "$session_name" --no-attach)` for Codex Astra. Use the launcher for the requested family/model and pass `--effort` when specified. Choose an unused tmux name. On a name collision or interrupted launch, inspect the existing thread before retrying. Use the socket-backed Codex launcher for native delivery. A short-lived worker cannot receive overnight wakes.

Send this brief **only to the identified repo chat**, filling in the actual path, run, prior decisions and stop time. Treat the reply as evidence to verify:

> You own orchestration for REPO. The fleet watcher is THREAD. Verify your physical cwd and your own thread ID. Read the current queue, run, active agents, recovery decisions and wake record. Register your own session for this repo if needed. Report your session ID, subscription, lease, current stage, pending wake or last native receipt, and what you can do under the existing GO. Use autometta-escalations while the operator is present or yolo within agreed unattended authority. Preserve any hold or missing GO.

Use the harness's thread-message tool when the child ID is known. For a newly launched tmux chat, wait for the interactive prompt, paste the brief into its exact pane with a named tmux buffer, then submit it. If startup or delivery times out, inspect that same pane and thread before sending anything again. On replacement, hold repo actions until the old chat has stood down or is confirmed inactive and the new owner has been verified.

In a Codex child the registration command is `"$scripts/wakeups.sh" enable codex --session "${CODEX_THREAD_ID:?}" --repo "$repo"`, evaluated **inside that child**. Give it the resolved script and repo paths as data. For Claude use its verified session ID. When the operator supplied an attendance deadline, apply the supported `--lease-until` UTC option at registration if needed. Inspect the record first because re-enabling can overwrite delivery diagnostics. If a child auto-registered on startup, verify that registration before issuing another command.

## Take the watch

Read status and the subscriber files again. Verify the global switch, the calling thread under `fleet`, one distinct responsive owner per named repo, and a reachable registered transport (connect to the Codex Unix socket). Compare owner IDs and repo settings to the starting state. Record any unrelated concurrent change for its owner. A setup reply proves chat reachability. A native receipt requires a new `last_received` on the intended session. Report pending or untested delivery explicitly and respect any fresh-receipt condition on unattended GO.

Continue **in this conversation** with `watch-the-watchers` for the named scope. Reuse its fleet log, registration and any existing backstop for this attendance. Verify that the backstop targets this thread and expires at the agreed stop. A superseded watcher must stand down. Report partial coverage when it cannot be confirmed. Keep one line per repo showing the session to reconnect to, GO/hold, current stage, receipt and next action. After a quota reset, check for a real stage start. At handback distinguish completed stages, failed verification and a deliberately parked run.
