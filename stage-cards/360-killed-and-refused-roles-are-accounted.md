# Stage card 360: Killed and refused roles are accounted

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/360-killed-and-refused-roles-are-accounted
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261222-4ff4
- **Also closes:** P-20261222-5fd7, P-20261222-616b
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 350-ignored-build-output-is-not-a-deliverable
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** The frontier tier is deliberate. The change joins the heartbeat, five kill paths, two retry paths and the attempt counter in the tick's main function, where a mistake dispatches or charges a role twice. Opus 5.6 verifies from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `b80135e3`; findings folded in at the commit titled "card(360): fold in the cold read": a failed ledger or budget write, the `aborted` value on every kill row, rows with no identity on every kill path, reused process ids and the documented value are frozen, and criterion 4 assigns what no case covers.
- **Scope:** scripts/tick.sh, scripts/heartbeat.sh, docs/cost-log.md, scripts/killed-and-refused-roles-are-accounted-contract-smoke.sh

## Surfacing concern

Three faults were found by reading the tick. Each was then reproduced in whole fires at `bd5202ad`, and again at `6d9fa90d`.

- **A spend kill is dispatched again (P-20261222-4ff4).** `scripts/heartbeat.sh` kills a token outlier, or a Codex run past its weekly run cap, but writes the outcome only to `state/heartbeat.json`. The next pass overwrites that report and files the agent as `exited`. The tick then treats a killed verifier as an ordinary death and starts another, up to the cap. A killed worker is requeued by `tick --repair`, and by the automatic retry whenever its run worktree is still standing. In the usual order the reaper has already removed the worktree and the automatic retry declines.
- **A refused verifier loses an attempt (P-20261222-5fd7).** The attempt is counted at spawn. The provider-refusal branch clears the pid and says it does not consume an attempt, but never returns it. Three instant refusals stall the stage though no verifier ran.
- **Roles the tick kills are not charged (P-20261222-616b).** The kills for silence, wall clock and API errors write no cost-log row and add nothing to the budget, except for a verifier in an open fix loop. A worker the heartbeat kills is charged, but its row says `stalled`.

## Objective

A role that was killed or refused is accounted for as what it was: a spend kill waits for a person, an instant refusal costs no attempt, and every role the tick kills is charged once.

## Inputs (read these in your own context)

- `scripts/killed-and-refused-roles-are-accounted-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/heartbeat.sh`: the two kills, and the block that moves a dead agent to the recent-agents folder.
- `scripts/tick.sh`: `is_terminal_stall_marker`, `log_written_seconds_after_start`, `reap_worker_handoff`, `account_interrupted_role`, `auto_retry_dead_workers`, `supervise_worker_clock`, and in `_process_repo_locked` the API-error kill, the two verifier kills and the branch for a dead verifier with no artefact.
- `scripts/usage-limit.sh`: `USAGE_LIMIT_INSTANT_SECONDS`.
- `docs/cost-log.md`: "Interrupted dispatch accounting".

## Deliverables

1. `scripts/heartbeat.sh`: leave a durable record of each spend kill that a later heartbeat pass does not lose or rewrite.
2. `scripts/tick.sh`: when a worker or verifier is found dead without its output and the record shows the heartbeat killed that same process, stall the stage with `stall_marker: heartbeat_spend_kill` and treat the marker as terminal.
3. `scripts/tick.sh`: return the reserved verifier attempt on an instant provider refusal.
4. `scripts/tick.sh`: account a killed role before the stage is marked stalled, on the worker's silence, wall-clock and API-error kills and the verifier's silence and wall-clock kills. When the charge cannot be written, log one line, `cannot account interrupted STAGE/ROLE: ledger or budget write failed`, and carry on. A row with no pid, start time or identity keeps the line it has today.
5. `docs/cost-log.md`, "Interrupted dispatch accounting": in one sentence, name the silence, wall-clock and API-error kills and give `result: "aborted"` for them. Say that a spend kill by the heartbeat has the same result. Correct step 3 of the write order, which says a failed write always leaves the charge to be replayed: after a kill by the tick the stage still stalls and the charge is not retried.

## Constraints

- **Terminal means held.** Neither the automatic retry, `tick --repair` nor verifier re-dispatch starts the stage again. It stalls once, counts one failure, raises one escalation, is charged once, and a killed worker's output is still preserved.
- **The hold belongs to one process.** A record from an earlier run of the stage has no effect on a later one, with or without a clean-up of the record. That includes a later worker or verifier given the same process id. Match the role, the pid and a kill no earlier than the start time on the row. Do not compare that start time for equality with the agent registry's, which `scripts/register-agent.sh` stamps later. `scripts/requeue-stage.sh` belongs to another card and must not need a change.
- **Finished work wins.** A worker envelope or verifier verdict written before the kill is used as today, and its cost-log row keeps the result it has today, such as `pass`. Everything below about killed roles means one that left no output.
- **Ordinary deaths are unchanged.** A dead worker is still eligible for one automatic retry and for repair; a dead verifier is still re-dispatched within its cap.
- **Instant means the bound the worker already uses.** The log was last written from 0 to `USAGE_LIMIT_INSTANT_SECONDS` after `verifier_started_at`. Return exactly one attempt, never below zero. A later match, or one whose age cannot be established, keeps its attempt: the pattern also matches a verifier's own output, and an unconditional return would let such a stage repeat without bound.
- **One charge.** A role killed by the tick or the heartbeat leaves one cost-log row with `result: "aborted"` and one budget charge, and later fires, the retry and the reaper neither repeat nor lose it. Reuse `account_interrupted_role` and its dispatch identity.
- **Accounting never blocks a kill.** When the tick kills a role, neither missing identity nor a failed write to the ledger or the budget stops the kill, the stall or the fire. That charge is logged as above and not retried.
- **A spend kill is held whatever its accounting does.** The heartbeat has already killed the role. With no recorded identity the stage stalls with the marker and no charge. If the write fails, the fire may stop there as it does today for any dead role; nothing is dispatched, and a later fire that can write charges the kill once and stalls the stage.
- **An open fix loop is unchanged.** Its verifier is accounted as today, once, and its failed write still leaves the charge to the next fire.
- Kill thresholds, limits, budgets, caps and the failure count do not change. Add no field to `state.yaml`; its schema is outside Scope.
- Do not change `card_deliverable_paths`, `force_add_card_deliverables`, `log_unpreserved_card_mentions`, `commit_stage_work` or `preserve_failed_work`.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/killed-and-refused-roles-are-accounted-contract-smoke.sh
- green: bash scripts/auto-retry-smoke.sh
- green: bash scripts/bulk-repair-markers-contract-smoke.sh
- green: bash scripts/interrupted-spend-smoke.sh
- green: bash scripts/limit-refusal-keeps-work-smoke.sh
- green: bash scripts/pause-accounting-contract-smoke.sh
- green: bash scripts/verifier-clock-smoke.sh
- green: bash scripts/verifier-clock-contract-smoke.sh
- green: bash scripts/verifier-attempt-cap-smoke.sh
- green: bash scripts/outlier-uncached-smoke.sh
- green: bash scripts/quota-pace-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh
- green: bash scripts/failure-cap-counts-a-stage-once-contract-smoke.sh

## Acceptance criteria

Both seats run every Check. The verifier judges each criterion from its own runs on the candidate. Case names are those of the frozen smoke, which takes one as its argument.

1. **P-20261222-4ff4.** `outlier-worker-held`, `quota-worker-held`, `outlier-verifier-held`, `quota-verifier-held`, `requeue-clears-hold`, `reused-pid-is-not-held`, `unaccountable-spend-kill-is-held`, `spend-kill-charge-stays-owed`, `finished-role-is-honoured` and `ordinary-death-retries` pass.
2. **P-20261222-5fd7.** `refusals-cost-no-attempt`, `refusal-returns-one-attempt` and `late-match-keeps-attempt` pass.
3. **P-20261222-616b.** `silent-worker-charged`, `overrun-worker-charged`, `api-error-worker-charged`, `silent-verifier-charged`, `overrun-verifier-charged`, `failed-charge-still-stalls`, `unaccountable-kill-still-stalls`, `loop-verifier-charged-once` and `cost-log-doc` pass.
4. No case covers the following. The verifier answers each from the source, with a file and line citation for every item, and any that does not hold fails the criterion:
   - each tick kill still calls `terminate_process_tree`, and the heartbeat still stops children before the parent;
   - a dead pipeline tail reaches the same hold through `reap_worker_handoff`, and `pipeline_after_member_failure` still runs on every stall this card touches;
   - a loop verifier's failed write still leaves its pid and start time for the next fire;
   - no threshold, limit, budget, cap or failure count changed, and no field was added to `state.yaml`;
   - the write order in `docs/cost-log.md` is correct for both a kill by the tick and one by the heartbeat.
5. The whole frozen smoke exits 0 with twenty-two PASS cases, and `scripts/check-contract-test-gate.sh print` on that file prints the digest below. The remaining Checks exit 0.
6. `git diff --name-only <dispatch-base-sha>`, with the recorded SHA, lists only Scope paths and the card outside `state/`, and `git diff <dispatch-base-sha> -- scripts/tick.sh` leaves the five functions named in Constraints unchanged.

These named cases are the whole of criteria 1 to 3. Anything further goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/killed-and-refused-roles-are-accounted-contract-smoke.sh`
- **Assertions digest:** `sha256:eae105d174778eb44484792c0ae5d32692621bcbb6b55de756956fda22a49779`
- **Oracle proof:** At `6d9fa90d11c8e1eaf6331e9eda8f17e0d49d5939`, with card 350 landed, the smoke exits 1 with eighteen red cases and four green controls (`finished-role-is-honoured`, `ordinary-death-retries`, `loop-verifier-charged-once`, `unaccountable-kill-still-stalls`). First failure: `outlier-worker-held: the unattended repair pass requeued the killed stage`. `outlier-verifier-held` fails with `a killed verifier was dispatched again`, `refusals-cost-no-attempt` with `the stage is stalled after 3 refusals though no verifier ran`, each charge case with `0 cost-log rows` and `failed-charge-still-stalls` with `0 lines say that the worker killed for clock could not be charged`. A scratch stand-in passed all twenty-two on the host and in the Codex sandbox. Thirty-one mutants of it each failed at the intended case. They cover the marker missing from the terminal list, an unrecorded kill, a record matched by pid alone, without a time, or by the registry's start time, every death held, a kill preferred to finished work or to its result, the refused attempt always returned, zeroed or bounded at 30 seconds, a double or missing charge, the wrong `result` on each kind of kill, a missing identity or failed write that ends the fire, loops or goes unlogged, an owed charge dropped, a loop verifier uncharged, and the documented value left out.
- **Residual risk:** The fixture's roles are single processes, because listing a process tree may be refused in the Codex sandbox; criterion 4 covers the tree and the pipeline tail by reading. The API-error kill applies only to a worker known to be Claude, so its uncharged case loses the start time, not the identity. A kill and a new run of the same role with the same pid in the same second would be confused; start times are whole seconds. Card 163 was never built. Its smoke, `scripts/retry-after-reap-smoke.sh`, expects the kill record at `state/kills/<stage>.json`. This card leaves the place and format of its record open, so if card 163 is revived the two must agree. Card 364 may land before or after this one and re-pins `scripts/auto-retry-smoke.sh`, adding `--discard` in case (m) (`sha256:5985c8500831869b9da97ecb977fba195f13c13d0a9f48a7b408108351de599b`). The Check holds either way: with this card's stand-in, the current form, the amended form, and the amended form with card 364's stand-in all exit 0.
- **Preparation receipt:** Harness card. Base red, stand-in, mutants and regression rehearsal done. The parent records the final replay and usage.

## Out of scope

- Roles inside an open fix loop, which its own allowance and round limit bound.
- The automatic retry of a worker whose worktree the reaper has removed (card 163, recorded for the operator as P-20261222-8ac5).
- `docs/observability.md` and `docs/tick-loop.md`. Card 361 owns the second.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run every command from the checkout root, in the foreground, one at a time. The frozen smoke takes about four minutes on a quiet host, so give it a ten-minute timeout or run it case by case. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. A missing result fails its criterion. Put unrelated findings in `additional_findings`.

## Family-specific notes

The fixtures start only sleeping processes and stop them by recorded pid. `pgrep` and `pkill` are called by the code under test and may be refused in the Codex sandbox; the cases do not depend on them. No network or provider access is needed.
