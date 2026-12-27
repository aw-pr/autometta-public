# Stage card 321: Record API value and metered spend on each dispatch

## Metadata

- **Authored:** 2026-12-17
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/321-dispatch-economics
- **Source:** Operator cost accounting review, 17 December 2026.
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 319-usage-pricing, 320-cache-write-durations
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 handles a bounded accounting change. Opus 5.5 checks the arithmetic and integration independently. Both use subscriptions.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5 on 17 December 2026, review 1 at 6e026a9a. Read only. Clarified legacy rows, rounding, missing counts, local cost and unresolved routes.
- **Scope:** scripts/cost-log.sh, docs/cost-log.md

## Surfacing concern

The dispatch ledger folds cache writes into base input and gives a subscription row the same dollar field as a paid API call.

## Objective

Record API value and metered spend on each dispatch. Keep token volume, standard API value and incremental charges distinct.

## Inputs (read these in your own context)

- `docs/cost-log.md`
- `scripts/rates.sh`
- `scripts/lib/cost_estimate.py`
- `scripts/dispatch-economics-contract-smoke.sh`

## Deliverables

Use 320's six-count opt-in for transcript data. Store cache_write_short_tokens, cache_write_long_tokens and the existing write total, zero duration counts when unknown. Use 319 price_usage for primary pricing in a nested pricing object, service_tier standard at top level for normal dispatches (never infer batch from names). Preserve legacy token fields, total-only and unknown usage, subscription observations, idempotent receipts and immutable historic rows. Set cost_usd_est to standard equivalent and total_cost_usd_est to this plus the advisor once. Preserve legacy tier fallback estimates for unmapped rates but flag unknown pricing. Preserve free local accounting. Add metered_api_usd_est only as a number on resolved API rows with known or partial service estimates, including advisor once. Otherwise emit null. Keep auth_route as resolved, mark resolution error explicitly as unknown rather than claiming a subscription. No inference of actual provider billing. Document in docs/cost-log.md including runtime re-resolution limitation.

## Constraints

Only the Scope paths may change. Use existing dependencies, offline fixtures and relative paths. Do not rewrite historical rows, change admission, spend caps, model selections or provider access. Amounts in USD are estimates unless backed by billing records. Preserve unknown values and label partial coverage.

Read scripts/cost-log.sh and scripts/budget.sh. The verifier enforces Scope in the full diff. Round final ledger amounts to six decimal places. On recorded local T5 usage keep legacy zero cost, unknown nested pricing and null metered cost. On route resolution error use auth_route unknown and null subscription_usage. For recorded counts without a duration split use zero matched counts. Total-only or unknown usage keeps null breakdown including durations and unknown nested pricing. Invalid write counts cannot produce a known estimate. Document the nested pricing object as the distinction from older rows which lack the write premium and may mix in sums. Update stale comments on fallback behaviour.

## Checks

- red: bash scripts/dispatch-economics-contract-smoke.sh
- green: bash scripts/cost-log-smoke.sh

## Acceptance criteria

1. Both seats run every Check. Require exit zero on the candidate and verify the literal results against Deliverables.
2. The independent verifier runs git diff against the recorded dispatch base for all paths listed in Scope. Trace each Deliverables rule through the changed code and cite evidence for arithmetic, missing data, compatibility and scope. Reject unproved rules, fabricated totals, double counting or changes outside claims.

## Contract test

- **Test file:** `scripts/dispatch-economics-contract-smoke.sh`
- **Assertions digest:** `sha256:3e15c8c4cba563d72d23b072ffec11b07241007b73e140519de5857f5bbc8522`
- **Oracle proof:** At `5943d643` the focused check exits non-zero because the dispatch has no service_tier or distinct metered estimate.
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
