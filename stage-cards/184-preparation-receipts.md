# Stage card 184: Measure preparation and attendance from session receipts

## Metadata

- **Authored:** 2026-11-25
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/184-preparation-receipts
- **Proposal:** P-20261125-90cd
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Sol handles the two receipt formats. Sonnet independently checks the accounting and unknown cases.
- **Open decisions:** none
- **Cold read:** Claude Sonnet reviewed the four cards and frozen fixtures together. Its material findings are incorporated in the criteria. Review used 48,965 cache-inclusive tokens.

## Surfacing concern

On 25 November the dispatch ledger covered 44.50M tokens. The separate audit, authors and reviews used 82.84M. Capturing the same work twice or missing a running chat would distort the comparison.

## Objective

Give the operator an incremental, read-only receipt for a named run or card while preparation is still in progress.

## Inputs

- `bin/autometta`
- `scripts/budget.sh`
- `scripts/rates.sh`
- `scripts/lib/transcript-tokens.py`
- `docs/cost-log.md`
- `skills/autometta-card-review/SKILL.md`
- `skills/yolo/SKILL.md`

## Deliverables

1. Expose `autometta prep-usage --since ISO [--until ISO] --source ROLE FAMILY FILE ...`. Roles are preparation, cold-read and attendance. Use the current time when the end is omitted. Print JSON to stdout. Accept explicit transcript files and UTC instants. Multiple sources may contribute to one role.
2. Report elapsed seconds and the fresh input, cached input, output, total and estimated USD for each role and combined. Use the repository rate functions and the dispatch ledger's units. Explain how to take snapshots at authoring, admission, landing and hand-back and compare them with dispatch spend. Put the recipe in the card-review and attendance skills. Make any missing price visible.
3. Scope reads to the named files. Deduplicate Claude request IDs across repeated and forked transcripts. Attribute a shared request once in source order. For Codex use cumulative differences against the last sample before the interval and count a repeated sample once. Fold Claude input and cache creation into fresh input as the cost log does. Codex fresh input is input less cache reads. Use the existing cost estimator. Count a session that begins inside the interval from zero. Surface an unavailable starting balance for a resumed session. Elapsed wall time is the interval length. A valid cumulative baseline and an unchanged sample in the interval measures zero. A file with no usable usage sample or no provable baseline is unknown. A valid Claude stream with only prior observations and no new requests during a closed interval contributes zero. Keep partial or unknown usage visible.

## Acceptance criteria

1. Both seats run the frozen receipt fixture. The simultaneous Claude and Codex sources produce 20 fresh, 140 cache-read and 7 output tokens over 120 seconds. Repeating a source produces the same total.
2. The verifier independently exercises overlap across two Claude files, a growing Codex file, a missing source, measured zero and an interval with no usable reading. Ambiguous or missing usage yields an incomplete receipt with unknown aggregate, a diagnostic and nonzero exit. A known subtotal may remain visible.
3. Compare the monetary estimate with the model-rate function for a known fixture. Verify the help and skill examples use the shipped CLI. Confirm the command neither modifies the input files nor charges the dispatch ledger or budget. Snapshot readers may observe a partially appended final line.

Both seats run `bash scripts/preparation-receipt-contract-smoke.sh` from the candidate checkout. The verifier records commands and observations for every criterion. Use disposable fixtures. The initial frozen positive path is intentionally left to the worker and independent verifier.

## Constraints

Keep the frozen block intact. Preserve historical cards, role boundaries, subscription routes and existing caps. Paths in committed material are repo-relative.

## Contract test

- **Test file:** `scripts/preparation-receipt-contract-smoke.sh`
- **Assertions digest:** `sha256:20265598dc37d52c4c57d0ded2203036b054dd3a54398f951ac00d5041563e02`
- **Oracle proof:** The CLI on 32df27e prints usage and exits 1 for prep-usage. Literal cross-family arithmetic was checked independently. No full reference implementation.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 2.5M cache-inclusive tokens for one worker and verifier. Four first attempts total 12M, with 12M pooled for diagnosed retries. Recent harness pairs typically used around 2.5M. Track preparation and attendance separately.

## Dispatch envelope

Worker writes `state/envelopes/184-preparation-receipts.json`. Verifier writes `state/verifiers/184-preparation-receipts.json`.
