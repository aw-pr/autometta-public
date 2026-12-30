# Stage card 482: The oracle skill marks unproven lines pending and says when to rerun

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/482-oracle-pending-lines-and-reruns
- **Source:** Weekly review, 27 December 2026.
- **Proposal:** P-20261124-31a4
- **Also closes:** P-20261214-daab
- **Capabilities:** orchestration
- **Path claims:** skills/autometta-oracle/SKILL.md, scripts/oracle-pending-lines-and-reruns-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Bounded wording against a frozen test, read for meaning by the other family. A cheaper coding tier would do the edit; the operator asked for the stronger models while quota is plentiful (P-20261222-7aa8) and approved this pairing, which answers the frontier-tier note.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at cd28daea; no change needed

## Surfacing concern

Card 370 folded the card-review half of two proposals into `skills/autometta-card-review/SKILL.md` and left the oracle half. A preparation session cut off mid-proof had already written baseline counts and proof lines as if done (P-20261124-31a4). A stage ran five full corpus checks before verification where a targeted sample would have served between edits (P-20261214-daab). `skills/autometta-oracle/SKILL.md` says neither thing at this base.

## Objective

The oracle procedure tells its author when a proof line may be written, and what to rerun while iterating.

## Inputs (read these in your own context)

- `skills/autometta-oracle/SKILL.md`, Procedure steps 5 to 7
- `skills/autometta-card-review/SKILL.md`, section 1, item 3: the matching rules card 370 added, read only
- `scripts/oracle-pending-lines-and-reruns-contract-smoke.sh`: the frozen test. Read it, do not edit it.

## Deliverables

All in `skills/autometta-oracle/SKILL.md`.

1. P-20261124-31a4, step 7: `Oracle proof`, baseline counts, `Cold read` and preparation lines are written only once the evidence exists, and read `pending` until then.
2. P-20261214-daab, step 6: where running the oracle is expensive, take from the card the small iteration sample, the final matrix by runtime and seat, and the changes that invalidate a result.
3. P-20261214-daab, step 6: run targeted cases while editing, and reuse a result only for the same seat and revision when nothing has invalidated it.
4. P-20261214-daab, step 6: reuse never drops a frozen gate and never replaces the fresh independent verification of the final candidate.

## Constraints

- Change only the skill. Add at most 14 lines and no heading; renumber nothing.
- The new rules do not relax the base-red proof, the positive control, the mutant or the regression rehearsal requirements.
- Say nothing that contradicts the card-review skill's matching rules. No proposal ids or card numbers in the added prose.
- Prose in British English, with no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/oracle-pending-lines-and-reruns-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/oracle-browser-evidence-and-refreeze-contract-smoke.sh
- green: bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh
- green: bash scripts/oracle-fixture-controls-contract-smoke.sh
- green: bash scripts/oracle-race-values-and-neighbour-checks-contract-smoke.sh
- green: bash scripts/regression-rehearsal-contract-smoke.sh

## Acceptance criteria

The verifier judges each; both seats run the named commands and every Check, and observe exit 0 on the candidate.

1. P-20261124-31a4. `bash scripts/oracle-pending-lines-and-reruns-contract-smoke.sh pending_until_evidence`. Read it against deliverable 1.
2. P-20261214-daab. Cases `sample_and_matrix_from_the_card`, `targeted_while_editing` and `gates_kept`. Read each against deliverables 2 to 4 and reject any wording that lets a reused result stand in for the final candidate's verification.
3. Case `kept`, and the verifier confirms the Constraints. The candidate's changes are the working tree against the commit the run worktree sits on, new files included (`git diff --name-only HEAD` with `git status --short --untracked-files=all`), and name only the skill.

## Contract test

- **Test file:** `scripts/oracle-pending-lines-and-reruns-contract-smoke.sh`
- **Assertions digest:** `sha256:b925473359b7c9ca7b5488cfe7b446f164e99cf5df082547c3e38851d671e1f3`
- **Oracle proof:** At base `8aa16f45` the test exits 1. The first failing assertion is `pending_until_evidence`; the three other rule cases fail at their own assertions, and `kept` passes there as the control. A scratch stand-in passes all five. Five mutants, one per case, turn only that case red. Author scratch, not committed: `apply482.py`, `mutants479.py`.
- **Neighbour checks left out:** the other smokes that read this skill ran in the regression rehearsal on a stand-in, so they are left out of Checks. The smokes lint lists that do not read it are left out as unaffected.
- **Residual risk:** The test finds elements, not meaning, so the verifier reads the diff.
- **Preparation receipt:** Harness card. Both proposals and card 370 read, gap checked at the base, base red, stand-in, mutants, regression rehearsal, strict lint and card-test.

## Out of scope

- The card-review, run-design and yolo skills, `templates/`, `docs/` and every script other than the smoke.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair. Card 459, a comparable oracle wording card, took 1.3M. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD` from the checkout root, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3, with FILE outside the deliverables. Colours describe the base; require exit 0 on the candidate. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence, a changed frozen block or a change outside Path claims fails acceptance.

## Family-specific notes

None. The test reads repository files. It needs no network, provider or process table.
