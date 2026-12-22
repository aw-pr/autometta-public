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
- **Cold read:** pending, parent

## Surfacing concern

Three read-only reports count wrongly at `d640c2e4`.

- `scripts/run-summary.sh` adds up whatever cost rows exist. A stage whose verifier finished but left no cost row reports the worker's tokens as the stage total. Card 182 says missing receipts produce null. Card 120 in this repo's own history is one such stage.
- `scripts/cost-headroom.py` counts a completed card on every UTC day it has a row. Over the recorded days of this repo and its two build clones the daily counts add up to 82, 136 and 33 for 79, 134 and 32 cards.
- `scripts/reconcile-costs.py` compares timestamps as text. Python 3.15 accepts `2026-11-30T24:00:00Z`, which is 1 December, and the report counts it in November.

## Objective

A cost report gives a figure only when the records support it, and counts each card and each charge once, on the right day.

## Inputs (read these in your own context)

- `scripts/cost-reports-do-not-miscount-contract-smoke.sh` (frozen). Read it first.
- `scripts/run-summary.sh`, `scripts/cost-headroom.py` and `scripts/reconcile-costs.py`.
- `docs/tick-loop.md`, "Portable run summary", and `docs/cost-log.md`, "Daily cost headroom", to read only.

## Deliverables

1. `scripts/run-summary.sh`: `total_tokens` is null when a verifier finished in the run and left no cost row for that dispatch, by the first table.
2. `scripts/cost-headroom.py`: `landed_cards` counts a card on its landing day only, by the second table. State the landing-day rule in the module docstring, which is also the `--help` text.
3. `scripts/reconcile-costs.py`: refuse a timestamp whose hour is 24, wherever a timestamp is read, with the existing "expected a valid UTC timestamp" message and exit status. The result must not depend on the Python version.

### When a verifier's cost row is missing

| Evidence on the stage | Verifier rows attributed to the run | `total_tokens` |
| --- | --- | --- |
| `verifier_completed_at` is set, or the report yields a verdict | None | null |
| The same, with `verifier_started_at` recorded | Only rows from before `verifier_started_at` | null |
| The same | A row at or after `verifier_started_at`, or any row when no start is recorded | As now |
| Neither | Any | As now: a verifier still running has no row yet |

### A card's landing day

| Rows of a card whose current status is `completed` | Landing day |
| --- | --- |
| At least one verifier row with `result: pass` | UTC day of the latest such row |
| No such row, for example a card the operator accepted | UTC day of its latest row of any role |

A card in any other status has no landing day.

## Constraints

- A missing verifier row changes `total_tokens` and nothing else in the summary.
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

1. **No partial total (P-20261130-4b58).** `missing_verifier_row`, `missing_row_by_verdict`, `missing_row_by_completion` and `earlier_verifier_row` give a null total and leave the verdict, attempts and retries alone. `complete_rows` and `verifier_in_flight` keep their totals.
2. **One landing day (P-20261220-e289).** `card_over_two_days`, `last_passing_verifier`, `row_after_the_pass` and `no_passing_verifier` count each card once, on the day in the table. `card_not_landed` is not counted.
3. **Hour 24 (P-20261220-e289).** `hour_24` is refused as a ledger, billing and argument value. `last_second` still counts.
4. **Source review.** The verifier cites the line for each row of both tables, for the duplicate-ID constraint and for the docstring.
5. **Scope.** The verifier compares the working tree with the run worktree's `HEAD`, new files included. Only claimed paths changed.

The listed cases are the whole of criteria 1 to 3. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/cost-reports-do-not-miscount-contract-smoke.sh`
- **Assertions digest:** `sha256:8f20eb55170254377765774be6e027b2315981966a082a293145752e8cdb4139`
- **Oracle proof:** At `d640c2e4` Check 1 exits 1. First failure, `missing_verifier_row: the total is 13, a partial sum: the finished verifier has no cost row`. The other eight changed cases fail for their own reasons: the total is 13 or 18, a card is counted on two or three days, or hour 24 is accepted with exit 0. The four controls pass. All 13 cases pass on a disposable stand-in, on the host and in the Codex sandbox. Sixteen altered stand-ins each turned their named case red. Author scratch, not committed: `realcheck.py`, `mut382.py`, `mut382.log`.
- **Residual risk:** `hour_24` is red only where Python accepts hour 24, as 3.15 does here. On an older Python the base already refuses it. Until `docs/cost-log.md` is updated, its `landed_cards` row describes the old count. `scripts/commit-run-summary-contract-smoke.sh` is red on the base ("halted run has no private summary commit") and is not a Check.
- **Preparation receipt:** Harness card. Seats checked, consumers of the three commands read, base red, stand-in green and mutants recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

- A stage with a missing worker row.
- The verdict of a report whose own `ran_at` is later than the stage's completion, which P-20261130-4b58 also mentions.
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
