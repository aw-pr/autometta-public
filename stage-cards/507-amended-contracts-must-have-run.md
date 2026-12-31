# Stage card 507: An amended contract has run before its card is admitted

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/507-amended-contracts-must-have-run
- **Source:** Harness review, 31 December 2026. Operator, asked to say "yes to all" to the four recommended decisions: "yes lets do all those". On the batch plan the same day: "Yes to all please and take your recomednations".
- **Proposal:** P-20261230-be9d
- **Capabilities:** orchestration
- **Depends on:** 506-run-checks-verb
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** scripts/card-lint.sh, skills/autometta-run-design/SKILL.md, skills/autometta-card-review/SKILL.md, scripts/amended-contracts-must-have-run-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at medium effort for one lint finding with its grammar settled below and two passages of guidance. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, read-only at 334ff67c, no blockers and no gaps

## Surfacing concern

Card 97 in cat-herdr was queued with this in its evidence: "the amended 91 and 93 were compiled and not run". The amended 93 was broken by the card's own change, and so were tests in the unit suite that the card did not list. That cost a worker attempt, a verifier and a referee's park. Another card in the batch had to be re-frozen after its first worker failed. The author had written the gap down, and nothing stopped the card.

## Objective

Guidance holds a card back until every contract it amends, and the repo's unit suite, has run on the merged stand-ins. Strict lint refuses a card whose own evidence says one was not run.

## Inputs (read these in your own context)

- `scripts/amended-contracts-must-have-run-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lint.sh`: `sections_from`, `inline_code_spans`, `instruction_paragraphs`, `instructs_commit`, `worker_commit_section` and where `lint_card` calls it.
- `skills/autometta-run-design/SKILL.md`: section 1, step 4.
- `skills/autometta-card-review/SKILL.md`: "Regression rehearsal".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/card-lint.sh`: the finding `unrun-amendment`, by the table below. Its message quotes the words it read, and says to run the test on the merged stand-ins or to name the operator's coverage exception in the same sentence.
2. `skills/autometta-run-design/SKILL.md`, section 1, step 4, beside the merged stand-ins: admit no card until every contract it amends, and the repo's unit suite where there is one, has run on them. Compiling a contract or applying its patch is not a run. Record each command and result on the card. Only an authorised coverage exception lifts this.
3. `skills/autometta-card-review/SKILL.md`, "Regression rehearsal": the same rule in two or three sentences, naming the lint finding.
4. `scripts/amended-contracts-must-have-run-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

| Part of the rule | What counts |
| --- | --- |
| Sections read | Those whose heading begins `Contract test`, `Review evidence` or `Amended frozen contracts`. No other section, so a history of an earlier attempt is left alone |
| Text ignored | Fenced blocks, HTML comments, and words inside double quotes. A code span counts only as a name |
| Unit | One clause. A sentence is split at a semicolon or colon, at a comma unless a number or a code span follows it, at `but`, `while`, `though`, `although` and `whereas`, and at `and` before `the`, `its`, `no`, `every`, `all` or `other`. A paragraph's lines are joined first |
| What was not run | `amended`, or `amended frozen`, followed by contract, test, smoke, case, assertion, oracle, a card number or a code span. Or `unit suite`, `unit test suite` or `unit tests` |
| The admission | `not run` or `never run`, with an optional `yet` or `been` inside, then the end of the clause, or `yet`, `because`, `for`, `before`, `together`, or `on` or `against` a stand-in |
| A finding | A clause with both, unless its sentence contains `coverage exception` |

So these pass: `not run on the base`, `not run in the Codex sandbox`, a neighbour or live smoke that was not run, and amended wording rather than an amended test. Case does not matter. Precision comes before reach: an odd wording that slips through is accepted.

## Constraints

- Every other finding, note, exit status and the `--json` shape stay as they are.
- `scripts/add-stage.sh` does not change. Lint is the only gate this card adds.
- No date limits the rule.
- Use plain `rm` with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/amended-contracts-must-have-run-contract-smoke.sh
- green: bash scripts/amended-contracts-must-have-run-contract-smoke.sh accepts
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-lint-checks-contract-smoke.sh
- green: bash scripts/worker-commit-and-state-link-contract-smoke.sh
- green: bash scripts/regression-rehearsal-contract-smoke.sh
- green: bash scripts/run-design-batch-preparation-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/guidance-where-the-reader-meets-it-contract-smoke.sh
- green: bash scripts/strong-seating-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The admission is refused.** `refuses`, `every_word` and `strict_only`: the real note word for word and eight others, each with that finding and no other, then each word the table lists.
2. **Honest notes pass.** `accepts`: eighteen notes, most of the kinds landed cards carry. Check 2 is green on the base as well.
3. **The guidance holds admission.** `guidance`, and the verifier reads both passages against deliverables 2 and 3.
4. **Nothing else moves.** Checks 3 to 10, and the verifier reads the diff of `scripts/card-lint.sh` against the table.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed.

This list is the whole of the criteria. A wording the table does not settle goes in `additional_findings`, with its reproduction.

## Contract test

- **Test file:** `scripts/amended-contracts-must-have-run-contract-smoke.sh`
- **Assertions digest:** `sha256:dd8e2390aad9166361b5a88df1a54836113071bf7e19a5bdb200257939dc71a2`
- **Oracle proof:** At `a0b780d3` Check 1 exits 1. First failure, `refuses`, on the real note: `findings [], not one unrun-amendment`. `every_word`, `strict_only` and `guidance` are red too, each for its own missing piece, and `accepts` passes there as the control. All five pass on a disposable stand-in. Thirty-three single changes to it each turned a case red, at least one for every row of the table and every piece of the guidance. One more stayed green because it changes nothing: a pattern for `unit tests` already matches `unit test suite`, so the words need no pattern of their own. Author scratch, not committed.
- **Precision, measured:** The finished rule read 810 cards on 31 December 2026: every card in this repo, 288 of them dated December, and those of cat-herdr, emergence-lab and cyber-ledger. It found two, both true: cat-herdr 97, and cat-herdr 98 with the same note about 95 and 96.
- **Residual risk:** Lint reads what an author admits. A card that says nothing passes, and the guidance and the cold read are what remain.
- **Preparation receipt:** Harness card. Base red, stand-in and altered stand-ins recorded. Checks 1 to 10 each exit 0 on the stand-in, run one at a time. Wider regression rehearsal, on the merged stand-ins of cards 506, 507, 508 and 513: stopped at 70 of 118 smokes, all exit 0; the parent runs the full suite on the merged result. card-test: run by the parent on the admission commit.

## Out of scope

Running the amended contracts from lint or `card-test`. Finding amendments by digest. Cards already queued.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair. 470-worker-commit-and-state-link, one lint finding with guidance, took 1.8M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq and Python 3. Every fixture card and home is disposable. No network or live credentials.
