# Stage card 339: An unversioned Fable resolves to 5.2 and an older pin is noted

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/339-fable-default-5-2
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261214-e6d3
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a one-line default change and a small advisory lint rule. Opus 5.5 checks from the other family that nothing else moved. Both use subscription routes.
- **Open decisions:** 1. `scripts/tier-checks-contract-smoke.sh`, case `model-defaults` (`case_model_defaults`, lines 139 and 141) pins `AUTOMETTA_MODEL_FABLE` and the unversioned `Claude Fable` to `claude-fable-5-1`, so a correct change turns that frozen smoke red. The operator decides whether to amend those two literals to `claude-fable-5-2`, and the amendment lands before this card is queued. Set this line to `none` once decided.
- **Cold read:** GPT-6.1 Sol, 19 December 2026, pool-a.review, read-only without execution. Added frozen cases for an older Referee pin, a card with no parseable date and the Worker and Fixer duplicate; the card 205 amendment stays open.
- **Path claims:** scripts/models.sh, scripts/card-lint.sh, scripts/fable-default-contract-smoke.sh

## Surfacing concern

Two subscriber cards (Promo Flow 98 and 100) named Fable 5.1 with no stated reason while an earlier card ran on 5.2. Routing honoured both slugs correctly. The unversioned fallback in `scripts/models.sh` still names 5.1, and nothing asks an author who pins an older Fable to say why.

## Objective

An unversioned Fable seat resolves to `claude-fable-5-2`. An explicit older Fable pin keeps routing to the model it names, and `card-lint` prints a NOTE for one so the author states why. Nothing else about routing moves.

## Inputs (read these in your own context)

- `scripts/models.sh`, `AUTOMETTA_MODEL_FABLE` and `claude_model_for_identity`.
- `scripts/card-lint.sh`, the `astra-version` and `frontier-tier` notes.
- `scripts/claude-model-routing-smoke.sh`, `scripts/card-lint-smoke.sh` and `scripts/tier-checks-contract-smoke.sh`, existing frozen smokes that touch the surface. Read them; do not edit them.

## Deliverables

1. `scripts/models.sh`: set `AUTOMETTA_MODEL_FABLE` to `claude-fable-5-2`. Keep the comment above it true.
2. `scripts/card-lint.sh`: add an advisory note, check name `fable-version`, for a Worker, Verifier, Fixer or Referee line whose slug is `claude-fable-5` or `claude-fable-5-1`. Mirror the `astra-version` rule: apply it to a card authored on or after 2026-12-18 or with no parseable date, and skip a Fixer line equal to the Worker line. The text names the role and the pin, says `claude-fable-5-2` is the default for a new Fable role unless an older release was requested, asks the author to say why in the Pairing rationale, and says the pin is still honoured.
3. `scripts/fable-default-contract-smoke.sh`: the frozen contract test, unchanged.

## Constraints

- Only the unversioned Fable default moves. `AUTOMETTA_MODEL_OPUS`, `_SONNET`, `_HAIKU`, `_CODEX` and the unknown-identity fallback keep their values.
- A model is resolved at dispatch, from the identity string the stage record holds, by `claude_model_for_identity`. An identity with a slug resolves to that slug before any tier default is read, so every queued stage whose roles carry a slug (every card in `stage-cards/` does) resolves to the same model after the change as before. The only identity that follows the default is a slugless `Claude Fable`; none exists in `stage-cards/` at the base, and the live queue's `state/state.yaml` cannot be read offline, so that remains a stated limit and not a proven fact.
- The note is advisory. It never becomes a finding, never changes an exit status, and does not apply to the Orchestrator line, which is never dispatched.
- Do not edit any existing smoke. The `model-defaults` case in `scripts/tier-checks-contract-smoke.sh` is red after this change until the operator amends it (Open decisions 1); it is not a Check below for that reason.
- Out of scope: the model registry outside this repository (`config/models.json` in mcp-hub still names 5.1 and its header says newer defaults are set there first), `skills/autometta-card-review/SKILL.md` (card 337 owns it and no new card-time check may be added before 22 December), `agent-whoami`, `scripts/rates.sh` (5.2 is already priced) and the advisory text in `scripts/verify-sdk.py`.

## Checks

- red: bash scripts/fable-default-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/claude-model-routing-smoke.sh
- green: bash scripts/model-window-smoke.sh
- green: bash scripts/quota-follow-ups-contract-smoke.sh
- green: bash scripts/advisor-order-smoke.sh
- green: bash scripts/model-rates-smoke.sh

## Acceptance criteria

1. Both seats run the red Check. It exits 0 on the candidate with eleven PASS lines: the unversioned default and `claude-fable-5-2`; explicit `claude-fable-5-1`, `claude-fable-5` and `claude-fable-5-2` slugs unchanged; the other tiers unchanged; a slug never reading the default; the note on an older Worker, Verifier and Fixer pin; the note on an older Referee pin; the note on a card with no Authored line and on one with a malformed Authored line; one note, for the Worker, when the Fixer line equals the Worker line; the note never failing a card under `--strict`; no note on a 5.2 pin, a non-Fable card or an Orchestrator line; no note on a card authored before 2026-12-18.
2. Both seats run every green Check and each exits 0, as it does on the base.
3. The independent verifier runs `git diff <dispatch-base-sha> --stat` with the recorded SHA and confirms only the three Path claims changed. The verifier runs `bash scripts/tier-checks-contract-smoke.sh` and records its result without treating the `model-defaults` failure as a defect of this card while Open decisions 1 stands.
4. The frozen cases are the frozen coverage, not the whole contract. A Deliverables or Constraints row that the candidate violates fails the stage when the verifier shows it with a reproducing command.
5. The verifier greps every script for `AUTOMETTA_MODEL_FABLE` and `claude-fable-5-1` and confirms no other reader of the default, and no other pin of 5.1 outside the existing smokes, changed behaviour.

## Contract test

- **Test file:** `scripts/fable-default-contract-smoke.sh`
- **Assertions digest:** `sha256:4be0f3ad9f042abdb5d39268938c7f826166c832d98485e9cea01a2247f7019f`
- **Oracle proof:** At `69c2a725` the smoke has eleven cases and exits 1 with six red: `default-is-5-2` fails at `got [claude-fable-5-1] want [claude-fable-5-2]`, and `lint-notes-older-pin`, `lint-grandfathers-dated-cards`, `lint-notes-referee-pin`, `lint-notes-undated-card` and `lint-worker-fixer-duplicate-once` each find zero `fable-version` notes. The five cases that guard what must not move pass on the base. A scratch stand-in (one line in `models.sh`, one note block in `card-lint.sh`) passes all eleven. Eleven mutants each failed their own case: a 5.1 slug routed to the default, Opus moved, the tier word read before the slug, the Worker line skipped, the note raised as an error, the note matching 5.2, no date gate, the Orchestrator line noted, the Referee line skipped, undated and malformed dates not noted (two mutants, one per form) and the Worker and Fixer duplicate noted twice.
- **Residual risk:** The queued-work guarantee is proved for slugged identities through `claude_model_for_identity` only; the live `state/state.yaml` is not read. The smoke does not exercise `tick.sh` or the spawn scripts, which call the same function.
- **Preparation receipt:** Harness class. Claims checked; the stand-in is not committed. The cold read is recorded above. Regression rehearsal against the stand-in: card-lint, claude-model-routing, model-window, quota-follow-ups, quota-pause-clears-early, advisor-order and model-rates exit 0 as on the base; tier-checks exits 1 (Open decisions 1).

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 20 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, status and observations. The independent verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only the three Path claims may change. Missing evidence, altered frozen blocks or changes outside scope fail acceptance. Put unrelated findings in `additional_findings`.

## Family-specific notes

The smoke uses disposable HOME and controller directories and a disposable Git fixture. No live service, network or provider access is needed.

## Amendment, 21 December 2026

The operator approved Claude Opus 5.6 and Sonnet 5.6 as the default models. Only the Opus and Sonnet values in `case_other_tiers_unchanged` moved from 5.5 to 5.6. Previous digest `sha256:76306dcd42333aaf8705e59aa2b3417c455f9f9cc8683144205fd4768c30102d`; new digest `sha256:4be0f3ad9f042abdb5d39268938c7f826166c832d98485e9cea01a2247f7019f`.
