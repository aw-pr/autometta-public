# Stage card 451: A conflict between two other files is not the worker's defect

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/451-card-conflict-opens-no-loop
- **Source:** Backlog after the 24 December cutover. The operator, 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens."
- **Proposal:** P-20261223-7479
- **Also closes:** P-20261220-7804
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 450-fire-ends-without-a-slow-repo
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes two small changes at named places in the tick. Opus 5.6 verifies them from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** 25 December 2026, GPT-6.1 Sol, at `a488b988`; folded in, so the parent decides whether the changed text needs another
- **Scope:** scripts/tick.sh, schemas/state.yaml.json, docs/tick-loop.md, skills/autometta-escalations/SKILL.md, scripts/card-conflict-opens-no-loop-contract-smoke.sh

## Surfacing concern

**P-20261223-7479.** Card 415 claimed `scripts/verifier-route-matrix-smoke.sh`, which carries `AUTOMETTA-CONTRACT-NONE` while card 99 still named it as its `Test file`. The contract gate checks changed files only, so the base passed and every candidate that touched the smoke was refused with `AUTOMETTA-CONTRACT-NONE contradicts stage-cards/99-...`. The tick wrote that refusal as class `implementation` and opened a fix loop that no fixer could close inside the card. The fixer disputed it and a referee parked it. Card 455 finds such a card at admission. This card is for one that gets through.

**P-20261220-7804.** When a class hand-off to the referee opens no loop, the tick leaves `fix_loop.referee_next` on the stage. Every later class failure of that stage then resumes the old hand-off, fails, and gets no referee. Reproduced on `f0ee1f6e` by one route: the tick dies after it starts the referee and before it opens the loop, and the next fire collects the ruling. The proposal also names `reassessment_refused`; on the base this route stops before writing it, because the spend check needs an open loop. No live occurrence is known.

## Objective

A refusal that no candidate could avoid goes straight to the author, and a hand-off that opened no loop leaves nothing to stop the next one.

## Inputs (read these in your own context)

- `scripts/card-conflict-opens-no-loop-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: `write_contract_check_verdict`, `fix_loop_on_fail`, `fix_loop_record_decline`, `fix_loop_referee_handoff`.
- `scripts/check-contract-test-gate.sh`: `cmd_gate`, for the messages it prints and the count on its last line. Do not change it.
- `schemas/state.yaml.json`: `fix_loop_admission`.
- `docs/tick-loop.md`, Fix loop, and the paragraph that begins "A verifier spawn that stops at the required contract check". `skills/autometta-escalations/SKILL.md`, "A FAIL that never opened a loop".

## Which refusals are card conflicts

| The checker's findings | Class | Fix loop |
|---|---|---|
| Every finding is `PATH: AUTOMETTA-CONTRACT-NONE contradicts CARD`, and at the dispatch base PATH already had that marker and CARD already named PATH as its `Test file` | `card` | none, and no referee |
| The candidate put the marker in PATH, or made CARD name PATH | `implementation`, as today | as today |
| Any other finding, alone or beside such a contradiction | `implementation`, as today | as today |

The checker prints the same sentence in the first two rows, so the message alone does not decide.

## Deliverables

1. `scripts/tick.sh`: the verdict the tick writes for a refused candidate follows the table. For a card conflict its evidence still carries the checker's output, and its `defect_class` and `breaks` describe the conflict, not a changed frozen block.
2. `scripts/tick.sh`: for a card conflict, record `fix_loop_admission` with rule `card-conflict` and a detail that names PATH and CARD (the first pair, if there are several). The failure is counted, the work preserved, the escalation written and the queue continued as for any FAIL that opens no loop.
3. `scripts/tick.sh`: when a class hand-off opens no loop, remove what it left under the stage's `fix_loop`. Keep the ruling, its decision file and the `referee-declined` record.
4. `schemas/state.yaml.json`: allow the new rule.
5. `docs/tick-loop.md` and `skills/autometta-escalations/SKILL.md`: add `card-conflict` to the list of rules, and in `docs/tick-loop.md` correct the two places that say a refused contract check is always class `implementation`. The remedy is a named amendment to CARD or to this card, by its author.

## Constraints

- A verdict written by a verifier is handled as today, whatever its class. Only the tick's own contract-check verdict can earn `card-conflict`.
- An open loop keeps `referee_next` and `reassessment_refused` until it closes, as today.
- A leak-guard refusal stays `implementation`.
- No change to the checker, `scripts/verify-sdk.py`, the verifier schema or another frozen test.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/card-conflict-opens-no-loop-contract-smoke.sh
- green: bash scripts/contract-check-fails-attempt-contract-smoke.sh
- green: bash scripts/referee-handoff-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh
- green: bash scripts/tick-loop-signals-contract-smoke.sh
- green: bash scripts/escalation-file-facts-contract-smoke.sh
- green: bash scripts/panel-failure-criteria-contract-smoke.sh
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/environment-reverify-contract-smoke.sh
- green: bash scripts/repeated-fixer-refusals-contract-smoke.sh
- green: bash scripts/operator-accept-and-role-routes-contract-smoke.sh
- green: bash scripts/fix-loop-forecast-contract-smoke.sh
- green: bash scripts/failure-cap-counts-a-stage-once-contract-smoke.sh
- green: bash scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh
- green: bash scripts/reassessment-waits-for-idle-contract-smoke.sh
- green: bash scripts/dispatch-fault-halts-are-labelled-contract-smoke.sh
- green: bash scripts/stalled-head-hands-over-contract-smoke.sh
- green: bash scripts/facts-ledger-is-no-overlap-contract-smoke.sh
- green: bash scripts/context-handover-contract-smoke.sh
- green: bash scripts/operator-guidance-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/corrected-contract-base-contract-smoke.sh
- green: bash scripts/escalations-smoke.sh
- green: bash scripts/reassessment-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh
- green: bash scripts/frozen-bare-tests-can-fail-contract-smoke.sh
- green: bash scripts/dead-verifier-exit-is-recorded-contract-smoke.sh
- green: bash scripts/automatic-retry-after-reap-contract-smoke.sh
- green: bash scripts/fixer-collection-refusal-reason-contract-smoke.sh
- green: bash scripts/escalations-and-yolo-guidance-contract-smoke.sh
- green: bash scripts/reassess-same-visit-contract-smoke.sh
- green: bash scripts/fixer-role-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **A card conflict opens no loop (P-20261223-7479).** `card-conflict` and `two-card-conflicts`: class `card`, rule `card-conflict`, no fixer, referee or verifier started, one failure counted, the work preserved, the reason in the escalation, and the next stage dispatched. Base: red at `card-conflict`.
2. **The worker's own defects still do.** `worker-opts-a-frozen-test-out`, `worker-edits-the-other-card` and `conflict-beside-a-defect` stay `implementation` with an open loop. They also pass on the base.
3. **A declined hand-off is forgotten (P-20261220-7804).** `a-declined-hand-off-is-forgotten`: from the state a dead tick would leave (simulated, see Residual risk), a later class failure of the stage starts its own referee, and the first ruling's decision is unchanged. Base: red.
4. **Told.** `docs-list-the-rule`. The verifier reads the changed sentences in both documents against the table, and reads the verdict from `card-conflict` for Deliverable 1's last sentence.
5. **Constraints.** The verifier cites from the diff the lines that keep the first two constraints.
6. **Neighbours stay green.** Every Check after the first.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed, and `scripts/check-contract-test-gate.sh print` on the frozen test prints the digest below.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/card-conflict-opens-no-loop-contract-smoke.sh`
- **Assertions digest:** `sha256:699a050022c04392762c3b7b9403c9303969d939aeaf8abb5ec8f5d582a67c3b`
- **Oracle proof:** Red on `f0ee1f6e`, without this card's prerequisites 448 to 450: exit 1, first failing case `card-conflict: the refusal is classed 'implementation', not card`. The parent proves it red again at admission, on the base that holds them. Author scratch, not committed: a stand-in passes all seven cases on the host and in the Codex workspace sandbox (`r1.log`, `r3.log`); nine mutants, each without one rule, all turn their case red (`m451.log`). In the regression rehearsal (`reg2.log`, `r391.log`, `reg3.log`) 134 of 135 existing smokes passed with the stand-ins of cards 450 and 451 together. The other, `scripts/panel-receipts-contract-smoke.sh`, fails the same way on the base (`base2.log`). So do `scripts/budget-fail-closed-smoke.sh` and `scripts/tick-cost-smoke.sh` (`chain3.log`). None of the three is a Check. Neighbours that strict lint names and Checks leaves out passed in the rehearsal; they were left out to keep a run of the Checks short.
- **Residual risk:** `a-declined-hand-off-is-forgotten` kills no tick. It simulates the state a tick's death would leave: it opens the hand-off, then puts back every field the opening wrote (`fix_loop`, `current_stage`, `verifier_attempt_cap` and its reason). It is not the death sequence itself, whose timing stays unproved: that the referee ends before the next fire looks is assumed. The one field that tells the two states apart is `current_stage`: an opening clears it, and a dead tick leaves it naming the stage, which is why the next fire reads the verdict again. The fixtures are read with `git show` from `f0ee1f6e` and `2d83f47e`, so the test needs those commits in the clone. The panel route is not run; it prints the same receipt.
- **Preparation receipt:** Harness card. Seats checked, the readers of the class and of both markers closed over, base red, stand-in, mutants and regression rehearsal done. One cold read folded in. Usage recorded by the parent.

## Out of scope

- Finding the conflict at admission (card 455), and any change to `scripts/card-test.sh` or `scripts/check-contract-test-gate.sh`.
- Acting on the ruling of an interrupted hand-off by itself. The chat still does that.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 90 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair. A landed comparable card, 407-fix-loop-waits-for-pipeline-tail, took 5.9M tokens. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD` from the checkout root and repeat the same call while it exits 3, with FILE outside the deliverables. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Stubs stand in for the provider CLIs and record whether an agent was started.
