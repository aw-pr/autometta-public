# Stage card 448: A reassessed landing keeps the recovery log the base already holds

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/448-landing-carries-the-accepted-card
- **Source:** Backlog after the 24 December cutover. Operator, 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens."
- **Proposal:** P-20261224-813c
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 447-owed-prose-truth-ups
- **Scope:** scripts/tick.sh, scripts/lib/reassessment.py, docs/tick-loop.md
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** The rule and the places are named below, so Sol 6.2 suffices. Opus 5.6 judges it from the other family, because a wrong exemption lands a changed criterion without a word. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 24 December 2026, read-only at `4399530b`. Findings folded in at the commit titled `card(448): fold in the cold read`: edits after a cut-off are tested at all three points, with and without a ledger, in the card and in another tracked file, and staged content stays staged; a link parks on either side; and Constraints says why this is no change of authority. Card 447 was called missing because it lives in another lane; the parent proves this card again at admission.

## Surfacing concern

A referee's correction commits the stage card on the run branch and on the base. Later repairs are recorded on the base's card only: the attempt number and a `## Recovery log` entry. The run's card and the base's card then differ, and both differ from the dispatch base, so the tick calls the card an overlap and parks a stage that passed.

It happened to promo-flow stage 126 on 24 December. The base's card had exactly the bytes the reassessment had accepted, and it differed from the run's card in the attempt number and two log sections at the end. Two dependants waited overnight for a person to merge it. Card 215 settled the case where both cards are the same.

## Objective

A reassessed landing whose card differs from the base's only by recovery metadata the reassessment accepted lands by itself, and the base keeps its card. Every other difference in the card still parks.

## Inputs (read these in your own context)

- `scripts/landing-carries-the-accepted-card-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: the PASS path of `_process_verifier_artefact` (the block that builds `$scratch`), `recover_reassessment_checkout`, `guard_reassessment`, `rebase_disjoint_run_branch`.
- `scripts/lib/reassessment.py`: `card_comparison`, `validate_decision`.
- `docs/tick-loop.md`: the paragraph that begins "When base has moved".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. While the landing commit is built, before the overlap is looked for, the run's stage card is replaced by the base's when the rule below holds. The two sides then agree on that file.
2. `recover_reassessment_checkout` finishes such a landing when the tick died part way. The run worktree can already hold the landing's card while its branch is still at the candidate, and today that reads as an edit by someone else. The reverse also occurs in a repo with no fact ledger: the landing commit is recorded and the worktree is not yet on it.
3. The paragraph in `docs/tick-loop.md` gives the rule, with the names `card_sha256`, `Recovery attempt` and `Recovery log`.

### The rule

| Condition | Why |
| --- | --- |
| The stage has a reassessment, and the card committed at the base branch's tip has the SHA-256 recorded in its `card_sha256` | That is the card the reassessment accepted. A later commit to it was not |
| The card is a plain file of mode 100644 on the run branch and on the base | A link or a changed mode is a change someone should see |
| From the run's card to the base's, the only differences are the number on the `Recovery attempt` line and text added at the end of the file | The criteria, the ruling and the test digest are then the ones that were verified |
| The added text is one or more `## Recovery log` sections and has no other heading of level 1 or 2 | A new section can change what the card asks for |

## Constraints

- This is no change of authority: the base's card is byte for byte the one the reassessment accepted, and it adds recovery metadata only to the card that was verified. A referee amendment without a new test still parks.
- Only the stage's own card. No other path is replaced or left out of the comparison.
- When the rule does not hold, the landing goes on as today with the run's card, and the overlap is named.
- An edit in the run worktree made after the tick died, staged or not, tracked or not, is neither landed nor discarded.
- The checks on `memory/facts.jsonl` in `recover_reassessment_checkout` stay as they are.
- No change to `merge-awaiting`, to what a reassessment accepts or to another frozen test.

## Checks

- red: bash scripts/landing-carries-the-accepted-card-contract-smoke.sh
- green: bash scripts/facts-ledger-is-no-overlap-contract-smoke.sh
- green: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/landing-rebase-smoke.sh
- green: bash scripts/landing-correctness-contract-smoke.sh
- green: bash scripts/landing-hygiene-contract-smoke.sh
- green: bash scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh
- green: bash scripts/landing-subject-from-card-contract-smoke.sh
- green: bash scripts/landing-smoke-finds-the-rebase-contract-smoke.sh
- green: bash scripts/reassessment-smoke.sh
- green: bash scripts/reassess-same-visit-contract-smoke.sh
- green: bash scripts/reassessment-waits-for-idle-contract-smoke.sh
- green: bash scripts/corrected-contract-base-contract-smoke.sh
- green: bash scripts/evidence-only-repair-contract-smoke.sh
- green: bash scripts/approved-parked-amendment-contract-smoke.sh
- green: bash scripts/referee-handoff-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh
- green: bash scripts/stalled-head-hands-over-contract-smoke.sh
- green: bash scripts/rolling-pipeline-chain-contract-smoke.sh
- green: bash scripts/ready-siblings-ordering-smoke.sh
- green: bash scripts/reassessment-bare-tests-can-fail-contract-smoke.sh
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/verifier-evidence-per-dispatch-contract-smoke.sh
- green: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/operator-accept-and-role-routes-contract-smoke.sh
- green: bash scripts/ready-siblings-landing-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **Recovery metadata does not park (P-20261224-813c).** `lands`: the stage lands as one commit on the base's last record, with and without a fact ledger, and the base's card keeps its bytes. `controls`: a card that is the same on both sides, and a card only the base changed, land as today.
2. **The rule is kept.** `parks` has a case for a base card committed after the acceptance, a changed criterion, digest, ruling or attempt ceiling, another heading, loose text, a log that is not at the end, a dropped ruling, a link or a changed mode on either side, a second shared file and a landing with no reassessment. The verifier cites the line that refuses a link: `parks` proves that one parks, but other comparisons would stop it as well.
3. **Cut-off landing.** `cut_off`: a landing that dies before the run worktree moves, before the run branch moves or after the rebase finishes at the next fire. At each of the three points, with and without a fact ledger, an edit to the card or to another tracked file, staged or not, or an added file, is neither landed nor discarded, and what was staged stays staged. `ref_refused`: a hook that refuses the branch's move leaves the verified candidate in place.
4. **Told.** `docs`. The verifier compares the paragraph with the rule.
5. **Neighbours stay green.** Checks 2 to 30.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/landing-carries-the-accepted-card-contract-smoke.sh`
- **Assertions digest:** `sha256:fd5b9c055b3822eac1f828575f276f7d48e1b91e37aae1af881325cc0de0131e`
- **Oracle proof:** Red on `f0ee1f6e`, without card 447, which changes prose only. First failing assertion: `lands: ledger: the base added only recovery metadata: the landing did not happen: stage 02-stage PASS: stage 02-stage: dev moved with overlapping path stage-cards/02-stage.md`. `cut_off` and `docs` are red as well; `controls`, `parks` and `ref_refused` pass on the base and guard the rule. All six cases pass on a disposable stand-in, on the host and in the Codex sandbox. Sixteen altered stand-ins each turned their named case red. Two others stayed green because a later comparison in the same function refuses the same edit. Logs are author scratch, not committed: `base448.log`, `green448.log`, `mut448.log`, `sandbox-standin.log`, `regress.log`.
- **Residual risk:** An amendment without a new test adds its `## Referee ruling` section to the base's card only. That landing still parks, because the ruling differs. A stage already parked by this fault is not picked up again: `merge-awaiting` or a person lands it.
- **Preparation receipt:** Harness card. Seats checked, base red and stand-in green recorded. The two cards of promo-flow stage 126 were read from Git: the base's has the SHA-256 of the accepted card in the stage's last archive, and the stand-in's comparison admits the pair. The other neighbours `card-lint.sh` names share a file with this change and none of the lines. The nearest of them passed on the stand-in, and all run in the merged Checks before the cutover. Usage recorded by the parent.

## Out of scope

`merge-awaiting`, conflicts in any other file, and the way the referee and the fixer write the card.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 90 minutes
- **Verifier wall-clock:** 90 minutes
- **Spend basis:** 7M cache-inclusive tokens per worker/verifier pair. Card 442 changed the same functions and measured 6,187,297 in one attempt; this one has more Checks. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, and repeat the same call while it exits 3. FILE lies outside the deliverables. Record revision, command, exit and the printed result line for each Check. Colours in Checks describe the base; the candidate must exit 0 on all of them. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test, or a change outside Scope fails acceptance.

## Family-specific notes

None. Repositories are disposable stand-ins.
