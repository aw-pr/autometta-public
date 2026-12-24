# Stage card 442: The fact ledger alone does not hold a landing back

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/442-facts-ledger-is-no-overlap
- **Source:** Weekly backlog, 23 December 2026. The operator said that day: "I'l take you recomednatios on what to run". The carding chat told the operator it was carding this proposal and they did not object.
- **Proposal:** P-20261223-ebe5
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 435-superseded-retry-smoke-is-retired
- **Scope:** scripts/tick.sh, docs/tick-loop.md
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** The three places and the rule are named below, so Sol 6.2 suffices. Opus 5.6 judges it from the other family, because a wrong exemption lands a damaged ledger without a word. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 24 December 2026, read-only at `7952d0b8`. Findings folded in at the commit titled `card(442): fold in the cold read`: either side of every ledger condition, the mode at the dispatch base, another union-merged file, a driver dropped after the dispatch and the recovery guards after a union rebase are frozen; the card says which checkout is asked for the attribute. Checks 18 to 21 were called missing because the lane predates them; they are on `dev`.

## Surfacing concern

In a repo that keeps a fact ledger, every landing appends to `memory/facts.jsonl`, and `.gitattributes` gives that file the union driver. When a run starts before another lands, both sides have changed it. The tick calls that an overlap and parks a verified stage with `dev moved with overlapping path memory/facts.jsonl`. It happened to 375 and 416 on 23 December. A chat then runs `merge-awaiting`, which merges it cleanly.

## Objective

A landing whose only shared path is the fact ledger lands by itself when both sides only added lines. Everything else that parks today still parks.

## Inputs (read these in your own context)

- `scripts/facts-ledger-is-no-overlap-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: `rebase_disjoint_run_branch`, `pipeline_tail_landing_hold_reason`, `recover_reassessment_checkout`, `file_path_overlap`.
- `.gitattributes`
- `docs/tick-loop.md`: the paragraph that begins "When base has moved".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `rebase_disjoint_run_branch` leaves the ledger out of the shared paths when the rule below holds.
2. `pipeline_tail_landing_hold_reason` leaves it out when the union driver applies. The tail then goes through 1, which has the whole rule.
3. `recover_reassessment_checkout` finishes a reassessed landing that was cut off after its rebase. Today it compares the ledger with the version from before the rebase, which a union changes. For a rebased tip the reference is that tip, whose tree the function has already compared with Git's own merge.
4. The paragraph in `docs/tick-loop.md` gives the rule.

### The rule

| Condition | Why |
| --- | --- |
| Git's attributes give `memory/facts.jsonl` the union driver | Without it the two sides conflict. Ask in the run worktree, or in the base checkout for the order link. If the branches' attributes differ, Git's own conflict still parks the landing |
| It is a plain file of mode 100644 at the dispatch base, on the base branch and on the run branch | A link or a changed mode is a change someone should see |
| From the dispatch base, each side only added lines | A union of a rewritten or removed line can keep both versions, or lose the removal |

## Constraints

- Only `memory/facts.jsonl`. No other path is set aside, whatever its attributes say.
- A ledger that does not meet the rule parks as today, and the message names it.
- `recover_reassessment_checkout` keeps its other comparisons: the tree, the index entry, the file mode and a clean checkout.
- No change to what a landing writes to the ledger, or to `merge-awaiting`.

## Checks

- red: bash scripts/facts-ledger-is-no-overlap-contract-smoke.sh
- green: bash scripts/landing-rebase-smoke.sh
- green: bash scripts/ready-siblings-ordering-smoke.sh
- green: bash scripts/ready-siblings-landing-contract-smoke.sh
- green: bash scripts/rolling-pipeline-chain-contract-smoke.sh
- green: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/landing-hygiene-contract-smoke.sh
- green: bash scripts/landing-correctness-contract-smoke.sh
- green: bash scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh
- green: bash scripts/landing-subject-from-card-contract-smoke.sh
- green: bash scripts/verifier-facts-contract-smoke.sh
- green: bash scripts/operator-accept-and-role-routes-contract-smoke.sh
- green: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/verifier-evidence-per-dispatch-contract-smoke.sh
- green: bash scripts/limit-resume-contract-smoke.sh
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/paused-tick-is-announced-contract-smoke.sh
- green: bash scripts/automatic-retry-after-reap-contract-smoke.sh
- green: bash scripts/dead-verifier-exit-is-recorded-contract-smoke.sh
- green: bash scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh
- green: bash scripts/unwatched-fleet-escalates-contract-smoke.sh
- green: bash scripts/fleet-fire-parallel-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The ledger alone does not park (P-20261223-ebe5).** `lands`: both sides added facts, the stage lands, and the ledger holds every line once.
2. **The rule is kept.** `parks` covers a second shared file, another file with the union driver, a ledger that was executable at the dispatch base, and, on either side, a line rewritten, a line removed, a changed mode and a link. `no_driver` covers the attribute, also when the base drops it after the dispatch.
3. **Order link.** `order_link`: a tail lands behind its landed head, and a tail that rewrote a fact waits.
4. **Cut-off landing.** `reassessed`: a landing that dies after the rebase finishes at the next fire. A ledger edited, staged, hidden from Git or given another mode in between is neither landed nor discarded.
5. **Told.** `docs`. The verifier compares the paragraph with the rule.
6. **Neighbours stay green.** Checks 2 to 22. The tests of Checks 18 to 22 landed on `dev` with 408, 409, 407, 390 and 391.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/facts-ledger-is-no-overlap-contract-smoke.sh`
- **Assertions digest:** `sha256:23d76d41dc70a04292a0e5df11ae6c7318d7ae4af212f309a4c2f6947623821f`
- **Oracle proof:** Red on `3230d68d`, the merge of `dev` at `e2eaacf0`, and again on `dev` at `5c2197ab`, which has every prerequisite. First failing assertion: `lands: both sides added facts: the landing was parked: stage 02-stage PASS: stage 02-stage: dev moved with overlapping path memory/facts.jsonl`. `parks`, `order_link`, `reassessed` and `docs` are red as well; `no_driver` is a control and passes. All six cases pass on a disposable stand-in, on the host and in the sandbox. 15 altered stand-ins each turned their named case red. The stand-in passes on both revisions and uses nothing of card 441. Twenty-one neighbouring smokes, among them those of the last cards to change the tick, exited 0 on base and stand-in. Logs are author scratch, not committed.
- **Residual risk:** `pipeline_prepare_tail_rebase` compares a tail's work with its head's before the tail is verified, and still counts the ledger. The tick writes a stage's facts only at its landing, so that matters only when a worker edits the ledger itself. Lines from two landings can end up in either order, which carries no meaning in this file.
- **Preparation receipt:** Harness card. Cold read folded in. Seats checked, every caller of `file_path_overlap` read, base red and stand-in green recorded. Usage recorded by the parent.

## Out of scope

Any other union-merged file, the proposals ledger, `merge-awaiting`, and the wording in `skills/yolo/SKILL.md`, which is a follow-on.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 90 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair, for three small edits in one script with slow whole-landing Checks. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. Run them in the foreground. Colours in Checks describe the base; the candidate must exit 0 on all of them. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test, or a change outside Scope fails acceptance.

## Family-specific notes

None. Repositories are disposable stand-ins.
