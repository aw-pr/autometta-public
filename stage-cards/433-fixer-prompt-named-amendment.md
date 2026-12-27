# Stage card 433: The fixer prompt allows an amendment its card names

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/433-fixer-prompt-named-amendment
- **Source:** Weekly backlog, 23 December 2026. The operator first let a worker edit an earlier card's frozen block under an amendment its card names: "yes to both on 431, and run 402 and 413 as recommended". Extending that exception to the fixer prompt was then put to the operator as a recommendation. The operator answered on 23 December 2026: "yes to 428 and take your reconmednations". This card was one of the recommendations then open.
- **Proposal:** P-20261222-9b86, the fixer's side. Card 414 changed the oracle skill and card 432 changes the worker prompt.
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** templates/fixer-prompt.md, scripts/fixer-prompt-named-amendment-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 rewrites one sentence of a prompt against a frozen test. Opus 5.6 reads it for meaning from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `965d819a`. It asked whether card 414 must land first, which rule governs until the dispatch contract changes, and who updates an earlier card's digest after a repair. It also found that the frozen test left out the limit to listed assertions, and that the claim about the oracle skill is false on a checkout without card 414. All are folded in by the commit that adds this line.

## Surfacing concern

`templates/fixer-prompt.md` tells every fixer: "Never edit the card or a frozen assertion block." The operator has since said that a seat may edit an earlier card's block under an amendment its own card names. Since card 414 landed (`99fa465e`), the oracle skill says so for a worker, and card 432 says so in the worker prompt. A stage that carries such an amendment and fails on it goes to a fixer, and the fixer that obeys its prompt has to dispute a repair the card allows.

Nothing in the collector singles out a frozen block. The contract gate compares a changed test with the digest its owning card records. Tried in a scratch clone on an earlier card's test, it refuses the change while that card still declares the old digest and passes once the digest is updated. The new wording closes only this card, so a fixer can update the earlier card's digest where the amendment and the Deliverables include it.

## Objective

A fixer keeps out of its own card and that card's frozen block, and can repair an amendment that its card names.

## Inputs (read these in your own context)

- `scripts/fixer-prompt-named-amendment-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- `templates/fixer-prompt.md`: the paragraph that begins "Never edit the card or a frozen assertion block."

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `templates/fixer-prompt.md`: the first sentence of that paragraph, "Never edit the card or a frozen assertion block.", gives way to this wording. The worker may better it within the frozen test.

> Never edit this card or its frozen assertion block. Edit no other frozen block except an earlier card's that this card amends by name, and there only the assertions the amendment lists.

## Constraints

- The fixer's own card and its frozen block stay closed, with no exception.
- An earlier card's block opens only under an amendment that this card names, and only for the assertions that amendment lists. The oracle skill sets the same limit for a worker.
- This card runs on a base that holds card 414. It is not a declared dependency because it has already landed on the build clone.
- `docs/dispatch-contract.md` keeps the old rule until its own correction lands from the other build clone. A dispatched fixer follows this prompt. No card should rely on the exception until both have landed.
- A card that amends an earlier test lists that test and its owning card under Deliverables and claims, so that whoever repairs the test can update the digest. The oracle skill asks for the amendment on the earlier card; this card does not add that to the prompt.
- Every other line of the file stays as it is, the placeholders under "This dispatch" included. "Never edit the oracle" and "Leave both untouched" speak of this card's own test and stay.
- No size limit is frozen for this file. Keep the change to the one passage.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/fixer-prompt-named-amendment-contract-smoke.sh
- green: bash scripts/fixer-prompt-named-amendment-contract-smoke.sh own_card_is_closed
- green: bash scripts/fixer-prompt-named-amendment-contract-smoke.sh rest_is_kept
- green: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh
- green: bash scripts/fixer-role-contract-smoke.sh
- green: bash scripts/fixer-envelope-contract-smoke.sh
- green: bash scripts/fixer-dispute-evidence-contract-smoke.sh
- green: bash scripts/no-operator-dotfiles-contract-smoke.sh
- green: bash scripts/prompt-scratch-and-scope-contract-smoke.sh

## Acceptance criteria

Seat for criteria 1 to 3: worker and verifier, from the checkout root, one command at a time.

1. **The prompt allows a named amendment and nothing wider (P-20261222-9b86).** Check 1 exits 0. `old_rule_gone`: every sentence that forbids editing a frozen block says whose block it means. `amendment_is_named`: an earlier card's block opens only where the card names the amendment. `only_listed_assertions`: inside it, only what the amendment lists. Baseline: all three red.
2. **The rest of the rule holds.** Checks 2 and 3, `own_card_is_closed` and `rest_is_kept`, pass before and after.
3. **Nothing beside it is lost.** Every other green Check exits 0.
4. **It says what it means.** The verifier quotes the changed passage and confirms that it does not let a fixer edit its own card or that card's frozen block, an earlier card's block without an amendment on this card, or an assertion the amendment does not list.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only the two claimed files changed. It then reads `git diff <dispatch-base-sha> -- templates/fixer-prompt.md`, which compares the base with the working tree, and confirms that only the passage under Deliverables differs.

Criteria 4 and 5 are the whole of the verifier's own judgement. Anything further goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/fixer-prompt-named-amendment-contract-smoke.sh`
- **Assertions digest:** `sha256:9f41825681b8d825f91515d5a3451d938e19e79a5280734032c8578435182819`
- **Oracle proof:** Check 1 exits 1 at `7c1cc006`, where this card was written, and at `b14ff905`, which holds card 414's change to the same file. First failure: `old_rule_gone: templates/fixer-prompt.md: still bars a fixer from every frozen block`. `amendment_is_named` and `only_listed_assertions` fail too, because the rule has no exception. `own_card_is_closed` and `rest_is_kept` are controls and pass on both. Positive control: all five pass on two uncommitted stand-ins with different wording built on `b14ff905`, and the first also passes in the Codex worker sandbox. Twenty mutants of the first each turned red the cases they should: the old wording back or left beside the new, the exception widened, dropped, left unnamed, freed from the amendment's list or stretched to the fixer's own card, a neighbouring limit dropped, the rule in a comment or outside the part every fixer receives. Author scratch, not committed: `si433.py`, `mut433.py`, `mut433.log`.
- **Regression list:** Thirteen existing smokes were run on the first stand-in, built on `b14ff905` (`st433.log`), author scratch, not committed. They render or read the fixer prompt, drive a fixer round, or are carried by the last five cards that landed on the file (414, 348, 327, 308 and 235). All exit 0. Six are Checks, which card-test also ran on the base. The others were not run on the base, since none failed. Seven are left out because they take a fake fixer through the loop and do not read this rule: `fixer-role-follow-ups-contract-smoke.sh`, `fixer-collection-refusal-reason-contract-smoke.sh`, `evidence-only-repair-contract-smoke.sh`, `fix-collect-contract-smoke.sh`, `repeated-fixer-refusals-contract-smoke.sh`, `referee-contract-smoke.sh` and `fix-loop-contract-smoke.sh`. Not run: `attempt-ledger-contract-smoke.sh` and `catch-up-collapse-contract-smoke.sh` from card 327, which read the tick, and the rest of card 414's Checks, which read the skills, the stage card template, lint and wake shares: `card-lint-checks-contract-smoke.sh`, `card-review-claims-scope-and-replay-contract-smoke.sh`, `card-review-interview-guidance-contract-smoke.sh`, `card-template-fields-smoke.sh`, `card-template-smoke.sh`, `escalations-and-yolo-guidance-contract-smoke.sh`, `oracle-and-card-review-guidance-contract-smoke.sh`, `oracle-browser-timing-and-ports-contract-smoke.sh`, `oracle-fixture-controls-contract-smoke.sh`, `preparation-tiers-contract-smoke.sh`, `preparation-trial-contract-smoke.sh`, `regression-rehearsal-contract-smoke.sh`, `routine-share-shows-contract-smoke.sh`, `skill-wording-truth-ups-contract-smoke.sh`, `yolo-park-card-defect-contract-smoke.sh` and `yolo-start-checks-contract-smoke.sh`. `author-fixer-and-cutover-guidance-contract-smoke.sh` came with card 414, so its row fails on a base without that card. This card gives no full-suite baseline.
- **Residual risk:** The test finds elements and place, not meaning, so criterion 4 gives meaning to the verifier. No test shows a live fixer repairing an amendment. The gate trial above was run by hand and is not frozen.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, mutants, regression rehearsal, strict lint and card-test ran. This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- `templates/worker-prompt.md`, which card 432 changes. The two cards can land in either order.
- `docs/dispatch-contract.md`, "Fixer after a verifier FAIL", which still puts every frozen assertion block outside the fixer's write authority. The other build clone owns that file.
- `templates/verifier-prompt.md`, `templates/referee-prompt.md`, the collector and the contract gate.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker and verifier pair, from 1.5M measured for card 374 (wording, same pairing). First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, exit status and last output line for each. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside the Path claims fails acceptance.

## Family-specific notes

Everything runs offline. No Check needs the process table.
