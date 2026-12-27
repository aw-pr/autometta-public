# Stage card 441: A ready repair can wait for the repo to be idle

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/441-reassessment-waits-for-idle
- **Source:** Weekly backlog, 23 December 2026. Approved on 22 December 2026 under the operator's words "Approve non-policy, report after (Recommended)". The three limits under Operator decision were asked separately. On 24 December 2026 the operator was asked "may one waiting repair hold back side-by-side running for up to 24 hours, with its repair claim extended to that deadline? I recommend yes", as the second of four decisions, and answered "yea to all of the m". After the three choices were explained in plain terms, the operator said the same day: "yes keep 441 at 24 hours".
- **Proposal:** P-20261217-aa23
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 440-dispatch-fault-halts-are-labelled
- **Scope:** scripts/phat-controller.sh, scripts/lib/reassessment.py, scripts/lib/repair_activity.py, scripts/tick.sh, docs/tick-loop.md
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 because the change joins the controller, the claim record and the tick's idle path, and its failure modes are races between them; a cheaper tier has the test to follow but not the judgement on what else may start. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 24 December 2026, read-only at `1188683c`. Findings folded in at the commit titled `card(441): the operator answers; fold in the cold read`: an expired request holds nothing back, the owner's updates and a replacement never shorten the claim, a paused repo's two cases are told apart, the same-stage replacement, the removed file and the tick-log reason are tested, and the other stage now really lands in one case. Checks 20 to 24 were called missing because the lane predates them; they are on `dev`.

## Surfacing concern

On explainer-batch 81 a chat had a validated repair ready while another stage owned the repo. `reassess` refused it, rightly, with `repo already has active work`. The chat had no way to leave the decision for later, so it watched the filesystem from outside until the repo went quiet. With cards queued, the tick starts the next one in the same fire that lands the last, so a chat can miss every gap.

## Objective

A chat leaves one reassessment waiting. The next idle fire arms it with every check repeated, or drops it and says why.

## Inputs (read these in your own context)

- `scripts/reassessment-waits-for-idle-contract-smoke.sh` (frozen). Read it first.
- `scripts/phat-controller.sh`: `pc_reassessment`, `pc_reassessment_locked`, `pc_with_repair_lock`, the `reassess` verb and the usage text.
- `scripts/lib/reassessment.py`: `main` from `mode, root, stage`, `validate_decision`, `checked_evidence`.
- `scripts/lib/repair_activity.py`: `current_claim`, `owner_check`, `mutate`.
- `scripts/tick.sh`: `dispatch_pending_stage_if_available`, the callers of `stacked_try_dispatch_tail` and `pipeline_try_dispatch_tail`, and how `fix_loop_referee_handoff` calls the controller.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `reassess <repo> <stage-id> <json> --when-idle`, in the usage text. In an idle repo it arms at once, as `reassess` does. In a busy one it runs every check that does not depend on the repo being idle, writes `state/pending-reassessment.json` and exits 0, paused or not. An idle repo that is paused or at a cap refuses, as `reassess` does. A refusal exits 3 and writes no request.
2. The request holds its own copy of the decision, the session that holds the repair claim, the deadline, and digests of the card, the worker envelope and the evidence file. The claim is extended to the deadline. While the request waits, neither a `claim`, `investigating` or `fixing` by its owner nor a replacement request makes the claim end before the deadline it already had.
3. The tick handles the request under its lock, wherever it would start a pending card, and before that card.
4. Releasing the repair claim removes the request.
5. `docs/tick-loop.md`, Fix loop section: what the option needs, what keeps, arms and drops a request, and the 24 hours.

### What a request needs

| Subject | Rule |
| --- | --- |
| Claim | The caller holds the current repair claim |
| Deadline | The decision has `dispatch_before`, at most 24 hours ahead |
| Number | One per repo. A second stage is refused with the name of the first. The same stage replaces its own |
| Stage | Not a member of the running pair, and not in an open fix loop, whose repairs the tick hands over itself |

### What the tick does with it

| At the fire | Result |
| --- | --- |
| Other work in progress, or a fix loop open | Kept. No pending card, pipeline tail or stacked start begins until the deadline. A request past it holds nothing back |
| Repo paused, or held by a budget gate | Kept until the deadline. A paused fire may leave an expired request in place, and the next fire that looks for a card drops it |
| Idle, and every check passes | Armed. A later fire starts the verifier through its usual gates |
| No other work, and the deadline passed, the claim was lost or is held by another session, a digest differs, or any check of `reassess` fails | Dropped: the request is removed, the stage is untouched, and an escalation and a tick-log line give the reason. The queue goes on |

## Operator decision

The proposal asks for a handoff at the next idle slot. These three limits are the author's, and the operator approved the recommended column on 24 December 2026. The alternatives are the ones that were not chosen.

| Limit | Recommended, and its cost | Alternative, and its cost |
| --- | --- | --- |
| What stands still | No tail and no stacked start begins while a request waits. The running work goes on, and the queue is serial until it ends. The repair is then armed before the next card. A paused repo starts nothing with or without a request | Hold back only the stage and its dependants. No overlap is lost, but a chain of tails can keep the repo busy until the request expires, which is the fault this card is for |
| Longest wait | 24 hours, so one request covers a night. A request nobody attends can cost overlap for that long at most | 4 hours. Less overlap at risk, but a long stage or a pause overnight outlasts it and the chat must ask again |
| Repair claim | Extended to the deadline. No other chat can take the repair until then unless the owner releases it | Not extended, and the request lapses with the claim after its usual half hour. The claim frees itself sooner, but the chat must renew it, which is the watching this card removes |

## Constraints

- Plain `reassess` behaves as today, and keeps every guard it has. The option relaxes only the two that ask for an idle repo, and only while the request waits.
- A waiting request spends no attempt, starts no agent and changes nothing on the stage.
- The tick never acts as the chat: it compares the recorded session with the claim's and does not take the claim over.
- Card 407's rules for an open fix loop are unchanged.
- No change to a schema, a skill or another frozen test.

## Checks

- red: bash scripts/reassessment-waits-for-idle-contract-smoke.sh
- green: bash scripts/reassessment-smoke.sh
- green: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/reassess-same-visit-contract-smoke.sh
- green: bash scripts/evidence-only-repair-contract-smoke.sh
- green: bash scripts/referee-handoff-contract-smoke.sh
- green: bash scripts/approved-parked-amendment-contract-smoke.sh
- green: bash scripts/operator-accept-and-role-routes-contract-smoke.sh
- green: bash scripts/repoint-queued-stage-contract-smoke.sh
- green: bash scripts/paused-tick-is-announced-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/rolling-pipeline-chain-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/verifier-evidence-per-dispatch-contract-smoke.sh
- green: bash scripts/limit-resume-contract-smoke.sh
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh
- green: bash scripts/landing-subject-from-card-contract-smoke.sh
- green: bash scripts/automatic-retry-after-reap-contract-smoke.sh
- green: bash scripts/dead-verifier-exit-is-recorded-contract-smoke.sh
- green: bash scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh
- green: bash scripts/unwatched-fleet-escalates-contract-smoke.sh
- green: bash scripts/fleet-fire-parallel-contract-smoke.sh
- green: bash scripts/facts-ledger-is-no-overlap-contract-smoke.sh
- green: bash scripts/corrected-contract-base-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh
- green: bash scripts/fixer-role-contract-smoke.sh
- green: bash scripts/reap-fix-loop-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/phat-controller-smoke.sh
- green: bash scripts/escalations-smoke.sh
- green: bash scripts/requeue-reset-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **A ready repair waits and is armed (P-20261217-aa23).** `waits`: a plain `reassess` is still refused, the request changes nothing, and after the other stage ends one fresh verifier starts on the preserved commit, before the queued card and with the decision as it was left. `idle_now`: an idle repo arms at once.
2. **An idle fire comes.** `no_new_tail`: no pipeline tail starts while a repair waits, the repair is armed once the other stage has landed, and a request past its deadline no longer holds a tail back. The verifier cites the line that holds a stacked start.
3. **A request is bound.** `refuses` and `one_at_a_time` cover the first table and a decision about another failure, except a member of the running pair, for which the verifier cites the line.
4. **Every check is repeated.** `drops` has a case for the deadline, the claim, each digest, the verdict and the run worktree. Each leaves the stage alone, writes the reason in an escalation and the tick log, and lets the queue go on.
5. **The claim.** `claim_kept`: it lasts until the deadline, also after its owner's updates. `release`: letting it go withdraws the request without an escalation. The verifier cites the lock under which the verb writes the request and the tick reads it.
6. **A pause keeps the request.** `paused`: a busy, paused repo takes the request and arms it after the pause, and an idle, paused one refuses. The verifier cites the line for a budget gate.
7. **Told.** `docs`: the usage text and `docs/tick-loop.md`. The verifier compares that text with the two tables.
8. **Neighbours stay green.** Checks 2 to 34.
9. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/reassessment-waits-for-idle-contract-smoke.sh`
- **Assertions digest:** `sha256:1b58f6ac13d31e05fae2f482785acbc68cdd44caa2f2bf076b99744c9cb64c7f`
- **Oracle proof:** Red on `3230d68d`, the merge of `dev` at `e2eaacf0`, and on `dev` at `f1d69763`, which has 442 but not 439 or 440. First failing assertion: `waits: a ready repair could not be left waiting`. All ten cases are red there. They pass on a disposable stand-in. 29 altered stand-ins each turned their named case red. The stand-in passes in the sandbox too, and with the stand-ins of 439 and 440 beside it. Twenty of the neighbours exited 0 on base and stand-in at `f1d69763`. The other Checks were compared with an earlier form of the stand-in, on `3230d68d` or `5c2197ab`, and exited 0 there. Logs are author scratch, not committed.
- **Residual risk:** The agents are stand-ins, and except in `no_new_tail` the other stage is ended by retiring it in the state file, not by landing it. While a repair waits, no pipeline tail or stacked card overlaps the running stage, for at most the request's own deadline. A chat that ends without releasing its claim leaves the request to be armed or to expire.
- **Preparation receipt:** Harness card. Seats checked, the readers of the repair claim and both callers that start a tail closed over, base red and stand-in green recorded. Usage recorded by the parent.

## Out of scope

More than one waiting request, waiting `fix` or `requeue` requests, the escalations skill, and the claim's usual half hour.

Neighbouring tests left out of Checks, because they never leave a request waiting and the paths they cover do not change:

- quota readings: `claude-usage-read-contract-smoke.sh`, `quota-follow-ups-contract-smoke.sh`, `quota-pace-smoke.sh`, `quota-unknown-hold-smoke.sh`, `quota-window-smoke.sh`, `vendor-staleness-smoke.sh`
- fleet fires, wake-ups and views: `enqueue-tick-smoke.sh`, `launchagent-fleet-smoke.sh`, `tick-profile-smoke.sh`, `schedule-a-start-contract-smoke.sh`, `fleet-escalation-wake-contract-smoke.sh`, `fleet-watch-sees-parked-and-waiting-contract-smoke.sh`, `fleet-watch-smoke.sh`, `wake-run-owner-contract-smoke.sh`, `verifier-tick-wake-smoke.sh`, `pause-lifecycle-contract-smoke.sh`, `status-loop-label-contract-smoke.sh`, `state-branch-smoke.sh`, `card-digest-at-queue-contract-smoke.sh`, `loop-policy-docs-contract-smoke.sh`
- landing and pairing: `landing-correctness-contract-smoke.sh`, `landing-hygiene-contract-smoke.sh`, `landing-rebase-smoke.sh`, `verifier-facts-contract-smoke.sh`, `ready-siblings-landing-contract-smoke.sh`, `ready-siblings-ordering-smoke.sh`, `failed-add-does-not-complete-a-stage-contract-smoke.sh`, `pipeline-eligibility-is-explained-contract-smoke.sh`. Checks 3, 12, 19 and 25 cover the landing path here.
- retries, preservation and fixer refusals: `attempt-ledger-contract-smoke.sh`, `auto-retry-smoke.sh`, `killed-and-refused-roles-are-accounted-contract-smoke.sh`, `preserve-failed-work-smoke.sh`, `verifier-attempt-cap-smoke.sh`, `repeated-fixer-refusals-contract-smoke.sh`, `fixer-dispute-evidence-contract-smoke.sh`, `failed-stage-not-awaiting-contract-smoke.sh`. Checks 26 to 30 cover the claim and the reassessment helper.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 180 minutes
- **Verifier wall-clock:** 120 minutes
- **Spend basis:** 8M cache-inclusive tokens per worker/verifier pair, for one verb option, one record and one step of the tick, with slow whole-fire Checks. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. Run them in the foreground. Colours in Checks describe the base; the candidate must exit 0 on all of them. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test, or a change outside Scope fails acceptance.

## Family-specific notes

None. Repositories and agents are disposable stand-ins.

## Recovery log

- Fixer round 1, dispatched 2026-12-24T12:35:15Z on base 0b858a6a8f241444f04e27bbb6c0274f4dcb4680. Fixed from d1434d65f3cd2e9764a88b1143853c9c3a2214ae (wip/441-reassessment-waits-for-idle-attempt-1) in ce152840956ebb402d3dc27f45efa7c0c21f32a6. Shared decision copy failure returned the --when-idle refusal status for plain reassess.. Evidence in state/uat/441-reassessment-waits-for-idle/fix/1/evidence.md.
