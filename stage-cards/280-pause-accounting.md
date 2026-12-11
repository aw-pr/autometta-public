# Stage card 280: Account for finished roles while paused

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/280-pause-accounting
- **Proposal:** P-20261117-9b5d
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol worker at high effort for the scoped change and Opus CLI verifier for independent contract and evidence review. The serial subscription run keeps the pairing used for stages 262 to 279.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Pinned zero fix rounds for the terminal failure. Exercised handoff retention and no new starts. The verifier owns active-writer, eligible recovery and release traces.
- **Path claims:** scripts/tick.sh

## Surfacing concern

The pause returns before role reaping. The ledger records a completed FAIL left uncharged and unpinned across a handover. Repeated ticks risk double charging if accounting and verdict settlement stop at different boundaries.

## Objective

Keep completed role accounting and preservation moving during a pause while holding all new roles and PASS integration.

## Inputs (read these in your own context)

- `scripts/tick.sh`, _process_repo_locked, completion and preservation paths.
- `memory/proposals.jsonl`, P-20261117-9b5d.

## Deliverables

1. `scripts/tick.sh`: Account for finished roles under an active budget pause, settle FAIL and preserve its candidate, and defer successful integration and all starts until ordinary admission permits them.

## Constraints

Scope covers worker and verifier results. No new role or classification call may start while paused. Existing fixer and referee collection remains outside this change. Keep existing caps, quota and operator holds. Preserve the finished worker handoff and PASS verdict for later processing. Respect live writer PIDs. Cover primary and pipelined roles through the existing accounting and completion rules. Do not widen fix admission or change provider-refusal handling.

A live writer means a running PID for the same dispatch. For an eligible failure preserve recovery eligibility and defer any model call. Replaying the completed evidence must never charge it again.

## Checks

- red: bash scripts/pause-accounting-contract-smoke.sh
- green: bash -n scripts/tick.sh
- green: bash scripts/quota-pause-clears-early-contract-smoke.sh tick_proceeds
- green: bash scripts/limit-refusal-keeps-work-smoke.sh
- green: bash scripts/failed-stage-not-awaiting-contract-smoke.sh c

## Acceptance criteria

1. Both seats run the Checks. With a real active pause and dead writers, each fixture charges exactly 321 tokens and one cost row even after replay. With zero fix rounds, a classified FAIL becomes verifier_failed, pins the candidate and produces a pending escalation. A PASS and worker handoff preserve the candidate and remain resumable while the base and queued successor stay put.
2. The independent verifier requires a local tick trace for an active writer and a finished pipelined member, and for release followed by PASS integration and successor dispatch. Report PIDs, before/after ref, cost and stage rows. For a live writer with an output file, expect no premature charge or consumption. For a finished member expect one charge and no premature integration, then one ordinary landing after release. Exercise a worker with an envelope and a live PID, then a verifier with a verdict and a live PID. For an eligible FAIL, preserve any pending classification, fixer or referee decision until release, without a new model call or lost recovery opportunity. Check a replay with both an operator hold and a pause. Neither may be cleared by settlement. A provider refusal retains its existing handling after the pause. Missing trace or bypassing a halt or admission gate fails acceptance.

## Contract test

- **Test file:** `scripts/pause-accounting-contract-smoke.sh`
- **Assertions digest:** `sha256:341fb77ff857e6fa8b00c535b2f96be18c67c2c09bece122ae780ec5b6f234c8`
- **Oracle proof:** On `5f6e226`, the red Check exited 1. The real tick logged the active pause and the first verifier charge was 0 instead of 321. A disposable stand-in reached the real FAIL settlement, WIP ref and escalation, held PASS and worker completion, and passed the replay assertions with one charge and one cost row per role.
- **Residual risk:** Pending recovery, active-writer, pipeline and release traces still need independent candidate evidence. A PASS must remain eligible for normal integration without another charge.
- **Preparation receipt:** All 4 labelled green Checks passed on `5f6e226` with isolated fixtures. One or more 65-second regression runs timed out under concurrent load and passed on a longer retry. See `docs/reviews/2026-12-11-wave-2-baseline.md` for the shared exclusions. Record the final replay against the committed admission revision in the preparation receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is scripts/tick.sh. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.
