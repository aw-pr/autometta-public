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
- **Cold read:** Pending independent Claude review before admission.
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

Keep the existing selection and termination rules. Use the registration's role and episode with `agent_event` in finished mode and the existing `request_fleet_tick` helper. The former reads fresh artefacts and deduplicates events. The latter handles subscriber eligibility and coalescing. Both interfaces already exist. Leave the observer, repair guards and heartbeat alone. Do not run a tick directly.

## Checks

- red: bash scripts/requeue-finish-contract-smoke.sh
- green: bash scripts/requeue-reset-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh requeue

## Acceptance criteria

1. A full requeue with an exited verifier and fresh FAIL leaves exactly one matching verifier finish notice carrying the original episode, stage, repo and FAIL result. An enabled disposable subscriber has a pending fleet scan without an observer.
2. The target returns to pending with its registration and verdict removed. The sibling registration stays byte-identical and receives no finish notice. Existing reset and attempt history Checks stay green.

## Contract test

- **Test file:** `scripts/requeue-finish-contract-smoke.sh`
- **Assertions digest:** `sha256:75024d0dafcd003e08b516c5d97b03e669f7b1866bdf6f580d5a8d08c0dfee57`
- **Oracle proof:** On `48620fce` with only the 296 planning pair added, the red Check exited 1 after reset and sibling checks passed. Both the finish notice and scan were absent. Calling the existing event and request helpers separately on the same fixture satisfied both output assertions. Both green Checks exited 0.
- **Residual risk:** A real observer may also publish. The verifier checks the diff for use of the existing episode and coalescing helpers, with no role-specific shortcut or direct tick.
- **Preparation receipt:** Harness class. Claims traced and focused regressions rehearsed on `48620fce` in the author host shell. Full frozen suite not replayed here. The operator owns the independent cold read, final replay and admission receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `scripts/requeue-stage.sh` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use disposable local fixtures only. No live controller, provider calls, GUI or network required.
