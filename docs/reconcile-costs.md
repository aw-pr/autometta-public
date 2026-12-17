# Reconcile supplied billing and dispatch costs

`scripts/reconcile-costs.py` reads two local JSONL files and reports USD
subtotals for one provider and one UTC period. It compares billed API charges
with the recorded metered dispatch estimates. Subscription fees and overages
are reported as separate supplied subtotals.

## Synthetic example

Run this from the checkout root. The temporary files contain synthetic data.

```sh
(
  set -eu
  scratch=$(mktemp -d)
  trap 'rm -r "$scratch"' EXIT

  cat > "$scratch/bill.jsonl" <<'JSONL'
{"provider":"openai","start":"2026-11-01T00:00:00Z","end":"2026-12-01T00:00:00Z","id":"fee-1","kind":"subscription_fee","amount_usd":20,"coverage":"complete"}
{"provider":"openai","start":"2026-11-01T00:00:00Z","end":"2026-12-01T00:00:00Z","id":"overage-1","kind":"overage","amount_usd":2,"coverage":"complete"}
{"provider":"openai","start":"2026-11-01T00:00:00Z","end":"2026-12-01T00:00:00Z","id":"api-1","kind":"api","amount_usd":4.25,"coverage":"complete"}
JSONL

  cat > "$scratch/ledger.jsonl" <<'JSONL'
{"ts":"2026-11-17T10:00:00Z","repo":"sample","dispatch_id":"dispatch-1","identity":"GPT synthetic","auth_route":"api","service_tier":"batch","pricing":{"pricing_status":"exact","equivalent_usd":6,"service_usd":3},"metered_api_usd_est":4,"advisor_cost_usd_est":1,"total_cost_usd_est":7}
JSONL

  python3 scripts/reconcile-costs.py \
    --billing "$scratch/bill.jsonl" --ledger "$scratch/ledger.jsonl" \
    --provider openai --start 2026-11-01T00:00:00Z --end 2026-12-01T00:00:00Z
)
```

The command prints this report as a single line.

```json
{
  "provider": "openai",
  "start": "2026-11-01T00:00:00Z",
  "end": "2026-12-01T00:00:00Z",
  "subscription_fee_usd": 20,
  "overage_usd": 2,
  "billed_api_usd": 4.25,
  "metered_api_usd_est": 4,
  "api_coverage": "complete",
  "api_delta_usd": 0.25
}
```

## Input formats

Both inputs are UTF-8 JSONL with one object per line. Empty files are valid.
Supply all five options and choose `openai` or `anthropic`. Timestamps use
`YYYY-MM-DDTHH:MM:SSZ`, with `start` earlier than `end`.

Each normalised billing line represents a distinct charge. Supply `provider`,
`start`, `end`, a nonblank string `id`, `kind` (`subscription_fee`, `overage`
or `api`), `amount_usd` (a finite, non-negative JSON number), and `coverage`
(`complete` or `partial`). A charge is selected only when its provider and
both period endpoints match exactly. Overlapping periods are ignored and
there is no proration. Only API charges affect API coverage.

Use the dispatch cost log format for the ledger. The reader checks `ts` for
the reap time and selects dispatches from `start` inclusive to `end`
exclusive. For `auth_route: "api"`, an identity containing `Codex` or `GPT`
maps to OpenAI. Otherwise, an identity containing `Claude` maps to Anthropic.
The matches are case-sensitive. An in-period API dispatch with an
unattributable identity is an error for either provider. The reader ignores
`subscription` and `local` rows. Any in-period row with an unknown or missing
route prevents complete API coverage.

A finite, non-negative `metered_api_usd_est` counts towards the subtotal when
`pricing.pricing_status` is `exact` or `partial`. A missing or null estimate,
absent pricing, or an unrecognised status contributes no amount. The recorded
metered amount includes service-tier adjustments and any recorded advisor
cost. The reader uses it as supplied and ignores separate advisor, total,
equivalent and savings fields.

Within the selection, billing `id` must be unique and ledger rows with a
nonblank `dispatch_id` must be unique by `(repo, dispatch_id)`. Rows with a
missing, null or blank dispatch ID are compared as whole parsed objects.
Reordering fields or changing whitespace still counts as a replay. Both
identical and conflicting repeats of a key are errors. Distinct dispatches
can share a stage and role.

## Report and exit status

Exit `0` prints one JSON object. Subtotals with no contributing amounts are
`null`. An explicit zero remains a number. `api_coverage` determines whether
the report gives a signed API delta.

| `api_coverage` | Meaning | `api_delta_usd` |
| --- | --- | --- |
| `missing` | At least one API subtotal is absent. | `null` |
| `partial` | Both API subtotals are present, but an API charge is partial, a selected dispatch lacks an exact estimate, or an in-period route is unknown or missing. | `null` |
| `complete` | Both API subtotals are present, all selected API charges are complete, all selected API dispatches have exact estimates, and all in-period routes are recognised. | Billed API subtotal minus metered API subtotal. |

Input errors exit `2` with empty standard output and a reason on standard
error. The reader checks JSON objects, timestamps and billing structure before
filtering. It checks amounts and duplicate keys for selected rows. It reads
the supplied inputs without modifying them.

Completeness describes the supplied files. Align the provider account, UTC
period and ledger scope before interpreting the delta. Other traffic on the
same account can contribute to the bill without appearing in the dispatch
ledger. A dispatch reaped near a period boundary may fall into a different
period from the provider charge. With incomplete coverage, treat the API
subtotals as the amounts present in the supplied data. Fee and overage
subtotals likewise reflect the supplied charges.
