# Stage card 196: Wake the fleet tick when a card enters the queue

## Metadata

- **Authored:** 2026-11-29
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/196-wake-tick-on-enqueue
- **Worker effort:** medium
- **Verifier effort:** medium
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 2
- **Dispatch:** serial
- **Pairing rationale:** Sol implements the enqueue and tick shell paths. Sonnet independently checks event ordering and installation compatibility.
- **Open decisions:** none
- **Cold read:** Claude Sonnet identified queue-directory relaunch, legacy template, cron and activation checks. The independent verifier covers these below.

## Surfacing concern

A queue is running on the host. The operator will activate the tested scheduler between fleet passes. Both dispatched seats exercise temporary controller homes with service control stubbed. Editing a live plist, booting out a job, starting another fleet tick or inserting a real test card is outside the worker and verifier assignment.

## Objective

Newly accepted work can wake the existing macOS fleet job promptly. Its five-minute heartbeat still handles ordinary transitions and catches missed requests.

## Inputs

- `scripts/add-stage.sh`
- `scripts/tick.sh`
- `scripts/install-launchagent.sh`
- `templates/launchagent.plist.tpl`
- `scripts/subscribers.sh`
- `scripts/phat-controller.sh`
- `scripts/launchagent-fleet-smoke.sh`
- `docs/setup.md`

## Deliverables

1. After a new row is persisted for an enabled subscriber, leave one pending request in a controller-local directory watched via launchd QueueDirectories. Scope identity to the actual subscriber path. Failed or duplicate inserts, other controller homes and unsubscribed repos must not wake this fleet. Multiple arrivals coalesce. A signal write failure is diagnostic and the successfully queued row remains eligible for the heartbeat.
2. The same fleet job consumes pending demand at scan start. A card added after consumption can request a follow-up, including after its repo has already been scanned. Preserve normal gates, single-job scheduling and the configurable heartbeat. Synchronise admission with other writers where the earlier scan or a simultaneous enqueue could lose a row. Preserve the queue-card entry point and its lock ownership. Ensure a wake issued by that path can still reach its repo once admission releases the lock.
3. Ensure an install using either the canonical template or an existing subscriber template produces a working watched directory and matching controller environment, preserving operator customisations and the stable binary path. Document activation between ticks and the timer fallback in the existing scheduling docs. Keep cron hosts functional.

## Acceptance criteria

1. Both seats run `bash scripts/enqueue-tick-smoke.sh`. Inspect the rendered plist, enqueue burst, mid-scan enqueue, follow-up scan and negative cases.
2. Both seats run `bash scripts/launchagent-fleet-smoke.sh`. Independently exercise an old subscriber template and custom controller home in a fixture. Verify interval and environment, including event path agreement, AbandonProcessGroup, stable CLI path and a custom plist key. Check documented idle activation and rollback. Use only fixture launchctl and temporary HOME.
3. Verifier independently exercises simultaneous enqueues, queue-card with its lock, disabled and unregistered same-basename targets, a failed signal write and an existing paused or otherwise gated subscriber. Report queue contents, request count, scan/dispatch evidence and exit status. A held enqueue can be retried after the lock clears. Exercise a timer-only controller without a request directory. Verify safe directory ownership and that stray entries or a failed consume cannot cause repeated work scans. Existing admission, pause, budget and quota gates continue to own dispatch decisions.

## Constraints

Use the same fleet job and periodic scanner. Do not use chat wakeups or introduce an independent scheduler. Do not edit frozen assertions or perform live service changes in either seat. Preserve both normal queue writers' supported inputs and use disposable synthetic controllers for behavioral proofs.

## Contract test

- **Test file:** `scripts/enqueue-tick-smoke.sh`
- **Assertions digest:** `sha256:18a4c94a656c4da557d913d95ff86fc2e3abcc9e99faae38801e50270fb73ba1`
- **Oracle proof:** Baseline 6c6f1cb fails on the missing QueueDirectories entry. A disposable reference passed the enqueue and mid-scan assertions. A separate native launchd fixture ran two serial passes for two bursts of demand before its 300-second timer elapsed. Both seats must demonstrate full green on the candidate. Additional independent evidence is required for concurrency, legacy templates, gate preservation and signal write failure.

## Budget

- **Worker wall-clock:** 35 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** Estimated 1.8M cache-inclusive tokens per pair, 3.6M for two potential repairs. Initial preparation checkpoint 15 minutes.

## Dispatch envelope

Worker writes `state/envelopes/196-wake-tick-on-enqueue.json`. Verifier writes `state/verifiers/196-wake-tick-on-enqueue.json` and cites commands and results from the candidate.

## Recovery log

- Attempt 1 started at 20:33:42 UTC on 29 November 2026 from e1bb3d4. Worker passed; independent verifier failed criterion 3. An empty unsafe request directory prevented a timer invocation reaching a queued row. The verifier independently reproduced the same issue. Preserved at f01fe3f8be8fa8215e5e5f73db0cb0b9bdc2e1cd on wip/196-wake-tick-on-enqueue-attempt-1. Evidence is in state/uat/196-wake-tick-on-enqueue/timer-fallback-observation.txt and fallback-replay.log.
- Attempt 2 repairs the heartbeat fallback on 656e26a2255df94fbd24b3e81bf69848fa6a7e74. The original eligibility checks and oracle are unchanged. Candidate passes the failed replay, both card smokes and the custom interval boundary. Send this exact commit to the independent verifier under the existing allowance.
