# Autometta release history

These notes describe the changes as they shipped. For the current workflow see the [README](../README.md) and [runbook](runbook.md).

| Date | Autometta |
| --- | --- |
| 2026-05 | v0.1.0 - dispatch contract, tick loop and unattended launchd path |
| 2026-08 | v0.2.0 - TUI, pipeline pairs, stale-build warning and verifier bake-off |
| 2026-09 | v1.0.0 - typed fact ledger, guarded SDK verifier route, frozen card assertions and network preflight |
| 2026-10 | v1.1.0 - model-scoped reserve, live agent progress, stage dependency graph and Codex admission below full usage |
| 2026-12 | v1.2.0 - bounded fix loop with a fixer and a referee, attempt ledger, stacked starts, seat checks and a learning loop for the harness itself |
| 2026-12 | v1.3.0 - operator holds, a one-day budget, card-test before dispatch, wake-up leases and run slots, scheduled starts and fleet start-up |

## v1.2.0 (5 December 2026)

- **Controller retired.** The scheduled controller agent is gone. Lifecycle notices and bounded native wake-ups replace it.
- **Card quality.** Card lint, a first-attempt rate, and the card-review and oracle skills.
- **One tick agent per machine**, instead of one per repo.
- **A learning loop.** Harness lessons go to a proposals ledger and are decided at a weekly review. See [How it learns](../README.md#how-it-learns).
- **Failing closed.** An unreadable budget file refuses that repo's dispatch. An unknown Claude quota reading holds Claude dispatch. A provider limit that lands mid-run pins the work on a branch before the stage is rewound. An interrupted dispatch is charged once.
- **Spend, before and after.** A headroom report at card preparation compares the card and batch estimates with the remaining budget. The dashboard, TUI and ticker show the running dispatch's spend against a typical one. A run summary can be rendered at a finish or a halt.
- **Unattended runs.** The `yolo` skill attends a queued run with the operator away. Agree caps and a stop time up front. Each stage stops at its agreed attempt ceiling (ten by default). The decision log is there to read in the morning.
- **A fix loop and a referee.** An implementation FAIL gets bounded repair rounds from a fixer, each judged by a fresh verifier, and what the loop cannot settle goes to a referee from the other family before it reaches the operator. Every FAIL verdict names its failure class, and a candidate that fails the contract check fails its attempt instead of halting the repo. A per-stage attempt ledger records every attempt, fixer round and the stage's total tokens, and the dashboard and TUI show them.
- **Stacked starts.** A card that opts in can start its worker while its one unlanded prerequisite is still being verified. It is verified and landed only after that prerequisite lands, and a prerequisite that fails holds it without counting a failure.
- **Advice and seats.** Relevant lessons are shown at carding and dispatch, and each dispatch records which it was shown. Card lint notes a low-tier worker on a harness-core card. The tick reads Claude quota from Claude Code itself when the exported reading is stale or missing, and queue insertion and verifier hand-offs wake the fleet tick.
- **Fleet attendance.** The `watch-the-watchers` skill puts one master chat above the per-repo chats. A read-only script, `scripts/fleet-watch.sh`, prints the fleet on one screen with a digest over the signals that wait for someone, so the chat spends a turn only when that digest moves. It covers a repo whose own chat has gone deaf and brings decisions to the operator.

## v1.3.0 (27 December 2026)

- **An operator hold.** `autometta hold REPO` stops one repo from starting new work now, at a set UTC time or at the next pause, and lets running work finish. `autometta release REPO` lifts it.
- **A budget that means one day.** The budget file counts tokens and ticks for one UTC calendar day and enforces what it says. The budget file's wall-clock cap is gone. A stage's own time limit is unchanged.
- **Test the card before dispatch.** `autometta card-test` replays a committed card in a disposable clone. It runs strict lint, the contract gate and every declared check, and proves the frozen test fails on its base. The passive preparation meter records the start for an admission receipt. Card lint applies the same admission rules as the queue.
- **Fix-loop follow-ups.** The round ceiling counts the attempts already spent. The reaper leaves a run worktree alone while its fix loop is open. The tick says why no fix loop opened, and a fixer's disputed evidence is kept. The dashboard shows overall attempts and fix-loop rounds as two columns, and an Active queue filter cuts the stage table down to the current run's work.
- **Wake-up leases.** A wake-up registration lasts 48 hours as standard. The operator can set a different end and one verb renews every live owner. Each chat has its own routine wake allowance, and a held routine wake shows in the fleet picture.
- **Hermetic smokes.** The offline suite gives each smoke its own throwaway controller home and fails any smoke that changes the Git config of the checkout it runs from. The contract gate refuses a frozen block with no end marker.
- **Fleet start-up.** The `autometta-fleet-run` skill and `scripts/fleet-spinup.sh` start or reconnect one orchestration chat per subscriber and hand the fleet watch to the chat that asked. They call the operator's own tmux launchers, which are not in this repo. [Setup](setup.md#optional-launchers-for-fleet-start-up) gives the contract a replacement has to meet.
- **Lessons for orchestration chats.** A chat running a queue is shown the lessons tagged for orchestration as they are recorded, not only the ones matched to a card.
- **Shorter pauses.** A provider limit refusal pauses the repo to the reset the provider states. Where the refusal gives none, the pause runs to the reset in a fresh quota reading, and where that is missing too it lasts one hour. A reserve pause ends on the first fresh reading that shows its window back outside the reserve. A quota hold applies to one card. The tick starts a later card that is admissible, and pauses only when none is.
- **Card preparation.** Card review pins the baselines it checked. A card can declare a known worker-seat gap so `card-test` records it instead of failing. Dispatch flags a card whose text changed after it was queued. Preparation starts through the configured checkout and names the launcher revision, and the preparation meter measures without interrupting. A two-week preparation trial began on 2026-12-08.
- **Cost tolerance.** `autometta cost-tolerance show` prints the selected profile (`low`, `medium` or `high`, default `high`) beside the caps in force. The profile is read-only. No gate enforces it yet.
