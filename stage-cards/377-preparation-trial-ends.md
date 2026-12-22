# Stage card 377: The preparation trial ends and its rule is settled

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/377-preparation-trial-ends
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261222-4fbb
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 371-card-review-claims-scope-and-replay, 373-oracle-browser-timing-and-ports, 374-run-design-batch-preparation
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 edits three skills and one named frozen test to a closed table. Opus 5.6 verifies from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `d513732`; findings folded in at `d786401d`: helper and case changes separated with the case count, the red to be proved again after cards 370 to 373, and named proof files. The frozen block has not changed since.
- **Scope:** skills/autometta-card-review/SKILL.md, skills/autometta-oracle/SKILL.md, skills/autometta-run-design/SKILL.md, scripts/preparation-trial-contract-smoke.sh, stage-cards/247-preparation-trial.md, scripts/preparation-tiers-contract-smoke.sh

## Surfacing concern

Card 247 opened a two-week preparation trial on 8 December 2026. It ended on 22 December. The proposal reports 249 stages, a first-attempt pass rate of 79.9 per cent and card or oracle defects at 8.0 per cent, so neither rollback line was crossed. A recount of the tally at carding gives 199 first-attempt passes and 20 defects in 249 stages, which agrees. On ordinary cards 27 of 35 passed first time with a cold read and 30 of 43 without one.

At `b6d23b26` three skills still describe a running trial: the "Preparation trial" section of card review, step 8 of the oracle skill and the first sentence of run design's spend plan. The first still bars new card-time checks and still carries a rollback instruction.

The operator approved the change on 22 December 2026 ("okay gow with your recomednations and can yuo please fix all the issues"). The recommendation was to keep the steps optional and card the formal end.

## Objective

The three skills state one settled rule, with no trial: full preparation on harness and UI cards, and the cold read, regression rehearsal and claims closure optional on ordinary cards.

## Inputs (read these in your own context)

- `scripts/preparation-tiers-contract-smoke.sh`, this card's frozen test. Read it, do not edit it.
- `scripts/preparation-trial-contract-smoke.sh` and `stage-cards/247-preparation-trial.md`: the frozen test this card amends, and its owner.
- `skills/autometta-card-review/SKILL.md`: "Preparation trial".
- `skills/autometta-oracle/SKILL.md`: Procedure, step 8.
- `skills/autometta-run-design/SKILL.md`: section 5, first paragraph.
- `stage-cards/206-stacked-start.md`: its two Amendment sections, for the form of an amendment note.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `skills/autometta-card-review/SKILL.md`: replace the section "Preparation trial" with "## Preparation by card tier", in the same place.
   - Keep the three tier definitions, the sentences that make each of the three steps optional on ordinary cards, the precedence paragraph with its three links, the gates every card still requires, the fresh chat for each batch and the preparation receipt naming the steps that ran. Reword only what mentions the trial.
   - Say that full preparation is required on harness and UI cards. Use the word "required" in the same sentence as both tiers: this card's test and card 247's retained case both accept it.
   - Remove the trial's length, start and end dates, the measures and rollback paragraph, and the sentence that bars new card-time checks.
2. `skills/autometta-oracle/SKILL.md`, step 8: keep the sentence that asks for a cold read "by default" as it is, and say in one sentence that the cold read is optional on an ordinary card. Remove the trial. Any link points at the new heading.
3. `skills/autometta-run-design/SKILL.md`, section 5: size preparation by card tier, pointing at the card-review section. Remove the trial. Keep the sentence on ordinary cards.
4. `scripts/preparation-trial-contract-smoke.sh`: the amendment below, and nothing else in the file.
5. `stage-cards/247-preparation-trial.md`: record the new digest on its `Assertions digest` line, alone on the line, and append "## Amendment, 22 December 2026" naming card 377, P-20261222-4fbb, the operator's approval, each changed expectation, and the digest before and after.

### Authorised amendment of card 247's frozen test

Owner: `stage-cards/247-preparation-trial.md`. Digest before: `sha256:e0ecb53bdb683f727c2328a6b6ae9db3b62b2482a15ffff5d5fccb9d73661841`. This card authorises these changes and no others. The block has seven cases before and seven after: four are unchanged, two change and one is replaced.

Helper changes:

| Helper | Old | New |
|---|---|---|
| `trial_section`, used by five cases | finds a card-review heading matching `trial` | finds the heading "Preparation by card tier" |
| names and failure messages | name the trial section | may name the tier section |

Case changes:

| Case | Old expectation | New expectation |
|---|---|---|
| `tiers_defined`, `optional_steps`, `deterministic_gates`, `kept_rules` | as frozen | unchanged |
| `batch_rules` | fresh chat, receipt naming the steps, and "no new card-time check" | fresh chat and receipt as frozen; the third is removed |
| `dates_and_thresholds` | two weeks, cutover, a Trial start line, 20 and 65 per cent, roll back, first-attempt | replaced by `trial_ended`: the section carries no "trial", no length or ISO date, no rollback, no 20 or 65 per cent, and no bar on new card-time checks |
| `other_skills_follow` | oracle step 8 has "ordinary" and "trial"; run-design section 5 has "ordinary" and "trial" | oracle step 8 has "ordinary" and "optional" and no "trial"; run-design section 5 has "ordinary" and "tier" and no "trial" |

The worker makes this amendment. The oracle skill's "Superseding frozen assertions", landed by card 373 after this card was assigned, says the orchestrator does so before queueing. This card keeps the assigned route: the table is closed, card 247's test stays green until the skills change, and criterion 6 has the verifier compare it row by row. In that section's terms, every row marked as frozen or unchanged is `carried forward` and the rest `moves`.

## Constraints

- Only the Scope files change, and this card's own frozen test does not.
- No retained expectation in card 247's test is loosened, skipped or made conditional.
- Do not weaken the settled rule: no step becomes optional on a harness or UI card.
- Leave the file name of card 247's test and the rest of that card as they are.
- Leave reviews, facts and ledger entries that describe the trial alone. They are history.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/preparation-tiers-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh
- red/green after 374-run-design-batch-preparation: bash scripts/run-design-batch-preparation-contract-smoke.sh
- green: bash scripts/card-time-check-updates-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/run-design-modes-contract-smoke.sh

## Acceptance criteria

Seat for criteria 1 to 4: both. Command: `bash scripts/preparation-tiers-contract-smoke.sh CASE`, exit 0.

1. P-20261222-4fbb, the trial is gone: case `trial_removed`. No file under `skills/` or `templates/` names the preparation trial, and the tier section carries no date, length, threshold, rollback or bar on new checks.
2. P-20261222-4fbb, the rule is settled: cases `tiers_and_steps` and `pointers`. The three tiers, the optional steps, the harness and UI requirement, the precedence and the every-card gates are in card review; the other two skills follow it, and their links resolve.
3. Card 247's test is amended and recorded: case `owner_amended`. Its digest matches its card, the note names both digests, and it passes.
4. Card 247's test still bites: case `owner_keeps_its_teeth`. It fails on each of thirteen damaged copies of the skills.
5. Both seats run every other Check and each exits 0.
6. The verifier runs `git diff <dispatch-base-sha>` with the recorded SHA and compares the change to `scripts/preparation-trial-contract-smoke.sh` with the amendment table, row by row. A change the table does not list fails the stage. The verifier also confirms that only the Scope files changed.

## Contract test

- **Test file:** `scripts/preparation-tiers-contract-smoke.sh`
- **Assertions digest:** `sha256:2c36ce945629adc0cfd1c8eb88cd930dd89a551343283f13a31ba863d97a9d41`
- **Oracle proof:** Proved again on 22 December 2026 at `b6d23b26`, which holds landed cards 370 to 374. There the test exits 1 at `trial_removed: skills/autometta-card-review/SKILL.md still names the preparation trial`. Run alone, `tiers_and_steps` and `owner_keeps_its_teeth` fail at the missing "Preparation by card tier" section and `owner_amended` at "card 247's smoke still carries its trial expectations". `pointers` is a regression guard and passes. A throwaway stand-in of the three skill edits and the amended test built on that base passed all five cases, and card 247's amended test passed. Seventeen mutants each failed at their own case: trial start or rollback kept, a step optional on every tier, the harness and UI requirement dropped or negated, precedence lost, a dangling link, a digest not re-recorded, no amendment note, and an amended test with a case emptied or dropped. Author scratch, not committed: `apply377.py` (stand-in), `mut377.py`, `mut377-landed.log`, `regress377-landed.log`.
- **Residual risk:** Cards 370 to 374 left the trial section, oracle step 8 and the first paragraph of run-design section 5 as they were at `bd5202ad`. Criterion 6, not the test, catches an unlisted edit to card 247's block.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in, mutants and regression rehearsal done. The parent records the cold read and usage.

## Out of scope

- Any new preparation step or card-time check.
- Renaming `scripts/preparation-trial-contract-smoke.sh`, or changing `scripts/card-lint.sh`.
- The other wording that cards 370 to 374 add to these skills.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker and verifier pair, from 2.1M measured for card 337 (three skills, same pairing) plus the amendment. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, exit status and output for each. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block of this card or a change outside scope fails acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

The authorised amendment of card 247's block is in scope and is judged by criteria 3, 4 and 6.

## Family-specific notes

Everything runs offline on copies in a temporary directory. No Check needs the process table.
