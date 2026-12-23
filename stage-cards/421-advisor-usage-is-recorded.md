# Stage card 421: The cost log and preparation receipts record what the advisor cost

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/421-advisor-usage-is-recorded
- **Source:** Weekly backlog, 23 December 2026. The operator's words of that day: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261223-4f2b
- **Capabilities:** orchestration
- **Path claims:** scripts/cost-log.sh, scripts/lib/prep-usage.py, scripts/lib/advisor_usage.py, scripts/cost-headroom.py, docs/cost-log.md, scripts/advisor-usage-is-recorded-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 changes three accounting scripts to a settled rule. Opus 5.6 checks the arithmetic and the unchanged figures from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at 3913e910; findings folded in at the commit titled "card(421): fold in the cold read": the card says which receipt keys an unusable entry changes, that the API report is not a gate, that the token parser decides which lines count and that an impossible cache split is unusable, `prep_unchanged` holds the figures printed before the change, `unreadable` and `prep_unknown` take six malformed entries, and the receipts are named

## Surfacing concern

Claude Code can consult a second, stronger model inside a session: the advisor. In cards 350 to 405 it ran in 44 of 51 dispatched Claude sessions, and the cost log shows none of it: about 73 USD at list price missing from dispatch and 110 USD from preparation and attendance. Each reply is in the transcript, as an `advisor_message` entry of `message.usage.iterations`. The top-level counts of the same request leave it out, and those are all that our readers use. The ledger already has advisor fields, but only the SDK verifier's `advisor:` log line fills them.

## Objective

Every Claude role's cost log row and every preparation receipt shows the advisor's tokens and list price. No figure that the loop's budget and quota gates read moves.

## Inputs (read these in your own context)

- `scripts/advisor-usage-is-recorded-contract-smoke.sh` (frozen). Read it first: its `part`, `advice` and `request` helpers show the transcript shape.
- `scripts/cost-log.sh`: `costlog_append` and `costlog_parse_advisor`.
- `scripts/budget.sh`, to read and reuse only: `budget_parse_dispatch_tokens_from_transcript` and `budget_transcript_dir`. They decide which transcript lines belong to a dispatch.
- `scripts/lib/cost_estimate.py`, to read and reuse only: `price_usage`.
- `scripts/lib/prep-usage.py`, and `prep_equivalent` in `scripts/cost-headroom.py`.
- `docs/cost-log.md`: the field table, the table by route, the session receipts and the headroom section.

## Deliverables

1. `scripts/cost-log.sh`: fill the advisor fields of a Claude row from the transcript, by the tables below.
2. `scripts/lib/prep-usage.py`: report the advisor for each role and in the totals.
3. `scripts/cost-headroom.py`: with `--prep`, use `totals.total_cost_usd_est` when the receipt has that key, else `totals.cost_usd_est` as now. A null value gives a null cost per landed stage.
4. `docs/cost-log.md`: describe the new and changed fields, where each route's advisor figures come from, and that they are recorded but charged to no cap.

A shared reader in `scripts/lib/advisor_usage.py` is allowed, not required.

### Where a row's advisor comes from

| The row's token counts come from | Advisor source |
| --- | --- |
| A Claude transcript in which at least one matched request has an `iterations` list | Only that transcript, even when it holds no advisor entry. An `advisor:` line in the log is ignored: a session can quote one |
| A Claude transcript in which no matched request has one | The `advisor:` line, as now. Card 321's frozen test relies on it |
| A Codex transcript | None |
| The log, because no transcript was found | The `advisor:` line, as now |

Read the same lines as the token parser, which is the authority where the two could differ: every `*.jsonl` file under the project directory, subagents included, leaving out a line dated before the role's start. Each request counts once however many records repeat it. As in the parser, a line whose time is missing or unreadable is counted, and so is every line with neither a request id nor a message id.

### What is recorded

| Field | Value |
| --- | --- |
| `advisor_input_tokens` | Fresh input plus cache writes |
| `advisor_cached_input_tokens` (new) | Cache reads |
| `advisor_output_tokens` | Output |
| `advisor_cost_usd_est` | Each reply at its own model's list price, cache writes at their duration rates. In the cost log a model with no list price uses its tier's rate |
| `advisor_model`, `advisor_tier` (cost log) | The model with the latest reply. A reply with no time counts as the earliest |
| `total_cost_usd_est` | The session's own cost plus the advisor's, once |

With no advisor the model and tier are null, the tokens 0 and the cost 0.0. On an API route `metered_api_usd_est` includes the advisor once, as `docs/cost-log.md` already defines it.

### When a reply cannot be used

An advisor entry is unusable when it names no model, when a count is not a non-negative integer (`true` is not one), or when its cache writes by duration add up to more than its cache writes. An absent cache count is 0.

| Case | Cost log | Preparation receipt |
| --- | --- | --- |
| Unusable entry | Not counted. One line on stderr holds `WARNING`, `advisor` and `STAGE/ROLE`. The row is still written | Treated as unusable session usage is now: a diagnostic, `complete` false, every figure null, `pricing_status` unknown, exit 1. `known_subtotal` holds what was read, the session's part and the advisor's under their own keys |
| Model with no list price | Tier rate, as above | Advisor cost and total cost null, a diagnostic names the model, exit 0. The session's own price stays exact |
| Transcript with no `iterations` | Silent. The `advisor:` line if the log has one, else no advisor | Silent, zeros |

## Constraints

- Record only. `total_tokens`, `cost_usd_est`, `tokens_spent`, the dispatch charges and the fix loop's spend are the same with an advisor as without one. Charging it to a cap is a separate operator decision.
- `metered_api_usd_est` is not a gate. `scripts/cost-headroom.py`, which compares it with a cap typed on its command line, is a report that a person runs and nothing in the loop calls. On an API route its spend and headroom will include the advisor; on a subscription they do not move.
- When every advisor entry is usable, every existing key of a receipt keeps its value, except that a model with no list price adds a line to `diagnostics`. The token figures, `cost_usd_est`, `pricing_status` and `pricing_complete` describe the session alone.
- `scripts/budget.sh`, `scripts/claude-token-log.sh`, `scripts/lib/attempt_ledger.py` and the landing trailers do not change.
- Rows already written are not rewritten.

## Checks

- red: bash scripts/advisor-usage-is-recorded-contract-smoke.sh
- green: bash scripts/advisor-usage-is-recorded-contract-smoke.sh caps prep_unchanged
- green: bash scripts/cost-log-smoke.sh
- green: bash scripts/cost-headroom-contract-smoke.sh
- green: bash scripts/session-write-pricing-contract-smoke.sh
- green: bash scripts/preparation-receipt-contract-smoke.sh
- green: bash scripts/dispatch-economics-contract-smoke.sh
- green: bash scripts/killed-and-refused-roles-are-accounted-contract-smoke.sh
- green: bash scripts/reconcile-costs-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all nine Checks from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **A Claude row records its advisor (P-20261223-4f2b).** `recorded`, `replay`, `scope`, `cached` and `models`: tokens, price, repeated records, the role's start, subagents and several models.
2. **The source is the right one.** `source`: a transcript with `iterations` before the log line, the log line beside a transcript without them, and the SDK route's log line as before. `unreadable`: an unusable entry is reported and not counted. `metered`: an API route.
3. **No gate moves.** `caps`, which Check 2 also runs: the same session with and without advisor entries charges the same tokens everywhere. The verifier also confirms from the diff that no script under `scripts/` that gates a dispatch reads an advisor field.
4. **A preparation receipt records it (P-20261223-4f2b).** `prep` and `prep_unknown`. `prep_unchanged`: the existing keys keep the values that the reader prints before the change. `headroom`: preparation cost per landed stage includes it.
5. **The existing accounting stands.** Checks 3 to 9 are green.
6. **The document says what the code does.** The verifier reads the changed paragraphs of `docs/cost-log.md` against the diff and quotes the line of code behind each statement of a rule.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Path claims changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/advisor-usage-is-recorded-contract-smoke.sh`
- **Assertions digest:** `sha256:83bcd93bdee7a15e4373713d985d0e63f86b19a74cf1ce0f976a8750cae8a6b7`
- **Oracle proof:** At `c9e37d52` Check 1 exits 1 with eleven of its thirteen cases red. First failure, `recorded: the verifier row's advisor record is (None, None, 0, None, 0, 0.0)`. `caps` and `prep_unchanged` pass on the base: they hold what must not move. All pass on a disposable stand-in, on the host and in the Codex sandbox. Forty-four altered stand-ins each turned their named case red. Checks 3 to 9 and seventeen more smokes that read the ledger, receipts or budgets exit 0 on the base and on the stand-in. On the real transcripts of cards 392 and 380 the stand-in's reader gives 4.37 and 3.94 USD, as the review found. The receipts are author scratch, not committed: `m421.py` (the altered stand-ins), `reg421.list` and `reg.si421.*.log` (the existing smokes) and the stand-in `si421`, in `scratch-reports` beside the author lanes.
- **Residual risk:** A Claude role whose transcript is missing still shows no advisor, because its log line gives the session's own total only. The landing trailer's `Autometta-Cost-Est` still leaves the advisor out. Claude Code's documentation says that the advisor is deprecated and turns off for subscriptions on 5 January 2027 unless it is switched back on, so after that date most rows will hold zeros. The transcript shape was read from Claude Code 2.1.357 and is not a documented format.
- **Preparation receipt:** Harness card. Seats checked, readers of the ledger and of receipts searched for, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

Charging the advisor to a cap. Choosing whether a dispatched role has an advisor (card 428). Dashboards and tickers. The landing trailer.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair. Measured comparable: card 389, a similar size of script change with a new frozen smoke, took 4.0M in one attempt. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash, Git, jq and Python 3. Homes, transcripts and controllers are disposable. No network or live credentials.
