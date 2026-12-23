# Stage card 349: A failed git add never completes a stage

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/349-failed-add-does-not-complete-a-stage
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261222-ec91
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 348-evidence-only-repair-reaches-reassessment
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a bounded change to load-bearing shell. Opus 5.6 verifies it from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 7fa9d5e; findings folded in at the commit titled "card(349): fold in the cold read": tick-log line and preserve-before-requeue frozen, with git's full error text.
- **Scope:** scripts/tick.sh, docs/tick-loop.md, scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh

## Surfacing concern

On a verifier PASS, `_process_verifier_artefact` in `scripts/tick.sh` stages the work with an add whose output is discarded and whose failure is ignored (`|| true`). Three outcomes were reproduced at `c03c05d4` with real git failures in throwaway subscribers:

- With an `index.lock` in the run worktree's git directory, nothing is staged. The tick logs a state-only diff, marks the stage `completed` on the unmoved base and removes the run worktree with the verified work in it. An unwritable object store does the same.
- When the worker had already staged part of its work and the add of the rest fails, the staged part lands on `dev`, the stage is `completed` and the rest is lost with the worktree.
- In a subscriber whose `.gitignore` holds the literal `state` or `/state`, this add exits 1 on every landing although it staged everything, because its exclude pathspec names an ignored path. Refusing every non-zero exit would stop such a subscriber landing at all.

An unreadable file, the proposal's other example, does not reach this add: the verifier tree guard stalls the stage first as `verifier_changed_tree`.

## Objective

When the add that stages a PASS fails, nothing lands, the verified work stays in the run worktree and an escalation tells the operator why.

## Inputs (read these in your own context)

- `scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: the PASS path of `_process_verifier_artefact` from the commit subshell to the `commit_rc != 0` branch, `stage_run_worktree_changes` (it already handles the ignored `state` link), and the `escalation_write` call in `guard_verifier_tree`.
- `scripts/escalations.sh`: `escalation_write` and `escalations_scan`.
- `docs/tick-loop.md`: the paragraphs beginning "Landing has three outcomes" and "Verifier changed the run tree".

## Deliverables

1. `scripts/tick.sh`: the ordinary PASS landing checks whether its add succeeded.
   - A failure takes the exit a failed `git commit` already takes on this path: status `verifier_failed`, no current stage, counted once towards `consecutive_failures`, no landing record. The base branch, run branch and run worktree are left as they are.
   - This holds whether or not the index already contains staged work.
   - Exit 1 caused only by the ignored `state` link is not a failure. The link is never staged.
   - One escalation, written through `escalation_write`, contains the words `git add`, every line git wrote to standard error, the path of the run worktree, and the literal sentence opening `Run phat-controller.sh preserve before any requeue`. The order matters: a requeue deletes the worktree with the unpinned work in it. The ordinary `verifier_failed` escalation from the scan may appear beside it. Later fires add nothing.
   - The tick log carries exactly one line for the held stage, containing the stage id, `git add failed` and `nothing landed`. An ordinary landing logs none.
2. `docs/tick-loop.md`: beside the landing outcomes, say what a failed add does, what the escalation contains, and that the operator clears the cause and preserves the work before any requeue.

## Constraints

- Change only the ordinary add on the PASS path. Leave the reassessed-candidate branch, the facts ledger add, `preserve_failed_work`, integration and teardown as they are.
- A PASS with an already committed or clean worktree still completes as today.
- No retry, no lock removal and no new stage status.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh
- green: bash scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh controls
- green: bash scripts/landing-hygiene-contract-smoke.sh
- green: bash scripts/preserve-failed-work-smoke.sh
- green: bash scripts/landing-correctness-contract-smoke.sh
- green: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/verifier-leaves-the-tree-unchanged-contract-smoke.sh
- green: bash scripts/escalations-smoke.sh

## Acceptance criteria

Both seats run every Check. The verifier judges each criterion from its own runs on the candidate.

1. `bash scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh` exits 0 with seven PASS cases, and `scripts/check-contract-test-gate.sh print` on that file prints the digest below. Base: red at `lock-holds-the-stage`.
2. The remaining Checks exit 0. Base: green.
3. `git diff <dispatch-base-sha> -- scripts/tick.sh`, with the recorded SHA, changes only the ordinary add on the PASS path and any helper it calls. Cite the lines that separate a real failure from the ignored `state` link, and those that write the escalation.
4. `git diff <dispatch-base-sha> -- docs/tick-loop.md` states the behaviour in deliverable 2, and `git diff --name-only <dispatch-base-sha>` lists only Scope paths, the card and nothing else outside `state/`.

These named cases are the whole of criterion 1. Anything further goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh`
- **Assertions digest:** `sha256:05a9183ac671779ff92cb5c0302f3ad4c6b04998ec5ffbe64f3653febaedbfc9`
- **Oracle proof:** At `c03c05d4` the smoke exits 1. First failure: `lock-holds-the-stage: the failed add completed the stage (dev moved: no; run worktree: removed)`. `partial-index-is-not-landed` fails with `dev moved: yes`. The three controls pass. A scratch stand-in passed all seven. Nine mutants each failed at the intended case: refusing every non-zero exit, refusing only an empty index, no escalation, tearing the worktree down, holding every PASS, holding a self-committed PASS, no tick-log line, an escalation that puts requeue before preserve, and one that keeps only the first line of git's error.
- **Residual risk:** The deprecated landing without a run worktree shares the code and has no case. After a successful add that stages nothing, such as a dirty submodule, the state-only path is unchanged.
- **Preparation receipt:** Harness card. Claims closed, base red, stand-in, mutants and regression rehearsal done. The parent records the final replay and usage.

## Out of scope

- `scripts/requeue-stage.sh` removing a held worktree with uncommitted work.
- The state-only path after a successful add.
- Which ignored paths a preserve force-adds (card 350).

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run every command from the checkout root, in the foreground, one at a time. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. A missing result fails its criterion. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Both seats work on disposable subscribers in temporary homes. No network or provider access is needed.

## Amendment, 23 December 2026

Card 388 (P-20261211-6c30, approved on 22 December 2026 in the operator's words "Approve non-policy, report after (Recommended)"). A landing takes its subject from the card's title line, and a `headline` in the verifier report is not read. `ordinary-pass-lands` expected the fixture's headline as the subject and now expects the fixture card's title. It still proves that an ordinary PASS lands with its subject and its worker as author. Nothing else in the block changes.

Digest before: `sha256:3621f139a3aa5a15f6eaf8eeeaafcccdf50e4f4e825f51abd01f6130d118a968`. Digest after: `sha256:05a9183ac671779ff92cb5c0302f3ad4c6b04998ec5ffbe64f3653febaedbfc9`.
