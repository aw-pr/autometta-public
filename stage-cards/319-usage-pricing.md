# Stage card 319: Price cache writes and service tiers separately

## Metadata

- **Authored:** 2026-12-17
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/319-usage-pricing
- **Source:** Operator cost accounting review, 17 December 2026.
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 handles a bounded accounting change. Opus 5.5 checks the arithmetic and integration independently. Both use subscriptions.
- **Open decisions:** none
- **Cold read:** Pending independent parent review before admission.
- **Path claims:** scripts/lib/cost_estimate.py, scripts/rates.sh, docs/cost-log.md

## Surfacing concern

A million Opus 5.5 one-hour writes currently count as $4 instead of $8.

## Objective

Price cache writes and service tiers separately. Keep token volume, standard API value and incremental charges distinct.

## Inputs (read these in your own context)

- `docs/cost-log.md`
- `scripts/rates.sh`
- `scripts/lib/cost_estimate.py`
- `scripts/usage-pricing-contract-smoke.sh`

## Deliverables

319 adds scripts/lib/cost_estimate.py price_usage(model, *, input_tokens, cached_input_tokens, output_tokens, cache_creation_input_tokens=0, cache_write_short_tokens=0, cache_write_long_tokens=0, service_tier="standard") with input_tokens INCLUDING writes excluding reads. Returns dict {fresh_usd,cache_read_usd,cache_write_usd,output_usd,equivalent_usd,service_usd,cache_savings_usd,batch_savings_usd,pricing_status} standard equivalent, service discount batch 50%, status exact/partial/unknown, unmatched writes base input partial, unknown model or invalid counts null amounts.

Keep estimate_usd and legacy shell interfaces intact. Expose rates via scripts/rates.sh with no duplicate source in Python. Use standard model triples already there. Add explicit short and long write rates per million for Opus 5.5 (5,8), Sonnet 5.5 (2.5,4), Fable 5.2 (10,16), GPT-6.2 Sol (2.5,5) and GPT-6.3 Astra (10,20). Other known models without explicit write rates treat writes as unmatched. Read savings are gross avoided fresh input on hits. Batch savings are equivalent minus service. Components always at standard prices. Do not round intermediate amounts. Price only explicit standard and batch, integer counts >=0 excluding bool, writes within input, duration counts within writes. Unknown status means all amounts null. No shell interpolation of model IDs. Document scope, units, snapshot date and pricing sources https://developers.openai.com/api/docs/pricing and https://platform.claude.com/docs/en/about-claude/pricing in docs/cost-log.md.

## Constraints

Only the claimed paths may change. Use existing dependencies, offline fixtures and relative paths. Do not rewrite historical rows, change admission, spend caps, model selections or provider access. Amounts in USD are estimates unless backed by billing records. Preserve unknown values and label partial coverage.

## Checks

- red: bash scripts/usage-pricing-contract-smoke.sh
- green: bash scripts/cost-log-smoke.sh

## Acceptance criteria

1. Both seats run every Check. Require exit zero on the candidate and verify the literal results against Deliverables.
2. The independent verifier runs git diff against the recorded dispatch base for every claimed path. Trace each Deliverables rule through the changed code and cite evidence for arithmetic, missing data, compatibility and scope. Reject unproved rules, fabricated totals, double counting or changes outside claims.

## Contract test

- **Test file:** `scripts/usage-pricing-contract-smoke.sh`
- **Assertions digest:** `sha256:a128e90936641f8f8cf5fe3b353fd554ee3edf3622f0e98f6e17b90e258c00f5`
- **Oracle proof:** At `5943d643` the focused check exits non-zero because the shared module lacks price_usage.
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

