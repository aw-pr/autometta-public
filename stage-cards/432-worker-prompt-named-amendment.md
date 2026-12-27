# Stage card 432: The worker prompt allows an amendment its card names

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/432-worker-prompt-named-amendment
- **Source:** Weekly backlog, 23 December 2026. The author of card 414 put two questions to the operator. The first was whether a worker may edit an earlier card's frozen block under an amendment the new card names. The operator answered on 23 December 2026: "yes to both on 431, and run 402 and 413 as recommended". 431 was a working number for those two questions, which card 414 carries. The two replacement sentences under Deliverables were then put to the operator, who answered on 23 December 2026: "yes to 428 and take your reconmednations". Confirming the two sentences as drafted was one of the recommendations then open.
- **Proposal:** P-20261222-9b86, which card 414 closes for the oracle skill
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** templates/worker-prompt.md, scripts/worker-prompt-named-amendment-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 rewrites two short passages of a prompt against a frozen test. Opus 5.6 reads them for meaning from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `3e9690a9`. It found a scope criterion that could not show which lines of an uncommitted tree changed, a miscounted sentence, a wrong step number and a test that did not reject an exception for the worker's own block, and asked about landing order. All are folded in by the commit that adds this line.

## Surfacing concern

`templates/worker-prompt.md` tells every worker twice to stay out of every frozen block. Step 3 says "Do not edit a frozen contract-test assertion block", and a hard rule says "Do not edit the frozen assertion block of any contract test". The operator has since said that a worker may edit an earlier card's block under an amendment its own card names. Cards 359, 364 and 377 already asked for that, against this prompt. A worker that obeys the prompt has to stop with a blocker.

The file is 10,991 bytes at `7c1cc006`, and card 333's frozen test holds it to 11,000. The exception has to fit in the space the old wording gives up.

## Objective

A worker keeps out of its own card's frozen block, and can carry out an amendment that its card names.

## Inputs (read these in your own context)

- `scripts/worker-prompt-named-amendment-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- `templates/worker-prompt.md`: the paragraph that begins "Do not edit a frozen contract-test assertion block", and "Hard rules for every dispatch".
- `scripts/prompt-scratch-and-scope-contract-smoke.sh`, to read only: the growth limits.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

Two passages of `templates/worker-prompt.md` change: the opening bold sentence of one paragraph in Step 3, and one bullet of the hard rules.

1. The bold sentence that opens the paragraph on the frozen test speaks of this card's block. The rest of that paragraph stays as it is.
2. The hard-rule bullet, both of its sentences, says that a worker edits no frozen block except an earlier card's, and that one only where this card names the amendment. It keeps both marker names, and it still tells the worker to change the implementation or surface a blocker for its own card's test.

The operator confirmed this wording. Use it as written. The file is then 10,996 bytes:

> **Do not edit this card's frozen assertion block.**

> - Edit no frozen block (between `AUTOMETTA-CONTRACT-BEGIN` and `AUTOMETTA-CONTRACT-END`) except an earlier card's that this card amends by name. Satisfy yours by changing your implementation, or surface a blocker.

## Constraints

- The file stays at or under 11,000 bytes. Card 333's test is not amended. Make room only within the two passages.
- Every other line of the file stays as it is, the placeholders under "This dispatch" included.
- This card can land before or after card 414. Until 414 lands, the oracle skill still says that a worker never edits a frozen block, and `docs/dispatch-contract.md` says so until the other build clone changes it. The worker follows this prompt, and the exception opens only where its card names an amendment. No card should rely on the exception until this card has landed.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/worker-prompt-named-amendment-contract-smoke.sh
- green: bash scripts/worker-prompt-named-amendment-contract-smoke.sh own_block_is_closed
- green: bash scripts/worker-prompt-named-amendment-contract-smoke.sh cap_is_met
- green: bash scripts/prompt-scratch-and-scope-contract-smoke.sh
- green: bash scripts/worker-prompt-guidance-contract-smoke.sh
- green: bash scripts/worker-returns-requested-raw-records-contract-smoke.sh
- green: bash scripts/no-operator-dotfiles-contract-smoke.sh
- green: bash scripts/verifier-template-skew-contract-smoke.sh
- green: bash scripts/vendor-skew-contract-smoke.sh
- green: bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh
- green: bash scripts/envelope-migration-smoke.sh
- green: bash scripts/gate-smoke.sh
- green: bash tests/contract-gate-smoke.sh

## Acceptance criteria

Seat for criteria 1 to 3: worker and verifier, from the checkout root, one command at a time.

1. **The prompt allows a named amendment and nothing wider (P-20261222-9b86).** Check 1 exits 0. `old_rule_gone`: every sentence that forbids editing a frozen block says whose block it means. `amendment_is_named`: the hard rule opens an earlier card's block only where the card names the amendment. Baseline: both red.
2. **The rest of the rule and the size limit hold.** Checks 2 and 3, `own_block_is_closed` and `cap_is_met`, pass before and after.
3. **Nothing beside it is lost.** Every other green Check exits 0, card 333's among them.
4. **It says what it means.** The verifier quotes both changed passages, confirms that they are the wording under Deliverables, and confirms that neither lets a worker edit its own card's frozen block, or an earlier card's without an amendment on the card.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only the two claimed files changed. It then reads `git diff <dispatch-base-sha> -- templates/worker-prompt.md`, which compares the base with the working tree, and confirms that only the opening bold sentence and the hard-rule bullet differ.

Criteria 4 and 5 are the whole of the verifier's own judgement. Anything further goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/worker-prompt-named-amendment-contract-smoke.sh`
- **Assertions digest:** `sha256:a74a982f4b74b564d8511f2861888218e1125b8bf7bad1404120e86b48c3a9f4`
- **Oracle proof:** At `7c1cc006`, Check 1 exits 1. First failure: `old_rule_gone: templates/worker-prompt.md: still bars a worker from every frozen block`. `amendment_is_named` fails too, because the hard rule has no exception. `own_block_is_closed` and `cap_is_met` are controls and pass on the base. Positive control: all four pass on two uncommitted stand-ins with different wording, of 10,996 and 10,984 bytes, and the first also passes in the Codex worker sandbox. Fifteen mutants of the first each turned red the cases they should: the old wording back, the exception widened, dropped or stretched to the card's own block, the way out dropped, the file over the cap, the rule in a comment or at the end of the file. Author scratch, not committed: `si432.py`, `mut432.py`, `mut432.log`.
- **Regression list:** Eighteen existing smokes were run on the base (`b432.log`) and on the first stand-in (`st432.log`), author scratch, not committed. They read, render or copy the template, scan every smoke, or are carried by the last five cards that landed on it (371, 352, 333, 266 and 213). All exited 0 on both, except that `local-route-smoke.sh` exited 1 on the base and 0 on the stand-in. That smoke depends on the state of the host, and card 415 repairs it, so it is left out. Also left out: `vendor-staleness-smoke.sh`, `refresh-smoke.sh`, `lesson-receipts-smoke.sh` and `small-dispatch-fixes-smoke.sh`, which use the template without reading this rule, and `offline-smoke-discovery-contract-smoke.sh`, `negated-assertions-contract-smoke.sh` and `smokes-read-a-fixture-ledger-contract-smoke.sh`, which scan every smoke. The rest of card 371's Checks were not run, because they read the skills or the verifier's side: `verifier-prompt-wording-contract-smoke.sh`, `verifier-evidence-writes-contract-smoke.sh`, `verifier-browser-evidence-contract-smoke.sh`, `verifier-facts-contract-smoke.sh`, `verdict-class-contract-smoke.sh`, `timeout-retry-contract-smoke.sh`, `card-baseline-guidance-contract-smoke.sh`, `card-review-interview-guidance-contract-smoke.sh`, `oracle-and-card-review-guidance-contract-smoke.sh`, `skill-wording-truth-ups-contract-smoke.sh`, `loop-policy-docs-contract-smoke.sh` and `preparation-trial-contract-smoke.sh`. This card gives no full-suite baseline.
- **Residual risk:** The test finds elements and place, not meaning, so criterion 4 gives meaning to the verifier. Few bytes are left under the cap, so the next addition to this file must take something out.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, mutants, regression rehearsal, strict lint and card-test ran. This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- The oracle skill, which card 414 changes, and `docs/dispatch-contract.md`, which the other build clone owns.
- `templates/fixer-prompt.md`: "Never edit the card or a frozen assertion block" also bars a fixer from repairing an amendment the card names. The operator's answer was about workers.
- `templates/verifier-prompt.md`.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker and verifier pair, from 1.5M measured for card 374 (wording, same pairing). First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, exit status and last output line for each. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside the Path claims fails acceptance.

## Family-specific notes

Everything runs offline. No Check needs the process table.
