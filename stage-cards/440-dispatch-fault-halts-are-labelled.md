# Stage card 440: A worker or verifier dispatch fault halts with a label

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/440-dispatch-fault-halts-are-labelled
- **Source:** Weekly backlog, 23 December 2026. Approved on 22 December 2026 under the operator's words "Approve non-policy, report after (Recommended)". That approval covers the behaviour. On 23 December 2026 the operator was asked whether the one check on the op-fetch line in card 108's frozen test may change as set out under Amendment, and answered "yes to both amendments and yes the author can write scratch tests".
- **Proposal:** P-20261219-e5b0
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 439-stalled-head-hands-over-to-its-tail
- **Scope:** scripts/tick.sh, scripts/phat-controller.sh, docs/tick-loop.md, docs/dispatch-contract.md, scripts/network-fault-smoke.sh, stage-cards/108-a-dead-network-does-not-spend-a-dispatch.md
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 for moving one function and using it at one more place. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at the lane head of that evening. Findings folded in at the commit titled `card(440): fold in the cold read`: `limits` holds the 512 bytes and the two seconds, criterion 3 gives the verifier the shapes and the label order, criterion 4 names the three sentences, and card 108's note says which criterion it overtakes. The missing card 432 is the known hold under Constraints.

## Surfacing concern

Card 328 gives a referee that dies at launch one bounded reason: a fixed label, with at most a variable name and an exit code. A worker or verifier that dies the same way still has the matched line of its log copied into `halt_reason` and the tick log, whatever that line holds. Card 328 left this path out of its scope. It has cost no run.

## Objective

All three roles record a dispatch fault in the same words.

## Inputs (read these in your own context)

- `scripts/dispatch-fault-halts-are-labelled-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: `dispatch_configuration_fault_line`, `is_instant_dispatch_configuration_fault` and the two places that use `INSTANT_DISPATCH_FAULT_REASON`.
- `scripts/phat-controller.sh`: `pc_referee_fault_label` and its one caller.
- `stage-cards/328-referee-missing-ruling-reason.md`: the label table under Constraints.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/tick.sh` holds the label function and `scripts/phat-controller.sh`, which sources it, uses it from there. There is one copy.
2. `scripts/tick.sh`: the halt reason and the tick-log line of a worker or verifier dispatch fault carry the label. The label is read from the whole matched line, up to 512 bytes, as it is for the referee.
3. `docs/tick-loop.md` (the paragraph on credential resolution) and `docs/dispatch-contract.md` (two sentences on `halt_reason`) say that a label is recorded. The first gives the example `credential lookup failed for CLAUDE_CODE_OAUTH_TOKEN (op exit 1)`.
4. `scripts/network-fault-smoke.sh`: the amendment below, and nothing else in the block.
5. `stage-cards/108-a-dead-network-does-not-spend-a-dispatch.md`: set the `Assertions digest` line to the digest after. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line, and this text word for word:

```text
Card 440 (P-20261219-e5b0), which quotes the operator's approval of this amendment, makes the halt reason of a worker or verifier dispatch fault carry a fixed label in place of the matched log line, as card 328 did for the referee. The check `the halt reason carries the op-fetch line` wanted the raw op-fetch line inside `halt_reason`. It is now `the halt reason carries the op-fetch label` and wants the whole reason to be `dispatch-configuration-fault: credential lookup failed for CLAUDE_CODE_OAUTH_TOKEN (op exit 1)`. It still proves that the operator is told which lookup failed and with what exit. Nothing else in the block changes. Criterion 2 describes the reason as it was.

Digest before: `sha256:5f404402b1158533adc698c8538fe5c544a22ce42275e5afa56758945c9352fe`. Digest after: `sha256:60e35fc70e68a2846d41642aa06f97e2f9d80eef3fb195d86a4aa602e46cda5f`.
```

### Amendment

| Item | Value |
| --- | --- |
| Earlier card and test | Card 108, `scripts/network-fault-smoke.sh` |
| Digest before | `sha256:5f404402b1158533adc698c8538fe5c544a22ce42275e5afa56758945c9352fe` |
| Digest after | `sha256:60e35fc70e68a2846d41642aa06f97e2f9d80eef3fb195d86a4aa602e46cda5f` |
| Moves | The check `the halt reason carries the op-fetch line`. Old: `halt_reason` contains the raw op-fetch line. New: `halt_reason` is exactly the category and the label |
| Carried forward | Every other check in the block |

The check becomes this line:

```text
check "the halt reason carries the op-fetch label" "$(eq "dispatch-configuration-fault: credential lookup failed for CLAUDE_CODE_OAUTH_TOKEN (op exit 1)" "$b_halt_reason")"
```

## Constraints

- What counts as a dispatch fault does not change: the shapes, the 512-byte limit and the two-second window stay. Card 108's test replaces the end of the shape list by its exact text, so leave that line as it is.
- The label table and its order do not change, nor does anything the referee records.
- The halt is otherwise as today: the category in `halt_reasons`, the stall marker, the returned verifier attempt, and no failure counted. The role's own log keeps the full line.
- Dispatch this card only from a base that carries card 432, which landed on the other build clone at `afbdb9c6`, so not before the clones merge. Until then the worker prompt forbids any edit to a frozen block.

## Checks

- red: bash scripts/dispatch-fault-halts-are-labelled-contract-smoke.sh
- green: bash scripts/dispatch-fault-halts-are-labelled-contract-smoke.sh ordinary
- green: bash scripts/network-fault-smoke.sh
- green: bash scripts/referee-missing-ruling-reason-contract-smoke.sh
- green: bash scripts/usage-error-smoke.sh
- green: bash scripts/verifier-route-recovery-contract-smoke.sh
- green: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/verifier-evidence-per-dispatch-contract-smoke.sh
- green: bash scripts/limit-resume-contract-smoke.sh
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh
- green: bash scripts/landing-subject-from-card-contract-smoke.sh
- green: bash scripts/paused-tick-is-announced-contract-smoke.sh
- green: bash scripts/repoint-queued-stage-contract-smoke.sh
- green: bash scripts/operator-accept-and-role-routes-contract-smoke.sh
- green: bash scripts/approved-parked-amendment-contract-smoke.sh
- green: bash scripts/evidence-only-repair-contract-smoke.sh
- green: bash scripts/automatic-retry-after-reap-contract-smoke.sh
- green: bash scripts/dead-verifier-exit-is-recorded-contract-smoke.sh
- green: bash scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh
- green: bash scripts/unwatched-fleet-escalates-contract-smoke.sh
- green: bash scripts/fleet-fire-parallel-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The label is recorded (P-20261219-e5b0).** `worker` and `verifier`: each kind of fault in card 328's table gives its label in the halt reason and the tick log, and no other text of the role's log leaves it. `long_line`: neither a long line nor one that is not valid text loses the label.
2. **One copy.** The verifier cites the one definition of the label function and its callers.
3. **Nothing else counts as a fault.** `limits`: a log of 512 bytes written two seconds after the start is a fault, and one byte or one second more is not. The verifier compares the shape list, the label table and its order with the dispatch base. Check 2: an ordinary error does not halt as one. Check 3 exits 0 as amended.
4. **The docs agree.** `docs`: the old statements are gone. The verifier reads the three changed sentences: one in `docs/tick-loop.md` and two in `docs/dispatch-contract.md`, each of which says that `halt_reason` carries a label.
5. **The amendment is the one named.** `owners`: card 108's block has the digest after, its card declares it and carries the note word for word, and the rest of the card is as it was.
6. **Neighbours stay green.** Checks 4 to 22.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/dispatch-fault-halts-are-labelled-contract-smoke.sh`
- **Assertions digest:** `sha256:82d8da82d2026bd2125c1f9154df0577bf2e086af6dd15d1de45297172181794`
- **Oracle proof:** Red on `3230d68d`, the merge of `dev` at `e2eaacf0`, and again on `dev` at `5c2197ab`, without 442 and 439. First failing assertion: `worker: worker: want the halt reason to end 'credential lookup failed for FIXTURE_NAME (op exit 1)', found 'dispatch-configuration-fault: PLANTED: error: failed to resolve FIXTURE_NAME (op exit 1) PLANTED'`. `verifier`, `long_line`, `limits`, `docs` and `owners` are red as well; `ordinary` is a control and passes. All seven cases pass on a disposable stand-in that carries the amendment. Twenty-three altered stand-ins each turned their named case red. Twenty-four neighbouring smokes, among them those of the last cards to change the tick and the controller, exited 0 on base and stand-in. The stand-in passes in the sandbox too. Card-test has not run. Logs are author scratch, not committed.
- **Residual risk:** The role is a dead PID and a prepared log, so no real CLI prints the fault. The label tells an operator which kind of fault it was. For the exact message they open the role's log.
- **Preparation receipt:** Harness card. Seats checked, both users of the fault reason and the readers of `halt_reason` closed over, base red and stand-in green recorded. Usage recorded by the parent.

## Out of scope

New fault shapes or labels, the referee's own path, the verifier route's `verifier_route_fault` record, and the pair hand-over (card 439).

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair, for one moved function, three sentences, one amended assertion and slow whole-fire Checks. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. Run them in the foreground. Colours in Checks describe the base; the candidate must exit 0 on all of them. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test other than the named amendment, or a change outside Scope fails acceptance.

## Family-specific notes

None. Repositories are disposable stand-ins.
