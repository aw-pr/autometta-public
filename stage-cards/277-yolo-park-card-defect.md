# Stage card 277: Park a card defect with an open fix loop

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/277-yolo-park-card-defect
- **Proposal:** P-20261208-6124
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Cross-family pairing as in card 268. The worker adds one section and the verifier checks the approved authority and frozen regressions.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Confirmed the gate and exact clause. Mutation cases check sensitivity. The production skill text and actual hold gate supply the candidate evidence.

## Surfacing concern

A verifier misclassified a Cat Herdr card defect as implementation and the tick opened a fix loop. The 11 December approval note for P-20261208-6124 permits the unattended chat to use an immediate repo hold only when no other queued stage can move. Card 271 deliberately excluded that authority. The existing `pc_fixer_dispatch_gate` calls `operator_hold_dispatch_gate` before quota, budget and network checks. Its refusal applies to a new fixer start. Work in flight can continue.

The approval note says “an unattended chat may place autometta hold to park a stage whose open fix loop it classes as a card defect, only when nothing else in the queue can move, with the hold logged, left for the operator and its release command named at hand-back”.

## Objective

Document the approved hold, the evidence required to use it and the operator hand-back.

## Inputs (read these in your own context)

- `skills/yolo/SKILL.md`, Deciding alone, Session holds and Hand-back.
- `memory/proposals.jsonl`, P-20261208-6124 proposal and approval.
- `scripts/phat-controller.sh`, `pc_fixer_dispatch_gate`. `scripts/tick.sh`, both tick-side gate calls and `operator_hold_dispatch_gate`.
- `stage-cards/271-yolo-start-checks.md` and `scripts/yolo-start-checks-contract-smoke.sh`, for the frozen sections and table.
- `scripts/yolo-park-card-defect-contract-smoke.sh`, the frozen oracle.

## Deliverables

1. Insert this section immediately before Session holds in `skills/yolo/SKILL.md`. Line wrapping is flexible.

   > ## Parking an open fix loop
   >
   > After rechecking the current episode, an unattended chat may use `autometta hold <repo>` to park a stage with an open fix loop it has classified as a card defect, only when it can establish that no other queued stage can move.
   >
   > If the classification, loop status or queue eligibility is uncertain, do not place a hold and record the decision needed from the operator.
   >
   > Confirm the repo-wide hold is in force. It blocks new fixer dispatches. Work already in flight can continue.
   >
   > Log the stage, diagnosis, queue evidence and confirmed hold. Leave the hold for the operator and give `autometta release <repo>` at hand-back.

## Constraints

- The dispatch diff is one insertion in `skills/yolo/SKILL.md`. Preserve all existing prose, including 271's frozen bullets and table. Existing amendment rules still apply.
- A repo hold is neither cancellation nor a promise to suspend collection, verification or landing. Use the hold only after confirming the current episode and eligibility. The operator owns release.
- No runtime, ledger or existing oracle changes. Use offline fixtures only.

## Checks

- red: bash scripts/yolo-park-card-defect-contract-smoke.sh
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh docs-and-skill
- green: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh skill-yolo
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/quota-pause-clears-early-contract-smoke.sh docs
- green: bash scripts/quota-hold-next-card-contract-smoke.sh docs
- green: bash scripts/limit-refusal-reset-contract-smoke.sh docs
- green: bash scripts/wake-lease-until-contract-smoke.sh docs-and-skill
- green: bash scripts/honest-budget-limits-contract-smoke.sh hard-stops-kept

## Acceptance criteria

1. Both seats run the Checks. The new oracle and all green regressions exit 0 on the candidate. Both also run `bash scripts/escalations-and-yolo-guidance-contract-smoke.sh`. The inherited card 233 red exits 1 with only `FAIL: 233: 1: missing recovery log`, as on the base. Cases covered are the production fixer gate with and without a hold, and the scoped four-paragraph clause with misplaced and unsafe variants.
2. The independent verifier runs `git diff --name-status <dispatch-base>` and `git diff <dispatch-base> -- skills/yolo/SKILL.md` against the recorded dispatch base. Check `git status --short` for untracked files. Confirm one insertion matching Deliverable 1, with no other worktree changes or new files. Confirm the insertion has the same authority as the approval note and leaves the surrounding amendment and hold rules intact. Further findings outside these cases go in `additional_findings`.

## Contract test

- **Test file:** `scripts/yolo-park-card-defect-contract-smoke.sh`
- **Assertions digest:** `sha256:45ab4d50f2363f8bc4f89923c0d7ad5555342278e1c3947a84d0296e9502b566`
- **Oracle proof:** On `765f92e0`, `fixer_gate` passes and `park_clause` exits 1 at `missing or repeated Parking an open fix loop section`. In a temporary archive outside the repo with only the four paragraphs and their heading inserted, both cases pass. Existing checks have the same outcomes on base and stand-in, including the documented card 233 red. The prose controls reject eligibility based on running work alone, holding on uncertainty, claiming to stop in-flight work, self-release and misplaced wording.

- **Preparation receipt:** See `docs/reviews/2026-12-11-run-fixes-and-wave-2.md` for the shared 143/163 baseline, all 20 exclusions and rehearsal method. Reviewed consumers and lessons, reproduced the stated red and checked a disposable positive control. The Checks select regressions for the listed deliverables.

## Out of scope

P-20261211-3a54, stale quota and carry-over policy, a per-stage park command, and any changes to hold, fixer or tick behaviour.

## Budget

- **Preparation allowance:** Measured separately in the shared batch receipt. No runtime cap change.
- **Worker wall-clock:** 40 minutes
- **Verifier wall-clock:** 35 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per combined worker and verifier attempt. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record commands, revision and exit statuses, including the full inherited red. The verifier records the digest and the diff against the dispatch base.

## Family-specific notes

Offline Bash, Python 3 and jq. The fixer gate uses a disposable budget fixture and stands in for quota, budget admission and network checks downstream of the hold gate.
