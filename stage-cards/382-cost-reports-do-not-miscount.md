# Stage card 382: Cost reports do not miscount

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/382-cost-reports-do-not-miscount
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261130-4b58
- **Also closes:** P-20261220-e289
- **Capabilities:** orchestration
- **Path claims:** scripts/run-summary.sh, scripts/cost-headroom.py, scripts/reconcile-costs.py, scripts/cost-reports-do-not-miscount-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes three narrow fixes to read-only reports. Opus 5.6 checks the counting rules from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `6c3f0c4b`; findings folded in at `a14979fe`: untimed, foreign, equal-start, no-start and budget rows ruled and frozen; landing order, offsets and `start` fields frozen; the open half of P-20261130-4b58 and the no-start limit stated.
- **Cold read:** pending, parent

## Surfacing concern

Three read-only reports count wrongly at `d640c2e4`.

- `scripts/run-summary.sh` adds up whatever cost rows exist. A stage whose verifier finished but left no cost row reports the worker's tokens as the stage total. Card 182 says missing receipts produce null. Card 120 in this repo's own history is one such stage.
- `scripts/cost-headroom.py` counts a completed card on every UTC day it has a row. On 22 December 2026, over the recorded days of this repo and its two build clones the daily counts add up to 82, 136 and 33 for 79, 134 and 32 cards.
- `scripts/reconcile-costs.py` compares timestamps as text. Python 3.15 accepts `2026-11-30T24:00:00Z`, which is 1 December, and the report counts it in November.

This card closes P-20261130-4b58 only in part. That proposal also reports that a verdict is dropped when the report's own `ran_at` is later than the stage's completion. That half stays open.

## Objective

A cost report gives a figure only when the records support it, and counts each card and each charge once, on the right day.

## Inputs (read these in your own context)

- `scripts/cost-reports-do-not-miscount-contract-smoke.sh` (frozen). Read it first.
- `scripts/run-summary.sh`, `scripts/cost-headroom.py` and `scripts/reconcile-costs.py`.
- `docs/tick-loop.md`, "Portable run summary", and `docs/cost-log.md`, "Daily cost headroom", to read only.

## Deliverables

1. `scripts/run-summary.sh`: `total_tokens` is null when a verifier finished in the run and left no cost row that can be its own, by the first table.
2. `scripts/cost-headroom.py`: `landed_cards` counts a card on its landing day only, by the second table. State the landing-day rule in the module docstring, which is also the `--help` text.
3. `scripts/reconcile-costs.py`: refuse a timestamp whose hour is 24, wherever a timestamp is read, with the existing "expected a valid UTC timestamp" message and exit status. The result must not depend on the Python version.

### When a verifier's cost row is missing

A verifier finished when `verifier_completed_at` is set or the report yields a verdict. Only verifier rows attributed to the run count, from the ledger or from the durable charges in `state/budget.json`. A row that names another run never counts.

| A verifier finished, and its attributed rows are | `total_tokens` |
| --- | --- |
| None | null |
| All from before `verifier_started_at` | null |
| Attributed by run ID, but with a missing or unreadable `ts`, while `verifier_started_at` is recorded | null: nothing shows the row is this dispatch's |
| At least one at or after `verifier_started_at`, the exact second included | As now |
| At least one, with no `verifier_started_at` recorded | As now |

When no verifier finished, the total stays as now: a verifier still running has no row yet.

The rule has a known limit. With no start recorded, any attributed verifier row satisfies it, so an earlier attempt's row can stand in for a missing one. Keep that; do not strengthen it.

### A card's landing day

| Rows of a card whose current status is `completed` | Landing day |
| --- | --- |
| At least one verifier row with `result: pass` | UTC day of the latest such row |
| No such row, for example a card the operator accepted | UTC day of its latest row of any role |

A card in any other status has no landing day. "Latest" compares instants, not text or file order, and a timestamp with an offset is converted to UTC first.

## Constraints

- A missing verifier row changes `total_tokens` and no other field of the stage's entry.
- The day's spend, tokens, breakdowns and coverage still cover every row of the selected day. Only `landed_cards` and its quotient `per_landed_usd` change.
- Duplicate dispatch IDs are still judged within the selected day only.
- The three commands stay read-only and offline, with the same arguments and output keys.
- Do not edit `docs/cost-log.md` (card 360 owns it) or `docs/tick-loop.md` (card 361).

## Checks

- red: bash scripts/cost-reports-do-not-miscount-contract-smoke.sh
- green: bash scripts/cost-reports-do-not-miscount-contract-smoke.sh controls
- green: bash scripts/portable-run-summary-contract-smoke.sh
- green: bash scripts/cost-headroom-contract-smoke.sh
- green: bash scripts/reconcile-costs-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all five Checks from the checkout root and each exits 0 on the candidate. Named cases belong to Check 1.

1. **No partial total (P-20261130-4b58, in part).** `missing_verifier_row`, `missing_row_by_verdict`, `missing_row_by_completion`, `earlier_verifier_row`, `row_from_another_run` and `row_without_a_time` give a null total and leave the other six fields alone. `complete_rows`, `row_at_the_start`, `verifier_start_unknown`, `receipt_in_the_budget` and `verifier_in_flight` keep their totals.
2. **One landing day (P-20261220-e289).** `card_over_two_days`, `last_passing_verifier`, `row_after_the_pass`, `no_passing_verifier`, `rows_out_of_order` and `utc_offsets` count each card once, on the day in the table. `card_not_landed` is not counted, and `same_id_on_two_days` is not refused.
3. **Hour 24 (P-20261220-e289).** `hour_24` is refused as a ledger `ts`, as a billing `start` and `end` and as both arguments. `last_second` still counts.
4. **Source review.** The verifier cites the line for each row of both tables, for the duplicate-ID constraint, for the use of instants and for the docstring.
5. **Scope.** The verifier compares the working tree, new files included, with the recorded dispatch base (`dispatch_base_tip` in the stage record), which also shows work committed during the attempt, and with the run worktree's `HEAD`, which shows what is still uncommitted. Only claimed paths changed. If a rebase moved `HEAD` past that base, files from the landed head are not this stage's.

The listed cases are the whole of criteria 1 to 3. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/cost-reports-do-not-miscount-contract-smoke.sh`
- **Assertions digest:** `sha256:855e1a36d62d08751d0ac9977c791e6e60cfc8fd26a7fef160368644b97c1034`
- **Oracle proof:** At `d640c2e4` Check 1 exits 1. First failure, `missing_verifier_row: the total is 13, a partial sum: the finished verifier has no cost row`. The other twelve changed cases fail for their own reasons: the total is 13, 18 or 20, a card is counted on two or three days, or hour 24 is accepted with exit 0. The eight controls pass. All 21 cases pass on a disposable stand-in, on the host and in the Codex sandbox. Thirty altered stand-ins each turned their named case red. Author scratch, not committed: `realcheck.py`, `mut382.py`, `mut382.log`.
- **Residual risk:** `hour_24` is red only where Python accepts hour 24, as 3.15 does here. On an older Python the base already refuses it. `docs/cost-log.md` goes stale when this lands: its `landed_cards` row counts every completed stage touched on the day, and the paragraph on "daily workload per touched landing" explains the old divisor. The orchestrator carries this wording to card 360's author for the row: "Completed cards whose landing day is the selected day: the UTC day of the latest passing verifier row, or of the latest row if there is none." `scripts/commit-run-summary-contract-smoke.sh` is red on the base ("halted run has no private summary commit") and is not a Check.
- **Preparation receipt:** Harness card. Seats checked, consumers of the three commands read, base red, stand-in green and mutants recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

- A stage with a missing worker row.
- The verdict of a report whose own `ran_at` is later than the stage's completion, the open half of P-20261130-4b58.
- What the ledger records, and any change to historical rows.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair, for three small changes in three scripts. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash, Python 3 and PyYAML. All state is disposable. No network or live credentials.
