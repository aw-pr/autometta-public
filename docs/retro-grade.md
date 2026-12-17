# Retro-grade

`autometta retro-grade` re-runs the current verifier rubric over recent completed stages through the Anthropic Message Batch API. It is for drift detection: a stage that passed under an older rubric might fail under the current one, or the reverse.

## Run it

Dry-run builds the payload without credentials or API spend:

```sh
autometta retro-grade --dry-run --last 5
```

The payload is written to `/tmp/retro-grade-batch.jsonl`. Each line is one Anthropic batch request with `custom_id` and `params`.

Live mode submits and polls the batch:

```sh
autometta retro-grade --last 20
```

Live submission goes through `op-fetch` with `OP_REF_ANTHROPIC_API_KEY`, then runs `python3 scripts/retro-grade-batch.py`. There is no live API fallback. If submission fails, no report is written.

## Options

`autometta retro-grade` (`scripts/retro-grade.sh`) is a thin wrapper over `scripts/retro-grade-batch.py`, and it forwards fewer options than the Python script accepts.

| Option | Default | Through `autometta retro-grade` | Meaning |
|---|---|---|---|
| `--last N` | 20 | Yes | Number of completed stages to grade. Must be greater than zero. |
| `--dry-run` | Off | Yes | Write the payload and exit, with no credentials. |
| `--model ID` | `claude-sonnet-5-5` | No | Anthropic model for the batch messages. |
| `--repo PATH` | The autometta root | No | The repository whose completed stages are graded. |
| `--timeout-seconds N` | 90000 (25 hours) | No | Hard wall-clock cap for polling a live batch. |

The wrapper refuses any other argument with exit 1, so `--model`, `--repo` and `--timeout-seconds` are reachable only by running `scripts/retro-grade-batch.py` directly. A live run made that way needs `ANTHROPIC_API_KEY` supplied through `op-fetch`, as the wrapper does.

`AUTOMETTA_RETRO_GRADE_TIMEOUT_SECONDS` sets the default for `--timeout-seconds`. It applies to a dry run and to a direct run of the Python script. It does not reach a live run through the wrapper, because `op-fetch` starts the child with a sanitised environment that leaves the variable out.

## Cost

The default is `--last 20` to keep spend predictable. Anthropic batch pricing is lower than live calls, and this job can wait for the batch SLA rather than spending on interactive latency.

The report frontmatter and batch token log record valid fresh input and output counters from returned messages, even when a message has an invalid grade or cannot be priced. The log total is their sum. This keeps batch usage separate from the normal worker and verifier token accounting in `state/budget.json`.

The estimates use Anthropic's fresh input, cache creation, cache read and output counters. The shared pricing function takes fresh input plus cache creation as input, counts cache reads separately, and uses the reported five-minute and one-hour write counts for their respective rates. Unreported optional counters count as zero. Missing required input or output counters and invalid counts leave the estimate unknown. Pricing uses the model returned on the message, falling back to the requested model when the message omits it. Unlisted model IDs have unknown prices.

`equivalent_usd` estimates the observed usage at standard rates and `service_usd` estimates the same usage at batch rates. `cache_savings_usd` estimates the standard-rate savings from cache reads compared with fresh input. `batch_savings_usd` is the difference between the standard and batch estimates. All figures are list-price estimates.

An `exact` estimate covers the reported usage at known rates. A `partial` row can include cache writes estimated at the fresh input rate when their lifetime rates cannot be applied. An `unknown` row displays unavailable amounts as `null`. Subtotals add the known amounts in each column before rounding, including those from partial rows. A subtotal is `exact` when every row is exact, `unknown` when no row can be priced, and `partial` otherwise.

## Report

The live report is written to:

```text
memory/retro-grade-<YYYY-MM-DD>.md
```

The disagreements section includes only valid retro grades that differ from the original verdict. Among graded stages, absence from that section means the verdict matched. A completed stage without a verifier artefact is treated as original `PASS`, because completion is the only stored acceptance signal for that stage.

The estimates table lists every result in request order. `PASS` and `FAIL` are valid grades. A provider can return `errored`, `canceled` or `expired`, and an empty, non-text or malformed response or invalid verdict is marked `invalid`. A result without a message has model `unknown`. The `Stages graded` line counts valid grades, while the frontmatter `stage_count` records how many were requested.

If every request has a valid grade, the command writes the report and exits 0 even when some prices are unknown. If any request failed or returned an invalid grade, it writes the report and exits 1. Missing, duplicate or unexpected result IDs exit 1 before the report is written.

The frontmatter validates against `schemas/retro-grade-report.json`.

## Advisory contract

Retro-grade is advisory only. It never edits `state/state.yaml`, never overwrites `state/verifiers/<stage-id>.json`, and never reopens a completed stage. The operator decides whether a disagreement deserves a new card, a rubric change, or no action.

## Timeout

Polling has a hard cap, defaulting to 25 hours (see [Options](#options) for how to change it). If the batch has not ended before that cap, the command exits non-zero before writing a report and prints the batch id for manual recovery.
