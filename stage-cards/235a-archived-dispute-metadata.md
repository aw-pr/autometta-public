# Stage card 235a: Preserve validation records and notes on archived fixer disputes

## Metadata

- **Authored:** 2026-12-04
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/235a-archived-dispute-metadata
- **Proposal:** P-20261202-9f51
- **Depends on:** 235-fixer-dispute-evidence
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** medium
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** A bounded compatibility change with a portable whole-receipt fixture. Codex implements it and Claude independently verifies the collector through the CLI, both on their existing subscriptions.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, read-only, 4 December 2026.


## Surfacing concern

Full-receipt replay during stage 235 found a second cause in the same stage 184 incident. The original round 3 dispute contained one disputed criterion, one repaired criterion, four validation records and two notes. Stage 235 admits the first two arrays together. It still reports missing when the last two fields are also present. Removing only those two fields from a disposable copy produced a valid dispute. A temporary schema accepting typed bounded metadata on disputes returned the entire archived original unchanged. Preserve both the input and its held disposition.

## Objective

Read a stage 184-shaped dispute losslessly while retaining existing limits, dispatch binding, and the existing refusal of extra fields on fixed and blocked results.

## Inputs

- `schemas/fix-envelope.json`, `scripts/lib/reassessment.py`, `scripts/phat-controller.sh`.
- `scripts/archived-dispute-metadata-contract-smoke.sh`, `scripts/fixer-dispute-evidence-contract-smoke.sh`, `scripts/fix-collect-contract-smoke.sh`.
- `docs/dispatch-contract.md` and `stage-cards/235-fixer-dispute-evidence.md`.

## Deliverables

1. `schemas/fix-envelope.json`: for dispute receipts only, permit optional notes (1 to 20 existing bounded text values) and optional validation (1 to 20 existing command/observed records). Both, either or neither can be present. Reuse the existing field definitions. Accept no other new field.
2. `docs/dispatch-contract.md`: document these optional historical evidence fields, their types and bounds and the held disposition. The frozen oracle `scripts/archived-dispute-metadata-contract-smoke.sh` is supplied by the orchestrator and stays unchanged.

## Constraints

Worker edits only the schema and dispatch-contract document. No new acceptance route, status, metadata on fixed or blocked outcomes, receipt rewrite, changes to historical tests, live configuration, dispatch limits or subscriber files. All data in committed fixtures is synthetic. British English prose, no em dashes.

## Checks

- red: bash scripts/archived-dispute-metadata-contract-smoke.sh
- green: bash scripts/fixer-dispute-evidence-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh e-dispute

## Acceptance criteria

1. The orchestrator commits this card and its frozen oracle on the dispatch base before admission. Both seats run the three Checks. Require exit 0 on the candidate and unchanged frozen digest. The new oracle exercises the production reader on the complete historical shape, missing optional fields, malformed and oversized metadata, freshness and identity binding, and valid and invalid fixed/blocked controls.
2. Independent verifier uses git diff from the dispatch base to verify the changed paths are exactly Deliverables 1 and 2. Read the schema and docs: the new fields are optional, fully validated, retained as evidence, and legal only on disputes. The collector still holds the candidate on a dispute. These are the complete supplemental cases. Record other observations as follow-ups. After landing the orchestrator will compare the production reader's output to the original archived receipt read-only; the portable gate uses no private machine path.

## Contract test

- **Test file:** `scripts/archived-dispute-metadata-contract-smoke.sh`
- **Assertions digest:** `sha256:d4bdc2e3dd933cc644b6f626986d956fec57c1755bf1dca2d24525814fcfa488`
- **Oracle proof:** Against the stage 235 schema the reader exits successfully but returns missing, and the new oracle exits 1, “archived dispute or its evidence lost; status missing”. A narrow disposable schema reference passes the fixture and returns the real archived receipt exactly.

**Cold-read disposition.** The stage preparation commit supplies the oracle, so the worker diff starts with both files already present. The oracle also accepts 20 notes and 20 validation commands at the 4000-character boundary, accepts metadata without repaired criteria, and rejects an oversized validation observation.

## Out of scope

Publishing, integration into the live checkout, changes to the stage 184 archive or subscriber oracle, and any broader change to malformed envelope policy.

## Budget

- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 1M cache-inclusive tokens for one worker and verifier attempt combined. Small schema compatibility change and dispatch-contract update, with local fixture runs. Preparation checkpoint 100k tokens.

## Dispatch envelope

Report the three Check results, scope and digest. The independent verifier owns PASS.

## Family-specific notes

Both seats use the offline commands and the batch worktree. The host's Python jsonschema package or its CLI is sufficient.
