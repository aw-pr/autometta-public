# Stage card 511: The role prompts carry the rules their readers were missing

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/511-prompt-rules
- **Source:** Harness reviews of 29 and 31 December 2026. Operator, on the batch plan, 31 December 2026: "Yes to all please and take your recomednations".
- **Proposal:** P-20261228-7c4b
- **Also closes:** P-20261229-9ce0, P-20261230-d771
- **Capabilities:** orchestration
- **Depends on:** 506-run-checks-verb
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** templates/worker-prompt.md, templates/verifier-prompt.md, scripts/prompt-rules-for-removals-ancestry-and-gui-contract-smoke.sh
- **Pairing rationale:** Bounded wording against a frozen test for Sol 6.2, read for meaning by the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, read-only at d27ff95d, clean

## Surfacing concern

- **P-20261228-7c4b.** Card 493 put the plain `rm` rule in the card template, so only new cards carry it. The two prompts reach every dispatch.
- **P-20261229-9ce0.** The verifier prompt tells every verifier to confirm that `HEAD` is an ancestor of the base branch. A reassessment's candidate is an unmerged commit, so the check exits 1 on a correct candidate. Three verifiers, in two repositories, met this and chose the right rule by judgement.
- **P-20261230-d771.** Item 5 asks for a browser check whenever a card declares `Requires GUI`. Some cards declare it only to run Metal tests outside the sandbox, and say so. Four verifiers spent effort working out which meaning applied.

- Card 506 gives the check runner an installed verb. Item 6 names only the script.

No verdict was wrong and no attempt was lost.

## Objective

A worker and a verifier read the removal rule in their own prompt. A verifier makes the ancestry check that fits its dispatch, looks for a browser only when the card needs one, and passes the runner the right copy of the card whichever way the card names it.

## Inputs (read these in your own context)

- `scripts/prompt-rules-for-removals-ancestry-and-gui-contract-smoke.sh` (frozen). Read it first.
- `templates/worker-prompt.md`: "Hard rules for every dispatch".
- `templates/verifier-prompt.md`: "Required method", items 5 and 6, and the paragraphs from "You evaluate the" to "In a reassessment dispatch".
- `templates/stage-card.md`: the removal rule under "Constraints".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `templates/worker-prompt.md`: the removal rule, as one item of "Hard rules for every dispatch".
2. `templates/verifier-prompt.md`: the removal rule, as one paragraph before "Output destination".
3. `templates/verifier-prompt.md`: the ancestry check, in the paragraph on the dirty working tree and in the one on a reassessment.
4. `templates/verifier-prompt.md`, item 5: the limit on `Requires GUI`, in the item's opening paragraph.
5. `templates/verifier-prompt.md`, item 6: the runner sentence covers both spellings.
6. Both prompts: shorten the opening and closing HTML comments to make room. They address the template's editors and carry no rule for the reader. Keep these facts: reusable in any repo with no project content, the part above "## This dispatch" is a cached prefix that takes no placeholder, where that is documented, and who fills the block. Write no `<<...>>` field in a shortened comment: the render guard in `scripts/spawn-verifier.sh` accepts one only after two exact phrases.

| Rule | What it says |
| --- | --- |
| Removal, in both prompts | A removal is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script. Claude Code prompts for a removal it cannot inspect, and no rule can allow it. A temporary directory outside the checkout may be left |
| Ancestry, dirty-tree dispatch | Confirm that the run worktree's `HEAD` is an ancestor of the base branch. The sentence that asks this names the dirty-tree dispatch it is for |
| Ancestry, reassessment | The candidate is not merged. Confirm that the dispatch base is an ancestor of `HEAD`. The paragraph does not ask for `HEAD` on the base branch |
| `Requires GUI`, and the card says no window or browser is driven | The declaration alone does not call for a browser check |
| The same card also states a visual criterion | That criterion still needs its check |
| `Requires GUI`, and the card does not say that | A browser check is required, as today |
| The card names `scripts/run-checks.sh` or `autometta run-checks` | Pass it the run worktree's copy of the card, since the path in "This dispatch" can test the base. The words "If the card names" and the literal `scripts/run-checks.sh` stay |

## Constraints

- The two ancestry sentences stay in their own paragraphs and agree. The rest of the reassessment paragraph stays.
- Add no placeholder above "## This dispatch" in either prompt. That part is a cached prefix, the same for every dispatch.
- Add no heading, renumber nothing, and change no sentence the table does not call for. The comments of deliverable 6 are the only other text that changes.
- Earlier cards froze a size for each file: at most 11,000 bytes and 104 lines for the worker prompt, 16,000 bytes and 100 lines for the verifier prompt. The base stands at 10,996 bytes and 104 lines, and 15,962 bytes. The two comments give back about 600 bytes in each. Do not raise a limit.
- The verb is `autometta run-checks --out FILE CARD`, from card 506. The literal `scripts/run-checks.sh` stays beside it, because card 468's frozen test reads it.
- No proposal ids, card numbers or project names in the added prose.
- A removal is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script. Claude Code prompts for a removal it cannot inspect, and no rule can allow it.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/prompt-rules-for-removals-ancestry-and-gui-contract-smoke.sh
- green: bash scripts/prompt-rules-for-removals-ancestry-and-gui-contract-smoke.sh prefix kept
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/verifier-browser-evidence-contract-smoke.sh
- green: bash scripts/verifier-evidence-writes-contract-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/checks-name-their-checkout-contract-smoke.sh
- green: bash scripts/retry-waits-for-load-contract-smoke.sh
- green: bash scripts/timeout-retry-contract-smoke.sh
- green: bash scripts/prompt-scratch-and-scope-contract-smoke.sh
- green: bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh
- green: bash scripts/no-operator-dotfiles-contract-smoke.sh
- green: bash scripts/verifier-template-skew-contract-smoke.sh
- green: bash scripts/worker-prompt-named-amendment-contract-smoke.sh
- green: bash scripts/worker-prompt-guidance-contract-smoke.sh
- green: bash scripts/worker-returns-requested-raw-records-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1. The verifier also reads each rule against the table, since the cases find elements and not meaning.

1. **Removals (P-20261228-7c4b).** Cases `worker_removal` and `verifier_removal`.
2. **Ancestry (P-20261229-9ce0).** Cases `ancestry_dirty_tree` and `ancestry_reassessment`. The verifier reads both paragraphs together and confirms that a verifier in either dispatch is left with one instruction.
3. **GUI (P-20261230-d771).** Cases `gui_defers` and `gui_visual_criterion`. Reject wording that exempts a card which does not say that nothing is driven.
4. **Runner (506).** Case `runner_either_form`.
5. **Nothing else moved.** Cases `prefix` and `kept`, Checks 3 to 16, and the Constraints read from the diff.
6. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the two templates changed; the frozen test did not. This list is the whole of the criterion.

Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/prompt-rules-for-removals-ancestry-and-gui-contract-smoke.sh`
- **Assertions digest:** `sha256:bf1e3f424d58ae8631755d69a2c507f51614900d4905c328fa9200bfbe7222d7`
- **Oracle proof:** Red on `a0b780d3`: exit 1, first failure `worker_removal`. `prefix` and `kept` pass there as controls. A stand-in passes all nine cases, and each of 22 altered stand-ins fails the case meant for it.
- **Preparation receipt:** 50 neighbouring smokes ran on the stand-in. 49 exit 0. `scripts/cwd-independence-smoke.sh` exits 1 on the stand-in and on the base alike, because this checkout holds no `state/state.yaml`. `scripts/dependency-graph-smoke.sh` was left out: the host Python lacks `jsonschema`.

## Cutover

This changes `templates/verifier-prompt.md`, so every subscriber's vendored copy becomes stale and new cards are refused there until `autometta refresh-repo` has run in it. The operator's chat runs that in each subscriber after this lands, when nothing is in flight. It is not the worker's or the verifier's task.

## Out of scope

- Splitting `Requires GUI` into two fields. The approval limits this to deferring to a card that says nothing is driven.
- Refreshing any subscriber. `templates/stage-card.md`, `docs/`, `skills/` and `scripts/`.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair. 493-guidance-where-the-reader-meets-it, a comparable wording card, took 0.8M, and 432-worker-prompt-named-amendment, on one of these files, 3.2M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

The prompt a verifier of this card receives is rendered from the dispatch base, so it still carries the old wording. Judge the candidate's files, not the prompt in hand. The test reads repository files and needs no network, provider or process table.
