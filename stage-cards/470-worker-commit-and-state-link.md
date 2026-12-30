# Stage card 470: Strict lint refuses a card that tells the worker to commit, and scope criteria leave out the state link

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/470-worker-commit-and-state-link
- **Source:** Weekly review, 27 December 2026. The operator approved both proposals that day: "All as recommended (Recommended)".
- **Proposal:** P-20261225-625d
- **Also closes:** P-20261225-91a3
- **Capabilities:** orchestration, card-authoring
- **Dispatch:** serial
- **Path claims:** scripts/card-lint.sh, templates/stage-card.md, skills/autometta-card-review/SKILL.md, scripts/worker-commit-and-state-link-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Astra 6.3 at medium effort for one narrow lint reader and two passages. The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), which answers the frontier-tier note. Opus 5.6 checks from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at 0d633f21; findings folded in

## Surfacing concern

- Cards 224 and 225 of emergence-lab said "Commit the code before the envelope." The worker prompt forbids any Git mutation, and the tick commits on PASS. Each worker had to choose which to obey. Lint said nothing.
- Criterion 3 of research-sweeper card 06 asked that the Git status name exactly five paths. A run worktree also lists the harness's own untracked `state` link. The Codex worker had finished, but returned `partial` because of that sixth path. The verifier read past it.

## Objective

Strict lint refuses a card whose instructions tell the worker to commit, and both places that show an author how to word a scope criterion give commands that leave out the harness's `state` link.

## Inputs (read these in your own context)

- `scripts/worker-commit-and-state-link-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lint.sh`: `sections_from`, `section_content`, `inline_code_spans`, `index_step` and `lint_card`.
- `templates/stage-card.md`: the comment under Acceptance criteria.
- `skills/autometta-card-review/SKILL.md`: step 5 of the interview, "Claims closure".

## Deliverables

1. `scripts/card-lint.sh`: a `worker-commit` finding, by the tables under Constraints.
2. `templates/stage-card.md`: the comment under Acceptance criteria says that a criterion naming exact paths leaves out the harness's own `state` link, and gives the two commands below. It adds that they leave out everything under `state/`, so a card with a deliverable there names those files separately.
3. `skills/autometta-card-review/SKILL.md`: step 5, "Claims closure", says the same.

The two commands are `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`.

## Constraints

**What is read.** Prose under `Constraints`, `Dispatch envelope`, `Family-specific notes` and any `##` heading that starts with `Re-brief`. Fenced blocks and HTML comments are not read. A paragraph or list item is joined over its lines, then split into sentences at `.`, `!`, `?`, `;` or `:` followed by white space. Bold markers are ignored. Case does not matter.

**What tells the worker to commit.** The tables and the word lists are the whole rule. A word outside a list is no match.

| Form | Words | Example |
| --- | --- | --- |
| "Commit" opens the sentence, or follows an opening "Then" or "Please". It stands alone, or before a listed word or a code span | the, your, all, both, every, each, it, them, what, only, this, these, those, any, everything, code, changes, work, files, before, after, on, when, once, with, as, and, then, to, atomically | "Commit the code before the envelope.", "Commit `package.json` with the change.", "Run the Checks; commit." |
| "commit" follows a comma, "and", "or" or "then", and stands before a listed word | the, your, all, both, every, each, it, them, what, only, this, these, those, any, everything | "Run the Checks and commit the result." |
| "worker" or "workers", a listed word, then "commit". "then" or "also" may stand before "commit" | must, should, may, can, will, to | "The worker must commit the code." |
| "The worker commits" opens the sentence | | "The worker commits the code." |
| "Run" and a `git commit` command open the sentence, or follow an opening "Then" or "Please" | | "Run `git commit -am done`." |

**What does not, although a form above matches.**

| Form | Words | Example |
| --- | --- | --- |
| A listed word before the match in the sentence | no, not, never, cannot, without, nor, neither, and any word that ends in "n't" | "Do not tell the worker to commit." |
| A listed actor, singular or plural, before the match | orchestrator, operator, parent, tick, harness, verifier, fixer, referee, lead | "On PASS the orchestrator will stage and commit the code." |
| "by the" or "through the" and a listed actor, after the match | the same | "Commit the evidence by the orchestrator after PASS." |
| The code span after "Commit" is a commit hash, 7 to 40 hexadecimal digits | | "Commit `50a58a77` corrected those lines." |

Also:

- A card gets at most one such finding. It names the section, and says "the tick commits on PASS".
- Every other finding and note stays as it is, and so does the existing scope text in the template and the skill. Add to it, in one to three sentences each.
- Nobody edits the frozen test.

## Checks

- red: bash scripts/worker-commit-and-state-link-contract-smoke.sh
- green: bash scripts/worker-commit-and-state-link-contract-smoke.sh negations actors other_words commands
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-lint-checks-contract-smoke.sh
- green: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/lint-reader-follow-ups-contract-smoke.sh
- green: bash scripts/lint-nested-commands-contract-smoke.sh
- green: bash scripts/neighbour-checks-contract-smoke.sh
- green: bash scripts/digest-pins-contract-smoke.sh
- green: bash scripts/measured-basis-contract-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-template-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh
- green: bash scripts/receipts-for-deliverables-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh
- green: bash scripts/card-review-interview-guidance-contract-smoke.sh
- green: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh

## Acceptance criteria

The worker and the verifier each run every Check from the checkout root. Each exits 0 after the change. Named cases belong to Check 1.

1. **An instruction to commit is refused (P-20261225-625d).** `sections`, and one case for the rows of the first table and each listed word: `opening`, `joined` and `worker`. `exceptions_are_narrow` keeps an exception to the commit it covers.
2. **Nothing else is.** `negations` and `actors` for the second table and each listed word, `other_words` for the rest, and every Check after the second exits 0.
3. **Scope criteria leave out the state link (P-20261225-91a3).** `guidance` for the two passages, `commands` for what the two commands list in a plain repository with a `state` link. The verifier prompt already covers the link itself and the rest of what the harness does to `state/` in a run worktree. The verifier reads both passages and confirms that they are true and contradict nothing around them.
4. **Scope.** The verifier runs `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'` in the run worktree, new files included. Only the files under Path claims changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/worker-commit-and-state-link-contract-smoke.sh`
- **Assertions digest:** `sha256:794407b53dd32b882589d0cc29f7e834499f66167765a2c9f61dc98ec55af885`
- **Oracle proof:** Red was proved at `8aa16f45`: Check 1 exits 1. First failure, `sections: reported form: expected one worker-commit finding, got []`. `opening`, `joined`, `worker`, `exceptions_are_narrow` and `guidance` are red too, `guidance` because the template does not give the first of the two commands. `negations`, `actors`, `other_words` and `commands` are controls and pass (Check 2). All ten pass on a disposable stand-in. Thirty-six altered stand-ins, each breaking one rule, each turned the case that covers the rule red (`mut470.log`). Over 1,530 real cards from this machine's repositories the stand-in refuses 17, each of which does tell the worker to commit, and no Autometta card. The logs and the stand-in are author scratch, not committed.
- **Regression list:** Every other Check exits 0 on the stand-in, and so do 25 more smokes that read the three changed files (`reg470b.tsv`, author scratch).
- **Residual risk:** Lint reads the listed forms only. "Run the suite, commit, and write the envelope" and an instruction under Deliverables pass, the second because deliverables often describe a script that commits.
- **Preparation receipt:** Harness card. Seat check: no Check needs the process table, the network or a browser. This card amends no frozen test. Usage and the cold read are recorded by the parent.

## Out of scope

- The worker prompt, the verifier prompt and what the tick commits.
- The text of the `scope-base` finding.
- Cards already queued or landed.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.5M cache-inclusive tokens per worker/verifier pair, from 4,445,068 tokens measured for the worker and verifier of card 462, one reader in the same script. Its one fixer round took 2,273,536 more. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

The worker and the verifier each run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is `stage-cards/470-worker-commit-and-state-link.md` inside the tree under test (the run worktree) and FILE is outside the deliverables, and repeat the same call while it exits 3. Record the revision and, for each Check, the command, exit and result line. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Everything runs offline in temporary repositories.
