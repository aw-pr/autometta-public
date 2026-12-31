# Stage card 498: A landing the tick was killed in is finished by the next fire

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/498-interrupted-landing-finishes
- **Source:** Harness review. Operator, 31 December 2026, shown the plan for this batch with a recommendation for each decision: "Yes to all please and take your recomednations".
- **Proposal:** P-20261228-8c52
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Scope:** scripts/tick.sh, docs/tick-loop.md, scripts/interrupted-landing-finishes-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The landing path decides what reaches dev, and a wrong rule here either lands an unverified tree or strands finished work. That needs the stronger tier, so Astra 6.3 at high effort. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, read-only at a72a5bc0, no blockers. Four gaps and one unclear rule, all closed: three by cases, one by criterion 5, one in the tree table

## Surfacing concern

Landing a verified stage takes several steps: write the landing facts, commit, rebase if dev moved, move dev, record the integration, mark the stage completed. If the tick dies between two of them, the next fire compares the run tree with what the verifier left, finds the tick's own changes and stalls the stage as `verifier_changed_tree`. When dev had already moved, the stage is on dev and still marked stalled with no commit, so a chat may rework or requeue landed work. Reproduced through real fires at `c9a50f9c` and again at `a0b780d3`.

A reassessed stage already recovers from this through its own receipt. An ordinary stage does not.

## Objective

A tick that dies while landing a verified stage costs one fire. The next one finishes the landing, once. A tree that anyone else changed still stalls.

## Inputs (read these in your own context)

- `scripts/interrupted-landing-finishes-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: `guard_verifier_tree`, `verifier_tree_listing`, `rebase_disjoint_run_branch`, `finalize_run_worktree`, `facts_record_landing`, `facts_clear_pending`, and the PASS path of `_process_verifier_artefact`.
- `scripts/tick.sh`: `reassessment_episode_receipt` and `recover_reassessment_checkout`, the pattern to follow.
- `docs/tick-loop.md`: the paragraph that begins "**Verifier changed the run tree.**".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/tick.sh`: before a landing changes anything, keep a record of what the tree was and of each commit it is about to replace. On the next fire, use it to tell the tick's own steps from anyone else's, then act on the table.

| The tick died after | What the next fire finds | What it does |
| --- | --- | --- |
| the verdict, before any change | the tree the verifier left | lands as today |
| the landing facts were written, before the commit | the same `HEAD`, a longer `memory/facts.jsonl` | writes them once and lands |
| the commit, dev not moved | one commit on the verified tree | moves dev to it |
| the commit, dev moved before the next fire | the same | rebases and lands, or parks an overlap as `awaiting`, as today |
| part of the rebase | a rebase in progress | starts it again, onto dev as it is now, and lands |
| the rebase, before dev was moved | the commit rebased onto dev | lands it |
| the same, and dev moved again | the commit on an older dev | rebases the original commit onto dev as it is now and lands. A file that only dev changed is not an overlap |
| dev was moved, with or without a rebase | dev holds the commit | leaves dev alone and closes the record |
| the same, and dev moved on | dev holds the commit below its tip | the same |
| the integration record, before `completed` | the same, with a record | the same |

A landing that dies more than once follows the same rows each time.

| In every row that lands | Rule |
| --- | --- |
| `commit` | the commit on dev |
| `integration` | `merged`. `head` is the commit from before the rebase; `rebased` and `rebased_tip` as an uninterrupted landing writes them |
| Run worktree and branch | removed |
| Failures, stall marker, escalation | none |
| Verifier cost row, verdict and `landed` events, landing notice | one of each |
| Verification and measured facts, and each queued fact | recorded once. A fact queued between the two fires is kept |
| A tail waiting on this stage | keeps waiting, and is told that its head landed. If its own verdict is ready, it still lands second |

| The run tree | Result |
| --- | --- |
| Changed by the verifier before the first fire, in a file or a commit | stalls as `verifier_changed_tree`, as today |
| Changed by anyone after the dead fire, whichever step it died after: a file edited or added, a commit made, or the tick's commit or its rebased copy amended | the same. dev, the run branch and the run worktree stay as they were found, the change included |
| The one exception: lines added to the end of `memory/facts.jsonl` when the tick died before its commit | taken for the tick's own unfinished facts and dropped with them. The landing finishes |

2. `docs/tick-loop.md`: one paragraph after "Verifier changed the run tree" that says when a landing is resumed and when it stalls.
3. `scripts/interrupted-landing-finishes-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- A record from one worker attempt is never used for another.
- A stage whose worker committed its own work, so that the landing makes no commit, follows the same tables. It has no verification fact.
- A reassessed stage, a stage with no run worktree and a landing nobody interrupts behave as today.
- Recovery never widens what may land. If the record is missing, unreadable or does not explain the tree, the stage stalls as today.
- A half-done rebase is undone only after checking that the tree holds nothing but the landing's own commits, because undoing it throws the rest away.
- No change to the schema, to a stage's fields, or to any other frozen test. The record stays out of `state.yaml` and out of the subscriber's tracked files.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/interrupted-landing-finishes-contract-smoke.sh
- green: bash scripts/interrupted-landing-finishes-contract-smoke.sh stalls
- green: bash scripts/verifier-leaves-the-tree-unchanged-contract-smoke.sh
- green: bash scripts/rebased-stage-names-its-landed-commit-contract-smoke.sh
- green: bash scripts/landing-rebase-smoke.sh
- green: bash scripts/landing-correctness-contract-smoke.sh
- green: bash scripts/landing-hygiene-contract-smoke.sh
- green: bash scripts/landing-dispatch-smoke.sh
- green: bash scripts/landing-subject-from-card-contract-smoke.sh
- green: bash scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh
- green: bash scripts/landing-carries-the-accepted-card-contract-smoke.sh
- green: bash scripts/landing-smoke-finds-the-rebase-contract-smoke.sh
- green: bash scripts/facts-ledger-is-no-overlap-contract-smoke.sh
- green: bash scripts/finished-notice-precedes-landing-contract-smoke.sh
- green: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/reaper-keeps-the-pre-rebase-head-contract-smoke.sh
- green: bash scripts/ready-siblings-landing-contract-smoke.sh
- green: bash scripts/rolling-pipeline-chain-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/tail-rebase-stash-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh
- green: bash scripts/pause-accounting-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The next fire finishes the landing (P-20261228-8c52).** The rows of the first table, in order: `verdict`; `facts`; `committed`; `committed-then-moved` and `overlap`; `rebasing` and `rebasing-then-moved`; `rebased`; `rebased-then-moved`; `landed` and `landed-after-rebase`; `landed-in-place-then-moved` and `landed-then-moved`; `recorded` and `recorded-then-moved`. `repeatedly` dies three times.
2. **Nothing is counted twice.** Each of those cases except `overlap` also asserts the second table. `tail` and `tail-ready` cover the waiting tail, and `self-committed` the stage with no landing commit.
3. **A changed tree still stalls.** `changed`, `changed-commit`, `changed-after-facts`, `changed-after-commit`, `changed-while-rebasing`, `committed-while-rebasing`, `changed-after-rebase`, `changed-after-landing`, `changed-after-record`, `amended-commit` and `amended-rebase`. Each finds dev, the run branch, the worktree and every file in it as they were. Check 2 runs them alone and passes on the base.
4. **Nothing else moves.** `uninterrupted` and the remaining Checks are green.
5. **A damaged record stalls.** No case can know where the record is kept, so the verifier probes it. In a scratch repository, with a landing killed after its commit, delete the record and run the next fire. Repeat with every file of the record emptied, then with each file emptied on its own. The frozen test's helpers up to `finishes=` build both: `verified`, `die_at committed`, then `refused`. With the record gone or all of it empty the stage stalls as `verifier_changed_tree`, dev has not moved, and the run branch still holds the commit. With one file empty it does the same, or it lands with everything the second table asks: a fact recorded twice is a failure.
6. **By reading.** The verifier follows the PASS path from the guard to the final state write and names any step that changes the tree, a branch or dev without a record made first. They also check the first and last constraints on the record, which no case can test without knowing where it is kept. They compare the paragraph in `docs/tick-loop.md` with the tables.
7. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/interrupted-landing-finishes-contract-smoke.sh`
- **Assertions digest:** `sha256:fce4f5d8412592ac8b76c693d1312823e7afb5874596f43ee68e2bf55db21bdd`
- **Oracle proof:** At `a0b780d3` Check 1 exits 1 with 18 of 31 cases red, the first at `committed: the next fire left the stage stalled (verifier_changed_tree)`. `uninterrupted`, `verdict` and the eleven cases of Check 2 are controls and pass there. All 31 pass on a disposable stand-in of about 130 lines. Single changes to it turned their cases red: any change to the tree accepted, the commit or its rebased copy taken unread, queued facts all cleared or never cleared, measurements taken twice or one figure lost, a verification fact for a stage with no landing commit, the rebased tip recorded as `head`, a rebased commit rebased again, a landed commit ignored, a half-done rebase left in place, or aborted without first checking the tree or its commits, a refusal that resets the run branch, the restored ledger left out, the tail not told, a recorded landing not resumed, the tick's own commit not recognised, and the guard switched off. Apart from the cases, a landing with a rebase was killed after each of its Git and rename steps in turn: 45 steps, each finished once by the next fire. That sweep predates the last two corrections to the stand-in; its rerun is in the ready note. Author scratch, not committed.
- **Residual risk:** `tail-ready` stayed green on a stand-in that never told the tail, so `tail` alone proves that row. The deaths in the test are injected at a Git or rename command, never inside one. Emptying one file of the record is a probe, not a case; on the stand-in it first recorded a queued fact twice, which no case shows.
- **Neighbours left out:** Lint names about a hundred. The Checks take the smokes that land a stage, move dev, write facts or read the attempt ledger. Most of the others that run the tick reach a gate, a dispatch, a stall or a display and never a landing, or land a stage that nothing interrupted, which the Checks already cover. The rest share only a landed card with one of these files. The parent runs the full suite on the merged result.
- **Preparation receipt:** Harness card. Base red, stand-in green, altered stand-ins, and a death at each step recorded. The neighbours were rerun on the final stand-in alongside card-test, and the result is kept in the ready note. `scripts/dependency-graph-smoke.sh` exits 1 with the same error on the base and the stand-in: the host `python3` has no `jsonschema`. This card amends no frozen test. Usage recorded by the parent.

## Out of scope

- A tick that dies after `completed` is written and before the worktree is removed or the pair is resolved. The reaper collects the worktree, as today.
- A Git command killed part way that leaves an index lock behind. The landing then fails with an escalation that names the cause, as today.
- The recovery of a reassessed stage.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 90 minutes
- **Verifier wall-clock:** 75 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair. 472-rebased-stage-names-its-landed-commit, a small change on the same path, took 5.7M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the run worktree, and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. A Check that times out on a busy host is run again alone, and both runs are recorded. Leave the change uncommitted. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash 3.2, Git, jq, yq and Python 3. Everything runs offline in throwaway repositories with a disposable home. Check 1 runs its 31 cases four at a time and took two minutes on a busy host. Run one case by naming it, for example `rebased`. No Check reads the process table or opens a socket.
