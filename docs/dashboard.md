# Cost dashboard

`autometta dashboard` regenerates a static, offline-renderable HTML
dashboard that visualises token spend and stage activity across every
subscribed repo. There is no daemon. The page is regenerated on demand, or on
an interval with `--watch` / `--serve` for a live view; while
the fleet tmux viewer exists, a separate refresh job also regenerates the data
snapshot every 120 seconds. The fleet ticker remains a read-only renderer and
never walks subscriber repos.

The HTML dashboard is one consumer of the aggregate, not a separate data
path. The repo and fleet tickers, and the full-screen `autometta tui`, read the
same payload from `scripts/aggregate-dashboard.sh`; `--repo <path>` narrows it
to the subscriber those terminal surfaces display.

[Cat Herdr](https://github.com/aw-pr/cat-herdr), the recommended day-to-day
view of chats and runs, does not read this aggregate and is not a substitute
for the cost, trend and live-token views here
([comparison](observability.md#what-an-operator-now-has)).

A reporting surface says when it cannot answer: an unavailable query is shown
as unavailable, never as a confident zero. A repo with no cost log is different
and correctly reports zero spend.

## Subcommand

```
autometta dashboard                    # regenerate the fleet page
autometta dashboard --open             # regenerate and open the one-page view
autometta dashboard --repo <path>      # the same page scoped to one subscriber
autometta dashboard --watch            # regenerate every 5s until interrupted
autometta dashboard --serve --open     # live view: regenerate, serve, and open it
autometta dashboard --open --page dashboard    # open the earlier Dashboard instead
autometta dashboard --open --page throughput   # open the earlier Throughput page instead
```

`--repo` narrows the walk to one subscriber and writes the pair to
`<controller home>/dashboard/repos/<name>/`, never inside the repo it reports
on. It is the same document over a single-entry `repos[]`, so there is one
renderer rather than a second page to keep in step: the page hides the repo
filter and retitles itself, and nothing else differs.

## Reading the page

The page and the browser tab are titled "Autometta Dashboard"; on a page scoped to one repo the scope is appended, as "Autometta Dashboard - <scope>".

The header carries two controls. The repo filter narrows every panel, total and
chart to the repos ticked; it is drawn only on the fleet page. The range control
(24h/7d/30d/all) slices the token charts by stage date, and is remembered per
viewer.

Drag the right edge of a Per stage column heading to resize it. Drag the
bottom-right corner of the table to change its height. Column widths and table
height are saved in the browser, as are the selected repos. These preferences
persist between sessions at the same dashboard address (including its port).

Per stage, Failures and Provider windows page at ten rows, with a per-table size
control; the default comes from `AUTOMETTA_DASHBOARD_PAGE_SIZE` at generation
time. Each of those tables has a filter box under every column header, except
the Fix loops column of Per stage, which has none: a row
shows when each filled column contains its text, ignoring case. Filters apply
before paging, survive a poll, and never hide a pinned totals row. Opening a
card from the chart clears the Per stage filters if they hide it.

Every table has clickable column headings. Click to sort ascending, click again
for descending, then again to remove that column. Shift-click adds or changes
a secondary sort without replacing the earlier columns. Arrows and priority
numbers show the order; Clear sort removes the chain and restores Per stage
to newest first. Sorts are remembered per table and survive polls and reloads.
Sorting applies before paging, uses actual numbers rather than token estimates,
and keeps unavailable figures last and totals rows pinned.

Per stage has two orders, remembered per viewer. Matching queued cards lead
unless **Attempts** is the primary sort. With **Attempts** first, queued
and remaining cards are sorted together. Other column sorts apply within
the queued and remaining sets separately. Without a column sort, the
last-queued card leads each repo's queue, so newly added cards are visible
before they have a start time. Queue membership comes from the actual
dispatch queue; an undated terminal stage is not treated as queued.

The default, newest first, follows the queued cards with the fleet's dated
stages by last movement (completed, else started), then terminal stages that
never ran. By repo groups each set by repo, with dated stages newest first
within each repo. The Started column reports dispatch start time; it remains
blank until a queued card runs.

The **Active queue** checkbox beside the Per stage heading, remembered per
viewer, cuts the table down to the work in hand. It lists running stages
first, then the current run's stalled, failed and verifier-failed stages, then
pending ones. A finished run's failures stay history and are left out. While
it is on, the per-stage chart and the runs filter cover only the runs the
table lists.

### Unqueued cards

A card on disk that the queue has never been given appears in Per stage as a
row with the status `unqueued`, drawn as an outline. It is not queue depth: the
tick dispatches none of them until they are queued. The row shows the worker
and verifier named on the card with the usual prediction beside a spend of
zero, so it also answers what queueing the card is likely to cost. Opening the
row shows the card and when its file last changed.

An unqueued card has no start or completion time, so its file's last change
stands in for both orders. A card a model has just written sits near the top of
newest first and an untouched one sinks with age. It is never pinned with the
queued cards. The time is the file's on this machine, not the card's authored
date: a checkout, merge or bulk move that rewrites a card re-dates it, so a
batch of cards sharing one minute was moved together, not written together.

The `unqueued cards` switch beside the order buttons shows or hides the rows,
remembered per viewer, and carries the count across the visible repos. Typing
`unqueued` in the Status filter shows them alone. Each repo tile carries its
own count.

A repo tile also shows an `operator hold` row while `autometta hold` has that
repo held, scheduled or armed: `held since ...`, `cutoff at ...` or `armed
for the next pause`. `data.json` carries it as the repo's `operator_hold`.

The rule is the one `scripts/list-cards.sh` uses: the file name is a stage id,
`state.yaml` has no stage for it, no registered agent names it, and neither a
done row in `PLAN.md` nor a completed registry record says it landed before the
ledger kept count. The walker derives it from the card index and the stage list
it already holds, because `list-cards.sh` takes seconds a repo;
`scripts/dashboard-unqueued-smoke.sh` holds the two to one answer.

Unknown is not unqueued. With no readable stage list every card on disk would
read as never queued, so a repo whose `state.yaml` or card set cannot be read
reports `unavailable` on its tile and in the switch, and adds no rows.

The stage chart follows the same order, newest card first, and a runs slider
beside the range control scopes it to the most recent N runs (remembered per
viewer). Nothing is dropped for having spent nothing: a queued card sits at
zero until its worker starts and climbs on each poll. Bars are coloured by
status, amber for `in_progress`, grey for `pending`, red for `failed`,
`stalled` and `verifier_failed`, green for the rest, so the running card is
findable among a run's worth of green.

Clicking a Per stage row, or a bar in the stage chart, expands the stage card
that drove it. The aggregator writes card text to per-repo files in `cards/`
beside the payload, capped at 400 lines per card.
The Dashboard loads the repo's JSON file when a card is opened, or its
JavaScript file when the page is opened via `file://`.
Card rows in the payload carry `worker_effort` and `verifier_effort`.
Each field holds the declared thinking effort or `default` when the card has
no usable override. It is `null` when the card could not be read or the cap
was reached without finding a valid declaration.

A stage records its own token totals when it completes, so one that stalled
reports zero. The table and charts fall back to the cost log for those, and mark
the recovered figures with an asterisk.

The dashboard files live at `~/.autometta/dashboard/`:

- `data.json` - aggregated state from all subscribers
- `data.js` - the same object assigned to `window.AUTOMETTA_DATA` for `file://`
- `cards/` - a JSON and JavaScript file per repo, keyed by stage ID
- `index.html` - page entry point
- `dashboard.js` - vanilla JS renderer
- `dashboard.css` - dark theme
- `throughput.html`, `throughput.js`, `throughput.css` - the Throughput page
- `app.html`, `app.js`, `app.css` - the one-page view
- `vendor/chart.min.js` - Chart.js 4.4.0, vendored at install time

Both the aggregator and `scripts/attach-card-text.py` replace `data.json` and
`data.js` by rename, so a reader sees the old payload or the new one, never
part of either.

No external network access happens at render time. Chart.js is fetched
once at install time (`scripts/install-homebrew-local.sh`) with a pinned
SHA256 hash; a mismatch fails the install loudly.

## Regeneration model

`scripts/dashboard.sh`:

1. Runs `scripts/aggregate-dashboard.sh`, which walks
   `~/.autometta/subscribers/*.yaml` (excluding `template.yaml`),
   reads each repo's state, agent registry, heartbeat and cost log, and emits
   fresh `data.json` and `data.js` siblings and the per-repo card files in
   `cards/`. A broken `state.yaml` produces a
   red `state_error` row without stopping other subscribers from rendering.
   A heartbeat older than `AUTOMETTA_HEARTBEAT_ALIVE_MAX_AGE` seconds (default
   600) is not trusted for liveness, so a watchdog that has stopped cannot
   keep a dead agent showing as live.
2. Copies the static assets (`index.html`, `dashboard.js`,
   `dashboard.css`, `throughput.*`, `vendor/chart.min.js`) from the autometta install
   into `~/.autometta/dashboard/`.
3. With `--open`, launches the local file via `open` (macOS) or
   `xdg-open` (linux).
4. With `--watch`, repeats step 1 every `--interval` seconds (default 5) until
   interrupted. Step 2 is not repeated: the assets are already in place, and
   recopying them under a reading browser buys nothing.
   `AUTOMETTA_DASHBOARD_INTERVAL` sets the default interval.
5. With `--serve` (which implies `--watch`), binds a `python3 -m http.server`
   to `127.0.0.1:<port>` over the dashboard directory first, and reports that
   URL instead of the `file://` one. `AUTOMETTA_DASHBOARD_PORT` sets the
   default port (8787).

Both are foreground processes that end with the terminal, in the same shape as
`autometta tui`. Nothing supervises them and nothing restarts them, so this is
not the daemon the design rules out: stop the process and the page simply goes
back to being the snapshot it was.

## Live server (prototype)

The live page shows agents, runs, waiting alerts, quota and throughput, and
refreshes while the tab is visible. Run `autometta web --open` to open it in
the default browser. The prototype is a read-only view of the loop.

```
autometta web                  # serve the fleet on http://127.0.0.1:8788/
autometta web --open           # and open the page in the default browser
autometta web --repo <path>    # one enabled subscriber instead of the fleet
autometta web --port 0         # pick a free port; the first line names it
autometta web --interval 30    # rebuild the data at most every 30 seconds
```

| Address | Answer |
|---|---|
| `/` | The live page |
| `/index.html`, `/throughput.html` | The existing dashboard and throughput pages |
| `/api/fleet`, `/data.json` | The whole payload `aggregate-dashboard.sh` writes |
| `/api/runs` | The same payload, light enough to poll: no `throughput`, `by_day` or `by_model`, and no `stages`, `unqueued_cards`, `spend`, `history` or `heartbeat_baselines` in each repo |
| `/api/throughput` | The payload's `throughput` object |
| `/api/health` | `ok`, and the payload's `generated_at` and `age_seconds` |
| `/api/agents` | One row for each registered agent whose process is alive |
| `/api/escalations` | One row for each pending escalation, with the first line of its body |
| `/cards/NAME.json` | One repo's card text, keyed by stage id, as the aggregator wrote it beside the payload. Read by a page when a card is opened |

The payload is rebuilt when a request for it finds it older than the interval
(5 seconds by default). Requests that arrive together share one rebuild, and a
server nobody is asking does no work. Agents and escalations are read afresh on
each request. If a rebuild fails, the payload addresses answer 503 and the
reason is printed in the server's terminal.

The server is read-only and bound to 127.0.0.1, with no option to bind anything
else. It refuses every method but `GET` and `HEAD`, and any request whose `Host`
is not `127.0.0.1` or `localhost` with its own port. It writes only to `web/`
under the controller home. A build works there on private copies of the
controller files it reads, such as the subscriber list and any drain, and with
`--repo` on a copy of the agent registry, so an expired drain or a running agent
is reported but never changed. On macOS `sandbox-exec` also refuses a build any
write outside `web/`. Where that cannot start (another system, or inside another
sandbox) the server says so in its terminal and relies on the copies. The one
exception is Bash 3.2 itself, which passes short strings to commands through
files in the system temporary directory, deleted before the command reads them.

It does not serve `data.js`: another site's page could load a script and read
the fleet's data from it. The pages fetch `data.json` instead, so the missing
script does no harm.

The charts on the main page need `dashboard/vendor/chart.min.js`, which an
install fetches and a checkout does not track. The server runs in the
foreground until it is interrupted.

## Live updates

The page polls for new data every five seconds and re-renders only when
`generated_at` has moved, so a poll against an unchanged file costs one read
and no repaint. A freshness marker sits beside the generated-at stamp: green
while reads are landing, amber once three consecutive reads have failed, which
is what distinguishes a dashboard nobody is regenerating from a genuinely quiet
fleet. Open expander rows and their internal scroll positions survive refreshes.
When a card is visible, a poll keeps it on the current page and at the same
reading position even if its sorted position changes. Unchanged tables retain
their DOM; charts retain their instances, skip unchanged data and update without
animation, so a refresh does not replay every graph.

Polling needs something to poll. The page re-reading a file no one is
rewriting is the default arrangement and stays a snapshot; `--watch` is the
half that makes it live.

The TUI polls the per-repo seam every five seconds. Card 74 changed the
aggregator from repeated per-row forks and file scans to set-based passes over
the same inputs, reducing the measured `--repo` call on this repo from 37
seconds to under one second without changing the payload. That speedup is why
the five-second poll is an honest refresh interval rather than a backlog of
old snapshots.

Every commit-on-PASS records worker and verifier token counts onto the matching
stage entry in `state.yaml`. The next aggregator run surfaces those snapshots
in `data.json`; the tick itself does not walk the fleet.

### Live figures

SDK verifiers write cumulative `live_input_tokens`, `live_output_tokens` and
`live_updated_at` into their own `state/active-agents/<pid>.json` registry
entry as usage arrives. The aggregator copies those fields to an in-flight
agent's `live_usage` object in `data.json`; it omits that object when the
registry has no SDK figure. The agents table labels a present value `LIVE`.
For a CLI dispatch it instead uses the transcript total and the agent's `burn`
object, or shows `waiting` / `n/a` when no count is available rather than
treating absence as zero.

While a stage is in flight, its stages-table role column adds the live
uncached figure to the settled one, and the total column does the same. The
figure is the SDK's input plus output when present, else the heartbeat's
paired uncached sample; a transcript's processed total never reaches these
cells. Both cells carry a `live` label. A role whose agent has no reading yet
adds and marks nothing. An SDK reading carries no cache reads, so its role
shows no cached share until it settles. These sums are display only, and the
charts continue to use settled figures only.

The Status pill of a stage whose worker or verifier is running carries a live
share, for example `working (40%)`: the uncached tokens the running dispatch
has spent so far, from the same SDK or heartbeat reading, as a percentage of
the stage's `estimate` for that role. It counts the running dispatch only, so
a retry starts again from zero rather than inheriting earlier attempts. It is
spend against a typical dispatch, not progress through the work: the estimate
is a median, so half of all dispatches finish past 100%, and worker spend
commonly ranges from half to twice the median. The share turns amber from
200%, and red only when the heartbeat has flagged the dispatch as a token
outlier, so the colour never disagrees with the outlier kill. Its title gives
both figures and the basis of the prediction. A stage with no reading yet, no
prediction, or no running role (`waiting`) shows no share. On a verifier
panel, the panellist furthest past its own prediction speaks for the stage.
The heartbeat samples once per tick, so the share moves in steps of a few
minutes unless an SDK reading is present.

The run totals strip above the Per stage table shows each visible repo's current
run, completed-stage count, settled cost and token total. Tokens come from
`current_run.tokens_total` plus live SDK usage or a counted transcript total for
agents on that run; the live addition and its mark are display only.

`burn.bucket_seconds` starts at 60. Each item in `burn.points` carries the
bucket start `t` and the cumulative `tokens`, cache-read `cached` and `turns`
figures at the last usage record in that bucket. The reader retains Claude's
series beside its transcript offset. Once a series would exceed 240 points it
doubles the bucket width and keeps the last point in each wider bucket, so the
last point still matches `stage_tokens`. The dashboard uses those points for a
five-minute rate, cache-read share and a small cumulative sparkline.

Claude Code can repeat one assistant message's usage on several transcript
records, one per content block. Token totals and turns therefore count each
distinct `message.id` once, including when records for one message straddle two
incremental reads. Tool calls still count every `tool_use` block. Claude totals
may consequently be lower than readings made before this deduplication was
added.

The agents table's `Activity` column reads `activity.turns`, `tool_calls`,
`last_tool`, `last_detail` and `last_at`. The transcript reader derives the
object while consuming its existing transcript chunk, retains incremental
Claude counts beside the offset in the active-agent registry, and passes the
object unchanged through the per-repo aggregate seam to the TUI and dashboard.
No readable activity produces a blank cell, not a zero. The `--repo` path polls
every five seconds; views using the fleet snapshot can be up to its 120-second
interval behind.

Latency is bounded by the SDK usage message or transcript write, the registry's
atomic rename, the next seam regeneration, and the page poll. `--watch` and
`--serve` regenerate the dashboard every five seconds by default; the fleet
snapshot job defaults to 120 seconds; the TUI reads the per-repo seam every
five seconds. A missing or stale registry timestamp only weakens the display.
Settled accounting stays in `state/cost-log.jsonl`: live figures and `burn` are
display only and are never added to billing totals or counted again when the
dispatch lands.

`autometta attach /path/to/autometta` starts one background refresh job in the
tmux session. Override its 120-second interval with
`AUTOMETTA_FLEET_REFRESH_INTERVAL`. The fleet pane prints the exact
`generated_at` age, and retains the stale warning after
`AUTOMETTA_FLEET_STALE_SECONDS` (default 600).

## Fleet pane

Card 66 applied card 63's discipline (one repo, fits its pane) one level up:
the fleet pane now carries only what an operator acts on. It opens with one
TOTALS line (enabled repos, today's spend, window spend against cap), then
REPOS -- one row per subscriber: name, operational state (`HALTED: <reason>`,
`STALLED: <stage>`, `PAUSED: <reason>`, `running <stage>`, `queued <stage>` or
`idle`), queue depth, today's spend and window spend against cap -- then
ESCALATIONS: every halted, paused, attempt-capped or stale-vendor repo, every
stage in an alert status, every over-budget live agent and every alert younger
than 24 hours, one row each, with a repo, result, stage, role and agent
identity that render whole and a trailing detail column that carries the
ellipsis budget. A repo with nothing outstanding earns no ESCALATIONS row.
The itemised failures list and the per-role spend breakdown moved to
`scripts/failures-history.sh --fleet` (`autometta failures --fleet`), the
fleet-wide sibling of the per-repo command card 63 shipped. It reads the same
aggregated JSON for terminal stages and dispatch losses, plus each enabled
repo's cost log and attempt ledgers for recovered failures, their causes and
extra tokens from those checkouts' records. Recovered spend has its own total.
An active drain is named in the header with its effective cap and expiry.

The renderer is `scripts/lib/fleet-ticker-render.py`, the sibling of
`scripts/lib/repo-ticker-render.py` (card 63) one level up: it reuses the same
column-allocation algorithm, ANSI-safe `fit`/`pad` helpers and short-token
formatting rather than reimplementing them, reads only the already-aggregated
JSON `attach.sh` hands it, and truncates with an ellipsis only in a row's
trailing detail column -- repo names, stage ids, `role`, `result` and agent
identities render whole at 119 columns and wider. `attach.sh` gathers the
JSON (the shared `dashboard/data.json` fleet-wide, or a single repo object
from `aggregate-dashboard.sh --repo` when scoped) and calls the renderer once
per frame; neither reads a subscriber's `state.yaml`, `budget.json` or
`cost-log.jsonl` directly.

The autometta repo's own viewer session (`autometta-autometta`) renders this
same page scoped to one repo in its `repo` window (TOTALS and ESCALATIONS for
that repo, no REPOS table -- the other rows are the fleet view's business, not
that page's subject). Window 0 in every session, that one included, is the
TUI. The fleet-wide page stays reachable as its own tmux window (`fleet`),
never the landing view: an operator attached to one repo's session rarely
wants every subscriber.

## Traffic-light rules

Worst condition wins. `FLEET_FRESH_FAILURE_HOURS` defaults to 24.

**RED** (broken, needs a person now):

- `budget.json .halted == true`
- `.consecutive_failures >= .consecutive_failure_cap`
- any heartbeat entry with flag `over-budget`
- any stage in the `alert-statuses.sh` set whose timestamp
  (`completed_at`, else `started_at`, else the verifier artefact mtime) is
  younger than `FLEET_FRESH_FAILURE_HOURS` (default 24)
- repo's `state.yaml` unreadable or unparseable (render the row as
  `state unreadable`, never drop it; `append_state_error` in the aggregator
  renders the row)

**AMBER** (degraded or noteworthy, no action forced):

- `0 < consecutive_failures < cap`
- genuine provider-limit detection in the last 24h (post card 49's banner
  anchoring)
- `tokens_spent / token_cap_total >= 0.85`
- alert-status stages older than the 24h freshness bound (real, but history)
- drain in force covering this repo
- heartbeat `checked_at` older than 600s while stages are in flight

**GREEN**: none of the above.

`data.json` still carries `light` and `light_reason` per repo -- the web view
below reads them for its traffic-light marks (`●`/`◐`/`○` with colour,
`ok`/`WARN`/`FAIL` under `NO_COLOR`). The text-mode fleet pane (previous
section) does not repeat them: its REPOS state column and ESCALATIONS table
already say `HALTED`, `STALLED`, `PAUSED`, `vendor-stale`, `over-budget` or
`provider-limit` in words, so a colour-only signal is never the only one.

## Web view

The browser renders the same lights, agents, queue, failures and spend fields
as the fleet pane. Over HTTP it fetches `data.json`. `autometta dashboard
--open` uses a plain `file://` URL, so `index.html` loads `data.js` first and
the renderer uses `window.AUTOMETTA_DATA` when `fetch` is unavailable. The two
files are emitted from one assembled object by the aggregator; `data.js` is
not a second walker.

The same split governs how the poll re-reads. Served over http it is an
ordinary no-store fetch. On a `file://` origin fetch is blocked by the opaque
file origin, so the poll re-injects `data.js` with a cache-busting query and
reads `window.AUTOMETTA_DATA` again. That path depends on the browser honouring
a query string on a file URL; where it does not, `generated_at` never advances
and the page reads "unchanged" indefinitely, which looks exactly like an idle
fleet. The freshness marker therefore names the transport it is on, and
`--serve` exists to avoid the question entirely.

## One-page view

`app.html` is one page over the same payload, meant to replace the three
pages above as it grows. The earlier pages stay until it covers what they
show. It is the page `autometta dashboard --open` opens, and `/app.html` on either server.

Flow and Spend carry a row of pills with the cost per card in each paid
phase (worker, verifier, fixer, referee) and its share of the run cost, from
the per-role dollars in `throughput.cards` up to 30 days and from
`weekly[].by_repo[].phase_usd` past that. Flow's chart has a "Cost per card"
measure beside the time ones.

Carding and attending are orchestration chats, and their cost is the largest
part. It comes from `throughput.receipts`: one row for each
`state/prep-receipts/*.json` a chat took with `autometta prep-usage`, with the
dollars and tokens of its `preparation`, `cold-read` and `attendance` roles.
A receipt covers a batch, so the pills share its cost over the cards
dispatched in the range, and the Cost chart places it on the day the receipt
closed. A batch with no receipt is not counted, and the pills say how many
receipts they rest on.

The header holds everything that scopes the page: four views, one repo
picker and one range. The choice is kept in the address, so a bookmark
reopens the same view. The strip beside the tabs shows what is running,
queued and waiting on the operator, the subscription allowance and the age
of the data.

| View | Shows |
|---|---|
| Flow | Time per phase by day (per card, total hours or share), each phase's median and trend, outcomes by day and over fourteen weeks, first verdict by verifier and by preparation route |
| Now | Running agents, the queue, pending escalations, allowance, today's spend and one row per repo; clicking a repo scopes every view to it |
| Cards | One search box over card, repo, model and status, with five groups: recent, running and queued, failed, landed and unqueued; clicking a row opens the card's text, read from `cards/` |
| Spend | Spend grouped by day, repo, model or role |

Flow draws days from the payload's 30-day card list at 7d and 30d, and
weeks from `weekly[].by_repo` at 90d and All. Its tiles and tables always
cover the last 30 days. Pending escalations come from the payload's `escalations` list, or from
`autometta web` where that is serving; the page says so when neither can be
read. In the payload `escalations` is `null` when the pending folder
could not be read. The model and role groups count tokens,
because cost is recorded per card.

## Throughput page

`throughput.html` shows what each phase of a card costs in time and money, so a
change to how cards are prepared can be judged by readings. It draws the
payload's `throughput` object, built by `scripts/lib/throughput.py`, from the
same `data.json` and `data.js` as the main page. The two pages link to each
other. `--page throughput` opens it, with `--repo` and `--serve` as usual; an
unknown page name is refused. It follows the system's light or dark setting,
with a button to override it.

A card belongs to the day and week of its first dispatch. The 30-day panels and
the 14-week panel count every such card; the `cards` list keeps the newest 600.

| Panel | Reads |
|---|---|
| Tiles | `summary`: medians, first verdicts and preparation time over run time for the 30 days |
| One card, end to end | The newest 25 of `cards`: seconds and dollars per role from `state/cost-log.jsonl`, completion and `queued_at` from `state/state.yaml`, preparation from `prep-meter/history.jsonl` in the controller home |
| By route | `routes`: the same figures grouped by the route on the preparation record; cards without one are `unrecorded` |
| Week by week | `weekly`: 14 ISO weeks, one measure per panel |
| Where the hours go | `phase_hours`, with the number of cards behind each phase in `phase_known` |
| First verdict by verifier model | `verifiers`: the result of each card's first verifier dispatch. Anything but `pass` counts against the rate, aborted and refused dispatches included |

Each `weekly` row also carries `by_repo`: one entry per repo with cards that
week, holding counts (`cards`, `judged`, `first_pass`, `fix_loops`,
`referees`) and the `phase_hours` and `phase_known` sums. A page can add
these across repos and weeks, which it cannot do with the row's percentages
and medians.

Run time is the wall clock of worker, verifier, fixer and referee added
together. Time between phases is first dispatch to completion, less that. A card
that has not completed has none. A preparation record is matched to a card by
stage id. A record from the same repo wins, so a card prepared in one checkout
and run in another still finds its record.

A figure nothing recorded is `null` in the payload and "not recorded" on the
page. These are unavailable until something records them:

- **Preparation, its ratio to run time, and routes** need closed intervals in
  `prep-meter/history.jsonl`. Cards queued before that file existed stay unknown.
- **Queue wait** needs `queued_at` on the stage. It is also unknown when a
  requeue stamped `queued_at` after the first worker had started.
- **Card test** needs `total_seconds` in `state/card-tests/timing/<stage>.json`.
- **Preparation in dollars** is not recorded per card at all.

A cost log that cannot be opened puts its repo in `unavailable_repos`, and the
page says those cards are missing. If the whole object cannot be built it holds
only a `state_error`, and the page says so.

## Four breakdowns

1. **Per repo.** One card per subscriber: tokens spent, token cap,
   stage count, and a halt indicator if applicable. Mirrored as a bar
   chart of tokens-spent per repo.
2. **Per stage.** Table of every stage across every repo with status,
   worker / verifier identity, per-stage worker / verifier / total
   token counts, and completion timestamp. Mirrored as a bar chart of
   per-stage totals. The status chip shows the stage's `phase`: an
   in-progress stage reads `working` while its worker pid is live and
   `verifying` while its verifier pid is, derived by the seam from
   `state.yaml`; every other status renders as itself. `status` stays
   the loop's raw contract; `phase` is display only.
3. **Per model.** Token spend grouped by canonical agent identity
   (e.g. `Claude Opus 5 <claude-opus-5@local>`,
   `GPT-5.6 Sol <gpt-5-6-sol@local>`,
   `Claude Sonnet 5 <claude-sonnet-5@local>`), the identity strings
   `scripts/models.sh` dispatches. Orchestrator identity is
   read from each stage card's metadata; worker / verifier identity is
   read from `state.yaml`.
4. **Per day.** UTC daily token rollup, drawn as a line chart of
   tokens-per-day.

## Schema

`data.json` shape (excerpt):

```jsonc
{
  "generated_at": "2026-05-26T20:00:00Z",
  "repos": [
    {
      "name": "emergence-lab",
      "repo_path": "/Users/.../emergence-lab",
      "enabled": true,
      "tokens_spent": 0,
      "token_cap_total": 1000000,
      "halted": false,
      "halt_reason": null,
      "today_tokens": 12345678,
      "today_cost_usd_est": 3.455,
      "seven_day_cost_usd_est": 12.34,
      "last_hour_tokens": 456789,
      "last_dispatch_at": "...",
      "state_error": null,
      "light": "green",
      "light_reason": "no dashboard rule fired",
      "drain_active": false,
      "drain_cap": null,
      "drain_expires_at": null,
      "heartbeat_checked_at": "...",
      "agents": [
        {
          "pid": 12345,
          "stage_id": "49-fleet-pane",
          "role": "worker",
          "family": "codex",
          "identity": "GPT-5.6 Sol <gpt-5-6-sol@local>",
          "started_at": "...",
          "elapsed_seconds": 120,
          "elapsed": 120,
          "budget_seconds": 5400,
          "flags": [],
          "live_usage": {
            "input_tokens": 1200,
            "output_tokens": 300,
            "updated_at": "..."
          }
        }
      ],
      "queue": [
        {
          "stage_id": "50-next-stage",
          "worker": "GPT-5.6 Sol <gpt-5-6-sol@local>",
          "verifier": "Claude Sonnet 5 <claude-sonnet-5@local>"
        }
      ],
      "spend": {
        "scope": "today_utc",
        "input_tokens": 1000,
        "cached_input_tokens": 8000,
        "output_tokens": 500,
        "tokens_total": 9500,
        "cost_usd_est": 0.12,
        "productive": {"tokens": 7000, "cost_usd_est": 0.08},
        "lost": {"tokens": 2500, "cost_usd_est": 0.04},
        "by_role": [],
        "failures": []
      },
      "stages": [
        {
          "id": "01-...",
          "status": "completed",
          "phase": "completed",
          "worker": "GPT-5.6 Sol <gpt-5-6-sol@local>",
          "verifier": "Claude Sonnet 5 <claude-sonnet-5@local>",
          "orchestrator": "Claude Opus 5 <claude-opus-5@local>",
          "started_at": "...",
          "completed_at": "...",
          "tokens": 142672,
          "worker_tokens": 117339,
          "verifier_tokens": 25333,
          "verifier_overall": "PASS",
          "estimate": {
            "worker": {"uncached_tokens": 98000, "basis": "model", "samples": 12},
            "verifier": {"uncached_tokens": 61000, "basis": "role", "samples": null},
            "total_uncached_tokens": 159000
          },
          "live_share": null
        }
      ],
      // Cards on disk the queue has never held. Beside the stages, never
      // among them: every figure read from "stages" is about dispatched work.
      // null when the stage list or the card set could not be read.
      "unqueued_cards": [
        {
          "id": "12-...",
          "status": "unqueued",
          "card": "stage-cards/12-....md",
          "orchestrator": "Claude Fable 5.2 <claude-fable-5-2@local>",
          "worker": "Claude Opus 5.5 <claude-opus-5-5@local>",
          "verifier": "GPT-6.2 Astra <gpt-6-2-astra@local>",
          "card_modified_at": "...",
          "estimate": {"worker": null, "verifier": null, "total_uncached_tokens": null}
        }
      ]
    }
  ],
  "drain_active": false,
  "drain_cap": null,
  "drain_expires_at": null,
  "drain": {"active": false, "cap": null, "expires_at": null, "repos": []},
  "escalations": [
    {"id": "...", "repo": "alpha", "stage": "01-light", "kind": "stalled", "created": "...", "summary": "..."}
  ],
  "spend": {
    "scope": "today_utc",
    "input_tokens": 1000,
    "cached_input_tokens": 8000,
    "output_tokens": 500,
    "tokens_total": 9500,
    "cost_usd_est": 0.12,
    "productive": {"tokens": 7000, "cost_usd_est": 0.08},
    "lost": {"tokens": 2500, "cost_usd_est": 0.04},
    "by_repo_role": [],
    "failures": [
      {"repo": "emergence-lab", "stage_id": "48-example", "role": "worker", "result": "fail", "tokens_lost": 2500}
    ]
  },
  "by_model": [{"identity": "...", "tokens": 0}],
  "by_day":   [{"date": "2026-05-26", "tokens": 0}]
}
```

The per-stage `tokens` / `worker_tokens` / `verifier_tokens` fields are
**additive**: older `state.yaml` files without them parse to `0` /
`null` and continue to render.

Each stage also carries two fields derived from its runtime records.

- `attempts_ledger` is null without a stage ledger. It reports the
  `source` (live or backfill), worker starts as `attempts`, the recovery
  `ceiling` or null, and fix rounds used as `fixer_rounds`. Its
  `fixer_ceiling` is the effective `Fix rounds` limit from card 228, bounded
  by the recovery attempts left after counting the current attempt. The
  ceiling is null if the card is unreadable or the limit is invalid. The
  ledger also reports the ordered verdict `sequence` as `P` and `F`, and
  the latest `landed` commit and spend figures or null.
- `stage_totals` is null without stage cost rows. It reports `tokens`
  including cached input, `cost_usd_est`, `attempts` counted from worker
  cost rows, `fixer_rounds`, tokens `by_role`, `unread_rows` and
  `unpriced_rows`. The attempts summary skips malformed cost rows and rows
  written before the tick kept the cost log (keyed `stage` and
  `tokens_total`). Each kind is reported once on stderr under the repo's name,
  malformed rows with their count and first line number.

`current_run.run_totals` aggregates dispatch spend over the run's stages
with `stage_totals`. It reports the number of those `stages` and the sums of
`attempts`, `fixer_rounds`, `tokens`, `cost_usd_est`, `unread_rows` and
`unpriced_rows`. A stage or run with no priced dispatches has null cost.

The stages table's **Attempts** column shows `attempts_ledger.attempts`
against `attempts_ledger.ceiling` (`?` if unknown), and up to the last
twelve verdicts. An ellipsis marks an earlier part of the verdict sequence.
The column sorts numerically
by `attempts_ledger.attempts`, using zero for a stage without a ledger. As
the primary sort it orders all matching stages together, including queued
stages. The `backfill` marker appears when `attempts_ledger.source` is
`backfill` and its tooltip says the ledger was rebuilt from the cost log.

The adjacent **Fix loops** column shows `attempts_ledger.fixer_rounds`
against `attempts_ledger.fixer_ceiling` (`?` if unknown). A dash (`-`)
means no fix loop has opened. A stage without a ledger has an empty cell
and sorts as zero. The column sorts numerically by `fixer_rounds` and keeps
queued stages on their side of the queue boundary.

Below the existing **Total tokens** figure, `stage_totals` supplies the
cache-inclusive tokens, estimated cost in USD and worker attempts covered.
Expanding a stage shows `stage_totals.by_role`, including the fixer when
present. The run line adds tokens, estimated cost, attempts and any fixer
rounds from `current_run.run_totals`. These totals are left out while none of
the run's stages has a recorded cost row (`run_totals.stages` is 0). In both
totals, `+` marks a lower bound on tokens if `unread_rows` is positive or on
cost if `unpriced_rows` is positive. A null cost is omitted.

A stage's `estimate` predicts each role in uncached tokens (input plus output,
cache writes included) per dispatch: the median for that model in that role
in this repo's cost log, counting only dispatches with an uncached split, with
`basis: "model"` and that sample count. A model with no history here falls
back to the middle of the per-model medians in the role, with `basis: "role"`
and `samples: null`. A role with no history at all is `null`, and so is
`total_uncached_tokens` unless both roles have a prediction. This is the
`~predicted` figure the stage cells show; `spend.model_rates[].median_tokens`
stays the processed median the Per model burn table shows.

A stage's `live_share` is `null` unless its phase is `working` or `verifying`
and an agent in that role has a reading and a prediction. Otherwise it is
`{role, identity, percent, live_uncached_tokens, estimate_uncached_tokens,
basis, samples, level}`, where `percent` is the rounded share and `level` is
`normal`, `high` (200% or more) or `outlier` (the heartbeat's `token-outlier`
flag). See Live figures above.

`agents` is the live registration joined to the matching heartbeat row by
PID; `live_usage` is present only when the registry carries an SDK figure
(see Live figures above). `queue` preserves `state.yaml` order and includes pending stages only.
Per-repo `spend` and top-level `spend.by_repo_role` cover the current UTC day,
which is why `spend.tokens_total` reconciles with `fleet_totals.today_tokens`.
`spend.failures` uses a seven-day window and treats every result other than
`pass` as lost. Each failure retains the three token buckets and their sum in
`tokens_lost`. The top-level `drain` object summarises enabled repos whose
per-repo drain fields are active.

The fleet pane shortens token counts for scanning and rounds estimated USD to
two decimal places. The exact token and cost values remain in `data.json`.

### Role usage and subscription allowance

The stage table combines each role's model and usage in one wider column.
Details flow inline and wrap between figures when needed: uncached tokens,
predicted uncached tokens (historical median), cached reads and a cost equivalent. Worker and verifier headings sort by uncached tokens;
column filters also match the displayed model. When available, dispatch history supplies burned totals including failed attempts,
so cache shares and cost equivalents use the same scope. Old stage sort preferences are
versioned out because the column positions changed. Existing queue pinning,
card expansion and refresh behaviour remain intact.

Expand a stage to inspect each settled dispatch's input, cache writes, cached
reads, output, billing route and subscription observations. A running role's
token split includes paired live heartbeat counts; cost equivalents explicitly
refer to settled dispatches until the live dispatch is reaped. Old records
without a breakdown remain unavailable rather than acquiring a synthetic split.

Codex subscription rows with a recognised model show a Standard-speed credit
equivalent using the published rates checked on 2026-10-24:
<https://learn.chatgpt.com/docs/pricing#token-rates>. This is a comparison at the
current rate, not a historical invoice, speed-adjusted debit or conversion to
included allowance. Other complete rows show the cost log's estimated API
cost, whose cache-write premiums may be excluded. Neither measure proves a
subscription charge. Unknown models do not inherit another model's credit rate.
GPT-6.2 Astra and GPT-6.2 Sol have no credit row, so their rows show the estimated API cost and no credit equivalent.

Subscription allowance shows provider-reported used and remaining percentages,
reset times and reading age. These are shared account readings observed in each
repo, not independent repo budgets; never sum them. Readings older than ten
minutes or past their reset are marked stale, with remaining capacity unknown.

New dispatches retain starting quota evidence for both families. When a newer
reading exists in the same window, the dispatch detail reports the change in
percentage points as shared-account movement. This includes other chats and
jobs, can include reporting/reaping lag and is never attributed exclusively to
the card or added across overlapping dispatches. Missing evidence, decreased
meters and reset windows have no inferred delta. Historical cards cannot
recover subscription usage from tokens alone.

The fleet opens with no repositories selected until a selection is saved.
Checkboxes and All/None persist an explicit selection across reloads; newly
appearing repositories start unselected. Single-repo pages still show their
repository automatically. Account allowance stays visible independently of
repo selection, because those limits belong to the shared provider accounts.

The stage table's primary token measure is now uncached input plus output
(including cache writes). It displays `actual / ~predicted +cached cache`, with
a short key beside the panel title. Predictions use medians of the same
uncached measure, and role/total sorts use uncached actuals. Cached reads still
contribute to cost equivalents. Missing splits display `?`, never the full
total relabelled as uncached. Live splits use the heartbeat's paired total and
uncached counts from the same sample. Expanded dispatch details retain full
processed totals; run banners explicitly label their full totals as processed
tokens. Charts and budget enforcement keep their existing processed measure.

Each role shows its card-declared thinking effort beside the model, for example
`GPT-6.1 Sol (high)`. `default` means no usable card override; the CLI/provider
chooses the level. `?` means the card could not establish the setting. This is
the current card declaration, not proof of the level used by every historical
attempt; the tooltip states that distinction.

Cached counts include their share of input, for example `+5.6M cache (98%)`.
The denominator is uncached input plus cached reads; output is excluded. The
combined percentage is weighted by input counts, not averaged across roles.
Live input comes from the same heartbeat sample as the cached count. A missing
live input split omits the percentage until fresh evidence arrives.
