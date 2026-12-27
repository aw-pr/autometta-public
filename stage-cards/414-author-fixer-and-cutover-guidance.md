# Stage card 414: Five lessons reach the author, the attending chat and the fixer where they act

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/414-author-fixer-and-cutover-guidance
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return." The card first asked the operator two questions: whether a worker may edit an earlier card's frozen block under an amendment the new card names, and whether every card must show each frozen case passing once before its digest is recorded. The operator answered on 23 December 2026: "yes to both on 431, and run 402 and 413 as recommended". 431 was a working number for these two questions, which stay in this card.
- **Proposal:** P-20261218-aa3e
- **Also closes:** P-20261222-9b86, P-20261223-1afa, P-20261223-67e0, P-20261223-dc84
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Dispatch:** serial
- **Depends on:** 419-routine-share-shows, 375-card-lint-checks
- **Scope:** skills/autometta-oracle/SKILL.md, skills/autometta-card-review/SKILL.md, skills/yolo/SKILL.md, templates/stage-card.md, templates/fixer-prompt.md, scripts/author-fixer-and-cutover-guidance-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 adds a few sentences to three skills and two templates against a frozen test. Opus 5.6 reads them for meaning from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `8d5f96ea`. It found an under-specified cutover rehearsal, two earlier sentences that contradicted the new rules, and an amendment record the test checked only in part. All are folded in by the commit that adds this line. Card 419, card 375 and the scratch receipts were out of its reach.

## Surfacing concern

- **P-20261218-aa3e.** Market-emergence card 03 compared a hand-written key list with sorted keys, and the list was not in sorted order. No implementation could pass. Strict lint, the red on the base and card-test all passed. It cost a worker attempt, a FAIL, a referee round and a second verification. Its author knew that it had no positive control, because a prerequisite had not landed, and recorded that as a note. Oracle step 6 says "Base red and assertion review are the default proof".
- **P-20261222-9b86.** "Superseding frozen assertions" says that the orchestrator amends an earlier test before queueing and that a worker never edits a frozen block. Amending first leaves `dev` red until the new card lands. Cards 359, 364 and 377 had the worker do it instead, each with a closed list, both digests and an `owners` case. Card 377 had to explain why it departed from the skill.
- **P-20261223-1afa.** Promo-flow-review card 123's frozen test intercepts a route and never removes the handler. A late prefetch reached it after the page had closed and failed one worker run whose assertions had passed.
- **P-20261223-67e0.** A chat committed `b9c607fe` to live `dev` while two build clones held unlanded cards. It conflicted with card 369's text and nobody knew until the cutover was rehearsed, hours later.
- **P-20261223-dc84.** On promo-flow-review stage 120 the fixer repaired one criterion and reran the other, a timeout under load, which did not recur. It reported that only inside the first criterion's sweep. Collection refused the round with `missing failed criteria 8`, at a cost of 19 minutes and about 2.35M tokens. Round 2 gave criterion 8 its own entry and was collected. The prompt asks for a red reproduction for each failed criterion and does not say what to write when there is none.

At `7c1cc006` none of the five is met.

## Objective

Each of the five readers meets the rule at the step where it would have prevented the loss.

## Inputs (read these in your own context)

- `scripts/author-fixer-and-cutover-guidance-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- `skills/autometta-oracle/SKILL.md`: "Keep proof proportional", Procedure steps 5 to 7, "Browser cases", "Superseding frozen assertions" and "Done when".
- `skills/autometta-card-review/SKILL.md`: "Preparation must earn its cost", "Preparation by card tier" and section 2.
- `skills/yolo/SKILL.md`: "Standing authority", "Deciding alone" and "Hard stops".
- `templates/fixer-prompt.md`, `schemas/fix-envelope.json`, and the comment above `Oracle proof` in `templates/stage-card.md`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

The wording is the worker's, within one to five sentences a rule. The test looks for the elements of each rule in three consecutive sentences.

| # | File and place | Rule | Case |
|---|---|---|---|
| 1 | `skills/autometta-oracle/SKILL.md`, Procedure step 6 | Before the digest is recorded, every frozen case has passed once against a positive control. The smallest will do: a stub, a throwaway conforming build, or a stub of a missing prerequisite. A red on the base does not show that a case can pass. This replaces "Base red and assertion review are the default proof" and the sentence after it, and the step's heading if it no longer fits. | `positive_control`, `old_default_gone` |
| 2 | `skills/autometta-card-review/SKILL.md`, section 2 | A case with no positive control, such as one waiting until a prerequisite lands, is an open decision for the operator and never a note. | `missing_control_is_a_question` |
| 3 | `skills/autometta-oracle/SKILL.md`, "Superseding frozen assertions" | A worker never edits its own card's frozen block. It may edit an earlier card's block only under an amendment that the new card names: the earlier card, its test and the old digest, every assertion that moves with its old and new expectation, and that no others may. The description at the top of the file, "the worker never authors or edits the frozen block", now speaks of its own card's block. The new card freezes an `owners` case that checks the new digest, and the verifier compares the diff with the list. The orchestrator still decides what is superseded, before queueing. | `named_amendment`, `no_other_edit` |
| 4 | The same section | The rule that an amended test stays red until the new card lands now applies where the orchestrator amended it before queueing. | `no_other_edit` |
| 5 | `skills/autometta-oracle/SKILL.md`, "Browser cases" | A test that intercepts a route calls `page.unrouteAll({ behavior: 'ignoreErrors' })` before the case ends, because a late prefetch can reach a closed page. | `route_teardown` |
| 6 | `skills/yolo/SKILL.md`, "Deciding alone", in the list | In a build clone whose branch will later merge into a live branch, rehearse that merge after each landing and once more just before the cutover, because the live branch can move after the last landing. Fetch the live branch, check it out in a detached throwaway worktree, and merge the build branch into it with `git merge --no-commit --no-ff`; `--no-commit` alone still fast-forwards. Tell the operator of a conflict then, with the files. Never resolve or commit it. | `cutover_rehearsal` |
| 7 | `templates/fixer-prompt.md`, before "This dispatch" | "For each failed criterion, reproduce the failure before editing" stays the default and names this exception beside it. Every failed criterion has its own entry in `criteria`, even one that does not reproduce. For that entry `red` holds the command and says that it did not reproduce, with the number of attempts and the host load; `swept` holds the same command on the dispatch base, or why it was not run there; `green` holds the last run on the candidate. | `unreproduced_criterion` |

Three passages that would contradict rule 1 change with it, in case `old_default_gone`:

8. `skills/autometta-card-review/SKILL.md`: the sentence in "Preparation by card tier" that begins "Every card still requires" also names a positive control. The first paragraph of "Preparation must earn its cost" does too.
9. `skills/autometta-oracle/SKILL.md`, "Done when": every case has passed once against a positive control, or an authorised exception names those that have not.
10. `templates/stage-card.md`, the comment above `Oracle proof`: "Add positive proof if a named risk on the card calls for it" becomes an instruction to name the positive control.

## Constraints

- Guidance only. No script, schema, lint or gate changes, and no promise of one.
- The exception in oracle step 6 stays: the operator may accept a bounded attempt before complete proof, recorded as a coverage exception. So does the rule in "Keep proof proportional" that a larger test or reference implementation needs a named risk first. A positive control is the small thing that rule leaves room for. Case `exception_kept`.
- The form in rule 7 fits `schemas/fix-envelope.json` as it stands, with no new key. Case `form_is_collected`.
- Rule 6 is a check, not an authority: it lets nobody resolve a conflict, move a live branch or push. Card 271's test pins the bullets of "Standing authority" and the table in "Deciding alone", so both stay as they are.
- Every other line of the five files stays as it is.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh
- green: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh exception_kept
- green: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh form_is_collected
- green: bash scripts/oracle-fixture-controls-contract-smoke.sh
- green: bash scripts/oracle-browser-timing-and-ports-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/regression-rehearsal-contract-smoke.sh
- green: bash scripts/preparation-tiers-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh
- green: bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh
- green: bash scripts/card-review-interview-guidance-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/yolo-park-card-defect-contract-smoke.sh
- green: bash scripts/escalations-and-yolo-guidance-contract-smoke.sh
- green: bash scripts/fixer-collection-refusal-reason-contract-smoke.sh
- green: bash scripts/fixer-dispute-evidence-contract-smoke.sh
- green: bash scripts/prompt-scratch-and-scope-contract-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh
- green: bash scripts/card-template-smoke.sh
- red/green after 419-routine-share-shows: bash scripts/routine-share-shows-contract-smoke.sh
- red/green after 375-card-lint-checks: bash scripts/card-lint-checks-contract-smoke.sh

## Acceptance criteria

Seat for criteria 1 to 6: worker and verifier, from the checkout root, one command at a time. Criteria 1 to 5 are judged by Check 1, which exits 0, in the cases named. Baseline: all of those cases are red.

1. **A frozen test that nothing can pass is caught before queueing (P-20261218-aa3e).** `positive_control`, `missing_control_is_a_question` and `old_default_gone`.
2. **The skill says who may amend a frozen block, and how (P-20261222-9b86).** `named_amendment` and `no_other_edit`.
3. **A browser case removes its route handlers (P-20261223-1afa).** `route_teardown`.
4. **A cutover conflict is known at the landing that causes it (P-20261223-67e0).** `cutover_rehearsal`.
5. **A fixer can report a failure that does not reproduce (P-20261223-dc84).** `unreproduced_criterion`.
6. **Nothing beside them is lost.** Every other Check exits 0. `exception_kept` and `form_is_collected` pass before and after.
7. **They say what the table says.** The verifier quotes each added or changed passage beside its row. Both sentences of Deliverable 8, and Deliverables 9 and 10, are among the passages to quote; the first paragraph of "Preparation must earn its cost" has no case of its own. For rule 3 the verifier confirms that the amendment record names the earlier card, its test, the old digest and each assertion's old and new expectation, and for rule 6 that the build branch is merged into the live one and not the reverse. A passage that carries the words and says something else fails. So does one that contradicts "Keep proof proportional", the yolo "Hard stops" or `schemas/fix-envelope.json`.
8. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Scope changed, and in them only the passages the Deliverables name.

Criteria 7 and 8 are the whole of the verifier's own judgement. Anything further goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/author-fixer-and-cutover-guidance-contract-smoke.sh`
- **Assertions digest:** `sha256:57cbb75b4fe13eb222415afb83823a7988d159b6937f8eeb97f9664a7328bc54`
- **Oracle proof:** Red was proved on the base without its prerequisites. Card 419, which edits step 4 of the yolo start check, and card 375, which edits two other comments in `templates/stage-card.md`, had not landed. With uncommitted stand-ins for both applied and this card's change absent, the same eight cases are red. With all three, every Check exits 0 (`stfull2.log`). At `7c1cc006`, Check 1 exits 1. First failure: `positive_control: oracle step 6: no three consecutive sentences carry the rule`. The other seven cases under criteria 1 to 5 fail too, each at its own missing rule or at the old wording it must replace. `exception_kept` and `form_is_collected` are controls and pass on the base. Positive control: all ten pass on two uncommitted stand-ins with different wording, the first also in the Codex worker sandbox. Forty-nine mutants of the first, at least two for each case, each turned red exactly the case they should: rules dropped, reversed, moved to the end of the file or put in a comment. Author scratch, not committed: `standin414.py`, `alt414.py`, `mut414.py`, `mut414.log`, `stfull2.log`.
- **Regression list:** Fifty-eight existing smokes read, copy or scan the claimed files or the skills tree, drive a fixer dispatch or its collection, or scan every smoke. All exited 0 on the base (`base414.log`, `base400.log`, `base-extra.log`) and all exit 0 on the final form of the first stand-in, with the stand-ins for cards 419 and 375 beneath it (`stfull2.log`), author scratch, not committed. The Checks are the seventeen nearest to the change. The first draft of rule 6 added a bullet to "Standing authority" and turned `yolo-start-checks` red, because card 271 pins that list; the rule moved to "Deciding alone". Every other frozen smoke is excluded because a search found no read of these files in it, so this card gives no full-suite baseline.
- **Residual risk:** The test finds elements and place, not meaning, so criterion 7 gives meaning to the verifier. Until the collector's own refusal names the form in rule 7, a fixer that ignores the prompt still loses a round.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, mutants, regression rehearsal, strict lint and card-test ran. This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- `scripts/lib/reassessment.py`: having the refusal reason name the form. `docs/dispatch-contract.md`: the sentence that the frozen lines are read-only to the worker. The other build clone owns both files, and the parent has the wording for the second. Until it lands, that sentence and rule 3 disagree.
- `templates/worker-prompt.md`, which is at its size limit. It tells every worker not to edit the frozen block of any contract test, so a card with a named amendment must say plainly that the amendment is the exception.
- A lint or card-test check for a positive control or for a route with no teardown.
- A check on the chat that edits live `dev` directly. The attending chat's rehearsal finds the same conflict.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker and verifier pair, from 1.5M measured for card 374 (skill wording, same pairing), with more files here. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, exit status and last output line for each. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside Scope fails acceptance.

## Family-specific notes

Everything runs offline. No Check needs the process table.
