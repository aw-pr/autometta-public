# Stage card 263: A worker's exit requests a scan

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/263-worker-exit-kicks-a-tick
- **Proposal:** P-20261127-d1db
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. Sol landed card 237, the same observer extended to two more roles, on its first attempt with this smoke style, so the seat can run the process-exit cases. The diff is a few lines, so medium effort and no frontier tier.
- **Open decisions:** 1. Should a worker that exits within 60 seconds (`USAGE_LIMIT_INSTANT_SECONDS`) of its stage's `started_at`, and has written no dispatch envelope, request a scan? Recommended: no, leave it to the timer. Such an exit is a provider refusal or a configuration fault, so nothing useful waits on it. When a refusal names a reset that passed in the last 15 minutes (`USAGE_LIMIT_RESET_GRACE_SECONDS`), `usage_limit_reset_epoch` returns now, so the rewind writes no real pause and counts no failure. Today the interval paces the redispatch that follows; with a kick on every exit, a provider that still refuses could be redispatched every few seconds for up to 15 minutes. A fast worker that did write its envelope still kicks. The oracle freezes this answer in `instant_exit_silent` and `instant_exit_with_envelope_requests`. Answering "yes, kick these too" means deleting `instant_exit_silent`, which changes the digest.
- **Cold read:** GPT-6.2 Sol (Codex, read-only) on 11 December 2026, pooled with cards 262 to 271. Four items, three material. The 60-second rule suppressed a fast successful worker too: narrowed to exits with no dispatch envelope, frozen in a new case. How elapsed time is measured and what a missing `started_at` does: rule stated in Deliverable 2 and a missing or unreadable `started_at` frozen as "requests". The worker seat's kqueue evidence: rebutted with card 197's worker run and the fallback seat stated in Family-specific notes. Minor: the observer deadline wording corrected to 15 minutes.

## Surfacing concern

A worker's exit is seen only when the LaunchAgent next fires. Across 96 exited dispatches in the autometta repo's recent-agents registry (15 to 27 November) the log was last written a mean 160 seconds before the tick noticed, a third of observed role time, so reaping, the verifier dispatch and landing all wait for the timer.

The mechanism to fix this already exists for every other dispatched role. `scripts/register-agent.sh` starts `scripts/lib/verifier_exit_wake.py` for a verifier (card 197) and for a fixer or referee (card 237). That observer waits for the registered PID to exit, checks the registration against stage state, and calls `request_fleet_tick`, the coalesced request that enqueue (card 196) uses. Workers were left out by scope, not by a recorded decision: card 197 was raised from a verifier handoff and card 237 from a referee ruling, and neither card's Out of scope or Decisions names workers. The proposal names `spawn-worker.sh`, `spawn-verifier.sh` and `tick.sh`; none of them needs to change.

## Objective

When a dispatched worker process exits, one coalesced fleet scan request is published at once, through the same observer and `request_fleet_tick` path a verifier, fixer or referee exit uses. The LaunchAgent interval stays as the backstop.

## Inputs (read these in your own context)

- `scripts/register-agent.sh`: `registration_id` (line 100) and `observe_exit` (lines 125 to 134)
- `scripts/lib/verifier_exit_wake.py`: `main`, its role allow-list and `current_registration`
- `scripts/spawn-worker.sh`: the worker launch, `update_stage_worker_pid` (line 418) before `register-agent.sh` (line 438)
- `scripts/subscribers.sh`: `request_fleet_tick`, `enabled_subscriber_for_repo`, `tick_request_dir_safe`
- `docs/setup.md`: the paragraph beginning "New cards and successful verifier resumes"
- `stage-cards/197-wake-for-verifier-handoffs.md` and `stage-cards/237-repair-role-exit-wake.md`
- `scripts/worker-exit-kicks-a-tick-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/register-agent.sh`: a `worker` registration gets a `registration_id` and starts the exit observer, as a verifier registration does. The verifier, panel-member, fixer, referee and `AUTOMETTA_DEFER_REPAIR_EXIT_WAKE` behaviour is unchanged.
2. `scripts/lib/verifier_exit_wake.py`: accept the `worker` role. A worker registration is current only while the stage row's `worker_pid` equals the registered PID and the registry entry keeps its `registration_id`; the same subscriber, request-directory and deadline rules apply as for the other roles. A worker exit is instant when, at the moment the observer sees the exit (or finds the PID already gone when it arms), no dispatch envelope exists at `state/envelopes/<stage>.json` or the legacy `state/handoffs/<stage>.json`, and no more than 60 seconds have passed since the stage row's `started_at`. An instant exit publishes no request (Open decision 1). A missing or unreadable `started_at` is not instant, so it requests. The rule applies to workers only.
3. `docs/setup.md`: in the paragraph named in Inputs, say that the observer also requests a scan when the recorded worker process exits.

## Constraints

Path claims: `scripts/register-agent.sh`, `scripts/lib/verifier_exit_wake.py`, `docs/setup.md`.

- `scripts/tick.sh` does not change. `scripts/spawn-worker.sh` does not change either: it records `worker_pid` in stage state before it registers the worker, so the registration-before-PID race card 237 handled for repair roles with `AUTOMETTA_DEFER_REPAIR_EXIT_WAKE` does not arise for a worker.
- The observer only publishes the request. It takes no repo lock, writes no stage state and no budget file, and never runs a tick itself. Reaping, the envelope check, the usage-limit rewind and pause, the instant configuration-fault halt, automatic retry, pipeline-pair and stacked-start handling, repo pauses and operator holds all stay with the tick, unchanged. If the repo lock is held or the repo is paused when the scan arrives, the tick behaves as it does on a timer fire.
- The observer watches the PID that `spawn-worker.sh` records as `worker_pid`, the same PID the tick tests with `kill -0`.
- A worker that exits before the observer is armed still requests a scan if its registration is current and its exit is not instant as defined in Deliverable 2. An instant exit requests nothing and is reaped on the timer (Open decision 1).
- The observer's deadline rule is unchanged: the registered wall-clock allowance plus half again; with no allowance registered, 600 seconds plus half again, 15 minutes. A worker that outlives it is reaped on the timer, as today.
- Every worker registration path is covered: a tick dispatch (serial, pipeline-pair tail, stacked start) and a manual `spawn-worker.sh` dispatch all register through `register-agent.sh` with role `worker`. A hand registration through `register-agent.sh` without `spawn-worker.sh` (the manual pattern in `CLAUDE.md`) leaves no `worker_pid` in the stage row, so it requests nothing, as for the other roles. The SDK worker route (card 98) is an unwired experiment, not a registration path.
- A frozen oracle owns no line outside its block, and no other frozen contract's block may change.
- British English, no em dashes, none of the repo's banned words.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). `landing-dispatch-smoke.sh` ("missing log line: worker 02-next") and `budget-fail-closed-smoke.sh` ("167 (h2): the healthy repo after the unreadable budgets was not dispatched") register workers through `spawn-worker.sh`, so they reach `scripts/register-agent.sh`; their first failures must not change.

## Checks

- red: bash scripts/worker-exit-kicks-a-tick-contract-smoke.sh
- green: bash scripts/repair-role-exit-wake-contract-smoke.sh
- green: bash scripts/verifier-tick-wake-smoke.sh
- green: bash scripts/verifier-route-recovery-contract-smoke.sh
- green: bash scripts/enqueue-tick-smoke.sh
- green: bash scripts/launchagent-fleet-smoke.sh
- green: bash scripts/reassessment-smoke.sh
- green: bash scripts/reassess-same-visit-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/fixer-role-contract-smoke.sh
- green: bash scripts/fixer-role-follow-ups-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh
- green: bash scripts/log-streams-smoke.sh
- green: bash scripts/subscription-usage-smoke.sh
- green: bash scripts/effort-flags-smoke.sh
- green: bash scripts/state-writable-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/auto-retry-smoke.sh
- green: bash scripts/limit-refusal-reset-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's thirteen cases are the whole of its coverage. Each case has its own controller home and request directory, and `bash scripts/worker-exit-kicks-a-tick-contract-smoke.sh <case>` runs one alone.
   - `worker_exit_requests`: a registered worker whose PID is the stage's `worker_pid` requests nothing while alive and one scan within ten seconds of its exit; stage state and a paused `budget.json` are byte-identical afterwards.
   - `already_exited`: a worker that exited before it was registered, after running past the 60-second window, still requests a scan.
   - `instant_exit_silent`: a worker that exits within 60 seconds of its stage's `started_at` with no dispatch envelope requests nothing.
   - `instant_exit_with_envelope_requests`: a worker that wrote its dispatch envelope and exits within those 60 seconds requests a scan.
   - `no_started_at_requests`: a worker whose stage row has no `started_at` requests a scan.
   - `rewrite_survives`: a registry entry rewritten in place (as the dashboard and usage writers do) before the exit still requests a scan.
   - `duplicate_coalesces`: with a request already pending, the exit leaves only `pending` in the request directory.
   - `stale_silent`: a worker whose `worker_pid` was cleared from the stage row before its exit requests nothing.
   - `disabled_silent`: a worker of a disabled subscriber requests nothing.
   - `no_request_dir`: on a controller with no request directory, registration succeeds and creates none.
   - `spawn_path`: a worker started by the real `scripts/spawn-worker.sh` (stub `op-fetch`) is recorded, the spawn returns through a pipe within 18 seconds while the worker still runs, and the worker's exit requests a scan.
   - `other_roles`: verifier, fixer and referee exits still request a scan, even within 60 seconds of the stage's start; a panel-member verifier and a deferred fixer registration still do not.
   - `docs`: a paragraph of `docs/setup.md` names both the observer and the worker.
2. The independent verifier confirms from the diff against the recorded dispatch base that no file outside the Path claims changed, that `scripts/tick.sh` and `scripts/spawn-worker.sh` are untouched, and, by reading the code, that the observer neither takes the repo lock nor writes state for a worker. It runs `bash scripts/landing-dispatch-smoke.sh` and `bash scripts/budget-fail-closed-smoke.sh` and confirms each first failure is unchanged from base. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/worker-exit-kicks-a-tick-contract-smoke.sh`
- **Assertions digest:** `sha256:406aeab3cf3556f28d37288dd887543f9907f2f67fd5d27cfc5be673349626cb`
- **Oracle proof:** On dev `08131bb`, each case run alone with `AUTOMETTA_HOME` exported to a temporary directory: `worker_exit_requests` exits 1 at "the recorded worker exited without requesting a scan within 10 seconds"; `already_exited` at "a worker that exited before registration did not request a scan"; `rewrite_survives` at "a registry metadata rewrite stopped the worker's exit request"; `spawn_path` at "a worker started by spawn-worker.sh exited without requesting a scan within 10 seconds", after the spawn had returned, `worker_pid` had been recorded and the stub worker had exited, so the path was reached; `docs` at "docs/setup.md has no paragraph naming both the exit observer and the worker"; `instant_exit_with_envelope_requests` at "a worker that wrote its envelope within 60 seconds of its start did not request a scan"; `no_started_at_requests` at "a worker whose stage row has no started_at exited without requesting a scan within 10 seconds". `instant_exit_silent`, `duplicate_coalesces`, `stale_silent`, `disabled_silent`, `no_request_dir` and `other_roles` pass, as regression guards should. Reachability witness: in `other_roles` the same fixture, registration and request directory produce a request for a fixer, referee and verifier on the base, so the worker reds are for the card's reason. Positive control: a stand-in of about fifteen changed lines (role `worker` added to the `registration_id` and `observe_exit` conditions and to the observer's allow-list, a worker-only instant check: no envelope and within 60 seconds of the stage row's `started_at`, a missing `started_at` counting as not instant, and the `docs/setup.md` sentence) passes all thirteen cases, alone in about 60 seconds and with four copies running at once in 68 seconds; `spawn_path` passed eight times out of eight with four copies at once. Mutants of the stand-in each fail their case: no instant check fails `instant_exit_silent`; an instant check that ignores the envelope fails `instant_exit_with_envelope_requests`; one that fails on a missing `started_at` fails `no_started_at_requests`; the check applied to every role fails `other_roles`; an observer that ignores the stage row fails `stale_silent`; a blocking observer start fails `spawn_path`; an observer for every role fails `other_roles`; a request that skips the subscriber and request-directory checks fails `disabled_silent` and `no_request_dir`; a second request entry fails `duplicate_coalesces`. Every Check listed green passed on the base and on the stand-in; `landing-dispatch-smoke.sh` and `budget-fail-closed-smoke.sh` kept their base first failures on the stand-in.

## Out of scope

Running a tick from the observer or from `spawn-worker.sh`. Scoping a request to one repo: `request_fleet_tick` asks for a fleet scan, and each busy repo in that scan charges a work tick against `clock_tick_cap` as a verifier exit already does. Changing the observer deadline, the LaunchAgent interval or `clock_tick_cap`. Wiring the SDK worker experiment. Hosts other than macOS, which keep the timer alone.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and need macOS: the observer uses `kqueue`, and the oracle fails at setup on any other host. The oracle runs real registrations against inert `sleep` processes and one real `spawn-worker.sh` dispatch whose `op-fetch` is a stub that sleeps for 25 seconds; fixture quota readings keep admission out of the way. The full file takes about 60 seconds alone. `spawn_path` uses a Codex worker on purpose: the Claude launch in `spawn-worker.sh` is a backgrounded subshell that keeps the spawn's stdout open until the worker exits, so a caller reading that stdout through a pipe waits for the whole run (seen on the base while building this oracle). That is outside this card and unchanged by it.

Seat evidence for the process-exit cases: the observer uses `kqueue` (`KQ_FILTER_PROC`) on a sibling PID. Card 197's worker, GPT-6.2 Sol in a Codex workspace-write seat, ran `scripts/verifier-tick-wake-smoke.sh`, which needs the same observation, and reported it green (its dispatch envelope; only `/bin/ps` was denied, which this card's Checks do not use). So no Seat gap is declared. If the worker seat is nevertheless denied process observation, the worker records that as an environment gap with the error, and the verifier's run of the oracle on the macOS host is the evidence for criterion 1.

Timing: `spawn_path` and the ten-second request waits are bounds, not measurements. A timing failure in any Check is decided by a serial rerun of that Check alone; the known-red contracts are judged unchanged from base unless the first failure is of a different kind. Every inert process is stopped before its case ends, so the detached observers exit with it; a request any late observer tried to publish would land only in the run's own temporary controller home.
