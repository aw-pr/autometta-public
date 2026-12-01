# Stage card 197: Wake the fleet for verifier handoffs

## Metadata

- **Authored:** 2026-11-29
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/197-wake-for-verifier-handoffs
- **Depends on:** 196-wake-tick-on-enqueue
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** medium
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 2
- **Open decisions:** none
- **Cold read:** Claude Sonnet requested a measurable observer setup bound and finite timeout. Criterion 3 specifies both.
- **Pairing rationale:** Sol handles process lifecycle and controller shell code. Sonnet independently tests PID exit, state handoff and gate preservation.

## Surfacing concern

The 07-to-08 handoff in Cat Herdr took two seconds once the scheduler landed PASS but the report waited nearly four minutes for a tick. Verifier reassessment itself also waits for the next scan. Both can use stage 196's coalescing fleet request. Real launchd, live scopes and paid provider processes are outside the test fixtures.

## Objective

Schedule an early normal fleet scan when an orchestrator successfully puts a card back for verification or when the recorded verifier process finishes. The existing scheduler validates the result, lands eligible work and starts the next eligible card in that pass.

## Inputs

- `scripts/phat-controller.sh`
- `scripts/register-agent.sh`
- `scripts/spawn-verifier.sh`
- `scripts/spawn-verifier-panel.sh`
- `scripts/subscribers.sh`
- `scripts/reassessment-smoke.sh`
- `scripts/landing-dispatch-smoke.sh`

## Deliverables

1. Both successful reassess and resume-to-verifier paths publish through stage 196's helper after the durable state write and repository lock release. Read-only plan/claim and rejected operations remain silent. Publishing a hint must not undo a successful handoff.
2. Arrange a single prompt request after the recorded verifier PID exits for ordinary and panel registrations. Use a nonpolling OS exit event on macOS or an equivalent bounded process-completion hook. Cover fast or already exited PIDs, ensure observers release inherited file descriptors and cannot keep the spawn/tick blocked. Scope to the registered enabled repo with an installed request path. Handle the early-report race, replaced/stale registrations, missing outcome, and any unsupported host by relying on the normal heartbeat. A failure or missing report can prompt ordinary reconciliation but cannot advance a dependent.
3. Preserve the same-tick successor behavior, frozen checks and all eligibility, integration, quota and budget gates. The event path only requests a scan. Document the triggers and timer fallback in the existing scheduling section. Do not restart a service in either judging seat.

## Acceptance criteria

1. Both seats run `bash scripts/verifier-tick-wake-smoke.sh` in the candidate checkout. The real resume verb arms a scan and a real registered PID can write PASS while remaining alive without triggering premature landing. After its exit a pending request is visible within ten seconds.
2. Both seats run `bash scripts/reassessment-smoke.sh` and `bash scripts/landing-dispatch-smoke.sh`. Extend or supplement disposable fixtures to prove a successful reassessment signals after unlock and refusal is silent. Independently verify actual single-verifier and aggregate panel registration paths, including a short-lived child and redirected output. No live credentials, subscriptions, workers or launchctl jobs for tests.
3. Independent verifier demonstrates fresh PASS with a ready successor, dependency held for awaiting integration or FAIL, disabled/unregistered and timer-only hosts, coalescing concurrent hints, stale or missing reports and a lost watcher. Use existing frozen checks and deterministic temporary state. Demonstrate no change in attempts, authorisation or verdict from the signal itself. With a long-lived fixture child, observer setup must return within two seconds of reaching its hook. Bound any observer lifetime by the verifier wall-clock allowance plus existing stall grace (use a finite default for an absent budget). Exercise the timeout with a short fixture deadline; expiry may request a scan but cannot change stage state. Parent-lock timing evidence may instrument a temporary fixture only.

## Constraints

The 300-second heartbeat continues and handles lost events. Waking uses the normal scheduler. Preserve the original verifier PID and the existing stage-state, token and recovery accounting. Worker and verifier use temporary controller homes.

## Contract test

- **Test file:** `scripts/verifier-tick-wake-smoke.sh`
- **Assertions digest:** `sha256:f6eb089941c35b565e008e84992a1e4339f70d4db3f8027f1701f445a5f869a7`
- **Oracle proof:** Existing resume succeeds without a pending marker. A disposable positive control passed both frozen boundaries against the stage 196 candidate. A separate native kqueue probe observed exit of a same-user sibling PID. Reassessment and same-tick landing baseline smokes exited zero. Regression and gate proofs are required from both seats.

## Budget

- **Worker wall-clock:** 35 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 3M cache-inclusive tokens for one pair based on stage 196's first pair, with a 6M allowance estimate for two potential repairs. Initial preparation checkpoint 15 minutes.

## Dispatch envelope

Worker writes `state/envelopes/197-wake-for-verifier-handoffs.json`; verifier writes `state/verifiers/197-wake-for-verifier-handoffs.json` with commands and observations.

## Recovery log

- Attempt 1 started 2026-11-29 21:19:58 UTC at fa5f1bf. Independent verifier failed the normal registered exit path after a dashboard refresh replaces the live registry file for the same verifier. SDK usage updates also replace the file. First pair used 5,460,716 tokens. Preserved implementation de0dbe444b35be1b61fa7fd2ca33de9c60effd41 on wip/197-wake-for-verifier-handoffs-attempt-1. Original report, logs, state and recovery plan are in state/uat/197-wake-for-verifier-handoffs/attempt-1. The native reproducer is state/uat/197-wake-for-verifier-handoffs/native-handoff.py with --enrich and the failed replay is enrichment-initial.log.
- Attempt 2 starts from that preserved implementation. Restore only its eight implementation and smoke paths with the command below. Keep this updated card and its frozen assertion block and digest. Correct the registration semantics and the worker-authored supplementary regression that used file replacement as a proxy for re-registration. All accepted behavior stays binding.

Restore before editing:

```sh
git restore --source=de0dbe444b35be1b61fa7fd2ca33de9c60effd41 -- docs/setup.md scripts/landing-dispatch-smoke.sh scripts/lib/verifier_exit_wake.py scripts/phat-controller.sh scripts/reassessment-smoke.sh scripts/register-agent.sh scripts/spawn-verifier-panel.sh scripts/verifier-tick-wake-smoke.sh
```

Bind the observer to a unique registration generation that survives normal metadata rewrites, including dashboard transcript caching and SDK usage updates. Two registrations of the same PID within one second must remain distinguishable. Demonstrate the old observer cannot signal after a real newer registration, even within that second. Independently replay both ordinary registry writers, an enrichment before or during watcher startup and an exit afterward. Use isolated fixture homes and the normal commands. No changes to existing dashboard or SDK behavior are required. Limit any diagnostic retry to the expected transient condition and a short deadline. Reuse the first verifier's passing evidence on unaffected code and rerun the named card smokes on the candidate.
