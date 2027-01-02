# Autometta Operator Manual

This is the single operator reference for Autometta: what has shipped, every
`autometta` command, and the runbooks for driving the system end to end. It
links out to the deep design docs under `docs/` rather than duplicating them.

Autometta is a pattern library for headless agent orchestration on one machine.
It dispatches worker and verifier agents across two CLI families (Claude Code
and Codex CLI) in the same working tree, and uses cross-family verification:
one family checks the other's work. Latest tagged release: v1.3.0. Single
operator; macOS reference platform, Linux cron path. Native Windows is
unsupported and WSL2 is untested.

If you are new, read in this order: this manual for orientation, then
`docs/dispatch-contract.md` (the load-bearing document) and `docs/lessons.md`
(the gotchas) before your second dispatch.

---

## 1. What is delivered

Autometta ships in two layers plus an observability layer. All three are
shipped today and have been self-hosted against this repo.

### Layer 1 - Dispatch contract (pass 1)

The contract between an orchestrator session and a single worker for one unit
of work: stage card to worker prompt to sandbox boundary to acceptance command
to verifier handoff to commit. Driven by a human in an orchestrator session.

- Templates: `templates/stage-card.md`, `templates/worker-prompt.md`,
  `templates/verifier-prompt.md`, `templates/orchestrator-checklist.md`.
- Design: `docs/dispatch-contract.md`. Gate model: `docs/verification.md`.

### Layer 2 - Autonomous tick loop (pass 2)

A cron or launchd driven tick that reads `state/state.yaml`, dispatches one
worker and/or verifier, writes the next state, and exits. The budget file is
the only safety: a hard stop on bounded spend, with no retries or backoff.
Two adjacent stages with declared, disjoint path claims may run as a pipeline
pair, while verification and landing remain in queue order.

- Runtime: `scripts/tick.sh`, `scripts/spawn-worker.sh`,
  `scripts/spawn-verifier.sh`, `scripts/budget.sh`.
- Housekeeping: `scripts/reap-worktrees.sh` collects run worktrees
  (`../<repo>-run-<stage>`) that no stage still needs, after every tick.
  Run it by hand with `--dry-run` to see what it would do.
- Schemas: `schemas/state.yaml.json`, `schemas/budget.json`.
- Design: `docs/tick-loop.md`. Operator setup: `docs/setup.md`.

The tick never moves `repo_root`'s HEAD. It snapshots state onto the
`autometta/state` ref with git plumbing rather than checking that
branch out, and it fast-forwards a base branch by moving the ref rather than
checking base out. Both used to run `git checkout` in the shared tree, which
put an operator commit on the wrong branch on 2026-08-23. See
`docs/tick-loop.md` section (j); `scripts/state-branch-smoke.sh` is the
offline proof, and it replays the race rather than arguing about it.

The loop sits on top of the dispatch contract and never bypasses it. You can
use the dispatch contract without the loop; you cannot use the loop without the
contract.

### Layer 3 - Agent observability

Catches silent agent deaths in both manual and loop dispatches.

- Per-agent liveness registry: `state/active-agents/<pid>.json`, written by
  `scripts/register-agent.sh`.
- Heartbeat watchdog: `scripts/heartbeat.sh` surfaces stalls and over-budget
  conditions to `state/heartbeat.json`. It never retries, and it kills only a
  runaway token outlier or a Codex run past its weekly run cap; exit is
  always 0 so it cannot break a tick.
- tmux viewer: `autometta attach <repo>` opens `tui`, `repo` (full-window
  repo ticker) and `log` windows; the control-plane session adds `status` and
  `fleet`. Window set and keys in section 6. `scripts/agent-ticker.sh` is a
  standalone ticker that `attach` does not launch. For watching chats and
  runs day to day, section 6 recommends Cat Herdr, a separate tool.
- Polling primitive: `scripts/watch-agent.sh` - a manual dispatch blocks on it
  until the agent exits cleanly (0), goes STUCK (2), or gets bad input (3).
- Design: `docs/observability.md`.

### Cross-cutting features shipped

- **Auth routing (subscription vs API key vs free).** Per-family billing route
  resolved per repo, with a fail-closed `op-fetch` path. See section 5 and
  `docs/setup.md` section 7.
- **SDK verifier routes.** Both families have verifier transports alongside
  CLI dispatch. Claude's raw API SDK route supports prompt caching and
  requires API credentials; subscription routes must satisfy the transport
  guard. The Claude Agent SDK is opt-in. See `docs/sdk-verifier.md` for
  preconditions, resolution and the transport matrix.
- **Worker dispatch envelope.** The worker's structured completion signal,
  validated against `schemas/envelope.json` by
  `scripts/validate-envelope.sh`, written to `state/envelopes/` (or, for a
  subscriber still vendoring a pre-card-104 worker prompt, `state/handoffs/`).
  It is the sole completion signal a worker emits. Design:
  `docs/dispatch-envelope.md`.
- **Dashboard.** A static HTML dashboard regenerated from subscriber state.
  `scripts/dashboard.sh`, `scripts/aggregate-dashboard.sh`. See
  `docs/dashboard.md`.
- **Terminal UI.** A live run and history view over the
  same per-repo dashboard aggregate. Run `autometta tui [repo-path]`; see
  section 6.
- **Publish workflow.** A private `dev` line and a clean public `publish`
  line, with a fail-closed git gate and publish-guard hooks. See section 7 and
  `docs/PUBLISH-WORKFLOW.md`.
- **Local Homebrew install.** `scripts/install-homebrew-local.sh` renders a
  local tap from the working tree.

---

## 2. CLI command reference

The `autometta` CLI (`bin/autometta`) is a thin wrapper over the scripts in
`scripts/`. Run with no arguments to print usage. Every subcommand below maps
to one backing script.

| Command | What it does |
|---|---|
| `autometta --version` | Print the resolved build SHA, root, resolution origin and checkout/installed state. In a checkout it uses Git; an installed build uses its `VERSION` stamp. This is distinct from the latest release tag. |
| `autometta init-host` | One-time host setup: create the Autometta home (`~/.autometta` by default) and its subdirectories. It runs `check-deps` first, asks on a terminal for the daily token cap each repo inherits (`AUTOMETTA_HOST_TOKEN_CAP` answers it; default 100,000,000), writes it to `config.yaml` as `token_cap_total`, and installs the reserve mandate when none exists. See `docs/setup.md` section 2. |
| `autometta init [repo-path]` | Run `init-host`, subscribe the repo and ensure a tmux viewer. Defaults to the current directory. On macOS subscription installs or refreshes the fleet LaunchAgent too. Review generated setup and commit files intended to be tracked; honour existing ignore rules and keep `.autometta.local.yaml` local. Check auth and budget before queueing. |
| `autometta subscribe [repo-path]` | Subscribe a repo to the fleet tick without the full init flow. Defaults to the current directory. |
| `autometta refresh-repo <repo-path> [--dry-run] [--adopt]` | Refresh one subscriber's vendored dispatch contract from the resolved Autometta root. It refuses dirty vendored paths and in-flight work; `--adopt` creates the vendor stamp for a first refresh. |
| `autometta refresh-all-repos [--dry-run]` | Refresh the vendored dispatch contract across every enabled subscriber, naming every skip or refusal. |
| `autometta card-test REPO CARD [--timeout SECS]` | Test a committed card before it is queued. It replays the card in a disposable clone with a disposable home: strict lint, the contract gate, the frozen test on the dispatch base (which must fail there) and each declared check. A FAIL exits 1. Declare each known worker-seat gap with its cause using `- **Seat gap:** check N: CAUSE` to record the replay mismatch as GAP. The receipt is `state/card-tests/<stage-id>.json`. See [the dispatch contract](docs/dispatch-contract.md#test-the-card-before-dispatch). |
| `autometta run-checks --out FILE CARD` | Run Checks one at a time and record the results in FILE. Use the copy of CARD inside the tree under test, such as the run worktree. Exit 0 means all Checks passed, 1 means at least one Check failed, 2 means the runner refused the call, and 3 means Checks remain. Repeat the same call while it exits 3. |
| `autometta chat-evidence run REPO STAGE [--check N --criterion C] [--again REASON] [--timeout SECS]` | Measure the declared commands or supply a Check for an environment FAIL. See [docs/chat-evidence.md](docs/chat-evidence.md). |
| `autometta chat-evidence check REPO STAGE` | Check the newest receipts against the candidate and print JSON. See [docs/chat-evidence.md](docs/chat-evidence.md). |
| `autometta heavy-slot [--kind sweep\|single] [--label TEXT] -- COMMAND ...` | Run a heavy test command in the machine's shared queue, so chats do not overload the host between them. `card-test`, `batch-baseline.sh` and `merged-checks.sh` take a slot themselves. See [one queue for heavy test runs](docs/dispatch-contract.md#one-queue-for-heavy-test-runs). |
| `autometta add-stage <repo-path> <stage-card-path>` | Append a stage to a subscribed repo's `state.yaml` from a stage card. It inherits the active `run_id` from the most recent pending or in-progress stage, or starts a new UTC timestamped run when none is active; historic rows are not backfilled. It warns when the card has no fresh passing `card-test` receipt and ends the preparation meter if one was started for this card; neither blocks the insertion. |
| `autometta prep-start CARD [--source ROLE FAMILY FILE ...]`, `autometta prep-stop`, `autometta prep-usage --since ISO [--until ISO] --source ROLE FAMILY FILE ...` | Start passive measurement in the target repo before the chat's first authoring turn. Use the printed UTC start and explicit transcript paths for the `prep-usage` receipt at admission. `prep-stop` ends the meter, as does inserting that card. See [the cost log](docs/cost-log.md#preparation-meter). |
| `autometta attempts show <repo> <stage>`, `autometta attempts backfill <repo> [<stage>] [--write]` | Read a stage's attempt ledger: every attempt, fixer round and the dispatch total. `backfill` previews events derived from the cost log for stages that have no ledger, and `--write` saves them. See [observability](docs/observability.md). |
| `autometta status` | Per-repo table: enabled flag, current stage, status, budget (ticks/failures), and the live process plus log path. A disabled repo with a live registered agent shows `in-flight` and lists each live agent on an `in flight:` line under its row. Any stage whose run branch is still waiting to be merged into its base branch gets an `awaiting integration` line under the repo's row, naming the branch to merge. Reads each subscriber's `state.yaml` and `budget.json`. An `operator hold:` line appears while a hold is held, scheduled or armed, and a `budget overrun:` line when recorded spend or work ticks have reached a binding cap. Requires `yq` and `jq`. `scripts/status.sh --repo <path>` narrows the table to one subscriber; the tmux status pane uses it so an attached dash shows the repo you attached to. |
| `autometta graph [--repo <repo-path>] [--json]` | Read-only dependency readiness, blockers and landed-code evidence. See [the dependency guide](docs/dependency-graph.md). |
| `autometta attach [repo-path] [--dry-run]` | Open or refresh the tmux viewer (`autometta-<repo>`). An ordinary subscriber gets `tui`, `repo` (full-window repo ticker) and `log` windows. The `autometta-autometta` control-plane session opens `tui`, `repo`, `status`, `fleet` and `log`, and lands on `tui` like any other session; its `repo` window is the fleet page scoped to the autometta repo. An interactive attach replaces an existing viewer so ticker changes take effect; `--dry-run` prints the commands and `--ensure` (used by `init`) creates only when absent. A separate job refreshes fleet `data.json` every 120 seconds. Orphaned viewers whose subscriber is disabled or gone are reported. |
| `autometta tui [repo-path]` | Open the full-screen terminal UI for one repo, defaulting to the current directory. It polls the shared per-repo dashboard aggregate every five seconds (`AUTOMETTA_TUI_INTERVAL`). |
| `autometta detach [repo-path\|--all]` | Remove one tmux viewer, defaulting to the current repo, or tear down every `autometta-*` viewer with `--all`. Other tmux sessions are never touched. |
| `autometta tick [--repair]` | Run one tick across subscribers: read state, dispatch one worker and/or verifier, write next state, snapshot state onto `autometta/state`, sweep retention and stale run worktrees, exit. A declared pipeline pair may dispatch worker N+1 while verifier N is live, but landing remains ordered and overlap escalates. It never changes the branch checked out in a subscriber's own checkout. `--repair` requeues every stalled or failed stage across all enabled subscribers, via the same reset `scripts/requeue-stage.sh` performs by hand; it leaves `in_progress` and `verifier_failed` alone, refuses a stage whose card no longer resolves (`stall_marker: card_missing`), skips a repo still over a spend cap, and stops at `repair_attempts` 2 per stage (`AUTOMETTA_REPAIR_ATTEMPT_CAP`). |
| `autometta tick --reset-halt <repo-path>` | Clear tick and failure counters for one enabled subscriber. Retains spend, breach history and any active spend halt. |
| `autometta tick --reset-halt [--reset-tokens]` | Clear tick and failure counters across all enabled subscribers. The optional flag also clears the current window's token spend. |
| `autometta phat-controller recovery-plan REPO STAGE` | Print the episode-bound decision form, failed criteria and attempt headroom. The orchestration chat supplies the diagnosis and route. |
| `autometta phat-controller repair-activity REPO STAGE ACTION PLAN.json [OWNER]` | Use `claim`, `investigating`, `fixing`, `release` or `takeover`. Supply a display name with `claim` and `takeover`. Repeat the current phase to refresh the 30-minute claim. CLI status, the terminal UI, the dashboard and fleet watch show the activity beside the stage outcome. |
| `autometta phat-controller fix REPO STAGE [BRIEF]` | Dispatch a fixer on the preserved commit under your current repair claim in phase `fixing`. |
| `autometta phat-controller referee REPO STAGE [TRIGGER [VERDICT]]` | Dispatch or collect the cross-family referee for a preserved FAIL. The final JSON line reports `dispatched` or `ruled` with a decision for `reassess` or a brief for `fix` (exit 0), `running`, `refused` or a parked ruling (exit 3), or `failed` for a missing ruling (exit 1). An open fix loop refuses the `chat` trigger. The default trigger is `chat` and the default verdict is the stage's current verifier report. |
| `autometta phat-controller referee-flags REPO [--since TIME]` | Print the operator's hand-back list as JSON lines in recording order. The optional ISO timestamp is inclusive. Exit 0 includes an empty list. |
| `autometta phat-controller fix-collect REPO STAGE` | Collect the finished round under the same claim. Exit 0 means the `fixed` candidate passed the repair checks. Run the printed `reassess` command to request verification. Exit 3 indicates a dispute, a blocked or refused candidate, a live fixer, or a stale or unowned claim. If the fixer exits without a valid envelope, collection exits 1 and names the log to inspect, whatever the state of the run worktree. |
| `autometta phat-controller reassess REPO STAGE DECISION.json` | Restore the preserved candidate or accept a bounded child commit. Archive the failure and give the next eligible verifier the evidence index. Decisions and the unattended mandate are described in the escalation and YOLO skills. |
| `autometta phat-controller recovery-report REPO --since DATE [--limit N]` | Show the first N recorded verifier failures from the given UTC time (default 10), the next route, recorded role spend, newly failing criteria and seconds to independent PASS. Collection starts with this version. Null means pending or unavailable. |
| `autometta phat-controller <verb> [args]` | Run a queue-minder verb. Besides the rows above, the verbs are `picture`, `preserve`, `rebrief`, `propose-amendment`, `requeue`, `stale-halt`, `merge-awaiting` (the landing verb), `smokes`, `push`, `queue-card`, `escalate` and `journal`, each under the guards in `scripts/phat-controller.sh`; `resume-to-verifier <repo> <stage-id> [--accept-partial \| --dispatch-fault HALTED_AT]` sends a returned worker envelope on to its verifier without a fresh worker dispatch (`--accept-partial` admits a `partial` envelope; `--dispatch-fault` takes the `halted_at` of a verifier dispatch-configuration halt, clears that one matching halt and sends the same candidate back to its verifier, and refuses if another hold or stage is active). There is no controller agent: the tick does the mechanical recovery and escalations go to the operator's orchestration chat (`docs/proposals/controller-retired.md`). `autometta warden ...` is the deprecated alias. |
| `autometta drain start [--cap N\|--lift] [--hours H] [--repo PATH] [--reason TEXT] [--ignore-reserve] [--replace]`, `autometta drain status`, `autometta drain end` | Start, inspect or end a bounded, self-expiring host-level drain that temporarily raises the effective token cap without editing repo budgets. A drain lasts 8 hours unless `--hours` says otherwise, and a request over 12 hours (`AUTOMETTA_DRAIN_MAX_SECONDS`) is refused. `--lift` raises the cap to `AUTOMETTA_DRAIN_LIFT_CAP` (default 1,000,000,000). `--repo` repeats. `--ignore-reserve` suspends the window reserve for the life of the drain. A second start joins a compatible drain and is refused otherwise unless `--replace` is given. See [budget drains](docs/budget.md). |
| `autometta cost-tolerance show [REPO] [--json]` | Show the selected cost-tolerance profile and, with a repo path, the caps currently in force and their sources. The profile is `low`, `medium` or `high` (default `high`), set by `cost_tolerance:` in the controller home's `config.yaml` or by `AUTOMETTA_COST_TOLERANCE`, which wins. An invalid value exits 2. The command is read-only and no gate enforces the profile yet: every value reports `wired: false`. |
| `autometta hold REPO [--at UTC \| --on-next-pause]` | Hold new worker and fixer starts now, at a future UTC cutoff (`YYYY-MM-DDTHH:MM[:SS]Z`), or at the next session-reserve pause or provider limit refusal. REPO may be a registry name or a repo path. |
| `autometta schedule REPO --at UTC [--reason TEXT]` | Set the time queued work can start (`YYYY-MM-DDTHH:MM[:SS]Z`). Run again to move the start. An existing operator hold is left alone. A time before a provider or quota pause ends is refused. REPO may be a registry name or a repo path. |
| `autometta release REPO` | Remove the repo's held, scheduled or armed operator hold. Existing budget and quota gates still apply. REPO may be a registry name or a repo path. |
| `autometta caps REPO [--ticks N] [--failures N]` | Set the tick cap, the consecutive failure cap, or both, while the operator is present. REPO may be a registry name or a repo path. Clears no halt. |
| `autometta check-deps` | Verify required tooling is present: bash 3.2+, jq, git, codex, claude, python3, yq, agent-whoami, op-fetch and op are required; tmux is optional (attach viewer). Also refuses credential-bearing symlinks in the checkout. |
| `autometta check-build` | Compare the installed build with the source checkout file by file and report which root the loaded fleet tick runs. |
| `autometta dashboard [--repo <repo-path>] [--page <name>] [--open] [--watch] [--serve] [--interval <secs>] [--port <port>]` | Regenerate the static dashboard under the controller home. It opens the one-page view (Flow, Now, Cards, Spend); `--page dashboard` or `--page throughput` opens an earlier page. `--repo` narrows it to one subscriber; `--open` opens it in the default browser; `--watch` regenerates `data.json` every `--interval` seconds (default 5) until interrupted; `--serve` is `--watch` plus a loopback http server on `--port` (default 8787) so the page polls by fetch. |
| `autometta web [--port N] [--interval SECS] [--repo PATH] [--open]` | Prototype. Serve the dashboard pages, the running agents and the pending escalations on `127.0.0.1`, read-only. `--port` defaults to 8788 (0 picks a free port). The data is rebuilt when a request finds it older than `--interval` seconds (default 5), and never with nobody asking. `--repo` narrows it to one subscriber; `--open` opens the page in the default browser. See `docs/dashboard.md`. |
| `autometta failures (<repo-path>\|--fleet) [--json]` | Itemised failures history on demand: every terminal-status stage and every non-pass dispatch, with tokens lost. Moved out of the live ticker panes so they stop competing for space; `--fleet` covers every enabled subscriber instead of one repo. Reads the same aggregated JSON the pane it reports for reads, so the two never disagree. |
| `autometta first-attempts <repo-path> [--json] [--since <n>]` | Report first-attempt outcomes by run from stage history and commit provenance. |
| `autometta wake <enable\|disable\|status\|acknowledge\|renew\|release\|limits> [options]` | Manage optional native idle wake-ups for orchestration chats. A registration lasts 48 hours. Use `enable --lease-until <UTC time>` with a chat session to set its end up to seven days ahead, or `renew` from an operator terminal to renew all live owners without a delivery error. `enable --run RUN_ID` registers for one run. `release <family> --session <id>` closes a session's slots. `limits` prints the rate bounds in force; `limits --set NAME=VALUE` changes one within its allowed range and `limits --clear` returns to the defaults: 15 wakes an hour and 72 a day across the fleet, of which routine wakes may use 6 an hour and 24 a day, with 24 routine wakes a day per chat, 4 an hour per card and a 120-second cooldown. `flush`, `hook` and `wait` are plumbing for the hooks and the tick. See [the wake-up contract](docs/tick-loop.md#bounded-native-idle-wake-ups) for leases, caps and delivery requirements. |
| `autometta retro-grade [--last N] [--dry-run]` | Build and optionally submit an Anthropic Message Batch that re-runs the current verifier rubric over recent completed stages. |
| `autometta proposals <verb> [args]` | The harness proposals ledger, `memory/proposals.jsonl`. `add` records a suggested harness change with its evidence; `recur` adds evidence to an open proposal and leaves its status unchanged; `list` shows open items with recurrence counts; `due` prints review reasons and undecided proposals as JSON, with optional `--seen FILE` to account for the previous notice; `approve`, `reject`, `merge`, `card` and `land` record the weekly review's decisions and the card and commit that followed; `unlifted` lists verifier `HARNESS:` lines across the subscriber registry that no proposal cites yet, and `dismiss` records one as outside the harness; `lint` gates the file. Every write needs the recording agent's identity (`--agent` or `$AUTOMETTA_AGENT`). See [learning log](docs/learning-log.md). |
| `autometta lessons match REPO CARD --role author\|worker\|verifier [--json]`, `autometta lessons match REPO --role orchestrator [--json]`, `autometta lessons outcomes REPO [--id ID] [--json]` | Read advice from the proposals ledger. `match` ranks the lessons relevant to a card's paths and capability tags, or the lessons tagged for orchestration chats. `outcomes` lists which lessons each dispatch was shown and the verdict that followed. Both are read-only. See [learning log](docs/learning-log.md). |
| `autometta install-launchagent [<repo-path>] [--interval N]` | macOS: install one fleet LaunchAgent, `com.autometta.tick.fleet`, once per machine. Subscribing a repo re-runs this idempotent installer; it removes legacy tick agents. The interval is in seconds (default 300). |
| `autometta uninstall-launchagent [--dry-run / --keep-plist / <repo-path>]` | macOS: without a repo, list waiting stages, unload `com.autometta.tick.fleet` and remove its plist. Use `--dry-run` to list stages without changes or `--keep-plist` to unload the tick and retain its settings. Use `launchctl bootstrap` to load a kept plist again. A successful unload leaves a notice for every enabled repo with waiting stages. With a repo, remove only its legacy tick agent and leave the fleet agent unaffected. The repo need not exist. A repo named `fleet` is refused. |
| `autometta uninstall-launchagent-phat-controller` | macOS: unload and remove the retired phat-controller LaunchAgent. Safe to run when none is installed. |
| `autometta install-homebrew-local [--dry-run]` | Render and install the local Homebrew tap from the working tree. Rerun after every `git pull` of this repo. |
| `autometta auth status` | Per-family table: mode (`subscription`, `api`, or codex-only `local`), provenance (env, manifest, default), and ref status. Also prints which `op-refs.local.sh` was loaded, whether `op-fetch` is on PATH, and the sibling `CODEX_HOME` state. No token spend. |
| `autometta auth check <codex\|claude> [--role worker\|verifier]` | Probe one family without spending a token. With `--role` the check follows dispatch precedence for that role (role override, family override, manifest keys, then the subscription default) and a refusal names the setting that chose the route. `subscription` reports no-key-fetch; `api` resolves the ref via `op-fetch --print` and, for codex, checks the sibling `CODEX_HOME`; codex `local` runs the Ollama server/model preflight. Each route returns `PASS`, `FAIL`, or the explicit subscription result. |
| `autometta panel <stage-id> [repo-path]` | Dispatch the read-only verifier panel for a stage card resolved from the repo's canonical or legacy card locations. |

Notes:

- The Autometta home is `$AUTOMETTA_HOME` (default `~/.autometta`). The old
  `$PHAT_CONTROLLER_HOME` spelling is a deprecated one-release fallback.
  Subscribers live in `<home>/subscribers/*.yaml`; tick logs in `<home>/log/`.
- After the one-time home migration, rerun `autometta install-launchagent
  <repo>` at a queue gap so the installed plist adopts the new working
  directory.
- `tick` halts the loop (writes `budget.json.halted = true`) on any cap or
  blocking condition rather than retrying. See section 4 for halt reasons.

---

## 3. Runbook - your first dispatch (pass 1, five minutes)

No `scripts/`, no `tick.sh`, no cron. This is the dispatch contract by hand.

1. Clone Autometta somewhere reachable from your target project.
2. In the target project, open an orchestrator session in Claude Code (or
   Codex CLI; the orchestrator role is family-agnostic).
3. Copy three templates into the target repo:
   ```sh
   mkdir -p stage-cards
   cp <Autometta>/templates/stage-card.md stage-cards/01-my-first-stage.md
   cp <Autometta>/templates/worker-prompt.md /tmp/worker-prompt.md
   cp <Autometta>/templates/orchestrator-checklist.md /tmp/checklist.md
   ```
4. Fill in `stage-cards/01-my-first-stage.md`: one objective, one deliverable,
   one acceptance command. Walk the checklist in `/tmp/checklist.md` as you go.
5. Dispatch a worker from the orchestrator session and give it the stage card
   path. The worker writes code; you run the acceptance command yourself; if it
   passes, fire a verifier in a different model family to audit the change.
   Commit on green.

Read `docs/dispatch-contract.md` for the full seven-step protocol and
`docs/lessons.md` for the gotchas before your second dispatch.

---

## 4. Runbook - the autonomous loop (pass 2)

When the same dispatch loop is worth automating, install the CLI and subscribe
the repo.

```sh
cd /path/to/autometta
scripts/install-homebrew-local.sh
autometta init /path/to/target-repo
git -C /path/to/target-repo status --short
git -C /path/to/target-repo diff -- .gitignore
autometta status
autometta attach /path/to/target-repo
```

Review and commit intended setup files explicitly. Some target repos track
queue and budget files; others ignore them and use the tick's state snapshots.
Do not force-add ignored runtime state or the local manifest. Configure auth
and a bounded budget before queueing. See [the runbook](docs/runbook.md) for
the ordered cold-start procedure.

Author and review your stage cards, settle open decisions, and freeze any
executable oracle. Run `scripts/card-lint.sh --strict <card>` from this
checkout before queueing; `add-stage` does not run lint. Then queue a card:

```sh
autometta add-stage /path/to/target-repo stage-cards/02-next-stage.md
```

If it refuses because the committed verifier prompt is out of date, run
`autometta refresh-repo /path/to/target-repo`, commit the refreshed files and
queue the card again.

Put the tick under a heartbeat. On macOS, prefer the LaunchAgent (it has
Aqua-session keychain access, which cron lacks):

```sh
autometta install-launchagent /path/to/target-repo --interval 120
```

On Linux, use cron per `docs/setup.md`. Then walk away and inspect in the
morning with `autometta status`, `state/state.yaml`, and the tick log
(`$AUTOMETTA_HOME/log/tick-YYYY-MM-DD.log`).

### State lifecycle

Each stage in `state/state.yaml` carries a `status`, one of:
`pending`, `in_progress`, `completed`, `failed`, `stalled`, `verifier_failed`,
`superseded`.

On worker exit, the tick reads the dispatch envelope and branches:

- envelope says pass: dispatch the verifier.
- envelope says partial: record `worker_envelope: partial` on the stage and
  dispatch the verifier anyway; the deferred criteria reach it as a checklist
  and acceptability is its call, not the worker's.
- envelope says fail: mark the stage failed.
- no envelope written: stall with marker `worker_envelope_missing_after_exit`.
- envelope fails schema validation: stall with marker
  `worker_envelope_invalid` (the bad file is moved aside for inspection).

Other stall markers the tick writes: `card_missing` (the stage card no longer
resolves; `--repair` refuses it), `base_branch_unresolved`,
`dispatch_base_tip_unresolved` and `run_worktree_failed` (the run worktree
could not be prepared), `dispatch_configuration_fault:<role>` (an agent exited
before attempting its role), and the pipeline-pair escalations
`pipeline-rebase-input-missing`, `pipeline-rebase-conflict` and
`pipeline-actual-diff-overlap:<paths>`.

On a verifier FAIL, the stage is set to `verifier_failed`, `current_stage` is
cleared, and the tick attempts to pin failed work on a WIP branch while
retaining the run worktree for operator review. On PASS, inspect
`integration.state` as well as `completed`: `awaiting` means the commit still
needs integration into its base branch.

### Budget and halts

A halt stops the repo at its budget check, a provider pause lasts until its reset, and an operator hold blocks new workers and fixers until release while running work can finish verification and landing.

A pause is a wait, not a halt, and it ends by itself:

- **Limit refusal.** A worker or verifier refused by a provider limit pauses
  the repo until the reset named in the refusal. Failing that, the tick uses
  the earliest reset among that provider's exhausted windows in a fresh quota
  reading. Either is capped at six hours. With neither, the pause is one hour.
  The tick log says which source it used.
- **Reserve pause.** A pause for the window reserve ends on the first tick
  whose fresh reading shows the named window back outside the reserve.
  `autometta phat-controller stale-halt REPO` clears it on the same proof.
- **Quota hold.** With nothing in flight, a card held by quota admission keeps
  its place and the tick starts the first later card that meets its
  dependencies and gate and passes admission. The repo pauses only when no
  later card qualifies.

See `docs/tick-loop.md` for the rules in full.

The budget file (`state/budget.json`) is the only safety. When a cap is hit the
tick writes `halted: true` with one of these canonical `halt_reason` values:

- `token-cap` - tokens charged this UTC day reached the effective token cap.
- `tick-cap` - work ticks used reached `clock_tick_cap`. Only ticks that
  dispatched, reaped or supervised an agent count; a tick that found nothing
  to do charges `idle_ticks_used`, which halts nothing unless the optional
  `idle_tick_cap` is set.
- `idle-tick-cap` - idle ticks used reached `idle_tick_cap`, where one is set.
- `failure-cap` - consecutive failures reached `consecutive_failure_cap`.
- `dirty-working-tree` - retired. Dispatch runs in a sibling worktree, so the
  tick no longer halts on the shared tree. A budget file that still records
  it is historical, and the reason clears at the next window.
- `yq-missing` - the `yq` binary was not on PATH.
- `invalid-stage-id` - a stage id failed the id-format validator.
- `state-corrupt` - the top-of-tick integrity guard found `state.yaml`
  unreadable and could not restore `state/state.yaml.bak`.
- `dispatch-configuration-fault` - a worker or verifier exited before
  attempting its role (bad command, credentials or run worktree state
  symlink); the stage carries `dispatch_configuration_fault:<role>`.
- `controller-escalation` - a pipeline pair needs a human (rebase conflict,
  overlap or missing input) or `phat-controller.sh escalate --blocking` was called; the tail stage's
  `stall_marker` says why.

A window reset that clears a cap halt is recorded in the breach history as
`window-reset` rather than as a halt reason.

Clear a halt for one subscriber once you have fixed the cause.

```sh
autometta tick --reset-halt <repo-path>
```

The path must resolve to exactly one enabled registration. A busy tick lock
causes the command to refuse the reset. The reset records any current breach,
preserves breach history and token spend, and clears `clock_ticks_used`,
`idle_ticks_used` and `consecutive_failures`. A spend halt stays latched while
the spend cap is exhausted.

Omit the repo path to reset all enabled subscribers. To also clear this UTC
day's token spend fleet-wide, pass `--reset-tokens` explicitly. The scoped
form refuses that flag.

```sh
autometta tick --reset-halt
autometta tick --reset-halt --reset-tokens
```

There is no retry, no exponential backoff, and no circuit breaker by design.
See `docs/tick-loop.md` for the full FSM and token accounting.

---

## 5. Auth routes (subscription vs API key vs free)

Every dispatched worker or verifier uses an OAuth subscription (Claude Pro /
ChatGPT plan), an API key, or the free local Ollama route for the codex family.
Resolver fallback with no manifest is `subscription` for both families. The
shipped template recommends `codex: api` + `claude: subscription`. Flip per
repo or per dispatch.

Every launch goes through `op-fetch`, which exec's the child via `env -i` plus
an allowlist plus only the named refs. Subscription mode still goes through
`op-fetch`, so a stray `OPENAI_API_KEY` or `ANTHROPIC_API_KEY` in your parent
shell is stripped rather than silently flipping you to API billing.

### Three files

```
op-refs.sh                                  # committed - placeholder op:// refs
templates/op-refs.local.sh.tpl                    # committed - template
~/.config/autometta/op-refs.local.sh        # gitignored - your real op:// refs
```

Plant your real values at the XDG location (mode 0600). The brew-installed CLI
runs from a Cellar snapshot and cannot see files inside your dev checkout; XDG
is the one place both can read, and it shares one credential set across every
subscribed repo:

```sh
mkdir -p ~/.config/autometta
cp templates/op-refs.local.sh.tpl ~/.config/autometta/op-refs.local.sh
chmod 600 ~/.config/autometta/op-refs.local.sh
# then edit it with the real op:// refs
```

Resolution order: `$AUTOMETTA_LOCAL_REFS`, then
`~/.config/autometta/op-refs.local.sh`, then `<repo>/op-refs.local.sh` (dev
only). `autometta auth status` always prints the file actually loaded.

### Per-repo mode toggle

`.autometta.local.yaml` in the subscribed repo (gitignored under `*.local`)
carries only the mode, never keys:

```yaml
auth:
  codex:
    mode: api          # subscription | api | local
  claude:
    mode: subscription # subscription | api
```

Dispatch-time override beats the manifest:

```sh
AUTOMETTA_CODEX_MODE=api  autometta tick
AUTOMETTA_CLAUDE_MODE=api autometta tick
```

### Sibling CODEX_HOME (required for codex api mode)

Codex prefers `~/.codex/auth.json` over `OPENAI_API_KEY` from the env. Without
isolation the injected OpenAI key is silently overridden by your ChatGPT-mode
auth and the dispatch still bills the subscription. One-time setup:

```sh
mkdir -p ~/.codex-api-only && chmod 700 ~/.codex-api-only
op-fetch --print "$OP_REF_OPENAI_API_KEY" | \
  CODEX_HOME=~/.codex-api-only codex login --with-api-key
```

The spawn scripts export `CODEX_HOME=$AUTOMETTA_CODEX_HOME` and pass it through
op-fetch via `--pass CODEX_HOME` when codex is in api mode, and fail closed if
the sibling is missing or has the wrong `auth_mode`.

### Verify before any dispatch

```sh
autometta auth status         # mode + ref provenance + op-fetch presence
autometta auth check codex    # resolves the ref via op-fetch --print, no spend
autometta auth check claude
```

The spawn fails closed on a missing `op-fetch`, an unset `OP_REF_*`, or an
unresolved placeholder. Full surface: `docs/setup.md` section 7 and the
`auth-route-security` skill.

### Free verifier tier: flip, read and identify

The measured default is the codex-family local route (`gpt-oss:120b`) for
mechanical-acceptance stages, with a frontier verifier retained for
judgement-heavy criteria. See `docs/verifier-bake-off.md` for the evidence.

**Flip a repo onto the free verifier route.** Install, start and populate
Ollama as described in `docs/setup.md` section 7, then set the repo's
gitignored `.autometta.local.yaml`:

```yaml
auth:
  codex:
    mode: local
```

For one dispatch, use `AUTOMETTA_CODEX_MODE=local autometta tick` instead.
There is no Claude-family local mode, and the measured cloud-free candidates
are available only through `scripts/verifier-bake-off.sh`, not as manifest
modes.

**Read a local verifier in the cost log.** Route and tier are independent.
`auth_route` comes from the auth resolver; `tier` comes only from the stage's
identity string (`costlog_append` in `scripts/cost-log.sh` calls
`tier_for_identity` in `scripts/rates.sh`). An identity containing `GPT-OSS`
maps to T5, whose rate row from `rate_for_tier` is zero. A local route using a Terra, Sol or other identity
keeps that identity's tier and estimate; local mode does not rewrite it to T5.
Inspect all three facts together, including the actual tokens captured from
the role log:

```sh
jq -r 'select(.role=="verifier" and .auth_route=="local")
  | "\(.stage_id): identity=\(.identity) tier=\(.tier) tokens=\([.input_tokens,.cached_input_tokens,.output_tokens]|add) estimate=$\(.cost_usd_est)"' \
  state/cost-log.jsonl
```

For a correctly named local GPT-OSS verifier this prints `tier=T5` and
`estimate=$0`; the token total remains real and non-zero. Codex total-only logs
put the total in `input_tokens`, while routes with a full usage breakdown fill
all three buckets, so summing them works for both shapes. The checked-in
fixture behaviour is exercised by `scripts/cost-log-smoke.sh`.

**Identify a running verifier's route.** `autometta auth status` shows the
current per-family resolution from env override, repo manifest, then default,
which is the same precedence used at launch (`scripts/auth-route.sh`). For a
running codex verifier, `ps -p <pid> -o command=` identifies the local route by
`--oss --local-provider=ollama`; API and subscription both use `--model`
(`scripts/spawn-verifier.sh`, codex branch). For Claude, the
`verifier-transport:` log line reports the harness (`cli`, `sdk` or
`agent-sdk`) and its provenance, not the billing route. Both transports accept
either auth mode; the route guard (`claude_route_refusal` in
`scripts/models.sh`, applied by `resolve_verifier_transport` in
`scripts/spawn-verifier.sh`) downgrades the raw-API `sdk` surface to `cli` on
a subscription token, so a `cli (route-guard: ...)` line means the manifest
asked for a pairing the credential cannot serve. The running-agent registry does
not expose a separate billing-route field, so for a Claude CLI verifier use
the launch-time auth resolution; after reap, read `auth_route` in its cost-log
line.

---

## 6. Observability

The observability layer plugs into both manual and loop dispatches. Any
dispatcher registers an agent; the heartbeat and ticker read that registry
without further coupling.

### Recommended day-to-day view: Cat Herdr

[Cat Herdr](https://github.com/aw-pr/cat-herdr) is a separate terminal
dashboard for Claude Code and Codex sessions in tmux. When it finds the
Autometta home it adds Runs, Alerts and Notices views: live and finished
runs, each card's state and full text, pending escalations and halts, and
lifecycle notices, beside every chat on the machine. Install it with
`brew install aw-pr/cat-herdr/cat-herdr` (its README covers Linux); it needs
tmux and `yq` version 4. It is not part of this repo and nothing here
depends on it.

The views below are built in and are the detail views. Only they show
heartbeat flags, hold, pause and drain rows, spend and cost, fix-loop
counters, per-dispatch tokens, the fleet-watch digest and the tick log, and
they are the whole surface on a machine without Cat Herdr.
`docs/observability.md` compares the two.

### Terminal UI

`autometta tui [repo-path]` opens two pages over one repo. **Run** shows the
current run, live agents, escalations (with the pending count from
`scripts/escalations.sh list`), spend and card detail. **History** shows
completed card outcomes and the fourteen-day spend view.

Use `[` and `]` to change page, `j`/`k` or the arrow keys to move, and Enter to
pin a card. `h` and `r` jump to History and Run from either page. On the run
page, `0` to `5` focus a panel (`0` is the card detail, `5` is Status updates)
and Tab cycles panels `1` to `5`. `o` pages the pinned card read-only and `O`
opens it in the desktop's default application, which may be an editor. On the
history page `1` and `2` switch page, and Esc returns to the run page. `q`
quits.

The TUI polls `scripts/aggregate-dashboard.sh --repo <path>` asynchronously
every five seconds (override with `AUTOMETTA_TUI_INTERVAL`), so a slow read never freezes keyboard input and every
operator view shares the same data definitions. For deterministic rendering
and smoke tests, set `AUTOMETTA_TUI_CAPTURE=true`; optional
`AUTOMETTA_TUI_COLUMNS`, `AUTOMETTA_TUI_ROWS`, `AUTOMETTA_TUI_KEYS` and
`AUTOMETTA_TUI_ANSI` control the single captured frame.

- **Register** a dispatched agent so the watchdog can see it:
  ```sh
  scripts/register-agent.sh <repo_root> <pid> <role> <family> <identity> <card> <log> [budget_secs] [working_dir]
  ```
  The role is `worker`, `fixer` or `verifier`. The family is `codex` or `claude`. Idempotent on
  the same pid; writes `state/active-agents/<pid>.json`. Dispatchers record the
  launch working directory so the ticker can identify the matching harness
  transcript without reconstructing a worktree path.

- **Heartbeat** walks `state/active-agents/`, checks liveness and budget, and
  writes `state/heartbeat.json`. It moves dead entries to `state/recent-agents/`
  with `outcome: exited`. It is a watchdog, not a gate; its two kills are
  the token outlier and the Codex weekly run cap (`docs/observability.md`).

- **Watch** a manual dispatch until it terminates or stalls:
  ```sh
  scripts/watch-agent.sh <repo_root> <pid> [label]
  ```
  Exit 0 = clean, 2 = STUCK (silent past the grace window), 3 = bad input.
  Tunable via `AUTOMETTA_WATCH_POLL` (default 60s) and
  `AUTOMETTA_WATCH_STALL_GRACE` (default 120s).

- **Viewer**: `autometta attach <repo>` opens a tmux session with `tui`,
  `repo` and `log` windows. The `tui` window is the terminal UI above; the
  `repo` window is a full-window repo ticker with NOW, NEXT, ESCALATIONS, SPEND
  AND LOSS and FRESHNESS; the `log` window tails controller lines for that
  repo. Switch with `tmux next-window`. Run `autometta detach --all` to tear
  down all Autometta viewers.

- **Fleet viewer**: `autometta attach /path/to/autometta` opens
  `autometta-autometta`, which lands on `tui` like any other session. Its
  `repo` window is the fleet page scoped to autometta itself (TOTALS and
  ESCALATIONS, no REPOS table). The fleet-wide page,
  every enabled subscriber, its operational state and why, queue depth,
  today's spend and spend against the cap that binds, plus one ESCALATIONS
  row per halted, paused, attempt-capped, stale-vendor or over-budget
  condition, is the `fleet` window, sourced from the same read-only
  dashboard `data.json`. Completed roles are excluded from provider-limit
  scans so source text and commit subjects cannot cry wolf. The itemised
  failures list and per-role spend breakdown are reachable with
  `autometta failures --fleet` rather than rendered live. A separate job
  reuses the existing aggregator every 120 seconds, while the ticker only
  reads the snapshot. The pane states the exact generation time and still
  labels genuinely stale data. Fleet, status and agent headers name the
  running `autometta <sha>`; a
  mismatch between the installed command and checkout HEAD is shown as build
  drift and rechecked at most once a minute.
  Override the refresh interval with `AUTOMETTA_FLEET_REFRESH_INTERVAL`.
  The control-plane session's window set is `tui`, `repo`, `status`, `fleet`
  and `log`. In that session `repo` is the fleet ticker scoped to autometta
  itself, `status` carries the per-repo ticker an ordinary subscriber shows in
  `repo`, and `fleet` is the fleet-wide page.

Both families now stream their logs. Claude dispatches run with
`--output-format stream-json --verbose` and are registered `log_streams: true`,
so the heartbeat applies log-mtime staleness to them as it does to Codex. Only
a legacy Claude registration without that flag is exempt, and for those
over-budget is the one stuck signal. See `docs/observability.md`.

---

## 7. Publish workflow

Private development lives on `dev`; `publish` is the curated, append-only
public line. `scripts/publish-sync.sh` replays `dev`'s new commits onto it,
stripping the declared private paths (`publishguard.privatefile`), and moves
the `publish` ref forward. A fail-closed git gate guards the public push.

- Install the publish-guard hooks: `scripts/install-guards.sh`. The pre-commit
  hook blocks committing real `op://` refs and other configured patterns
  (`.publish-guard.local`).
- Publish is never a force-push. Under the default `publishguard.boundary=pr`
  the pre-push hook rejects any push to the public `main`; the flow is
  `scripts/publish-sync.sh` (read the dry-run plan), then
  `scripts/publish-sync.sh --apply --on-conflict abort`, an audit of the new
  public commits, `git push origin publish && git push public publish`, then
  a PR `publish -> main` on the forge (`gh pr create --base main --head
  publish` when none is open) merged there. Never `--no-verify`.

Full model, including the `direct` boundary that keeps the `git publish`
alias: `docs/PUBLISH-WORKFLOW.md` ("Normal publish"). The
`repo-publish-workflow` and `repo-publish-guard-*` skills automate setup in
other repos.

---

## 8. Troubleshooting (the headless gotchas)

These are the first eight failure modes that will bite you. `docs/lessons.md`
has the full write-up of all twenty-three, including the later ones this list
leaves out: state destruction (10), a secret read blocked on a permission
prompt (11), the argument-splitting fault that killed every verifier (12), the
budget cap that did not stop dispatch (13) and a provider limit that lost the
work mid-run (23). The load-bearing ones are also in `CLAUDE.md`.

1. **Stdin hang.** `codex exec` reads stdin after the prompt arg. Always
   redirect `</dev/null` from any wrapping harness.
2. **Card-sync race across worktrees.** Verifier and worker must see the same
   card content; serialise writes.
3. **Opaque log paths.** Use predictable paths (the loop writes
   `state/logs/<stage-id>-worker.log` and `<stage-id>-verifier.log`), not
   harness-generated task ids.
4. **Sandbox shadows.** A worker that appears to pass acceptance inside its
   sandbox may be lying about side effects it could not perform. This is why
   the verifier always runs outside the worker sandbox.
5. **Prior-gate regression.** Re-running acceptance after a later change can
   surface a regression in an earlier stage.
6. **Claude logs need stream JSON.** Without `--output-format stream-json
   --verbose`, `claude -p` writes its log in a single burst at completion and a
   live run looks dead. The loop dispatches with both flags and marks the
   registration `log_streams: true`, so log-mtime staleness is a stuck signal
   for Claude as well.
7. **Claude autonomy flags.** `claude -p` needs `--dangerously-skip-permissions`
   to act autonomously. Combining `-p` with `--permission-mode bypassPermissions`
   exits silently with an empty log.
8. **Codex auth precedence.** Codex prefers `$CODEX_HOME/auth.json` over
   `OPENAI_API_KEY`. If `~/.codex/auth.json` is in chatgpt mode, an api-mode
   dispatch still bills the subscription unless you use the sibling
   `CODEX_HOME` (see section 5).

### Resolved

- **LaunchAgent silent worker exit (fixed, verified 2026-05-29).** Claude
  workers spawned via the tick under launchd used to exit silently (0-byte log)
  when the tick job returned: the background subshell received SIGHUP and
  launchd reaped the worker's process group. Two complementary fixes close it -
  `disown "$pid"` in the spawn scripts (shell job-control SIGHUP) and
  `AbandonProcessGroup` in the LaunchAgent plist (launchd group reaping). A real
  LaunchAgent smoke test confirmed a claude worker now survives the tick exit
  and runs to completion. See `docs/lessons.md` gotcha 9.

For the dated session log and the current backlog, see `HANDOFF.md` and
`stage-cards/PLAN.md`.

---

## Cross-reference index

| Topic | Document |
|---|---|
| Design philosophy, scope, non-goals | `docs/philosophy.md` |
| Dispatch contract (the seven steps) | `docs/dispatch-contract.md` |
| Verification / gate model | `docs/verification.md` |
| Autonomous loop design (FSM, accounting) | `docs/tick-loop.md` |
| Operator setup, cron, auth section 7 | `docs/setup.md` |
| Observability model | `docs/observability.md` |
| SDK verifier route + prompt caching | `docs/sdk-verifier.md` |
| Worker dispatch envelope | `docs/dispatch-envelope.md` |
| Dashboard | `docs/dashboard.md` |
| Deployment, manifests, submodule escape hatch | `docs/deployment.md` |
| Private/public branch model and gate | `docs/PUBLISH-WORKFLOW.md` |
| Hard-won failure modes | `docs/lessons.md` |
| Prior art - adopted vs ignored | `docs/prior-art.md` |
| Dated session log / handover | `HANDOFF.md` |
