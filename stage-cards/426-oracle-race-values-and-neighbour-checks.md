# Stage card 426: Races, input values, named gaps and neighbouring tests reach the card before it is queued

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/426-oracle-race-values-and-neighbour-checks
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261223-6d0c
- **Also closes:** P-20261223-c69a, and the skill half of P-20261223-b8e7
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Dispatch:** serial
- **Depends on:** 414-author-fixer-and-cutover-guidance
- **Scope:** skills/autometta-oracle/SKILL.md, skills/autometta-card-review/SKILL.md, scripts/oracle-race-values-and-neighbour-checks-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 adds four short passages to two skills against a frozen test. Opus 5.6 reads them for meaning from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `7cab659f`. It asked what "every value" means for an open range, whether an authorised exception still applies and whether a limit of the reader's own seat is a gap. It also found three parts of rules 2, 3 and 6 that no case checked, and eleven regressions left unnamed. All are folded in by the commit that adds this line.

## Surfacing concern

The review of cards 350 to 405 found that every defect which escaped preparation was one that more mutants of the same stand-in could not show.

- **P-20261223-6d0c.** Card 394's frozen signal case sent the signal first and wrote its witness afterwards. The case was added when the cold read was folded in, and it was proved on one stand-in only. A sound candidate failed it. The FAIL, the referee round and the second verification took the card to 17.6 USD.
- **P-20261223-c69a.** Card 366's `accept` refused a report with an `OPERATOR` row or a repeated id, both of which normal use writes. Card 355's gate handled a directive at the start of a line and nowhere else. On card 392 the cold read had named pair and stacked starts, the card left them to the verifier's reading, and a stage started that way lost its resume record. None of the three had a frozen case.
- **P-20261223-b8e7.** Card 393 changed how the tick calls `git rebase`. `scripts/reassessment-landing-smoke.sh` stands in for `git` and broke. It takes 36 seconds and was already a Check on cards 349, 362 and 388, but not on 393. Nobody saw it for five hours.

At `7c1cc006` neither skill has any of these rules.

## Objective

An author who follows the two skills would have met each of these faults before the card was queued.

## Inputs (read these in your own context)

- `scripts/oracle-race-values-and-neighbour-checks-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- `skills/autometta-oracle/SKILL.md`: "Keep proof proportional" and Procedure steps 4 to 7.
- `skills/autometta-card-review/SKILL.md`: "Regression rehearsal" and section 3.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

The wording is the worker's, within five sentences a rule. The test wants the elements of a rule within three consecutive sentences. Rule 1 is read in three separate parts: the two orders with ten runs on each, the witness before the signal, and the repeat after a cold read.

| # | File and place | Rule | Case |
|---|---|---|---|
| 1 | `skills/autometta-oracle/SKILL.md`, Procedure step 6 | A case that sends a signal, or depends on the order of concurrent work, passes on two stand-ins that do the work in different orders, ten runs on each. Its fixture writes the witness before it sends the signal. The ten runs are repeated when a cold read adds or changes such a case. | `race_needs_two_orders` |
| 2 | The same file, step 4, in the list | For each input a criterion reads, list every kind of value it can take, from the schema and a real record: each enum value, an absent one, and for an open range each class and its boundaries. A new position or a repeat is a kind of its own. Each kind has a frozen case or a verifier probe named on the card. | `values_are_listed` |
| 3 | `skills/autometta-card-review/SKILL.md`, section 3, after "If a folded item changes" | Every gap the cold read names in the card or its test becomes a frozen case or a verifier probe named on the card, with its input and expected result. Leaving it to the verifier's reading is not enough. A limit of the reader's own seat, which that section already keeps under SEAT, is not a gap. | `named_gap_is_closed` |
| 4 | `skills/autometta-oracle/SKILL.md`, step 7 | The card's Checks include the Checks, where they exercise the file, of the last five cards that landed on each file it changes, found with `git log`. | `checks_include_neighbours` |
| 5 | The same step | If the card changes how a command is called, its Checks include every smoke that stubs that command. | `checks_include_stubs` |
| 6 | The same step | A smoke that rule 4 or 5 finds may be left out only once it has run in the rehearsal, or under an authorised coverage exception, with the reason on the card. | `left_out_is_named` |

Five is enough for the case that surfaced this: the five cards that landed on `scripts/tick.sh` before 393 include 388 and 362.

## Constraints

- Guidance only. No script, schema, lint or gate changes, and no promise of one. Card 427 carries the lint half of P-20261223-b8e7, as a warning.
- The rules beside these stay: "list every level or state", the witness for each case in step 5, the coverage exception in step 6, and the sentence in section 3 about a folded item that changes a criterion. Case `neighbours_kept`.
- What card 414 wrote in step 6 and in "Superseding frozen assertions" stays as it is.
- The coverage exception that the operator can already authorise applies to every rule here, the twenty runs of rule 1 included. None of them creates a new one.
- Two stand-ins apply only to rule 1's cases. "Keep proof proportional" still governs every other case.
- Every other line of the two files stays as it is.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/oracle-race-values-and-neighbour-checks-contract-smoke.sh
- green: bash scripts/oracle-race-values-and-neighbour-checks-contract-smoke.sh neighbours_kept
- green: bash scripts/regression-rehearsal-contract-smoke.sh
- green: bash scripts/preparation-tiers-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh
- green: bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh
- green: bash scripts/oracle-fixture-controls-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh
- green: bash scripts/card-review-interview-guidance-contract-smoke.sh
- green: bash scripts/card-time-check-updates-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh docs-and-skills
- red/green after 414-author-fixer-and-cutover-guidance: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh

## Acceptance criteria

Seat for criteria 1 to 4: worker and verifier, from the checkout root, one command at a time. Criteria 1 to 3 are judged by Check 1, which exits 0, in the cases named. Baseline: all of those cases are red.

1. **A race is proved in more than one order (P-20261223-6d0c).** `race_needs_two_orders`.
2. **A known gap or value has a case or a named probe (P-20261223-c69a).** `values_are_listed` and `named_gap_is_closed`.
3. **Neighbouring tests are Checks (P-20261223-b8e7, skill half).** `checks_include_neighbours`, `checks_include_stubs` and `left_out_is_named`.
4. **Nothing beside them is lost.** Every other Check exits 0. `neighbours_kept` passes before and after.
5. **They say what the table says.** The verifier quotes each added passage beside its row. For rule 1 the verifier confirms that both stand-ins conform and differ in order, and for rule 6 that the run comes before the omission. A passage that carries the words and says something else fails. So does one that contradicts "Keep proof proportional" or "Regression rehearsal".
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Scope changed, and in them only the passages the Deliverables name.

Criteria 5 and 6 are the whole of the verifier's own judgement. Anything further goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/oracle-race-values-and-neighbour-checks-contract-smoke.sh`
- **Assertions digest:** `sha256:d26ab95a41a03174e749552a87143ef37748405d522fd322c55523ccbdaee2eb`
- **Oracle proof:** Red was proved on the base without its prerequisite, card 414, which edits the same skills. At `7c1cc006`, Check 1 exits 1. First failure: `race_needs_two_orders: oracle step 6: no three consecutive sentences carry the rule`. The other five cases under criteria 1 to 3 fail too, each at its own missing rule, and all six stay red with card 414's stand-in applied. `neighbours_kept` is a control and passes on the base. Positive control: all seven pass on two uncommitted stand-ins with different wording, both on top of card 414's stand-in, and the first also passes in the Codex worker sandbox. Card 414's own test stays green on it. Forty mutants of the first, at least two for each case, each turned red exactly the cases they should: rules dropped, reversed, moved to the end of the file or put in a comment. Author scratch, not committed: `si426.py`, `alt426.py`, `mut426.py`, `mut426.log`.
- **Regression list:** Twenty-three existing smokes read, copy or scan the two skills, the skills tree or every smoke. All exited 0 on the base (`base414.log`, `base400.log`, `base-extra.log`) and on the first stand-in (`sn426.log`), author scratch, not committed, with one exception. `session-start-escalations-smoke.sh` missed its 1 second limit once on the stand-in, by 9 milliseconds, on a busy host. It then passed twice on each tree. They cover the Checks of the last five cards that landed on each skill (398, 377, 373, 372 and 247; 398, 377, 371, 370 and 337) wherever those Checks read the skill. The Checks here are the twelve nearest to the change. The other eleven are left out for these reasons. `prep-meter-passive`, `readiness-headroom`, `session-start-escalations` read a passage or a file this card does not touch. `tick-headroom`, `vendor-staleness`, `ledger-recurrence-event` and `lesson-lookup-and-ledger-guard` scan the skills tree for something else. `smokes-read-a-fixture-ledger`, `offline-smoke-discovery`, `negated-assertions` and `no-operator-dotfiles` scan every smoke, and matter only for the new test file, which is fixed before dispatch. Every other frozen smoke is excluded because a search found no read of these files in it. They are not named one by one, and this card gives no full-suite baseline; that is a recorded gap, as on the other wording cards of this batch.
- **Residual risk:** The test finds elements and place, not meaning, so criterion 5 gives meaning to the verifier. A card older than the last five on a busy file can still hold the one test that breaks. "Regression rehearsal" is the wider net for that.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, mutants, regression rehearsal, strict lint and card-test ran. This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- `scripts/card-lint.sh`: the warning that lists missing neighbours is card 427.
- `templates/stage-card.md`, `templates/verifier-prompt.md` and `templates/worker-prompt.md`.
- `skills/autometta-run-design/SKILL.md`, and a file that one build clone changes and a card in another relies on.
- Running timed Checks ten times on the base before a card requires them.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker and verifier pair, from 1.5M measured for card 374 (skill wording, same pairing, similar size). First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, exit status and last output line for each. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside Scope fails acceptance.

## Family-specific notes

Everything runs offline. No Check needs the process table.
