# Stage card 322: Price returned retro-grade batch usage

## Metadata

- **Authored:** 2026-12-17
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/322-batch-economics
- **Source:** Operator request, 17 December 2026.
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Dispatch:** serial
- **Depends on:** 319-usage-pricing
- **Pairing rationale:** Sol 6.2 implements the Python change. Opus 5.5 independently checks usage accounting and report evidence. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5 on 17 December 2026, review 2 at 6e026a9a. Read only. Clarified result validation, model fallback, order and schema documentation.

## Surfacing concern

The report counts only fresh input and output. The first unsuccessful request aborts collection, hiding usage from other results. A failed grade can itself have billable message usage.

## Objective

Show what returned usage would cost at standard and batch rates, including separate cache and batch savings. Distinguish an unknown charge from zero and an unsuccessful request from a verifier FAIL.

## Inputs (read these in your own context)

- `scripts/retro-grade-batch.py`, `memory/retro-grade-template.md`, `schemas/retro-grade-report.json` and `docs/retro-grade.md`.
- Stage 319's `scripts/lib/cost_estimate.py` supplies price_usage. Stage 321-dispatch-economics uses the same USD vocabulary. No dispatch ledger dependency.

## Deliverables

1. In `scripts/retro-grade-batch.py` retain each result by custom_id, extract usage independently of verdict parsing, price and aggregate it, and write the advisory report.
2. In `memory/retro-grade-template.md` add the pricing section below. Keep the closed frontmatter shape.
3. In `docs/retro-grade.md` explain result states, token accounting, estimates, incomplete coverage, savings and exit behaviour. Restrict the silence rule to graded disagreements.
4. In `schemas/retro-grade-report.json` update only the description of the body to distinguish drift from usage reporting.

## Constraints

For a returned message use its model (requested model if absent). Pass SDK input plus cache_creation_input_tokens as input_tokens, cache_read_input_tokens as cached_input_tokens and output_tokens unchanged to price_usage. Pass cache_creation_input_tokens too, and cache_creation.ephemeral_5m_input_tokens and ephemeral_1h_input_tokens as cache_write_short_tokens and cache_write_long_tokens. Absent optional counters mean zero. Use service_tier="batch". Do not apply another discount or copy rates. Missing usage or missing required input/output is unknown. Preserve partial and unknown pricing, including invalid counts. Retain the legacy fresh input and output token log and sum for valid counters, independent of price or verdict.

Use a Markdown section headed `## Batch estimates (USD)` with one pipe table, plain trimmed cells, leading and trailing pipes and this header order.

```text
| stage | result | model | pricing_status | equivalent_usd | service_usd | cache_savings_usd | batch_savings_usd |
```

Use the stage id and PASS or FAIL for a valid grade, the provider type for errored, canceled or expired requests and invalid for malformed envelope JSON or invalid overall. Use unknown for an unavailable model on a non-message result. Use decimal USD within 0.000001 of the shared values and literal null for unavailable amounts. End with a row labelled subtotal, dashes for result and model. Sum each known column before rounding, including partial rows. Status is exact if all rows are exact, unknown with null amounts if none priced, otherwise partial. Label figures as estimates in the heading and explain incomplete subtotals in the body.

Keep stage_count as requested count. Show the actual graded count on the Stages graded line. Only valid disagreements enter drift. Write the report then exit 1 for unsuccessful or invalid results, 0 for valid grades even with unknown prices. Keep missing and unexpected ids fatal before writing. Preserve dry-run, submission, polling, timeout and advisory boundaries. No live calls during development or verification.

A returned message without a model uses the requested model. A result without a message has model unknown. Do not guess aliases for dated IDs. Empty or non-text success is invalid. Reject duplicate result IDs before writing as for unexpected IDs. Use request order for display. The verifier reviews all four deliverables including the description-only schema change and both obsolete reporting rules.

## Checks

- red: bash scripts/batch-economics-contract-smoke.sh

## Acceptance criteria

1. Both seats run the Check. Validate the exact returned-model object with reads and both write lifetimes, unknown-model dictionary, combined exact and unknown subtotal, and all-failed null subtotal. Preserve the frontmatter counts, batch token log, PASS to FAIL disagreement and advisory state. Dry run emits its request without loading the SDK. A missing id refuses the report.
2. Both seats run the same Check for the reversed seven-result batch. Retain three valid grades with one disagreement, one malformed but partially priced response, and three provider failures. Missing usage and unlisted models remain unknown. Require all seven rows, the partial subtotal across both priced responses including both savings columns, and exit 1 after writing.
3. The verifier runs `nl -ba scripts/retro-grade-batch.py` and `git diff <dispatch-base-sha> -- scripts/retro-grade-batch.py memory/retro-grade-template.md docs/retro-grade.md schemas/retro-grade-report.json` using the recorded SHA. Cite the production call and argument mapping to 319, requested-model fallback, invalid counts and missing required counters staying unknown, bad overall retaining usage, unexpected-id rejection, unchanged submission and timeout paths, template substitution, closed frontmatter and documentation of deliverable 3. Reject duplicate pricing logic, invoice claims or writes to dispatch accounting.

## Contract test

- **Test file:** `scripts/batch-economics-contract-smoke.sh`
- **Assertions digest:** `sha256:fb503bc40928af941c2a82906578346a883f32906695e71495582bc4c46e64bf`
- **Oracle proof:** At `5943d643628e9a96e68cefc9f37351668d8281fb` in the author lane the Check exited 1 with “returned usage reached the drift report without batch estimates”. The real main wrote one PASS to FAIL disagreement and 1200 tokens before the missing heading assertion. The smoke imports stage 319 pricing only after that assertion. Its arrival alone cannot change this red.
- **Reachability:** Separate in-memory probes of the same run fixture on the base produced 7 tokens for the unlisted model, 1207 for the reversed pair and 0 for absent usage. Each provider failure exited 1 naming its type without a report. Both reversed failure batches stopped at canceled. Broken text gave a JSON error. Dry payload and missing-id controls passed. Valid FAIL is a grade, distinct from the failed requests. The totals compare with 319 on literal normalised inputs, leaving rate correctness to 319.
- **Preparation receipt:** Harness class. Author lane started 2026-12-17 08:15 UTC. Checked consumers, schema and offline controls. The existing cwd smoke requires local state and writes a shared payload. Use this isolated dry run here. Parent owns full baseline, replay, regression review, separate preparation usage and independent cold read before admission.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run the Check from the checkout root and require exit 0 on the candidate. Record revision, command, status and observations. The verifier checks the digest and runs `git diff --name-only <dispatch-base-sha>` with the recorded SHA. Only the four numbered deliverables may change. Missing evidence, skips, frozen edits or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use Python 3 with the offline SDK stand-in in the Check. It redirects the payload and report to a disposable directory. Neither seat needs provider credentials, a socket or subscriber state.
