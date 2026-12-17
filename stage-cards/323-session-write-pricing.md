# Stage card 323: Price cache writes in session receipts

## Metadata

- **Authored:** 2026-12-17
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/323-session-write-pricing
- **Source:** Operator request, 17 December 2026.
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 319-usage-pricing
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements the Python receipt change. Opus 5.5 independently verifies attribution and USD estimates. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5 on 17 December 2026, review 2 at 6e026a9a. Read only. Aligned the receipt comparison to six decimals and clarified incomplete prices.

## Surfacing concern

Claude write tokens already count towards primary input. Adding them again inflates usage, while dropping their durations charges every write at base input. Stage 184 requires a numeric estimate even on a legacy transcript without duration detail.

## Objective

Make `autometta prep-usage` price attributed usage through stage 319, including Claude cache creation, while keeping primary token totals and unknowns intact.

## Inputs (read these in your own context)

- `scripts/lib/prep-usage.py` for observation selection, attribution and aggregation.
- `scripts/lib/cost_estimate.py` for the shared price_usage interface after 319.
- `docs/cost-log.md` for session snapshot and subtotal semantics.
- `scripts/session-write-pricing-contract-smoke.sh`, `scripts/preparation-receipt-contract-smoke.sh` and `scripts/quota-follow-ups-contract-smoke.sh` for the CLI and rates_for contracts.

## Deliverables

1. Change `scripts/lib/prep-usage.py`. Carry Claude usage.cache_creation_input_tokens and the usage.cache_creation split (ephemeral_5m_input_tokens short, ephemeral_1h_input_tokens long) with the selected request through deduplication. Pass each attributed nonzero observation to price_usage with its model, input_tokens including creation once and excluding reads, cached_input_tokens for reads, output_tokens and the three write counts (cache_creation_input_tokens, cache_write_short_tokens, cache_write_long_tokens). Absent duration buckets contribute zero matched writes. Preserve Codex cumulative deltas with zero writes.
2. Sum standard equivalent_usd into cost_usd_est by role and combined, rounding reports to six decimal places. Expose pricing_status on each role and totals. Exact means fully priced, partial means a numeric estimate with unmatched writes at base input, unknown means unavailable usage or price. Unknown dominates partial, partial dominates exact. Measured zero is exact. Keep pricing_complete true only for exact pricing with complete usage, including at the receipt root.

## Constraints

Count only input, cached input and output in total_tokens. Keep first-source attribution and interval handling. A missing price leaves measured counts and successful usage exit intact. Incomplete usage still exits 1 with null primary totals on affected rows. In both unknown cases retain diagnostics, null cost and known_subtotal with observed counts and only available costs. Keep invalid usage handling and respect null prices from the shared API. Preserve the importable rates_for function for stage 214.

All amounts are USD list-price estimates. No service discount, advisor addition, billing-route inference, invoice claim or ledger write. Update the session receipt section in `docs/cost-log.md` for partial and unknown values. Leave dispatch, shared pricing, CLI routing, transcripts and frozen tests untouched.

A malformed duration split or one exceeding the aggregate makes price unknown with a diagnostic. Retain otherwise valid token measurements. A partial price retains known_subtotal and a numeric cost. Verifier checks the session documentation against all three pricing statuses.

## Checks

- red: bash scripts/session-write-pricing-contract-smoke.sh
- green: bash scripts/preparation-receipt-contract-smoke.sh
- green: bash scripts/quota-follow-ups-contract-smoke.sh fable-5-2-priced

## Acceptance criteria

1. Both seats run Check 1. The Opus request with 2M short and 1M long writes matches stage 319's standard equivalent for the literal normalised counts. Adding Sol gives USD 12.10 more and 9M primary tokens. A fork repeating the request contributes only the new 4M tokens and USD 28.20 partial estimate, leaving the first role exact and the 10M total partial.
2. Both seats run Check 1. An unlisted model leaves 9M observed tokens and null cost with exit 0. A missing source leaves null usage and cost with exit 1. Both preserve the priced Opus subtotal on the affected role and totals, with diagnostics at receipt level.
3. Both seats run Checks 2 and 3. Preserve stage 184's mixed interval, legacy writes, repeated source and missing file behaviour and stage 214's Fable rate lookup.
4. The verifier runs `git diff <dispatch-base-sha> -- scripts/lib/prep-usage.py docs/cost-log.md` with the recorded SHA. Cite the request and delta paths to the shared API, unchanged zero and invalid usage handling, null propagation, rounding and the three primary token fields. Reject duplicate pricing arithmetic, new billing assumptions or side effects.

## Contract test

- **Test file:** `scripts/session-write-pricing-contract-smoke.sh`
- **Assertions digest:** `sha256:265dbcda9383fcdf2e4830124c5af7d8150e9fed037ff6e78fa9e64f09b9fc1b`
- **Oracle proof:** On 5943d643628e9a96e68cefc9f37351668d8281fb, author checkout, Check 1 exited 1 with “mixed write premium absent, got USD 48.3 for 9000000 tokens”. Before the failure the four CLI runs returned 0, 0, 0 and 1 with 9M, 10M, 9M and null total respectively. The unlisted price was null. The premium assertion precedes importing price_usage. Stage 319 alone cannot supply durations discarded by the receipt reader. Checks 2 and 3 exited 0, one PASS each.
- **Residual risk:** Candidate parity uses the real 319 API for the mixed duration price. The independent premium bound rejects the old flat estimate. No reference implementation. Require the full candidate checks and diff review.
- **Preparation receipt:** Harness class. Author checked consumers and rehearsed focused regressions with TMPDIR set to the checkout and PYTHONDONTWRITEBYTECODE=1. Parent owns shared baseline and exclusions, independent cold read, separate usage receipt and exact-head admission replay including after 319.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, status and observations. The independent verifier checks the digest and full diff against the recorded dispatch base. Only the two deliverable files may change. Missing evidence, skips or frozen edits fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use disposable transcripts and controller directories. Neither seat needs network, GUI or provider access.
