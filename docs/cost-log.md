# Cost log

The cost log is the per-repo spend record that turns each Autometta tick into
something measurable. Every worker or verifier the loop dispatches appends one
JSON object, one per line, to `state/cost-log.jsonl` in the subscriber repo. It
is the stable contract between the tick loop (the producer) and any FinOps
dashboard (the consumer): the loop writes; the dashboard reads.

It complements `state/budget.json`. The budget file is a single running total
that gates the loop (a hard stop on spend). The cost log is the itemised
ledger behind that total: who spent what, on which stage, through which billing
route, with how much of the input served from cache.

Provider-window utilisation is a separate fact. It says how much subscription
capacity remains and when that provider window resets; it does not say what a
role cost. The tick reads it once through `scripts/quota-window.py` and writes
the sanitised result to `state/quota-window.json`. It does not append quota
readings to this ledger, invent token usage from a percentage, or treat unknown
as zero. See `docs/observability.md` for the snapshot contract and staleness
rules.

## Where it lives

`<repo>/state/cost-log.jsonl`, alongside `budget.json` and `logs/`. Like the
rest of `state/` runtime content it is gitignored (`state/**`), so it is a
local on-disk record, not a committed artefact. A dashboard reads it directly
from disk. Ordinary completions append a line. Interrupted dispatch accounting
uses an atomic replacement that preserves earlier complete lines and may
discard an incomplete final line.

## Schema

One JSON object per line. This historical example shows the core fields.
New dispatches also carry model, pricing, cache-creation and
subscription-observation fields. The ledger retains historical rows as written.

```json
{
  "ts": "2026-06-06T18:53:09Z",
  "repo": "fractals-from-the-90s",
  "stage_id": "U-USA-6",
  "role": "worker",
  "identity": "GPT-5.6 Sol <gpt-5-6-sol@local>",
  "tier": "T2",
  "auth_route": "subscription",
  "input_tokens": 3200,
  "cached_input_tokens": 14800,
  "output_tokens": 900,
  "total_tokens": 18900,
  "usage_status": "recorded",
  "wall_clock_s": 0,
  "cost_usd_est": 0.02754,
  "cache_hit_rate": 0.8222,
  "result": "pass"
}
```

| Field | Type | Meaning |
|---|---|---|
| `ts` | string | UTC ISO8601 timestamp when the line was written (role reap time, not dispatch time). |
| `repo` | string | Subscriber repo basename. |
| `stage_id` | string | The stage this role served. |
| `role` | string | `worker`, `fixer`, `verifier` or `referee`. Historical rows may contain `phat-controller`, the retired scheduled role. |
| `identity` | string | The full agent identity string from the stage card / state. |
| `tier` | string | Capability tier derived from the identity (`T0`, `T1`, `T2`, `T4`, `T5`), matching the agent-orchestrator tier table. Supplies the fallback rate when the model has no explicit rate. |
| `auth_route` | string | `subscription`, `api`, or `local` (Codex only), resolved per role using `scripts/auth-route.sh --print-mode --role`. A fixer resolves on the worker route and a referee on the verifier route. A resolution error records `unknown`. |
| `model` | string or null | Resolved cloud model identifier, where available. |
| `service_tier` | string | `standard` for ordinary dispatches, regardless of stage or role names. |
| `input_tokens` | int or null | Input tokens excluding cache reads and including cache writes. Null when no full breakdown was recovered. |
| `cached_input_tokens` | int or null | Input tokens served from the prompt cache (the cache-read count). Null when no full breakdown was recovered. |
| `output_tokens` | int or null | Generated output tokens. Null when no full breakdown was recovered. |
| `cache_creation_input_tokens` | int or null | Aggregate cache-write tokens, already included in `input_tokens`. Null when the breakdown is unavailable. |
| `cache_write_short_tokens`, `cache_write_long_tokens` | int or null | Observed short and long writes. Unavailable splits in recorded usage contribute zero matched writes. Both fields are null when the breakdown is unavailable. |
| `total_tokens` | int or null | Primary-model input including cached input, plus output. This remains populated for a `total_only` row. Null means usage could not be read. |
| `usage_status` | string | `recorded` for a full breakdown, `total_only` when only a real aggregate was recovered, or `unknown` when no usage signal was readable. |
| `wall_clock_s` | int | Estimated wall-clock seconds for the role. |
| `pricing` | object | Duration-aware pricing for the primary model, with status `exact`, `partial` or `unknown`. See [Duration-aware API estimates](#duration-aware-api-estimates). |
| `cost_usd_est` | float or null | Standard API equivalent for the primary model, with a legacy tier estimate when the model lacks a listed rate and the counts are valid. Zero on recorded local runs. Null when the breakdown is unavailable or pricing cannot use it. |
| `advisor_model` | string or null | Model of the latest usable advisor reply by timestamp, or the model named on the fallback `advisor:` log line. Undated replies precede dated replies. Null without a recorded advisor. |
| `advisor_tier` | string or null | Tier derived from `advisor_model`. Null when there was no advisor. |
| `advisor_input_tokens` | int | Advisor fresh input plus cache writes, summed over replies. Zero without an advisor. |
| `advisor_cached_input_tokens` | int | Advisor cache reads. Zero without an advisor or on the fallback `advisor:` log line. |
| `advisor_output_tokens` | int | Advisor output tokens; 0 without an advisor. |
| `advisor_cost_usd_est` | float | Sum of estimates for each reply at its own model's standard rates, including duration-aware cache writes. Unlisted models use the tier rate with writes valued at base input. Zero without an advisor. |
| `total_cost_usd_est` | float or null | `cost_usd_est` plus `advisor_cost_usd_est`. Null whenever `cost_usd_est` is null. |
| `metered_api_usd_est` | float or null | Estimated API spend including the advisor once. Numeric only when `auth_route` resolves to `api` and `pricing.service_usd` is available, including partial estimates. |
| `cache_hit_rate` | float or null | `cached_input_tokens / (input_tokens + cached_input_tokens)`, 0 when recorded input was genuinely zero, null when the breakdown is unavailable. |
| `result` | string | For a fixer, `fixed` records `pass`, `dispute` records `partial`, `blocked` records `fail`, and an absent or invalid envelope records `stalled`. For a referee, a collected ruling records `pass` and anything else, including a missing or refused ruling, records `fail`. The loop's terminal verdict for this role: `pass`, `fail`, `partial`, `stalled`, `aborted`, or `refused` for a provider limit rewind. |
| `dispatch_id` | string, optional | Durable interrupted-role identity: stage, role, PID and original role start time. Historical and ordinary completion rows may omit it. |

The writer resolves the route again when it records completion. The resolver
uses the per-role environment override, family environment override, per-role
manifest key, family manifest key, then the subscription default. Changes to
the environment or manifest during a dispatch can make the recorded route
differ from the one used at launch. A resolution error also leaves
`subscription_usage` null. Provider billing records establish actual charges.

### Worker vs verifier

Worker and verifier are captured as separate lines, each with its own
`identity`, `tier`, `auth_route`, tokens, and `result`. A stage that runs a
worker then a verifier produces two lines. A verifier that is re-dispatched
(died without writing its artefact) produces an extra line with
`result: "aborted"` for the failed attempt, then a further line for the
attempt that succeeds.

A fixer round and a referee dispatch each add one line of their own, written
when `phat-controller.sh` collects the role (`fix-collect`, `referee`),
whether a chat or the tick's fix loop called the verb. Their tokens are
charged to `tokens_spent` in the same step.

The retired scheduled controller wrote a further role, `phat-controller`, once
per dispatched pass. Those historical rows remain part of the ledger. The
current deterministic verbs dispatch no controller model and produce no
controller-role cost line. The itemised cost log never replaces the budget
ledger.

### Stage totals

The cost log records dispatch usage and estimates. The stage attempt record is
`state/uat/<stage-id>/attempts.jsonl`. A stage total sums non-null
`total_tokens` (including cached input) and `cost_usd_est` over all of the
stage's cost rows, across requeues and fixer rounds. It includes token sums
by role and counts worker rows as attempts and fixer rows as fixer rounds.
`unread_rows` counts rows with null tokens. `unpriced_rows` counts rows with
null cost, and an entirely unpriced total has null cost. These sums can mix
historical base-rate estimates, legacy tier fallbacks and duration-aware
values from newer rows. They can also mix subscription and API routes.

The total excludes `autometta prep-usage` receipts, whose session spend
has no stage attribution. Inspect a stage with
`autometta attempts show <repo> <stage>`.

### Interrupted dispatch accounting

A quota-refused worker is accounted before its PID and original `started_at`
are cleared for rewind. The existing provider pause, work preservation and
retry policy still apply. A dead verifier without a verdict is accounted with
`result: "aborted"` before its PID is cleared for another attempt. Provider
refusals use `result: "refused"`. A refusal can have measured usage; it does
not imply zero tokens or a stage failure.

Silence, wall-clock and API-error kills by the tick and spend kills by the
heartbeat all use `result: "aborted"` when the role leaves no output.

These paths use `stage_id:role:pid:original_start` as `dispatch_id`. A replay
with the same PID and original start has the same identity. A new PID or start
is a separate dispatch, even on the same stage and in the same worktree.
The verifier uses `verifier_started_at`; the worker uses `started_at`.

Under the tick's repo lock, the producer first checks both the budget receipt
and the cost log for this identity. An existing receipt takes precedence;
otherwise an existing row supplies the final measurement. Only when neither
exists does it parse the transcript or log. This freezes usage, including its
cache components and `usage_status`, before evidence can be replaced by a
subsequent dispatch.

The write order is:

1. Atomically replace `budget.json`, incrementing `tokens_spent` and
   `lifetime_tokens_spent` once and saving the complete row at
   `dispatch_charges[dispatch_id]` in that same replacement. Unknown usage
   saves a receipt without adding tokens; a measured zero remains numeric zero.
2. Install one matching cost row using a temporary file, flush, `fsync` and
   atomic replacement of the ledger. Earlier complete lines are retained.
   An incomplete final append from an older writer may be discarded; malformed
   complete lines stop recovery for inspection.
3. Clear or rewind the role's state after both writes succeed. If a write
   fails after a heartbeat spend kill, the tick keeps the PID and original
   start for replay before stalling the stage. The same replay rule applies
   to a verifier in an open fix loop. For other roles killed by the tick,
   the tick logs the failed write, stalls the stage and does not retry the
   charge.

If only the budget write survived, the receipt restores the missing cost row
without adding tokens again. If only the row exists, its stored usage supplies
the missing charge and receipt without appending a duplicate row. Replaying
both stores changes neither charge nor row count. Receipts survive budget
window resets, so a replay cannot charge the same dispatch to a later window.
They must be preserved with the budget during recovery. Historical rows without
dispatch identities are not guessed or retroactively matched.

### `wall_clock_s` is an estimate

Dispatch is fire-and-forget: the spawn scripts background the CLI and return,
so the loop never sees an exact end time. Wall-clock is measured as
`now - started_at` at the tick that reaps the role:

- Worker: `now - stage.started_at`.
- Verifier: `now - stage.verifier_started_at` (stamped when the verifier is
  dispatched).

Both are upper bounds. They include up to one tick interval of latency between
the role actually exiting and the loop noticing. Treat the figure as
"wall-clock to completion as observed by the loop", good enough for relative
comparison across stages, not a precise runtime.

## Per-route token fidelity

The parser prefers the harness transcript for either family, then falls back
to structured stdout. Transcript selection is scoped to the dispatch working
directory and start time, so a reused worktree does not re-bill an earlier
run.

| Route | Usage signal | What we get | Advisor source |
|---|---|---|---|
| Codex CLI (`codex exec`) | Latest valid cumulative `total_token_usage` or `thread_token_usage` in the matching Codex session JSONL | Full breakdown. Codex `input_tokens` includes cached input, so the producer records fresh input as `input_tokens - cached_input_tokens`, cached input separately, and output as emitted. The three fields reconcile to Codex `total_tokens`. | None when the transcript supplies usage. |
| Claude CLI (`claude -p`) | Per-message usage in the matching Claude Code transcript | Full breakdown, deduplicated by request and summed from dispatch start. Cache creation is included in input, short and long writes are captured when present, and cache reads remain separate. | `advisor_message` entries in `message.usage.iterations`. The log line is used only when no matched request has an iterations list. |
| SDK verifier (`verify-sdk.py`) | `cache: write=W read=R input=I output=O` | Full breakdown. `input_tokens = I + W`, `cached_input_tokens = R`, `output_tokens = O`. | The last `advisor: model=M input=I output=O` log line, with input valued as fresh tokens. |
| Claude CLI with stream JSON output | The final `result` line's `usage` object with `input_tokens`, `output_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens` | Full breakdown when present in stdout. `claude-token-log.sh` also reads that result line to write `Total tokens: N`; this is a fallback when the matching Claude transcript is unavailable. | The `advisor:` log line if present. |
| Terminal fallback | Codex `tokens used` or Claude `Total tokens: <N>` | `usage_status: "total_only"`, the real aggregate in `total_tokens`, and null breakdown, primary cost and cache-rate fields. | The `advisor:` log line if present. |
| No readable signal | Missing transcript usage and no terminal total | `usage_status: "unknown"` with null token, primary cost and cache-rate fields. The tick logs a `WARNING: usage unknown` line and does not charge an invented value to the budget. | The `advisor:` log line if present. |

Claude dispatch advisor usage follows the budget token parser's request
selection across all JSONL transcripts under the project directory, including
subagents. Requests dated before the role start are excluded. Requests with
missing or unreadable times remain eligible, and repeats are deduplicated by
request ID or message ID when available. If any matched request has an
iterations list, the transcript supplies all advisor usage, even when the
list contains no advisor replies. An unusable reply is skipped with a
`WARNING` naming the stage and role. A usable reply names a model and has
non-negative integer counts, excluding booleans, with any duration split
within total cache writes. Absent cache counts contribute zero.

Zero remains a measured fact. A complete transcript that reports zero records
numeric zeroes and `usage_status: "recorded"`. Missing data never becomes zero.
Historical rows retain the older schema and are not rewritten.

For Codex, `event_msg` / `token_count` supplies `info.total_token_usage`;
`token_usage_record` supplies `thread_token_usage`. Both are cumulative thread
totals. Read them in transcript order and retain the latest coherent record,
even when a later record is malformed. Components must be non-negative integers,
cached input cannot exceed input, and a supplied total must equal input plus
output. Per-response `usage` is a delta and never substitutes for the thread
total or gets summed with it.

Selection requires the session metadata's working directory to match and its
start to be at or after the role's original start. The first such session is
the dispatch session; later sessions in the same worktree are excluded, as are
older sessions and other working directories. Legacy `token_count`-only
transcripts and log-only dispatches retain their fallbacks. Unscoped legacy
callers without a dispatch start retain their sum of matching sessions; the
tick supplies the role start to isolate each dispatch.

## Rate table

The standard rates in [scripts/rates.sh](../scripts/rates.sh) are USD per
million tokens, with separate input, cached-read and output values.
The legacy tier fallback uses those three rates, treating any writes as
base input. An unknown identity falls back to T2. A fallback dollar amount
retains `pricing_status: "unknown"` and leaves the metered estimate null.

The numeric table is kept in code rather than duplicated here. It is an
operator-maintained estimate, not a live provider-price feed. When reviewing
or changing it, verify the model's pricing and update the matching rate row;
do not substitute a neighbouring model's price because it shares a tier.

Recorded local usage retains zero primary cost, unknown nested pricing and
a null metered estimate. Local tokens still count towards the budget.
Subscription rows with priceable usage carry an API equivalent and a null
metered estimate. A resolved API route with priceable usage carries a metered
estimate. Advisor usage is priced separately for each reply at the standard
model rates, including cache reads and writes. The advisor is added once to
`total_cost_usd_est` and any available `metered_api_usd_est`. Dollar fields
are rounded to six decimal places after calculating the amounts and totals.
Advisor figures are recorded for reporting. `total_tokens`, `cost_usd_est`,
the dispatch token charges and fix-loop spend continue to measure the
primary session. Advisor usage is charged to no budget or quota cap.

### Duration-aware API estimates

The producer uses `price_usage` in `scripts/lib/cost_estimate.py` to fill
`pricing`. `input_tokens` includes cache writes and excludes cache reads.
The helper takes reads as `cached_input_tokens`, all writes as
`cache_creation_input_tokens`, and the duration split as
`cache_write_short_tokens` and `cache_write_long_tokens`. Short and long mean
5 minutes and 1 hour for Claude and 30 minutes and 12 hours for OpenAI.

The write-rate snapshot is **17 December 2026** and uses USD per million
tokens, as do the standard model rates in `scripts/rates.sh`. Explicit write
rates cover Claude Opus 5.6 and 5.5, Sonnet 5.6 and 5.5, Fable 5.2, GPT-6.2 Sol and GPT-6.3
Astra. Write rates apply to exact model IDs, including where two IDs share
the same standard rates. Pricing references are [OpenAI API pricing](https://developers.openai.com/api/docs/pricing)
and [Claude API pricing](https://platform.claude.com/docs/en/about-claude/pricing).

`fresh_usd` values input after subtracting all cache writes.
`cache_write_usd` uses the duration rates where available and the base input
rate for unmatched writes. `cache_read_usd` and `output_usd` use their
standard model rates. The four standard-price components sum to
`equivalent_usd`. `service_usd` equals that sum for `standard` and half the
sum for `batch`. `cache_savings_usd` multiplies reads by the difference
between the standard input and cache-read rates. `batch_savings_usd` is the
difference between `equivalent_usd` and `service_usd`. All amounts are USD
estimates. Billing records establish actual incremental charges.

`pricing` identifies rows written by the duration-aware producer. Older
rows lack the object and their dollar estimates valued cache writes at base
input rates. Use this field when comparing estimates across the change.

`pricing_status` is `exact` when the model rates cover the supplied counts,
or `partial` when a positive write count lacks a matching duration rate.
An unknown model, unsupported service tier, or invalid count gives
`unknown` with every amount null. Counts must be non-negative integers and
exclude booleans. Writes must fit within input, and the two duration counts
together must fit within writes. The three write arguments default to zero,
so callers with missing measurements should keep that distinction when
interpreting pricing coverage.

## Reading the log

It is plain JSONL, so `jq` works directly:

```sh
# Primary-model API equivalent by stage and role
jq -r '"\(.stage_id) \(.role): $\(.cost_usd_est)"' state/cost-log.jsonl

# Sum of available primary-model estimates (may mix historical and new rows)
jq -s '[.[].cost_usd_est | numbers] | add' state/cost-log.jsonl

# Sum of available metered API estimates, including partial estimates
jq -s '[.[].metered_api_usd_est | numbers] | add' state/cost-log.jsonl

# Dispatches whose usage needs investigation
jq -c 'select((.usage_status // "legacy") != "recorded")' state/cost-log.jsonl

# Cache-hit rate per verifier (SDK route)
jq -r 'select(.role=="verifier") | "\(.stage_id) hit=\(.cache_hit_rate)"' state/cost-log.jsonl
```

### Preparation meter

Run `autometta prep-start CARD` in the target repository before the chat's
first authoring turn. The passive meter records the card and prints the UTC
start for the receipt. One card can be active per repository. Repeat
`--source ROLE FAMILY FILE` at start to store paths for `preparation` or
`cold-read` transcripts from `claude` or `codex`.

At admission, take an `autometta prep-usage` receipt using that UTC start
and explicitly supply each transcript for the full scope. Run
`autometta prep-stop` to end the interval explicitly. Insertion of the
active card also ends it.
A failed insertion or insertion of a different card leaves measurement active.

#### Preparation history

Finished intervals are kept in `prep-meter/history.jsonl` under the
controller home (`~/.autometta` by default). One JSON line is appended when
`add-stage` queues a card or when `prep-stop` ends an open interval.

| Field | Meaning |
|---|---|
| `repo` | Absolute path of the repository where the card was queued or stopped |
| `card` | Card file name without `.md` |
| `since`, `until` | UTC ISO 8601 start and end |
| `seconds` | Whole seconds between them |
| `opened_by` | What gave the start: `prep-start`, `card-lint` or `card-test` |
| `closed_by` | `queued` or `prep-stop` |
| `sources` | The `[role, family, file]` rows given to `prep-start`, else empty |
| `route` | The card's `- **Preparation:** <value>` metadata, else null; always null for `prep-stop` |

`prep-start` is optional. The first `card-lint` or `card-test` run on a card
leaves a marker in `prep-meter/cards/`, shared by every worktree of a clone.
The start is the earlier of that sighting and an open `prep-start` for the
card. A card queued from a different clone uses the marker with the same card
name, provided only one exists. A card with no start on record gets no line.
Time spent before the first sighting or `prep-start` is not measured, and the
interval is elapsed time, including any idle time.

Markers expire after 14 days. Recording a sighting never changes the output
or exit status of either command, and does nothing if the controller home has
no `config.yaml` or the card is outside a Git repository.

`add-stage` also records `queued_at` on the stage in `state/state.yaml`, in
UTC to the second. Stages queued by earlier versions do not have it.

### Session receipts

`autometta prep-usage` reads explicit Claude and Codex JSONL transcript files
for a card or run. Use `--source ROLE FAMILY FILE` for each session and record
the paths and UTC start when work begins. Authoring and admission receipts
cover `preparation` and `cold-read`. Landing and hand-back receipts can also
measure `attendance` from its recorded start. Pass a UTC `--until` to repeat a
checkpoint, or omit it to use the current time. Both interval endpoints are
inclusive. Keep the start fixed when comparing cumulative snapshots.

The receipt reports interval elapsed seconds and token counts per role and
combined. `total_tokens` sums `input_tokens`, `cached_input_tokens` and
`output_tokens`. Claude cache creation is included once in `input_tokens`,
with cache reads counted separately. Shared Claude requests go to the first
source that contains them, along with their 5-minute and 1-hour write counts.
Codex input is split into fresh input and cache reads. Within the interval,
Codex counts the increase from the last cumulative sample before the start,
or from zero for a session that started within the interval. A malformed,
unterminated trailing line is skipped so a live append can finish. Take
another snapshot when the append completes to pick up the new reading.

Compare the receipt and dispatch ledger for the same card or run using
cache-inclusive `total_tokens` and estimated USD. Supply transcripts for
preparation, cold reads and attendance whose usage is outside the dispatch
rows. The receipt sums standard API list-price estimates into `cost_usd_est`
and rounds reported amounts to six decimal places. Each role and the combined
totals report `pricing_status`.

- `exact` means all measured usage has a price. Measured zero is exact.
- `partial` means the estimate includes writes charged at the base input rate
  because a duration or matching rate is missing. An absent duration bucket
  contributes zero matched writes. `cost_usd_est` remains numeric.
- `unknown` means usage or a price is unavailable. `cost_usd_est` is null and
  the receipt includes diagnostics. An unlisted model or an invalid duration
  split, including counts that exceed aggregate writes, keeps the measured
  token counts and exits 0 if usage is complete. Incomplete usage makes the
  affected token totals null, sets `complete` false and exits 1.

When combining observations or roles, `unknown` takes precedence over
`partial`, which takes precedence over `exact`. `pricing_complete` is true
only for complete usage with exact pricing, including at the receipt root.
Rows with partial or unknown pricing include `known_subtotal` with observed
token counts and the sum of available estimates. Receipts are read-only.

Each role and the combined totals also report `advisor_input_tokens`,
`advisor_cached_input_tokens`, `advisor_output_tokens`,
`advisor_cost_usd_est` and `total_cost_usd_est`. The advisor entries use the
same request selection and deduplication as the receipt's Claude session
usage and the same duration-aware reply pricing as the dispatch log. Roles
with no advisor record zero advisor tokens and cost. `total_cost_usd_est`
includes the session and advisor costs once. The original token and price
fields, `pricing_status` and `pricing_complete` continue to describe the
session itself. An advisor model without a listed price is named in a
diagnostic, and the advisor and combined cost estimates are null. The
receipt still exits successfully if the usage is complete. Unusable advisor
entries make the affected role and combined receipt incomplete, with all
token and dollar figures null, `pricing_status` unknown and exit 1.
`known_subtotal` retains the observed session and usable advisor figures
under their respective keys.

### Daily cost headroom

```sh
python3 scripts/cost-headroom.py REPO --day YYYY-MM-DD --api-cap USD [--prep RECEIPT]
```

The offline report reads `state/cost-log.jsonl` and `state/state.yaml` and
prints one JSON object. The day is the UTC date of each ledger row's `ts`
(reap time). Within that day, identical rows with the same non-empty
`dispatch_id` count once, and conflicting rows with that ID fail the report.
Rows without an ID each count separately. The invoice audit requires unique
dispatch IDs. Missing files, malformed input, invalid timestamps or dates,
and invalid non-null amounts cause a non-zero exit.

| Key | Meaning |
|---|---|
| `total_tokens` | Sum of available dispatch `total_tokens` values, including cached tokens. |
| `equivalent_usd` | Known standard API equivalent across all selected attempts. Uses `total_cost_usd_est` to include advisors once and falls back to `cost_usd_est` when the total is unavailable. |
| `by_model`, `by_role`, `by_stage` | Dispatch-equivalent subtotals grouped by the corresponding ledger fields. Empty or missing values use the `unknown` bucket. |
| `failed_usd` | Dispatch-equivalent subtotal for rows with `result: fail`. |
| `metered_api_usd_est` | Known metered subtotal for API rows, including available partial estimates. |
| `headroom_usd`, `status` | Cap minus metered API estimate, with `within` above zero and `reached` at zero or below. An unknown route, missing API estimate or API pricing without exact coverage gives null headroom and `unknown` status. |
| `landed_cards` | Number of distinct selected stage IDs whose current state is `completed`. |
| `per_landed_usd` | Selected dispatch equivalent plus the optional preparation equivalent, divided by `landed_cards`. Null if there are no touched landings or the dispatch or preparation equivalent is incomplete. |
| `partial_rows` | Number of selected rows with incomplete equivalent or API cap coverage. Each such row counts once. |
| `observed`, `unavailable` | Subscription rows with a shared-account observation marked `observed` and subscription rows with every other or missing observation status. These are observation counts with no attribution of quota percentages. |

Monetary subtotals sum available values, with zero for an empty sum. Numeric
partial estimates contribute to subtotals and leave the corresponding
coverage incomplete. A historical numeric equivalent without a `pricing`
object contributes at its recorded value and leaves equivalent coverage
incomplete. Recorded local zero costs need no pricing. The cap is a shadow
estimate for the selected day's API dispatches.
Subscription, local and preparation values have no effect on the cap.
Advisor estimates contribute to the report's API headroom through metered
API rows. The report is run by the operator and has no effect on live
admission. Actual incremental charges require provider billing records.

The per-card metric expresses daily workload per touched landing. Its
numerator includes retries and dispatches for stages still open. Its
denominator uses current state, so a later landing or requeue can change the
result when the same day is rerun. The UTC day limits dispatch selection,
while current state determines which of those stages count as landings.

With `--prep`, supply one receipt scoped to the same UTC day. The caller
must choose non-overlapping usage and exclude transcript activity already
counted by the dispatch ledger. The report adds `totals.total_cost_usd_est`
when present, falling back to `totals.cost_usd_est` for older receipts. It
uses the supplied amount without trimming the receipt's interval. Null cost, explicitly
false `pricing_complete`, or partial or unknown receipt pricing makes
`per_landed_usd` null.

### Live outlier baseline

The heartbeat judges live uncached tokens (`input_tokens + output_tokens`)
against the role's median uncached tokens, excluding cache reads. It filters
for `usage_status: recorded` rows with non-negative integer input and output
counts, then takes the last ten eligible rows per role. Missing, null,
boolean or fractional split values are excluded regardless of usage status.
Worker and verifier rows never share a baseline.

At least five eligible split rows and a positive uncached median are required.
Otherwise judgement falls back to total tokens at the same warning and kill
multiples. The separate total baseline takes the last ten `recorded` or
`total_only` rows with non-negative integer `total_tokens`, requiring at least
five rows and a positive median. Unknown usage and null totals are excluded
rather than converted to zero.

`AUTOMETTA_OUTLIER_BASELINE_WINDOW` (default 10) and
`AUTOMETTA_OUTLIER_MIN_SAMPLES` (default 5) configure both baselines.
`AUTOMETTA_OUTLIER_MULTIPLE` (default 10) sets the warning multiple and
`AUTOMETTA_OUTLIER_KILL_MULTIPLE` (default 15, `0` disables this kill) sets
the kill multiple for uncached tokens or the total fallback.
`AUTOMETTA_OUTLIER_TOTAL_KILL_MULTIPLE` (default 40, `0` disables) adds an
independent total-tokens kill backstop for cache-heavy loops. Either kill
threshold can terminate a dispatch. Both kill variables must be `0` for
observe-only behaviour.

This command shows the default per-role uncached baseline against a repo's
real ledger:

```sh
jq -s '
  map(select(
    .usage_status == "recorded" and
    ([.input_tokens, .output_tokens] | all(.[];
      type == "number" and . >= 0 and . == floor))
  ) | . + {uncached_tokens: (.input_tokens + .output_tokens)})
  | group_by(.role)
  | map(.[-10:] | sort_by(.uncached_tokens) |
      {role: .[0].role, comparable_rows: length,
       median_uncached_tokens: (if length < 5 then null
         elif length % 2 == 1 then .[length / 2 | floor].uncached_tokens
         else ((.[length / 2 - 1].uncached_tokens + .[length / 2].uncached_tokens) / 2)
         end)})
' state/cost-log.jsonl
```

The heartbeat report carries `live_uncached_tokens` and
`baseline_median_uncached_tokens` alongside the total figures.
`token_outlier.measure` records `uncached` or `total`; uncached wins when
both kill thresholds fire. Kills terminate children before the wrapper and
leave the worktree standing, with `outcome: killed-token-outlier`. This changes
only the outlier judgement. Budget accounting, cost-log rows and repo token
caps still count every token, including cache reads.

## Verifying the producer

`scripts/cost-log-smoke.sh` exercises the producer offline (no API spend, no
dispatch) against synthetic logs for every route, and asserts the Phase-2
result on a repeated-prefix loop: a cold run with `cache_hit_rate` 0 followed
by a warm run with a non-zero hit rate and a strictly lower `cost_usd_est` for
the same token shape. The live end-to-end cache check that actually calls the
Anthropic API is `scripts/sdk-cache-smoke.sh`.

`scripts/outlier-warning-smoke.sh` replays the 2026-08-25 sequence with
ordinary worker rows followed by a live 45,758,708-token transcript. It also
checks cold-start silence, unknown and null-total exclusion, natural process
completion, the repo ticker warning and the tick-log route.

## Prompt caching (Phase 2)

See [the prompt caching section of the SDK verifier doc](sdk-verifier.md) for
the live caching implementation. Two points specific to the cost log:

- The cost log is how the caching saving is measured rather than assumed. Run
  the loop once to get a Phase-1 baseline (cold cache, `cache_hit_rate` 0),
  then again within the cache TTL window and compare `cached_input_tokens`
  against `input_tokens` on the second pass.
- Cache TTL is about five minutes on the Anthropic API. A loop that idles
  longer than the window between turns re-pays the full prefix, so the cost log
  on a slow loop will show `cache_hit_rate` near 0 even with caching enabled.
  Match polling cadence to the window to keep the prefix warm.

### Subscription vs API caching

The portfolio mixes billing routes, so the cost log records `auth_route` per
line. Both routes cache, they just expose it differently:

- API route (SDK verifier, codex api mode): caching is explicit. The SDK marks
  the stable prefix with `cache_control` and the API returns
  `cache_read_input_tokens` / `cache_creation_input_tokens` in the usage block.
  This is the route the cost log can measure precisely.
- Subscription / OAuth route (`claude -p`, codex chatgpt mode): caching is
  applied automatically by the harness. The terminal output is incomplete,
  but the local Claude and Codex transcripts expose cached-token counts, so
  ordinary dispatch rows now retain the full breakdown.

### Subscription observations and cache writes

Cache creation remains included in `input_tokens` for compatibility with
existing totals and budget gates. Subtract `cache_creation_input_tokens` to
recover fresh input. A missing field on a historical row leaves write usage
unknown. The transcript readers return three counts by default. The ledger
producer sets `AUTOMETTA_TOKEN_CACHE_WRITES=1` to include aggregate writes
and `AUTOMETTA_TOKEN_CACHE_DURATIONS=1` for the two duration counts.

Registration reads the existing credential-free quota reader and saves a
snapshot under `state/usage-starts/<agent-id>.json`. This survives removal of
the active-agent registry. Cost-log emission matches the log path, role,
family and dispatch start time, then captures a closing reading. Observability
failures remain non-fatal and do not affect admission, budgets or pacing.

`subscription_usage` contains `start`, `end`, `status`, `windows` and
`attribution: shared_account` when evidence is present. Each usable window has
`percentage_points`, its key, label and reset time. The two readings must be
chronologically distinct and in the same unexpired window with a non-decreasing
meter. Missing or unchanged readings and reset windows produce unavailable
observations. The observation is account movement between the recorded sample
times, including concurrent activity and collection lag; it is not a per-card
charge. Account movements must not be summed across overlapping dispatches.
