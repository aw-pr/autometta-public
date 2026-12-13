# Stage card 297: Publish role completion and request a scan on requeue

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/297-requeue-finish
- **Proposal:** P-20261211-b4cf
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements the shell change. Opus 5.5 independently verifies the offline fixtures and diff. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus, 13 December 2026, read-only (read2.review, 297). No execution claimed. The author confirmed approval in the canonical proposal history at 2026-12-13T20:02:24Z. The review checkout held only the proposal. No dependency on 296.
- **Path claims:** scripts/requeue-stage.sh

## Surfacing concern

A full requeue unlinks a matching registration before heartbeat can report the exit. It then purges the verdict that would explain the exit. An exit observer may never see that registration again.

## Objective

When requeue retires a registered agent, preserve its normal finish notice and request a fleet scan through the existing coalescing mechanism.

## Inputs (read these in your own context)

- `scripts/requeue-stage.sh`, matching registration loop and artefact purge.
- `scripts/heartbeat.sh` and `scripts/lib/lifecycle_events.py`, finished agent event and verdict freshness.
- `scripts/subscribers.sh` and `scripts/lib/verifier_exit_wake.py`, subscriber eligibility and fleet request.
- `scripts/lib/repair_activity.py`, guarded requeue entry point.

## Deliverables

1. `scripts/requeue-stage.sh` must use the normal lifecycle finish path for each matching registration before evidence is purged and request a fleet scan for the affected subscriber.

## Constraints

Keep selection, process termination, repair guards, budget rules and existing exit codes. Only a full requeue retiring a matching registration triggers this work. That includes `--keep-budget` when it retires one. Housekeeping and a reset without a match do neither.

After existing process handling, call `agent_event` in finished mode with each original registration while its evidence is still in place. This includes an agent stopped by requeue. Keep the normal `unknown` result without a fresh verdict. Leave outcome and recent-agent archival to the existing lifecycle machinery. Do not invent a requeue verdict.

Only after a successful pending reset and applicable budget handling, request a coalesced scan via `request_fleet_tick`. A spend halt with exit 3 retains the finish notice but requests no scan. The helper owns subscriber eligibility. Both notifications are advisory. A failed import, source or helper must not abort the reset or mask its result. Do not invoke a tick directly or change heartbeat or the observer.

## Checks

- red: bash scripts/requeue-finish-contract-smoke.sh
- red: bash scripts/requeue-finish-contract-smoke.sh disabled
- red: bash scripts/requeue-finish-contract-smoke.sh capped
- green: bash scripts/requeue-finish-contract-smoke.sh unmatched
- green: bash scripts/requeue-finish-contract-smoke.sh reset
- green: bash scripts/requeue-finish-contract-smoke.sh ledger

## Acceptance criteria

1. With an exited verifier and fresh FAIL, publish exactly one matching verifier finish notice carrying the original episode, stage, repo and FAIL. An enabled disposable subscriber gets a pending scan without an observer. A disabled subscriber still gets the notice but no scan. An exhausted tick cap preserves the halt and exit 3, with the notice and no scan.
2. The target returns to pending with registration and verdict removed. The sibling registration stays byte-identical and receives no finish notice. With only the sibling registered, neither a finish nor a scan appears. The isolated reset and attempt history regressions pass.
3. The independent verifier runs `nl -ba scripts/requeue-stage.sh` alongside the dispatch-base diff and traces the following paths against the named helpers in Inputs. Record file and line evidence for each. Fail on a missing witness or a conflicting path.
   - Trace both an exited agent and one stopped by the existing kill path. Confirm the role-independent finished call uses the original episode after termination handling and before artefact deletion, with normal freshness and unknown handling. Reject reconstruction after purge, a fabricated outcome or a new archive requirement.
   - Trace successful full reset, `--keep-budget`, housekeeping and exit 3. Confirm the scan follows the state write and applicable budget handling only on success with a match. Check the subscriber helper handles absent subscribers and coalesces an observer's existing request. Reject a direct tick.
   - Inspect error handling under `set -e` for lifecycle import, subscriber sourcing and both calls. Verify failures remain advisory and leave the reset and budget result intact. Do not kill a real process or contact a live controller.

## Contract test

- **Test file:** `scripts/requeue-finish-contract-smoke.sh`
- **Assertions digest:** `sha256:82fd8493f85804f1e5d8590f522340802e89391c9503d17e23bb21e6f22139bb`
- **Oracle proof:** On `d8090d07` with the revised smoke, all three reds exited 1 after the reset and sibling assertions. The enabled case lacked both outputs. Disabled and capped lacked the notice, with no scan and the expected exits 0 and 3 respectively. All three green Checks exited 0. Separate helper controls satisfied the enabled and disabled assertions. Injected pending directories failed disabled and unmatched controls.
- **Residual risk:** Final files cannot prove publication order, live process handling or advisory failure behaviour. Criterion 3 assigns these to independent review.
- **Preparation receipt:** Harness class. Author traced claims and rehearsed the focused Checks in the host shell. Claims reviewed and focused regressions rehearsed. Shared baseline at `f9bd1de3` (160/181 green) and named exclusions in `docs/reviews/2026-12-13-batch-290-299-baseline.md`. The admission receipt records the final revision, host and sandbox replay and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `scripts/requeue-stage.sh` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use only the wrapper commands above. They isolate HOME, both controller homes, scratch and Git config for every requeue. The reset case runs `scripts/requeue-reset-smoke.sh` and ledger runs `scripts/attempt-ledger-contract-smoke.sh requeue` under that isolation. No live controller, provider calls, GUI or network required.
