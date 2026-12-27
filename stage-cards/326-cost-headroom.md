# Stage card 326: Report monetary headroom and cost per landed card

## Metadata

- **Authored:** 2026-12-17
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/326-cost-headroom
- **Source:** Operator cost accounting review, 17 December 2026.
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 321-dispatch-economics, 323-session-write-pricing
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 handles a bounded accounting change. Opus 5.5 checks the arithmetic and integration independently. Both use subscriptions.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5 on 17 December 2026, review 3 at 6e026a9a. Read only. Settled partial attribution, duplicate scope, observation and input error rules.
- **Scope:** scripts/cost-headroom.py, docs/cost-log.md

## Surfacing concern

Token ceilings alone cannot distinguish cached volume from metered exposure.

## Objective

Report monetary headroom and cost per landed card. Keep token volume, standard API value and incremental charges distinct.

## Inputs (read these in your own context)

- `docs/cost-log.md`
- `scripts/rates.sh`
- `scripts/lib/cost_estimate.py`
- `scripts/cost-headroom-contract-smoke.sh`

## Deliverables

Add offline python3 scripts/cost-headroom.py REPO --day YYYY-MM-DD --api-cap USD [--prep RECEIPT] returning one JSON object. Read state/cost-log.jsonl and state/state.yaml without mutation. This is a shadow limit only. Do not gate live starts. Select UTC dispatch day, deduplicate identical nonempty dispatch_id, refuse conflicting IDs, malformed records, invalid dates and negative or nonfinite caps with nonzero exit. Keep anonymous rows distinct. Sum all attempts including failures and advisors once via total_cost_usd_est falling back to cost_usd_est. Count distinct touched completed stage IDs by current state. Report all selected dispatch equivalent plus optional caller-scoped prep receipt totals.cost_usd_est divided by that count, null on zero count or incomplete equivalent. Document this as daily workload per touched landing, not lifetime attribution. Break out dispatch equivalent by model, role and stage (unknown bucket for missing keys), and failed dispatch equivalent for result fail. Report raw total_tokens separately.

Only API rows consume the supplied cap using metered_api_usd_est. Emit signed headroom and status within, reached (including equality) or unknown. Missing/partial API pricing, unknown route or missing API estimate makes cap status and headroom unknown (status string unknown and headroom null). Never subtract subscriptions, local work or prep from cap. Keep known monetary subtotals, count incomplete rows once including missing equivalent, pricing or route. Expose shared subscription observation counts separately (observed vs unavailable, no attribution of quota percentages). Document keys, current-state limitation, caller responsibility for non-overlap and UTC receipt scope in docs/cost-log.md.

## Constraints

Only the Scope paths may change. Use existing dependencies, offline fixtures and relative paths. Do not rewrite historical rows, change admission, spend caps, model selections or provider access. Amounts in USD are estimates unless backed by billing records. Preserve unknown values and label partial coverage.

Use UTC reap time ts and check duplicate IDs after day selection. This operational report collapses identical IDs, whereas an invoice audit rejects repeats. Fail on missing files, non-object rows, invalid timestamps, malformed JSON including torn lines or invalid non-null amounts. Local zero rows need no pricing. Any partial or unknown equivalent, including partial numeric pricing, or a supplied prep receipt with null cost or explicitly false pricing_complete makes per_landed_usd null. Only result fail contributes to failed_usd. Only subscription rows contribute to observed and unavailable. Missing observation or any status other than observed counts as unavailable. The verifier checks Scope through the diff. The existing attempt ledger Check is a compatibility control.

## Checks

- red: bash scripts/cost-headroom-contract-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check. Require exit zero on the candidate and verify the literal results against Deliverables.
2. The independent verifier runs git diff against the recorded dispatch base for all paths listed in Scope. Trace each Deliverables rule through the changed code and cite evidence for arithmetic, missing data, compatibility and scope. Reject unproved rules, fabricated totals, double counting or changes outside claims.

## Contract test

- **Test file:** `scripts/cost-headroom-contract-smoke.sh`
- **Assertions digest:** `sha256:d57180b8e67918988e0b009fd82dbd030931bfc70479c20370c1af57bf71268f`
- **Oracle proof:** At `5943d643` the focused check exits non-zero because the report script is missing. Frozen JSON names are the required output keys.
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

## Recovery log

- Fixer round 2, dispatched 2026-12-17T09:47:47Z on base 528204d3eef9c34cbe6a9a138c308d6f52583498. Fixed from e637679623525b08a7530b406e72eae597b292f7 (wip/326-cost-headroom-attempt-1) in 018a23ccb45ebd9bad0ad3cab9c8c0f79b3c8c69. The report used a numeric equivalent as proof of complete pricing when the pricing object was missing or null. Equivalent completeness now requires exact pricing or a recorded local zero. The only production entry point is the report CLI; the sweep exercises its route, fallback and optional receipt paths.. Evidence in state/uat/326-cost-headroom/fix/2/evidence.md.
