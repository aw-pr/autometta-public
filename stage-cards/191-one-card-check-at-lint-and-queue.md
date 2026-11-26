# Stage card 191: One card check at lint and queue insertion, with declared evidence capture

## Metadata

- **Authored:** 2026-11-26
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/191-one-card-check-at-lint-and-queue
- **Supersedes:** 185-shared-card-preflight
- **Proposal:** P-20261125-f756
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Depends on:** 187-ready-sibling-overlap
- **Pairing rationale:** Sonnet wires one existing validator into two entry points. Sol checks the three entry points agree and that prose never changes an exit code.
- **Open decisions:** 1. Freeze the oracle and prove it red at the tip of dev once 186 and 187 have landed or parked, then run the Codex cold read.
- **Cold read:** DRAFT, not yet done. To be run by the Codex family on the frozen card before queueing.

## Surfacing concern

Stage 185 failed all three attempts by trying to infer evidence ownership and script references from free prose. Each attempt fixed some sentences and broke others. The operator approved P-20261125-f756 on 26 November 2026: declare evidence capture in one metadata line, keep prose checks advisory, and make strict lint, queue insertion and the installed contract checker share one static contract-declaration check. The template contradiction from 185's criterion 3 was fixed directly in `eda46fa`.

DRAFT: freeze the oracle and prove it red at the tip of `dev` after 186 and 187 have landed or parked, because both change `scripts/add-stage.sh` and the template.

## Objective

A card that strict lint accepts is also accepted by queue insertion, and a card refused by one is refused by the other with the same check, for the contract declaration, the dependency metadata and the evidence-capture line. Free prose never decides admission.

## Inputs

- `scripts/card-lint.sh`
- `scripts/add-stage.sh`
- `scripts/check-contract-test-gate.sh`
- `templates/stage-card.md`
- `templates/worker-prompt.md`
- `templates/verifier-prompt.md`
- `skills/autometta-card-review/SKILL.md`
- `state/uat/185-shared-card-preflight/`

## Deliverables

1. `scripts/check-contract-test-gate.sh`: expose the static named-oracle declaration check that `--verify-card` already runs (one Test file and one Assertions digest declaration, a digest that is exactly `sha256:` and 64 hex characters, a test path relative to the subscriber root, one complete frozen block, a BEGIN marker naming this card, recomputed digest equal to the declared one) as one callable check without the worktree change gate. `--verify-card` keeps its current behaviour by calling it. The subscriber root is derived from the card path, not the current directory.
2. `scripts/card-lint.sh`: the `contract-test` check uses that shared check. Add a `dependency-metadata` finding for a card with both a `Gate` and a `Depends on` line, and an `evidence-capture` finding for a `- **Evidence capture:**` line whose value is not `worker`. When Acceptance criteria tell the verifier to save or capture screenshots, print an advisory `evidence-capture` NOTE pointing at the metadata line. A NOTE never changes the exit code. Script paths mentioned in prose get no check at all.
3. `scripts/add-stage.sh`: before any queue mutation, refuse the same three cases through the same shared check and rules, with a diagnostic naming the check. A refusal leaves `state/state.yaml` byte for byte unchanged. Admission stays idempotent and never executes an acceptance command or a contract test body.
4. `templates/stage-card.md`, `templates/worker-prompt.md`, `templates/verifier-prompt.md` and `skills/autometta-card-review/SKILL.md`: document the optional `- **Evidence capture:** worker` line. The worker saves captures under `state/uat/<stage-id>/`; the verifier inspects them and writes only its JSON report. Document the line inside the template's existing metadata comment, not as a placeholder line, so the frozen card 156 fixture that fills every placeholder is unaffected.

## Acceptance criteria

1. Both seats run the frozen smoke and the regressions below. For each of these cards, `scripts/card-lint.sh --strict`, `scripts/add-stage.sh` and, where a contract is named, `scripts/check-contract-test-gate.sh --verify-card` give the same verdict, and every refusal leaves the queue bytes unchanged: a digest prefixed with prose, two Assertions digest lines with the first correct, a stale well-formed digest, a BEGIN marker naming another card, a missing named test, mixed Gate and Depends on, and `Evidence capture: verifier`. A valid card with a real oracle and `Evidence capture: worker` is admitted by both without running its test body.
2. Prose never changes an exit code or queue bytes at either entry point. Use 185's attempt-3 counterexamples as fixtures: "The verifier must save a screenshot to the stage UAT directory and describe it in the report", the historical Promo Flow 71 sentence quoted outside Acceptance criteria, and a bare backticked unused script path. Each is admitted by both. At most one literal NOTE case is asserted; NOTE precision beyond that is not judged.
3. Compatibility: a card with no Contract test section, one reading `None`, and `Test file: None` with no digest line are admitted by both. A card file outside the subscriber repo passed to `add-stage.sh` keeps the declaration-form check only, so card 131's fixture stays green. The verifier reads the four documentation surfaces for one consistent description of the line.

Regression commands, all green on base `ca14f1c` except where noted: `bash scripts/card-lint-smoke.sh`, `bash scripts/card-template-smoke.sh`, `bash scripts/card-template-fields-smoke.sh`, `bash scripts/named-verifier-contract-smoke.sh`, `bash scripts/gate-smoke.sh`, `bash scripts/serial-claims-contract-smoke.sh`, `bash scripts/pipeline-pair-smoke.sh`, `bash scripts/action-wake-policy-contract-smoke.sh`, `bash scripts/tui-smoke.sh`, `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH" bash scripts/dependency-graph-smoke.sh`, and the frozen 186 and 187 smokes once those stages land. `scripts/shared-preflight-contract-smoke.sh` belongs to the superseded 185, asserts prose refusals this card makes advisory, and is expected to stay red; it is not a regression and neither seat edits it.

## Constraints

Keep every prior frozen block intact, including card 131's fixture admitting a form-valid digest for a card outside the repo. Preserve historical and legacy card formats, role boundaries, subscription routes and existing caps. No new prose matcher decides admission. Paths in committed material are repo-relative.

## Contract test

- **Test file:** None
- **Assertions digest:** None
- **Oracle proof:** DRAFT. The oracle is written at freeze time, after 186 and 187 settle, through the autometta-oracle skill.

## Out of scope

Retiring or editing `scripts/shared-preflight-contract-smoke.sh`; script-existence checks on prose; the panel dry-run order (P-20261126-fccc); any change to dependency rules beyond the mixed Gate and Depends on case.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3M cache-inclusive tokens for one worker and verifier, from 185's three pairs (2.05M, 2.50M, 1.93M). Preparation checkpoint 10% of that, about 300k.

## Dispatch envelope

Worker writes `state/envelopes/191-one-card-check-at-lint-and-queue.json`. Verifier writes `state/verifiers/191-one-card-check-at-lint-and-queue.json`.
