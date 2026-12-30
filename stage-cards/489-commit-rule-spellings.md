# Stage card 489: Strict lint reads three more spellings of an instruction to commit correctly

## Metadata

- **Authored:** 2026-12-28
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/489-commit-rule-spellings
- **Source:** Weekly review, 28 December 2026. Operator, asked whether to approve the fourteen proposals listed by id: "yes approve those 14".
- **Proposal:** P-20261228-9d76
- **Capabilities:** orchestration, card-authoring
- **Path claims:** scripts/card-lint.sh, scripts/commit-rule-spellings-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Astra 6.3 at medium effort for three small changes to one lint rule. The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), which answers the frontier-tier note. Opus 5.6 checks from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 28 December 2026, at a5f6108d; findings folded in

## Surfacing concern

Since card 470, strict lint refuses a card that tells its worker to commit (`worker-commit`). Card 470's verifier found three spellings that it reads wrongly:

- `### Notes` with `Commit the code.` on the next line passes. `instruction_paragraphs` joins the heading to the text, so "Commit" no longer opens the sentence.
- "On PASS the `tick` will stage and commit the code." is refused, because an actor inside a code span is not seen.
- "Run git commit -am done." passes, because the rule knows the command only in backticks.

## Objective

Strict lint refuses the first and the third, and accepts the second.

## Inputs (read these in your own context)

- `scripts/commit-rule-spellings-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lint.sh`: `instruction_paragraphs` to `worker_commit_section`.
- `stage-cards/470-worker-commit-and-state-link.md`: the rule as it stands, under Constraints.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/card-lint.sh`: the three changes in the table under Constraints.
2. `scripts/commit-rule-spellings-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

Card 470's grammar stands. This table is the whole of the change to it.

| What | Rule | Stays as it is |
| --- | --- | --- |
| Heading | A line that opens with one to six `#` and then a space, or nothing, is a paragraph of its own. It ends the one before it and is no part of the one after it | One or two `#` and a space still open another section, as now. The heading's own text is read as now. Seven `#`, or a `#` followed by anything else, is not a heading |
| Actor in a code span | A code span whose whole text is one of card 470's listed actors, singular or plural, in any case, between single or double backticks, names that actor | Any other span is not an actor, `scripts/tick.sh` and `autometta tick` included. A negation inside a span is not seen. Longer runs of backticks are not covered, and either reading of them passes |
| Command without backticks | In the "Run" row, the command may stand without backticks. After it comes the end of the sentence, a comma, an option (a word that begins with `-`), or a word that may follow an opening "Commit" in card 470's first row | Any other word makes it a noun, as in "Run git commit messages through the reader." Card 470's exceptions apply to it as to every form |

- Every other finding and note stays as it is.
- Card 470 and its frozen test do not change.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/commit-rule-spellings-contract-smoke.sh
- green: bash scripts/commit-rule-spellings-contract-smoke.sh heading_read_as_before heading_quiet other_code command_quiet
- green: bash scripts/worker-commit-and-state-link-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-lint-checks-contract-smoke.sh
- green: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/lint-reader-follow-ups-contract-smoke.sh
- green: bash scripts/lint-nested-commands-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **A heading hides nothing (P-20261228-9d76).** `heading_told`, `heading_read_as_before` and `heading_quiet`.
2. **An actor in a code span is seen.** `actor_in_code` for each listed actor, `other_code` for spans that are not one.
3. **The command is seen without backticks.** `command_without_backticks` for each word that may follow, `command_quiet` for the rest.
4. **Nothing else moved.** Checks 3 to 8. The verifier also runs `scripts/card-lint.sh --strict stage-cards/*.md | grep ': worker-commit: '` on the candidate. It prints one line, for card 470, as on the base.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only files under Path claims changed.

These criteria are the whole list. Put anything further, another spelling included, in `additional_findings`.

## Contract test

- **Test file:** `scripts/commit-rule-spellings-contract-smoke.sh`
- **Assertions digest:** `sha256:149c2a178046579468467d43db63b4111647321f3ce863e5f8be8f590fcee5dc`
- **Oracle proof:** At `c9a50f9c` Check 1 exits 1. First failure, `heading_told: '### Notes\nCommit the code.': expected one worker-commit finding, got []`. `actor_in_code` and `command_without_backticks` are red too. The other four cases are controls and pass (Check 2). All seven pass on a disposable stand-in, and each of sixteen single changes to it turned only the case that covers it red. Over 1,824 distinct cards on this machine the stand-in refuses the same paragraphs as the base. Author scratch, not committed.
- **Residual risk:** The rule reads listed forms only. "Run git commit in the run worktree" passes, because "in" is not a listed word.
- **Preparation receipt:** Harness card. Every Check exits 0 on the stand-in, and so do eighteen more smokes that run strict lint or `card-test.sh`, left out of the Checks for their length. The rest that lint names came with earlier cards for a template or a skill, which this card does not touch. This card amends no frozen test. No Check needs the process table, the network or a browser. Usage recorded by the parent.

## Out of scope

- Card 470's own text. Lines 55, 60 and 61 match the rule, so strict lint still refuses that card. It has landed and is not linted again for queueing, and the approval covers one line only.
- Other spellings, and quoted text in general.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 1.8M cache-inclusive tokens per worker/verifier pair. Comparable: 470-worker-commit-and-state-link, which wrote this rule and two passages, measured 1,806,848 tokens on its first attempt. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit and the printed result line for each. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered frozen block fails acceptance.

## Family-specific notes

Bash, Git and Python 3. Everything runs offline in temporary repositories.
