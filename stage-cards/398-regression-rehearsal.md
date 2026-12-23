# Stage card 398: A stand-in meets every existing test its change can break

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/398-regression-rehearsal
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261208-441c
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** skills/autometta-card-review/SKILL.md, skills/autometta-oracle/SKILL.md, scripts/regression-rehearsal-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 adds a short section and three short passages to two skills against a frozen test. Opus 5.6 verifies from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at 0f20d2b0; findings folded in at ace89890: admission stays blocked without a stand-in unless the existing exception is authorised, and the gap carries its reason (rule 12, frozen); the test requires the stand-in to turn the card's own test green, the tests to have run and each new red to be settled; the regression list and the exclusions are named.

## Surfacing concern

The tier section of card review requires a "regression rehearsal" on harness and UI cards and points to section 2 for it. Section 2 only runs the frozen contracts on the baseline. No passage of either skill mentions a stand-in. Run design section 1 step 4 does, for a batch: the parent merges the stand-ins and runs the Checks each card already lists, which cannot find a test nobody listed.

What that let through:

- Cat-herdr card 50 (P-20261208-441c): a stand-in passed the card's own test and was never run through the card's regression loop. Frozen contracts 19 and 34 forbade the file the card required. Worker and verifier both stopped on it, and a serial batch blocked.
- Promo-flow-review card 119 (recurrence, 22 December 2026): a listed script ends in `git diff --exit-code HEAD` over paths the card changes, so it fails on any uncommitted candidate.
- Card 364, 23 December 2026: it amended card 194's frozen test as authorised. Card 206's test pins card 194's digest, and author, cold reader and verifier all missed it. `scripts/stacked-start-contract-smoke.sh` went red and held up the next card until card 404 moved the pin. Both cards are in the other build clone, not on this base.

## Objective

Both skills say that a rehearsed card is admitted only after its stand-in has been run against every existing test its change can break, and say how to find those tests. Where no stand-in is practical, the card waits for the exception the skills already have.

## Inputs (read these in your own context)

- `scripts/regression-rehearsal-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- `skills/autometta-card-review/SKILL.md`: "Preparation must earn its cost", "Preparation by card tier", section 2 and "Done when".
- `skills/autometta-oracle/SKILL.md`: "Keep proof proportional", Procedure step 6 and "Superseding frozen assertions".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `skills/autometta-card-review/SKILL.md`: at the end of section 2, a new `### Regression rehearsal` with rules 1 to 8 and 12, and one item in "Done when" with rule 9.
2. `skills/autometta-oracle/SKILL.md`: rule 10 as a new paragraph at the end of Procedure step 6, and rule 11 as a new item in "Superseding frozen assertions".

| # | Rule | Case |
|---|---|---|
| 1 | Do not admit the card until every existing test its change can break has been run against the stand-in. | `admission` |
| 2 | That includes every command in `## Checks`, as written, with any regression loop. | `checks_as_written` |
| 3 | It includes every other test that reads, runs or exercises what the card changes. | `tests_outside_checks` |
| 4 | For each frozen test the card amends, it includes every test that pins the old digest. Find them by searching the repo's tests and cards for that digest: `scripts/` and `stage-cards/` here. | `pinned_digest` |
| 5 | The stand-in stays uncommitted, as the worker's candidate will be, because a check that compares the tree with `HEAD` can fail on it. | `uncommitted` |
| 6 | When a test is green on the base and red on the stand-in, change the design or name the amendment on the card, linking to "Superseding frozen assertions" in the oracle skill. Then run that test again. | `new_red` |
| 7 | Record each command with its base and stand-in exits. | `recorded` |
| 8 | Link to "Preparation by card tier" for which cards need this, without restating the tiers. The rehearsal is reason enough for a stand-in: the smallest change that turns the card's own test green, in a disposable copy of the base. | `tier_and_cost` |
| 9 | Done when every existing test the change can break has been run against the stand-in and each new red is designed out or named as an amendment. A test not run is a recorded gap under an authorised exception (rule 12). | `review_done_when` |
| 10 | A stand-in that passes only this card's test is not enough where the rehearsal applies. Run the existing tests against it too, with a link to the new section. | `oracle_step_six` |
| 11 | Search the tests and cards for the old digest too. Another card's test can pin it: amend that test by name on the new card, and repeat the search for its own old digest. | `oracle_superseding` |
| 12 | The one way past rule 1. If a stand-in would take most of the worker's job, admission stays blocked unless a bounded attempt or coverage exception is authorised, with a link to "Keep proof proportional" in the oracle skill. With that authority, record on the card each test left unrehearsed as a gap, with its reason. This is the existing exception, not a new one. | `unrehearsed` |

The wording is the worker's, within one to three sentences a rule, merged where it reads better. The test looks for the elements of each rule in three consecutive sentences.

## Constraints

- Only add text. No existing line of either skill changes or moves. Blank lines may be added.
- The tier rule stands: the rehearsal is optional on ordinary cards.
- Guidance only. No new lint, script or card-test behaviour, and no promise of one.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/regression-rehearsal-contract-smoke.sh
- green: bash scripts/preparation-tiers-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh
- green: bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh
- green: bash scripts/card-review-interview-guidance-contract-smoke.sh
- green: bash scripts/oracle-fixture-controls-contract-smoke.sh
- green: bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/card-time-check-updates-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/prep-meter-passive-contract-smoke.sh
- green: bash scripts/readiness-headroom-contract-smoke.sh
- green: bash scripts/tick-headroom-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh docs-and-skills

## Acceptance criteria

Seat for criteria 1 and 2: both, from the checkout root, one command at a time.

1. **The rules are there (P-20261208-441c).** Check 1 exits 0 with all twelve cases passing, one a rule.
2. **Nothing they sit beside is lost.** Checks 2 to 15 exit 0.
3. **They say what the table says.** The verifier reads each added passage against its row and quotes it. A passage that carries the words and says something else fails. So does one that contradicts "Preparation must earn its cost", "Preparation by card tier" or "Keep proof proportional".
4. **Only additions.** The verifier runs `git diff <dispatch-base-sha>` with the recorded SHA for the two skills. No existing non-blank line is removed or changed, and no other file outside the Path claims changes.

Criteria 3 and 4 are the whole of the verifier's own judgement. Anything further goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/regression-rehearsal-contract-smoke.sh`
- **Assertions digest:** `sha256:81ec874604d8b3beaf5c9b899bd49eb0dda57c04fa142e51ca7e3e084f12f8de`
- **Oracle proof:** At `b79b826a`, Check 1 exits 1. First failure: `admission: skills/autometta-card-review/SKILL.md: section 2 has 0 headings '### Regression rehearsal', want 1`. The other eight section 2 cases fail for the same missing heading. `review_done_when`, `oracle_step_six` and `oracle_superseding` each fail at their own missing rule. Three uncommitted stand-ins pass all twelve cases: two with different wording, and one with rule 10 at the very end of step 6. Forty-six mutants of the first, at least one for each rule, dropped, reversed, moved to the end of the file or put in a comment, turned red exactly the cases they should. Author scratch, not committed: `standin398.py`, `alt398.py`, `mut398.py`, `mut398.log`.
- **Regression list:** Twenty-three existing smokes read, copy or scan these two skills or the skills tree. Each exited 0 on the base (`regress398.log`) and 0 on the first stand-in (`regress398-r2.log`), both author scratch, not committed. Contract smokes, `scripts/NAME-contract-smoke.sh`: card-review-claims-scope-and-replay, card-review-interview-guidance, card-test, card-time-check-updates, context-handover, ledger-recurrence-event, lesson-lookup-and-ledger-guard, loop-policy-docs, operator-guidance, oracle-and-card-review-guidance, oracle-browser-timing-and-ports, oracle-fixture-controls, prep-meter-passive, preparation-tiers, preparation-trial, readiness-headroom, run-design-batch-preparation, run-design-modes, skill-wording-truth-ups, smokes-read-a-fixture-ledger, tick-headroom, tier-checks. Also `scripts/session-start-escalations-smoke.sh`. The Checks are the fourteen nearest to the change.
- **Excluded from the green gate:** `scripts/panel-receipts-contract-smoke.sh` and `scripts/commit-run-summary-contract-smoke.sh` both exit 1 on the base (`base-panel-receipts.log`, `base-commit-run-summary.log`, author scratch, not committed), and neither reads a skill. Every other frozen smoke is excluded because a search found no read of these two skills in it. The author did not run those, so this card gives no full-suite baseline.
- **Residual risk:** The test finds elements and place, not meaning, so criterion 3 gives meaning to the verifier. A rehearsal shows what existing tests catch on the author's host at that moment. It would not have shown the fault card 378's fixer repaired, a process group whose only member is a zombie, which depends on timing. Section 3's manual cold-read commands still start the reader in the author's live worktree, although `scripts/card-cold-read.sh` pins a commit since card 384. Changing them is a separate outcome and may need amendments to cards 232 and 337, whose tests read those commands.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, mutants, strict lint and card-test ran. This card's own rule was followed: the smokes on the regression list ran on the base and on the first stand-in, left uncommitted, and all fifteen Checks exited 0 on it under `codex sandbox -P :workspace`, codex-cli 0.180.0 (`sb-stand398.log`, author scratch, not committed). This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- A lint or card-test search for pins of an amended digest (P-20261223-fb46, not approved).
- The manual cold-read commands in card review section 3.
- `skills/autometta-run-design/SKILL.md`, `skills/yolo/SKILL.md` and `skills/autometta-escalations/SKILL.md`. Other cards own them.
- Making the rehearsal required on ordinary cards.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker and verifier pair, from 1.5M measured for card 374 (skill wording, same pairing). First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, exit status and last output line for each. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside the Path claims fails acceptance.

## Family-specific notes

Everything runs offline. No Check needs the process table.
