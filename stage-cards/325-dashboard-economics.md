# Stage card 325: Separate metered API spend from subscription value on the dashboard

## Metadata

- **Authored:** 2026-12-17
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/325-dashboard-economics
- **Source:** Operator cost accounting review, 17 December 2026.
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 321-dispatch-economics
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 handles a bounded accounting change. Opus 5.5 checks the arithmetic and integration independently. Both use subscriptions.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5 on 17 December 2026, review 3 at 6e026a9a. Read only. Defined the visible equivalent, ledger coverage, duplicate and browser aggregation rules.
- **Scope:** scripts/aggregate-dashboard.sh, dashboard/dashboard.js, docs/observability.md

## Surfacing concern

Today’s spend display presents a single dollar figure for mixed billing routes.

## Objective

Separate metered API spend from subscription value on the dashboard. Keep token volume, standard API value and incremental charges distinct.

## Inputs (read these in your own context)

- `docs/cost-log.md`
- `scripts/rates.sh`
- `scripts/lib/cost_estimate.py`
- `scripts/dashboard-economics-contract-smoke.sh`

## Deliverables

Add spend.economics to the repo payload of scripts/aggregate-dashboard.sh for today UTC, including an empty ledger. Sum total_cost_usd_est (fallback cost_usd_est) once per row for equivalent_usd and subscription_equivalent_usd (subscription only). Sum metered_api_usd_est only on api rows for metered_api_usd_est. Sum pricing.cache_savings_usd, pricing.cache_write_usd and pricing.batch_savings_usd as separate gross measures. Include partial_rows counting each incomplete row once (absent or non-exact pricing, missing equivalent or required API estimate, or unresolved route). For local free rows allow zero without pricing. Return known subtotals, null where applicable rows are entirely unpriced, zero for no applicable rows. Keep previous fields intact.

In dashboard/dashboard.js renderSpend, show filtered totals in spend-total with labels API equivalent, Metered API est., Subscription equivalent, Cache reads saved, Cache writes and Batch saved in USD to two decimals. Flag partial totals, including missing economics on old payloads. Use unknown for absent values, preserve token and budget text and label the legacy cost column as an equivalent estimate. Keep quota readings separate and document scope and partials in docs/observability.md.

## Constraints

Only the Scope paths may change. Use existing dependencies, offline fixtures and relative paths. Do not rewrite historical rows, change admission, spend caps, model selections or provider access. Amounts in USD are estimates unless backed by billing records. Preserve unknown values and label partial coverage.

Use UTC reap time ts. For economics only collapse identical nonblank dispatch IDs after day selection and exclude conflicting groups as partial. Keep anonymous rows separate. Cache and batch measures apply to all nonlocal rows. Missing or empty file means no applicable rows. A state error yields unavailable amounts and a partial marker. Across visible repos sum available amounts and mark partial if any incomplete, display unknown when none known. Replace the old unlabelled dollar total with the advisor-inclusive equivalent and label the legacy column as primary equivalent excluding advisor. Use spend-total.textContent for the whole summary, including lowercase partial when incomplete. Preserve the existing renderSpend function layout and globals used in the frozen probe. The verifier checks Scope through the diff.

## Checks

- red: bash scripts/dashboard-economics-contract-smoke.sh
- green: bash scripts/adjudicated-spend-smoke.sh

## Acceptance criteria

1. Both seats run every Check. Require exit zero on the candidate and verify the literal results against Deliverables.
2. The independent verifier runs git diff against the recorded dispatch base for all paths listed in Scope. Trace each Deliverables rule through the changed code and cite evidence for arithmetic, missing data, compatibility and scope. Reject unproved rules, fabricated totals, double counting or changes outside claims.

## Contract test

- **Test file:** `scripts/dashboard-economics-contract-smoke.sh`
- **Assertions digest:** `sha256:fc1a70602a784c5f99d070e01dceb7034210c093057256743118778b862d6d3d`
- **Oracle proof:** At `5943d643` the focused check exits non-zero because the disposable repo payload lacks spend.economics. The isolated JavaScript probe expects the existing two-space function layout and self-contained renderSpend with its existing globals. Keep that seam.
- **Residual risk:** Fixtures cover representative values. The independent diff review covers additional combinations, documentation and unchanged behaviour.
- **Preparation receipt:** Harness card. Shared rehearsal on the build clone, claims reviewed. Parent records cold read, both seat replays and usage separately before queueing.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Record each command, exit, evidence and revision. Check frozen digest and full diff. Missing evidence fails. Record unrelated findings separately.

## Family-specific notes

Both seats use disposable data. No network or live account calls.
