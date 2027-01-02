# Observability

The tick loop needs an operator surface that answers four questions quickly:

1. Which repos are subscribed?
2. Which stage is active?
3. Is a worker or verifier still running?
4. Where is the log?

The status, ticker, TUI and dashboard views read existing state; they do not
advance the queue. The heartbeat is an active watchdog: it updates liveness
reports and can terminate a dispatch at configured silence or token limits.
The tick owns recovery and state transitions. None of these views creates
another model-driven controller loop.

## Authoritative surfaces

- `state/state.yaml`: current stage, stage statuses, worker/verifier identities,
  PIDs, verifier artefact path, tick metadata, halt fields.
- `state/budget.json`: spend caps, tick usage, failure counters, halt reason.
- `state/logs/<stage-id>-worker.log`: worker process log.
- `state/logs/<stage-id>-verifier.log`: verifier process log.
- `state/logs/<stage-id>-fixer.log` records the current fixer dispatch. Collection copies it to `state/uat/<stage-id>/fix/<round>/fixer.log`.
- `state/fixers/<stage-id>.json` records the fixer's result. The registry role is `fixer` and the lifecycle notices are `fixer_started`, `fixer_finished` (the fixer's claim) and `fixer_collected` (the collection outcome, refusal reason and round directory). A refused regular, non-symlink envelope is copied to `state/uat/<stage-id>/fix/<round>/rejected-envelope.json`.
- `state/verifiers/<stage-id>.json`: structured verifier result.
- `state/uat/<stage-id>/attempts.jsonl` records the ordered events for a stage across requeues.
- `state/active-agents/<pid>.json`: per-agent liveness registry, one file
  per dispatched worker, fixer or verifier currently in flight.
- `state/recent-agents/<pid>-<stage-id>.json`: completed agent runs,
  moved here by the heartbeat watchdog when the process exits.
- `state/heartbeat.json`: latest watchdog report (per-agent flags for
  `silent` log mtime, `over-budget` and `token-outlier`, plus the recent
  per-role token baselines).
- `state/usage-starts/<agent-id>.json`: the subscription usage reading taken
  when a dispatch starts, kept so its cost-log row can report the movement
  even if the liveness file has gone.
- `state/repair-claims/<stage-id>.json`: the orchestration chat's current
  repair claim on a failed stage (`autometta phat-controller repair-activity`).
- `state/escalated-episodes.json`: the failure episodes already raised as
  escalations, so one episode is escalated once.
- `state/quota-window.json`: the tick's latest sanitised provider-window
  reading. It carries only source, fetch time and window labels, utilisation
  and reset times. It never carries a publisher payload or credential.
- `${AUTOMETTA_HOME:-$HOME/.autometta}/log/tick-YYYY-MM-DD.log`:
  controller-level tick log.
- `${AUTOMETTA_HOME:-$HOME/.autometta}/subscribers/*.yaml`:
  subscribed repos.
- `autometta/state`: git branch containing committed state snapshots.

`state.yaml` remains the source of truth. Logs are evidence, not state.

## Commands

Print the current status of every subscriber:

```sh
autometta status
```

For the whole fleet on one screen:

```sh
scripts/fleet-watch.sh
```

It prints one row per enabled subscriber (the stage in flight, queue depth, blocked stages, consecutive failures, spend and tick counters against their caps, any halt or pause, the wake-up owner and its lease, waiting escalations), then the quota windows with the age of each reading, then a list of signals. It reads state and writes nothing. A signal is an observation, such as `queue-empty`, `no-live-owner` or `escalation-waiting`; it never names an action. `--json` prints the same picture as data. `--since-digest <digest>` prints one line when the signals that wait for someone are unchanged, which keeps a master chat's check-in cheap (`skills/watch-the-watchers`). Signals that resolve themselves, such as a pause or a session window at its line, are marked `~` and left out of the digest. A routine wake held back for a chat prints as a `held routine wake:` line, and raises the signal `routine-wake-held` when that chat also has an action waiting. The picture also lists the last few Claude session windows from the tick's own log: the peak each reached, what was left unused at its reset, how long it sat at or over the line where new cards stop, and the holds and provider limit exits inside it. That is the evidence for moving `window_reserve.percent`. `scripts/fleet-watch-smoke.sh` covers it against a fixture fleet.

For a live fleet owner, the last turn is the newest dated user or assistant message in the final 1 MiB of its own Claude transcript, excluding subagent messages. The age is unknown for a Codex owner, a missing or unreadable transcript, or a tail with no dated turn. After more than 60 minutes without a turn, the picture raises `fleet-owner-silent`. It raises `chat-held-at-prompt` for a live Claude fleet owner or a live Claude owner attending repo work when the latest assistant message has a tool call at least 15 minutes old with no start or result recorded, and no other call in that message is running. The oldest eligible call is probably at a permission prompt. Questions asked through `AskUserQuestion` keep their own repo signal. Both new signals are in the digest.

Other read-only commands answer one question each. `autometta graph [--repo <repo-path>]` shows dependency readiness and blockers ([dependency graph](dependency-graph.md)). `autometta wake status` prints the wake-up state as JSON (owners, leases, recent attempts and any held routine wake), and `autometta wake limits` the bounds in force ([wake-ups](tick-loop.md#bounded-native-idle-wake-ups)). `autometta drain status` shows any drain in force and the repos it covers ([budget drains](budget.md)). `autometta cost-tolerance show [REPO]` shows the selected cost-tolerance profile beside the caps in force; it is read-only and no gate enforces the profile yet.

The preparation meter measures what a chat spends preparing a card. `autometta prep-start CARD` starts it, `autometta prep-stop` or queueing that card ends it, and `autometta prep-usage` prints the receipt from the transcripts named. It is passive: it raises no notice and never interrupts a chat. See [the cost log](cost-log.md#preparation-meter).

To summarise a run at its finish or halt boundary, `scripts/run-summary.sh REPO RUN_ID finished|halted` prints one JSON summary to stdout and writes nothing (see `docs/tick-loop.md`, "Portable run summary").

### First-attempt history

`scripts/first-attempt-history.sh <repo>` and `autometta first-attempts <repo>`
list landed stages and the first-attempt clean rate. A stage is clean when
it has no further worker attempts, fixer rounds, referee changes, card
re-briefs or controller re-brief commits. The landing's token trailer, card
and ancestral commits supply these counts where a trailer exists, with a
separate rate for older landings judged from local WIP history, re-brief
commits and the current card. Verifier and referee dispatch counts from the
attempt ledgers are labelled as checkout-local information independent of
the clean rate.

### Stage attempt ledger

`state/uat/<stage-id>/attempts.jsonl` is the append-only per-stage event log.
Each line carries a schema version, sequence number, UTC write time, stage,
event, attempt number, source and stable event key. A repeated `key` leaves
the file unchanged. The attempt number counts worker starts and begins at
zero. Fixer rounds have their own count.

| Event | Writer and key |
| --- | --- |
| `worker_started` | `register-agent.sh` after worker registration. Keyed by PID and registry start time. |
| `verifier_started` | `register-agent.sh` after each verifier registration, including the panel parent and each member. Keyed by PID and registry start time. |
| `verifier_exited` | The macOS exit observer when a single verifier ends without a report. Keyed by PID and registry start time, with `pid`, `identity` and `started_at` from the registration. `exit_status` holds the dispatch process's exit code and `signal` holds the terminating signal. Both are null when the end was seen without a status, and only one can be set. If no observer ran, there is no event. The tick reports the exit status, signal or `exit not observed` before re-dispatching, even if the observer has yet to append the event. |
| `verdict` | `tick.sh` when it consumes the verifier artefact. Keyed by the report's SHA-256. |
| `requeued` | `requeue-stage.sh` after the state reset. Keyed by UTC time and script PID. |
| `reassessed` | `phat-controller reassess` after arming the stage. Keyed by the decision file's SHA-256. |
| `fixer_round` | `phat-controller fix-collect` after accounting for spend and determining the outcome. Keyed by round number and fixer start time. `candidate` is null for a dispute, a blocked round or a round with no valid envelope. `reason` records the refusal reason if any and `envelope` the relative path of a retained rejected envelope, each null when absent. |
| `landed` | `tick.sh` after the PASS commit is available, before integration. Keyed by commit SHA. |

Readers skip lines that do not parse. Event summaries skip event types they
do not yet know. A torn line stays on disk and is excluded from the sequence
count. Requeue and retention preserve the ledger, and a write error is
logged without changing the stage decision.

`autometta attempts show <repo> <stage>` prints the events and the stage's
dispatch total. `autometta attempts backfill <repo> [<stage>]` previews events
derived from the cost log for stages missing a ledger. Add `--write` to save
them. The source is `backfill` and fields the spend record cannot supply are
null, including verdict failure classes.

### What an operator now has

- **[Cat Herdr](https://github.com/aw-pr/cat-herdr)** is the recommended day-to-day view: every Claude Code and Codex chat in tmux, with Autometta's runs, cards, alerts and notices, on one screen. It is a separate tool, installed separately (`brew install aw-pr/cat-herdr/cat-herdr`; it needs tmux and `yq` version 4), and it reads the same files as everything below. The views below are built in, need nothing extra and are the detail views; the table after this list says what only they show.
- **`autometta status`** is the quickest fleet snapshot when one command and no persistent screen is enough.
- **The tickers** open through `autometta attach <repo>` and suit a passive watch of one repo, its controller log, or the fleet page. They are where heartbeat flags, hold, pause and drain rows, and spend and loss appear.
- **`autometta tui <repo>`** is the detailed live view for the current run, card history and pending escalations, with fix-loop counters and per-dispatch tokens.
- **`autometta failures <repo>`** (or `--fleet`) is the reach-for surface when the question is what failed, how often and what it cost.
- **The HTML dashboard** from `autometta dashboard --open` is the broad fleet and trend view when a browser is more useful than a terminal. It opens on Flow: where each card's time and cost went, phase by phase, day by day. Now, Cards and Spend are the other tabs.
- **The escalations folder** is how the tick reaches the operator without an attached session: `scripts/escalations.sh list` and the SessionStart hook show what is pending (see `docs/tick-loop.md`, "Escalations").

Cat Herdr reads the Autometta home (`subscribers/*.yaml`, `escalations/pending`, `lifecycle-events/`, `wakeups/state.json`) and each repo's `state/state.yaml`, `state/budget.json`, `state/cost-log.jsonl`, `state/active-agents/` and stage cards. It does not read the heartbeat report or the dashboard aggregate, which sets the split:

| Question | Cat Herdr | Built-in view |
| --- | --- | --- |
| Which chats are open, and which is working or idle? | yes | no |
| Live and finished runs, flat or by repo | yes | `autometta tui`, dashboard |
| A card's state, including worker, verify, fix and referee | yes | `autometta tui`, repo ticker |
| Worker and verifier models and effort; attempts against the ceiling | yes | `autometta tui` |
| Total tokens and share of the card's estimate | yes | `autometta tui`, dashboard |
| Full card text | yes | `autometta tui` (`o`) |
| Pending escalations, halts, awaiting integration, next card needed | yes (Alerts) | `scripts/escalations.sh list`, tickers |
| Lifecycle notices | yes (Notices) | the lifecycle hooks |
| Which chat owns a wake-up registration and whether it is listening | yes | `autometta wake status`, `scripts/fleet-watch.sh` |
| Heartbeat flags: silent, over budget, token outlier | no | tickers, `state/heartbeat.json` |
| Repo pause, operator hold and drain rows | no | repo and fleet tickers, `autometta status` |
| Spend and loss in USD, today and over seven days, and the cap in force | no | repo ticker, `autometta failures`, dashboard |
| Fix-loop counters and attempt ledger history | no | `autometta tui`, `autometta attempts show` |
| Per-dispatch tokens, cache share, burn and live tool activity | no | `autometta tui`, dashboard |
| Fleet signals and their digest | no | `scripts/fleet-watch.sh` |
| Quota window readings and session-window history | its own opt-in usage probes only | tickers, dashboard, `scripts/fleet-watch.sh` |
| Trend charts and first-attempt rates | no | dashboard, `autometta first-attempts` |
| The tick log | no | `log` window of `autometta attach` |
| `--json` output for scripts | no | `autometta failures`, `graph`, `first-attempts`, `scripts/fleet-watch.sh` |

The Cat Herdr column comes from a review of its source on 2026-12-11 and will drift as that tool changes; its own README is the authority.

The HTML dashboard renders both times in its header in the browser's local
timezone, so its generation time and freshness clock can be compared directly.
The aggregator still writes `generated_at` to `data.json` as a UTC ISO stamp;
hover over the generation time in the header to see that full UTC value.

### Dashboard spend

The Spend summary follows the repo filter and uses ledger rows reaped today
in UTC. Token volume and budget-window usage have their own totals.
Amounts are in USD and provider billing records establish actual charges.

- **API equivalent** adds each dispatch's standard API value including any
  advisor once. Older rows can supply their primary equivalent as a fallback.
- **Metered API est.** adds incremental estimates recorded for API routes.
- **Subscription equivalent** shows standard API value for subscription routes.
- **Cache reads saved**, **Cache writes** and **Batch saved** are separate
  gross pricing measures across nonlocal rows.

For these estimates, identical rows with a nonblank dispatch ID count once
after day selection. Conflicting rows with the same ID are omitted and count
as one partial dispatch. Rows without an ID are counted individually.
A partial marker means some visible ledger coverage is incomplete, for
example when pricing is missing or approximate, the route is unresolved or
a required amount is absent. Free local rows with a recorded zero need no
pricing breakdown. The summary adds available subtotals across visible repos.
A measure with no applicable rows is zero, and an entirely unpriced measure
is unknown. A subscriber state error makes its economics unavailable.
Older snapshots without economics also make the summary partial.

The per-role table shows the primary equivalent estimate excluding advisor
cost. Provider-window quota readings appear separately as account capacity
and have no part in the dollar estimates. See [the cost log](cost-log.md)
for the ledger fields.

### TUI run and history

The TUI has run and history pages. On the run page the number row
focuses a panel, matching the `[0]`-`[5]` labels the boxes carry (`[5]` is Status updates); on the
history page, where no numbered panels are drawn, it switches page as the footer's tab
strip says, and escape returns to the run page from anywhere. Focus `0` is the
card detail pane, which carries the stage card under the metadata and scrolls
with `j`/`k`; `o` pages that card read-only in a tmux window, and `O` opens it in
the desktop's default viewer, which can usually write to it. The escalations
panel title carries the pending count from `scripts/escalations.sh list`.
When no run is current, Card detail pins the last failed, verifier-failed or
stalled stage in the payload order of the greatest run ID, if any, ignoring
stages with no run ID. This run and Escalations retain their current-run
scope, and Card detail follows the run again when one becomes current.

The pinned card shows `attempts_ledger.attempts` against
`attempts_ledger.ceiling` (`?` if unknown) with up to the last twelve
verdicts. An ellipsis marks earlier verdicts. The separate **Fix loops**
field shows `attempts_ledger.fixer_rounds` against
`attempts_ledger.fixer_ceiling` (`?` if unknown). Card 228 defines that
effective ceiling as the card's `Fix rounds` limit bounded by the recovery
attempts left after counting the current attempt. A dash (`-`) means no
fix loop has opened. The web dashboard sorts its **Fix loops** column
numerically by `fixer_rounds` within each side of the queue boundary.

The pinned card also shows cache-inclusive tokens, estimated cost in USD
and the attempts covered by `stage_totals`. `verifier runs` counts verifier
dispatches against the verifier cap (three by default).

The **This run** panel shows cache-inclusive tokens, estimated cost, attempts
and any fixer rounds from `current_run.run_totals`. In both totals, tokens
are displayed in thousands. A `+` marks a lower bound for tokens when some
dispatch usage was unread, or for cost when some rows could not be priced.
A null cost is omitted.
When none of a run's stages has a recorded cost row, the TUI omits its total
and uses the same layout as a payload without run totals.

A box with one content row keeps its first line and shows the number of hidden
lines beside it, cutting the first line at its right-hand end if necessary to
fit the whole count.

The `[3] Agents` panel shows live agents followed by the queued next stages.
Queued rows come from the aggregate payload's `queue` field and are display-only;
the cursor remains confined to live agents.

The TUI polls the same `aggregate-dashboard.sh --repo` seam as the repo ticker
every five seconds (override with `AUTOMETTA_TUI_INTERVAL`), but does so on a background thread so input remains
responsive during a read. The footer clock and adjacent pulse advance once per
second between those polls. They prove that the TUI renderer is alive, not that
the tick loop is running or that its data is fresh. A still pulse means the TUI
process itself is wedged; tick health remains visible through the dashboard's
state and freshness readings.

For each readable live transcript, the panel also shows `activity.turns`, the
latest tool, its age and `last_detail`; the dashboard also includes
`activity.tool_calls`. `scripts/lib/transcript-tokens.py` derives those fields
from the transcript bytes it already reads, caches incremental Claude counts in
the agent registry, and returns them through `aggregate-dashboard.sh --repo` to
the panel. Missing activity stays blank. The per-repo path refreshes every five
seconds; a fleet dashboard can be up to the 120-second snapshot interval behind.
The ticker and dashboard share that one transcript reader and one registry state.

The same per-repo seam gives each live agent a `burn` object. Its
`bucket_seconds` starts at 60 and each `points` item records bucket-start `t`
with cumulative `tokens`, cache-read `cached` and `turns`. The series keeps at
most 240 points by doubling its bucket width and retaining the last point from
each wider bucket. Claude token and turn totals count repeated transcript
records with the same `message.id` once, including across incremental reads,
while every `tool_use` block remains a call. This corrects earlier inflated
Claude readings, so current totals can be lower than old observations. The
series serves the live display only; settled accounting remains in
`state/cost-log.jsonl`.

The run row adds the live SDK or counted transcript figure to its settled stage
total. The agents row shows that figure, the detail pane names a transcript
figure on its `live` line, and a transcript `burn` series replaces the local
eight-poll history with `burn this run`. SDK figures retain the `LIVE` label.
These figures refresh with the poll and are display only; they do not change
the cost log, billing totals or state.

A running stage's status in the run row also carries its live share, for
example `WORKER 40%`: the running dispatch's uncached tokens as a share of the
stage's estimate for that role, from the aggregator's `live_share` (see
`docs/dashboard.md`, Live figures). It is spend against a typical dispatch,
not completion, so half of all dispatches pass 100%. The percentage turns red
only when the heartbeat has flagged the dispatch as a token outlier. A stage
with no reading or no prediction shows its status alone.

Card 74 replaced per-row process forks and repeated file scans in that seam,
taking the measured per-repo read from 37 seconds to under one second; a
five-second poll now represents a fresh snapshot rather than a queue of stale
ones. The display is read-only.

`autometta init <repo>` creates the tmux viewer automatically when `tmux` is
available. Each `autometta tick` also re-ensures the viewer per repo it
processes, so a killed session reappears on the next tick and a freshly
subscribed repo gets one as soon as the loop touches it. The check is a
no-op when `tmux` is not on `PATH`, and a no-op when the session already
exists. The session is named from the repository basename:

```text
autometta-<project-name>
```

For example, a repo called `fractals-from-the-90s` gets
`autometta-fractals-from-the-90s`.

Open or create the viewer manually:

```sh
autometta attach <repo-path>
```

Cat Herdr is the recommended day-to-day view of chats and runs. This viewer
stays the place for heartbeat flags, spend and loss, hold, pause and drain
rows and the tick log, and it is the whole view on a machine without Cat
Herdr.

The per-repo tmux viewer has three windows. Window 0 is `tui`
(`autometta tui <repo>`), the view an operator lands on. The `repo` window is
one pane, one process, one repo: **the repo ticker** (`scripts/repo-ticker.sh`, card 63),
which owns the whole window rather than sharing it with a status pane and a
log pane the way it used to. That older three-pane layout squeezed the ticker
into whatever fraction of the terminal the right-hand column happened to get
(a 119-column pane routinely truncated a stage id to roughly 40 columns)
and it mixed a status table, a log tail and an agent ticker that could not
see each other's space. The `log` window (`tmux next-window`, or `autometta
attach <repo>` then switch windows) still tails the latest controller log
filtered to lines naming the attached repo's path; it is one keystroke away
rather than a quarter of the screen next to the ticker.

The repo ticker reads exactly one source: `scripts/aggregate-dashboard.sh
--repo <path>`, re-run on every refresh (every five seconds, override with
`AUTOMETTA_TICKER_INTERVAL`) so the figures are as fresh as the render and
scoped to that one subscriber: no other repo's data can appear in the frame.
It answers one question, "do I need to intervene?", in five sections:

- `NOW`: the live stage, in full: stage id, phase (`worker running` /
  `verifying` / `landing` while a passed stage awaits integration), the
  running dispatch's live share (`40% of typical`, amber from 200%, red when
  the heartbeat flags a token outlier), the acting family and identity,
  elapsed against the card's declared wall-clock budget, tokens spent on the
  stage so far, and the ledger's worker attempts and fix loops in separate
  fields with the same counts and ceilings as the pinned card. While
  verifying, `verifier runs` shows `verifier_attempts` against
  `verifier_attempt_cap`. For a stage without a ledger, the ticker shows
  the verifier count as `attempt` while verifying.
  Elapsed against budget is real time spent, not work done, and never clamps
  at 99% or 100%; a stage past its budget reads `OVER BUDGET` with the true
  percentage. The live share is spend against a typical dispatch, not work
  done either, and half of all dispatches pass 100%. A narrow pane drops the
  token count first, then the live share, verifier runs, fix loops and
  worker attempts in that order. When nothing is live, it reads `idle`.
- `NEXT`: a counts line (stages done, outstanding, and how many of those are
  escalated), then the next few queued stages with the family that will
  work each.
- `ESCALATIONS`: only what is waiting on a human right now: a halt or pause
  with its reason, and any stage sitting in `failed`, `verifier_failed` or
  `stalled` (`superseded` is deliberately excluded; see
  `scripts/alert-statuses.sh`, the one definition every renderer in the tree
  shares) with its preserved `wip_branch` pin. A
  re-queued stage is back to `pending` and so is correctly absent. A live
  `token-outlier` heartbeat flag also appears here with the current token
  figure and its multiple of that role's median. An operator hold
  (`autometta hold`) appears as `HELD` once it is in force and as `HOLD`
  while it is scheduled for a later cutoff or armed for the next pause. The
  whole section, header
  included, renders nothing when there is nothing outstanding.
- `SPEND AND LOSS`: tokens and estimated cost spent today, lost today
  (non-pass dispatch spend), lost over the last seven days, and the
  resolved cap (drain, this repo's own, or the host default) with percent
  used. Carries a caveat when a codex/GPT dispatch in the last seven days
  recorded `output_tokens: 0` against non-zero input
  (`spend.openai_zero_output_caveat` in the aggregate): the currency figure
  for those rows undercounts, because output is the expensive bucket and the
  row has none to price. Card 59 metered both providers; a zero-output row
  from a dispatch that logged no usage still reads this way.
- `FRESHNESS`: how long since the last tick, plainly, and loud
  (`AUTOMETTA_TICK_FRESHNESS_THRESHOLD`, default 1200s) past the threshold.

Column widths are allocated the way lazygit does: each declares a minimum and
a share of the remainder, and columns marked droppable drop lowest-priority
first when the width will not hold them all, never truncation by the
terminal, never a fixed 40-column guess. The itemised failures list moved out
of the live pane entirely: `scripts/failures-history.sh <repo-path>`
(`autometta failures <repo-path>`) prints every terminal-status stage and
dispatch loss on demand, using the same aggregated JSON as the ticker's
SPEND AND LOSS totals. It also reads the repo's cost log and attempt ledgers
to report recovered failures, their causes and extra tokens from this
checkout's records. The recovered spend has its own total.

`scripts/agent-ticker.sh` and `scripts/status-ticker.sh` (the ALERTS / SPEND /
ACTIVE / LIVE / RECENT / SCHEDULED ticker and the status-plus-COMPLETED pane
they replace) still exist and are still exercised by their own smoke tests,
but neither is wired into `autometta attach` any longer. Their `SPEND` panel
is the one place that still shows each family's most-used provider window and
reset time, or an explicit unknown reason.

The `repo` and `log` windows are scoped to the attached repo: `aggregate-dashboard.sh --repo`
walks only that one subscriber, and the log window filters the shared tick
log to lines naming that repo's path.

`list-cards.sh` treats `state/state.yaml` as authoritative for every card it
records, because that is the file the controller dispatches from. `PLAN.md`
and `state/recent-agents/` are consulted only for cards `state.yaml` has never
seen. A card on disk that has never been queued is labelled `unqueued`, which
is deliberately not the same word as `pending`: it is a real and useful
category, but it is not queue depth. The HTML dashboard draws the same set as
`unqueued` rows in its Per stage table (`docs/dashboard.md`, Unqueued cards).

`autometta-autometta` is the fleet viewer, and card 66 applied card 63's
"fits its pane" discipline to it. It has five windows: `tui` (window 0, the
landing view, the same `autometta tui` every subscriber gets), `repo`
(`attach.sh --fleet-ticker <path>`, the fleet page scoped to the autometta
repo itself), `status` (the ordinary per-repo ticker every subscriber gets),
`fleet` (the fleet-wide page, every enabled subscriber) and `log`. Landing on
the fleet-wide page by default was the wrong default for a session that is
already scoped to one repo ("I rarely if ever will want a fleet view",
operator feedback, 2026-08-25), so the fleet-wide page is a few
`tmux next-window` presses away, never the first thing an operator sees.
Cat Herdr's repo tree on its Runs view is the nearest equivalent for a
glance across repos; it carries no fleet totals and no spend against the cap.

The fleet page (`scripts/lib/fleet-ticker-render.py`, the sibling of the repo
ticker's renderer) reads only `${AUTOMETTA_HOME}/dashboard/data.json`, the
existing dashboard aggregator's output, or a single repo object from
`aggregate-dashboard.sh --repo` when scoped. Fleet-wide it shows TOTALS
(enabled repos, today's tokens and cost, window spend against cap), REPOS
(one row per subscriber: name, operational state with its reason, queue
depth, today's spend, and spend against the cap that binds), and ESCALATIONS:
every halted, paused, attempt-capped or stale-vendor repo, every stage in an
alert status, every over-budget live agent, and every provider-limit alert
younger than 24 hours, one row each, repo/result/stage/role/identity
rendering whole and a trailing detail column carrying the ellipsis budget. A
repo with nothing outstanding earns no ESCALATIONS row. Scoped to one repo,
REPOS is dropped entirely (that repo's row would be the whole page's
subject; the other rows are the fleet view's business) and TOTALS narrows to
that repo's own figures. The itemised failures list and the per-role spend
breakdown moved to `scripts/failures-history.sh --fleet`
(`autometta failures --fleet`), the fleet-wide sibling of the per-repo command
card 63 shipped. The fleet report also reads each enabled repo's cost log
and attempt ledgers to list stages that landed after failures, with causes
and extra spend drawn from those checkouts' records.

A separate tmux background job runs the existing dashboard aggregator every
`AUTOMETTA_FLEET_REFRESH_INTERVAL` seconds (default 120), feeding the
fleet-wide window; the repo-scoped `repo` window re-runs
`aggregate-dashboard.sh --repo` on every frame instead, the same as any other
subscriber's `status` window. The page prints the snapshot's exact generation
time and age. A missing snapshot or one older than
`AUTOMETTA_FLEET_STALE_SECONDS` (default 600) is labelled missing or stale
rather than healthy. Interactive `autometta attach` refreshes its viewer so
long-running ticker loops pick up script changes; `autometta detach --all`
removes all `autometta-*` viewers and nothing else. Attach also reports viewers
whose subscriber is disabled or absent.

It is an operator cockpit only. It must not dispatch `autometta tick`, send
commands to workers, or keep state that cannot be reconstructed from the
filesystem.

## Provider-window readings

`scripts/quota-window.py` is the single reader. At the start of a tick fire it
reads both families once and `tick.sh` passes the sanitised JSON to every
subscriber as `state/quota-window.json`. The tmux pane and web dashboard read
that file; they do not start their own pollers.

The published snapshot contract is one file per family at
`${AI_QUOTA_DIR:-$HOME/.local/state/ai-quota}/<family>.json`:

```json
{
  "fetched_at": "2026-08-25T09:30:00Z",
  "source": "publisher-name",
  "windows": [
    {"key": "five_hour", "label": "5-hour", "utilization": 72.5,
     "resets_at": "2026-08-25T12:10:00Z"}
  ]
}
```

For Claude, the reader reuses a fresh `claude.json`. If it is absent,
malformed, older than `AI_QUOTA_STALE_SECONDS` (ten minutes by default), or
past a window reset, the reader runs
`claude -p /usage --output-format json --setting-sources project --strict-mcp-config`
in an empty temporary directory. The command makes no model turn and the
reader accesses no credential. The weekly line is required; the session line
is optional, because a plan with no session limit prints none. A successful
read publishes Autometta's own `claude.json`, replacing any link to an external publisher.

A failed read keeps the previous snapshot and records the time and cause in
`claude-live-backoff.json`: `timeout` for a command still running at its limit,
`exit` for a non-zero exit or signal, or `unrecognised` for an invalid reply,
including a session line the reader cannot parse. The usual wait is five minutes
and the command normally has 15 seconds. After a timeout, if every window in the
last valid snapshot is at 50% used or less, however old the snapshot, the next
read gets 45 seconds and the wait falls to one minute for the first timeout
in a row only. A newer valid snapshot from any publisher ends the run of failures.

Set `AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS` to change the usual wait in seconds
and cap the shorter wait, or to zero to disable waiting and failure recording. Set `AUTOMETTA_CLAUDE_LIVE_READ=0` to turn off
the live read or `AUTOMETTA_CLAUDE_BIN` to choose the executable.

For Codex, the same reader may inspect local rollout JSONL because that source
is not rate limited. It uses the newest local `rate_limits` event and exposes
the same window shape. If the Claude live read fails or is off, an absent,
malformed or stale snapshot is `unknown` with a reason. Missing Codex rollout
evidence can also give an unknown reading.
Unknown is not zero utilisation: it is logged and displayed legibly.
Under a hold reserve, a stale or malformed
Claude snapshot or a failed reader holds that card for the tick without
pausing the queue. An absent snapshot admits. Unknown
Codex evidence holds new Codex cards under the default admission gate and
admits only under the legacy reserve policy. An observed Claude session reset
is published once as a fleet-wide notice (see
[Lifecycle notices](./tick-loop.md#lifecycle-notices)).

A repo paused for the window reserve does not wait out its recorded reset
when the reading moves first: the tick clears the pause as soon as a fresh
reading shows the named window back outside the reserve. A pause after a
provider refusal runs to its recorded deadline.

## Per-agent liveness registry

Every worker, fixer or verifier dispatched through `spawn-worker.sh` or
`spawn-verifier.sh` registers itself into `state/active-agents/<pid>.json`
at dispatch time. The registry entry records pid, role, family, identity,
card path, log path, start time, and parsed budget. Manual orchestrator
dispatches (`codex exec` / `claude -p` launched directly by an orchestrator
session) can join the registry by calling `scripts/register-agent.sh`
explicitly.

`scripts/heartbeat.sh` is invoked once per repo per tick. It walks the
active-agents registry and writes `state/heartbeat.json` with one entry per
agent, flagged for log-mtime staleness (default threshold 300 seconds;
override with `AUTOMETTA_HEARTBEAT_STALL`), budget overrun and unusual live
token spend. The
`silent` flag applies to Codex entries and to any entry carrying
`log_streams: true`. Claude CLI dispatches set that key because they use
`--output-format stream-json --verbose`; a legacy Claude registration without
the key stays exempt. This makes the registry symmetric across the worker /
verifier pairing: codex-worker / claude-verifier and the reverse both get
accurate stuck-detection without false positives. Dead
processes are moved to `state/recent-agents/` with `outcome: exited`. The
watchdog surfaces stalls and budget overruns; it never kills for those. It
kills in two cases. One is a runaway token outlier, described below. The
other is a Codex run that has moved the weekly window by its run cap or more
since it started, where weekly pacing set one: the entry is flagged
`quota-run-cap-killed` with `outcome: killed-quota-run-cap`. The cap is
account-wide, so concurrent Codex runs share it.

Separately, the tick can kill a streaming dispatch whose log stays silent for
`AUTOMETTA_SILENCE_KILL_SECONDS`. The default is 0, which turns that check
off, because quiet local compute can outlast any silence limit.

For token spend, the heartbeat reads the running family transcript once at
the heartbeat cadence. It compares live uncached tokens (fresh input plus
output, excluding cache reads) with the same role's median uncached tokens.
The baseline takes the last ten `recorded` cost-log rows with non-negative
integer `input_tokens` and `output_tokens`, filtering before taking the
window. Worker and verifier baselines are separate. At least five split rows
and a positive median are needed; otherwise judgement falls back to the total
measure (input plus cached input plus output). Its baseline uses `recorded`
or `total_only` rows with non-negative integer `total_tokens`.

`AUTOMETTA_OUTLIER_BASELINE_WINDOW` (default 10) and
`AUTOMETTA_OUTLIER_MIN_SAMPLES` (default 5) configure both baselines.
`AUTOMETTA_OUTLIER_MULTIPLE` (default 10) sets the warning multiple.
`AUTOMETTA_OUTLIER_KILL_MULTIPLE` (default 15, `0` disables this kill) sets
the kill multiple for the uncached measure or its total fallback.
`AUTOMETTA_OUTLIER_TOTAL_KILL_MULTIPLE` (default 40, `0` disables) is an
independent total-tokens backstop, so a loop dominated by cache reads is still
stopped. Either kill threshold reaching its multiple terminates the dispatch,
even when the warning threshold is higher. Set both kill variables to `0` for
observe-only behaviour.

The report retains `live_total_tokens` and `baseline_median_tokens` and adds
`live_uncached_tokens` and `baseline_median_uncached_tokens` per entry.
`token_outlier.measure` names the triggering measure (`uncached` or `total`);
uncached takes precedence if both kills fire. The outlier record carries both
figures, sample sizes and the selected multiple. Warnings go to the controller
tick log and the repo ticker's `ESCALATIONS` section. A warning alone does not
change state-machine status, budget state or process liveness. Budget caps
and cost-log accounting continue to count all tokens, including cache reads.

A kill sends SIGTERM to the dispatch's children and then its wrapper, flags
the entry `token-outlier-killed`, and records `killed_at`, `kill_multiple` and
`outcome: killed-token-outlier` in the report. The next heartbeat moves the
dead entry to `state/recent-agents/`. The run worktree is left standing so the
work survives for the reaper to preserve.

The heartbeat surface answers the "is this stuck?" question that
`state.yaml` does not: `state.yaml` reflects the FSM, the heartbeat
reflects the process.

## Polling primitive: `watch-agent.sh`

The heartbeat writes findings to a file; somebody has to read it. For
orchestrator-led manual dispatches (a `codex exec` or `claude -p`
launched directly from an interactive session, outside the tick loop
loop), `scripts/watch-agent.sh` blocks until the dispatched agent terminates
or stalls past a grace window. Use it after registering the agent:

```sh
codex exec -C "$repo" --sandbox workspace-write "$(cat prompt.txt)" \
  </dev/null >log.txt 2>&1 &
pid=$!
disown
scripts/register-agent.sh "$repo" "$pid" worker codex \
  "GPT-5.6 Sol <gpt-5-6-sol@local>" "$card" log.txt 3600
scripts/watch-agent.sh "$repo" "$pid" "stage-NN-worker"
```

Defaults: poll every 60s (`AUTOMETTA_WATCH_POLL`), escalate to STUCK
120s after the heartbeat first flags `silent` (`AUTOMETTA_WATCH_STALL_GRACE`).
Exit codes: `0` clean exit, `2` STUCK, `3` bad input. The watcher itself
never kills the agent; it returns a non-zero exit so the caller can
decide.

For the autonomous loop, the heartbeat is invoked once per tick and the
loop already polls process liveness via `kill -0`; the watcher is the
manual-dispatch equivalent of "the loop saw your agent finish".

Preview the tmux commands without opening a session:

```sh
autometta attach <repo-path> --dry-run
```

## Hygiene: idle dashes and retention

`tick.sh` does its own housekeeping. None of it is a gate: every sweep is
best-effort and silent, and a failure never stops a tick.

**Idle dash reaper.** `ensure_tmux_viewer` only fires when `current_stage`
is non-null, and stamps `dash_active_at` in `budget.json` when it does. It
runs *after* the tick's dispatch decision, so a stage that goes pending to
`in_progress` in this same tick gets its dash immediately rather than a
tick late. `reap_idle_dash_sessions` then kills any `autometta-<slug>`
viewer whose subscriber is disabled or retired (`<slug>.yaml.disabled`), or
whose `dash_active_at` is older than `AUTOMETTA_DASH_IDLE_HOURS` (default
24). An operator who is actually attached always wins: a session with
`tmux list-clients` output is never reaped. The reaper only touches viewers
it owns, by the same rule as `attach.sh`: the slug must belong to a
registered subscriber. A session of your own that happens to start with
`autometta-` (say `autometta-dash-run`) is left alone, and so, since it can
no longer be told apart from one, is a viewer whose subscriber file was
deleted outright; remove that one with `tmux kill-session`. `last_tick_at` and `tick_count` advance on every tick regardless of
dispatch, which is why `state.yaml`'s mtime cannot serve as the idle signal
and `dash_active_at` exists.

`session_slug()` lives in `scripts/session-slug.sh` and is sourced by both
`attach.sh` (which builds the session name) and `tick.sh` (which has to
reverse-match a live session name back to a subscriber). One definition, or
the spawner and the reaper drift and the reaper starts killing sessions it
cannot account for.

**Retention.**

| What | Default | Override |
|---|---|---|
| `~/.autometta/log/tick-*.log` deleted | 14 days | `AUTOMETTA_LOG_RETENTION_DAYS` |
| `state/recent-agents/*.json` deleted | 30 days | `AUTOMETTA_RECENT_AGENT_RETENTION_DAYS` |
| `state/logs/*.log` gzipped, never deleted | 30 days | `AUTOMETTA_WORKER_LOG_GZIP_DAYS` |

Worker and verifier logs are the audit trail, so they are compressed rather
than removed. One consequence worth knowing: `budget_account_tokens_from_log`
and the limit-refusal detector read the plain `.log` path, so a stage
requeued more than 30 days after its last run finds its old log gzipped and
logs "worker missing" instead of charging tokens twice. That is the intended
direction of the error, but it is why the gzip threshold should stay well
above any plausible stage turnaround.

Stale run worktrees (`<repo>-run-<stage>`) are swept by
`scripts/reap-worktrees.sh`, which `sweep_repo_retention` calls after every
tick. A hold message names the open fix loop, live fixer or live referee
that still needs the worktree. A live PID on the stage row or in a matching
active-agent registration holds it even when the loop is closed.

Before removal, `fixer envelope preserved` reports that the reaper saved
`state/fixers/<stage>.json` under
`state/uat/<stage>/fix/<round>/envelope-before-reap.json` and pinned the
run tip at `refs/autometta/fixes/<stage>/reaped-<round>`. This applies
when the envelope is newer than the committer time of `wip_commit` and
its bytes are absent from the stage's fix archive. A failed write leaves
the worktree standing and the reaper reports the reason.

The reaper uses `requeue-stage.sh --worktree-only` for removal. Its other
keep rules include the following.

| Condition | Why it stays |
|---|---|
| stage is current or `in_progress` | dispatch still owns the tree |
| uncommitted work, other than the known `state/` symlink | removing the tree could discard those changes |
| run branch has commits outside base without a matching WIP pin | those commits still need the branch. A completed stage is recorded as `integration.state: awaiting` |
| failed or stalled stage's pinned run tip is its reassessment candidate | further verification uses that checkout |
| no such stage in `state.yaml` | something else made it |

`autometta status` prints an `awaiting integration` line for completed
stages that still need to land. Run the reaper by hand with `--dry-run` to
see what it would do.

## Design constraints

- No resident daemon.
- No database.
- No hidden IPC.
- No tmux dependency for the controller itself.
- No second source of truth beside `state.yaml` and `budget.json`.

If an append-only event log is added later, it should be treated as an operator
transcript. It must not become the state machine.

### Waiting for quota data

A ready role can wait for a provider reading even when the repo has no budget
pause. The repo status and dashboard show the stage, role, provider and gate
reason. A stale publisher reading retains its source and observation time.
The TUI names the waiting role and provider. Refresh the publisher if the
observation stops advancing. The tick log records a newer observation when
the associated data hold clears. The next completed
tick replaces the hold list with the data gates that actually refused a role
on that fire. A fresh reading can still leave dispatch waiting on a different
gate. The repo snapshot is `state/quota-window.json`.

## Referee dispatches

The liveness registry records role `referee` with the card's verifier wall-clock. Its log is `state/logs/<stage>-referee.log` and its final artefact is `state/uat/<stage>/referee/<round>/ruling.json`. The routine lifecycle events are `referee_started` and `referee_finished`. The latter reports the ruling kind when the process left a fresh ruling. The attempt ledger records the controller's dispatch and collection, including refusals. Each cost-log row charges the referee against the loop allowance.
