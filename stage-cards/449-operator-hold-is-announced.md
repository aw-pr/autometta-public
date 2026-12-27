# Stage card 449: An attending chat hears of an operator hold and of the first start it refuses

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/449-operator-hold-is-announced
- **Source:** Backlog after the 24 December cutover. Operator, 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens."
- **Proposal:** P-20261223-681f
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 448-landing-carries-the-accepted-card
- **Scope:** scripts/hold.sh, scripts/budget.sh, scripts/tick.sh, scripts/lib/lifecycle_events.py, scripts/lib/wakeups.py, schemas/budget.json, docs/tick-loop.md
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Two notices through machinery that exists, with every place named, so Sol 6.2 at medium suffices. Opus 5.6 judges from the other family that a hold still refuses exactly what it refused. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 24 December 2026, read-only at `4399530b`. Findings folded in at the commit titled `card(449): fold in the cold read`: the summary is given for every state, a change notice that cannot be written is lost, and that is tested for each verb and state, `docs` covers the wake-up section, and `schema` checks types and required fields.

## Surfacing concern

On 23 December a person placed an operator hold on emergence-lab at 17:30Z. A run was scheduled there for 22:00Z, and from 22:02Z the tick refused its first card on every fire. Neither event produced a lifecycle notice. The attending chat found both 35 minutes after the start, at a backstop check-in, and could have handed back at 17:30Z.

`scripts/hold.sh` writes `operator_hold` and prints. `operator_hold_dispatch_gate` in `scripts/tick.sh` writes a log line. Neither publishes anything.

## Objective

A chat attending a repo gets one notice when a person changes the operator hold, and one the first time a hold refuses a start.

## Inputs (read these in your own context)

- `scripts/operator-hold-is-announced-contract-smoke.sh` (frozen). Read it first.
- `scripts/hold.sh`
- `scripts/budget.sh`: `budget_hold_filters` to `budget_release_hold`, and `budget_publish_pause_lifecycle`, whose mark-after-publishing pattern fits here.
- `scripts/tick.sh`: `operator_hold_dispatch_gate`. Every start a hold refuses passes through it, the fixer's included.
- `scripts/lib/lifecycle_events.py`: `emit`, `agent_run_id`, `main`.
- `scripts/lib/wakeups.py`: `KINDS`, `eligible_events`.
- `docs/tick-loop.md`: "Lifecycle notices" and "Bounded native idle wake-ups".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. The two notices in the table, published through `emit`.
2. `scripts/lib/wakeups.py` admits both kinds as routine, so that an idle chat is woken inside its present share.
3. If the hold's record gains a field, `schemas/budget.json` describes it.
4. `docs/tick-loop.md` lists both notices under "Lifecycle notices", and names both kinds in two sentences of "Bounded native idle wake-ups": the one that says which events qualify, and the one that says which use routine capacity.

| | `operator_hold_changed` | `operator_hold_refused` |
| --- | --- | --- |
| Sent when | `autometta hold` or `autometta release` changes the hold's state or its cutoff | A hold in force first refuses a start, of any role |
| How often | Once for each change, also for several within one second. It is sent as the command runs and never later | Once for each hold, however long it lasts. Event files are deleted after seven days, so the fact that it was sent is kept with the hold |
| Not sent when | The command leaves state and cutoff as they were, or the tick applies a cutoff or an armed hold | The hold refuses again, or refuses nothing |
| Fields besides the usual ones | `state` (`held`, `scheduled`, `armed` or `released`) and, for a cutoff, `at` | `stage`, that stage's `run_id`, and `held_at` |
| Summary | `held`: the time the hold took effect. `scheduled`: the cutoff. `armed`: that the hold waits for the next pause. `released`: the same for the hold that was released, so a released armed hold is said to have waited for the next pause | Names the stage and the time the hold took effect |

For both, `evidence` is the repo's `state/budget.json` and `wake_action` is false.

## Constraints

- A notice is advice. If it cannot be written, the verb prints and exits as today and the tick refuses the start as today. A change notice that cannot be written is lost: the hold itself is on record, and a repeated notice could describe a hold that has since changed. A refusal notice that cannot be written is sent at a later refusal.
- What a hold refuses, when it takes effect, who can lift it and how a held fire is counted stay the same.
- No wake-up limit changes, and neither kind becomes an action.
- No change to a skill, to `MANUAL.md` or to another frozen test.

## Checks

- red: bash scripts/operator-hold-is-announced-contract-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/cap-and-hold-verbs-contract-smoke.sh
- green: bash scripts/schedule-a-start-contract-smoke.sh
- green: bash scripts/pause-lifecycle-contract-smoke.sh
- green: bash scripts/paused-tick-is-announced-contract-smoke.sh
- green: bash scripts/loop-notices-contract-smoke.sh
- green: bash scripts/per-chat-wake-share-contract-smoke.sh
- green: bash scripts/routine-share-shows-contract-smoke.sh
- green: bash scripts/wake-delivery-gaps-contract-smoke.sh
- green: bash scripts/wake-run-owner-contract-smoke.sh
- green: bash scripts/action-wake-policy-contract-smoke.sh
- green: bash scripts/idle-budget-wake-contract-smoke.sh
- green: bash scripts/catch-up-collapse-contract-smoke.sh
- green: bash scripts/bounded-hook-history-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh
- green: bash scripts/quota-pause-clears-early-contract-smoke.sh
- green: bash scripts/limit-resume-contract-smoke.sh
- green: bash scripts/reassess-same-visit-contract-smoke.sh
- green: bash scripts/reassessment-waits-for-idle-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh
- green: bash scripts/batch-preparation-scripts-contract-smoke.sh
- green: bash scripts/yolo-park-card-defect-contract-smoke.sh
- green: bash scripts/wakeups-smoke.sh
- green: bash scripts/fleet-escalation-wake-contract-smoke.sh
- green: bash scripts/escalation-context-smoke.sh
- green: bash scripts/fleet-watch-smoke.sh
- green: bash scripts/wake-owner-handoff-contract-smoke.sh
- green: bash scripts/quota-hold-visibility-contract-smoke.sh
- green: bash scripts/limit-refusal-reset-contract-smoke.sh
- green: bash scripts/budget-cap-smoke.sh
- green: bash scripts/small-truth-ups-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **A change by hand is announced (P-20261223-681f).** `by_hand` covers all four states, each command that changes nothing, and changes in quick succession. `by_tick`: a hold the tick puts into force is not announced as a change.
2. **The first refusal is announced once.** `refused`: once for a hold over several fires and after the event files are gone, again for a new hold, and the held fires still count as idle and start nothing. `other_starts`: a successor, a fixer and a hold that began at a cutoff.
3. **Advice only.** `store_unavailable`: with no store, a hold, a cutoff, an armed hold and a release of each print and exit as today. The refusal is announced later and the changes are not. The verifier cites the lines that keep a failed notice from changing the verb's exit or the refusal.
4. **An idle chat is woken.** `wake`: both kinds use the routine share in both families and stop at its cap.
5. **Recorded and told.** `schema` checks each recorded hold against the types and required fields in `schemas/budget.json`, without a Python module a seat may lack. `docs` covers all three places. The verifier compares the text with the table.
6. **Neighbours stay green.** Checks 2 to 34.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/operator-hold-is-announced-contract-smoke.sh`
- **Assertions digest:** `sha256:3d4125a66c48ae87d64605f2becd88050350a6864935c660ddeccd6e3ab4f941`
- **Oracle proof:** Red on `f0ee1f6e`, without cards 447 and 448, whose changes this test does not use. First failing assertion: `by_hand: a hold placed by hand: got [0 ], want [1 held]`. `by_tick`, `refused`, `other_starts`, `store_unavailable`, `wake`, `schema` and `docs` are red as well. All eight cases pass on a disposable stand-in that also holds card 448's, on the host and in the Codex sandbox. Twenty-three altered stand-ins each turned their named case red. Logs are author scratch, not committed: `base449.log`, `green449.log`, `mut449.log`, `regress.log`.
- **Residual risk:** A change notice lost to an unwritable store is not repaired. Native delivery is not exercised; `wake` stops at the reservation. A change notice carries no run, so with both a repo slot and a run slot held it goes to the repo slot's chat. A verifier recovered from a launch fault that waits for the hold is not announced: it does not pass through the gate and is no new start. A chat that places a hold itself normally sees the notice at its next tool call, which spares it the wake.
- **Preparation receipt:** Harness card. Seats checked, every caller of the gate read, base red and stand-in green recorded. The other neighbours `card-lint.sh` names share a file with this change and none of the lines. The nearest of them passed on the stand-in, and all run in the merged Checks before the cutover. `scripts/budget-fail-closed-smoke.sh` is left out because it is red on the base: its fixture card names no worker, so the route preflight defers the start. Usage recorded by the parent.

## Out of scope

Announcing a cutoff or an armed hold as it takes effect, the wording in `skills/yolo/SKILL.md`, and any change to wake-up limits.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 90 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair. Card 399 added one such notice and measured 4,249,989 in one attempt; this one has more Checks. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, and repeat the same call while it exits 3. FILE lies outside the deliverables. Record revision, command, exit and the printed result line for each Check. Colours in Checks describe the base; the candidate must exit 0 on all of them. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test, or a change outside Scope fails acceptance.

## Family-specific notes

None. Repositories and controller homes are disposable stand-ins.
