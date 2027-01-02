# Stage card 505: Queueing takes a card-test receipt from another worktree

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/505-receipt-from-another-worktree
- **Source:** Harness review, 29 December 2026, P-20261228-5d42. Operator, 31 December 2026, shown the plan of this batch: "Yes to all please and take your recomednations".
- **Proposal:** P-20261228-5d42
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** scripts/add-stage.sh, docs/setup.md, scripts/receipt-from-another-worktree-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at medium effort for one lookup with every rule settled below. Opus 5.6 judges from the other family that no receipt counts which would not have counted on its own merits.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, at 3f39d53d; findings folded in

## Surfacing concern

On emergence-lab card 234 `autometta card-test` passed in a carding worktree, on the commit that was then fast-forwarded to `dev`. Queueing in the main checkout still warned that the card "has no fresh passing receipt", because `fresh_card_test` in `scripts/add-stage.sh` looks only in the target repository's own `state/card-tests/`. Clearing the warning needed a third five-minute replay of an unchanged commit.

## Objective

Queueing accepts a passing receipt that stands in any worktree of the same repository, when it was taken at the commit and on the card bytes being queued.

## Inputs (read these in your own context)

- `scripts/receipt-from-another-worktree-contract-smoke.sh` (frozen). Read it first.
- `scripts/add-stage.sh`: `fresh_card_test` and its call in `main`.
- `docs/setup.md`: the paragraph that names the `autometta card-test` receipt.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/add-stage.sh`: `fresh_card_test` follows the table.
2. `docs/setup.md`, in that paragraph: say that the receipt may stand in any worktree of the same repository, that the newest one for this commit and these card bytes decides, and that a receipt in a separate clone does not count.

| Subject | Rule |
| --- | --- |
| Where it looks | `state/card-tests/<stage-id>.json` in the target repository and in every worktree that `git worktree list` names for it, the main one included |
| Which receipts compete | Those with this stage id, this card path, the target's `HEAD` as `base_commit` and the digest of the card bytes being queued. Any other receipt is ignored, wherever it stands |
| Which one decides | The one with the latest `checked_at`. So a FAIL is not hidden by an older PASS, and a later PASS clears an earlier FAIL |
| Two with the same time | One that does not pass decides |
| A `checked_at` not in the form card-test writes | A receipt that does not pass counts as the newest, one that passes as the oldest |
| When the deciding receipt passes | As today: `checked_at` is a string, there is at least one result, and every result is PASS, WARN or GAP with its check and reason |
| A worktree that has gone, or a receipt that is missing or cannot be read | Passed over |
| Git cannot list the worktrees | Only the target repository is searched |
| Another clone at the same commit, a build clone included | Not searched. It is a separate repository, not a worktree, and outside this card |

## Constraints

- The warning keeps its words, its place and its effect: the card is queued with or without it.
- The lookup only reads. It does not copy a receipt, prune Git's list of worktrees or write to any worktree.
- Git variables in the caller's environment do not choose the repository, as today.
- `scripts/card-test.sh` and the receipt's form do not change.
- A removal that the worker or the verifier runs is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script. Claude Code prompts for a removal it cannot inspect, and no rule can allow it. This governs the commands they run, not code inside the frozen test.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/receipt-from-another-worktree-contract-smoke.sh
- green: bash scripts/receipt-from-another-worktree-contract-smoke.sh every_rule_stays
- green: bash scripts/receipt-from-another-worktree-contract-smoke.sh same_repository_only
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/queueing-offers-a-wake-slot-contract-smoke.sh
- green: bash scripts/stale-verifier-prompt-refuses-queue-contract-smoke.sh
- green: bash scripts/add-stage-waits-for-the-lock-contract-smoke.sh
- green: bash scripts/pipeline-eligibility-is-explained-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **A receipt in another worktree counts (P-20261228-5d42).** `taken`: from a carding worktree, and from the main one when queueing in a linked one.
2. **No rule is relaxed.** `every_rule_stays` breaks each rule alone, and `same_repository_only` offers a clone's receipt. Both are green on the base too.
3. **The newest receipt decides.** `newest_decides`: each order of PASS and FAIL here, in a worktree and in two worktrees, the same second, and times that cannot be read.
4. **A missing worktree or damaged receipt is passed over, and nothing is written.** `missing_worktrees`, which also covers a Git that cannot list worktrees, and `reads_only`.
5. **The guide says so.** `docs`, and the verifier reads the passage against the table.
6. **Nothing else moves.** Checks 4 to 9 are green.
7. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/receipt-from-another-worktree-contract-smoke.sh`
- **Assertions digest:** `sha256:be542b1a1721acbfcd7e8a14fb6cff27fe13f73aefaebe3311452d67900a2b6c`
- **Oracle proof:** Red on `a0b780d3`, exit 1, first at `taken: a receipt in a carding worktree: warned`. `newest_decides`, `missing_worktrees`, `reads_only` and `docs` are red there too; `every_rule_stays` and `same_repository_only` pass on it. A disposable stand-in passes every case. Nineteen altered stand-ins each fail the case meant for them: any PASS wins, the target's own PASS wins, each of the commit, card digest, stage and path ignored, empty results, a missing time, a row without a check or a check that is no string accepted, an undated FAIL taken as oldest, a damaged receipt or a folder in its place ending the search, the caller's Git variables kept, neighbouring folders searched, Git's list pruned, an existing file changed in a worktree and in Git's record of one, and a guide that does not say which receipt decides
- **Residual risk:** A receipt says nothing about the state of the worktree it was taken in beyond the commit and the card bytes, which is what card-test pins.
- **Preparation receipt:** On the stand-in every Check exits 0, run one at a time. Checks 1 to 3 were run again on the final text of the test. The parent runs card-test on the commit it queues. Lint names more smokes that call `scripts/add-stage.sh` or read `docs/setup.md`. They are left out of Checks because they queue cards without a receipt or read other passages. Their run on the stand-in: pending

## Out of scope

Receipts in separate clones. Copying or naming the receipt that was used. Refusing a card for a missing receipt.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 1.2M cache-inclusive tokens per worker/verifier pair. 480-queueing-offers-a-wake-slot, one function in the same script, took 1,173,755. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. Repositories, worktrees and homes are disposable stand-ins. No network or live credentials.
