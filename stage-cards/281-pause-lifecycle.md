# Stage card 281: Notify once on pause and once on resumed dispatch

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/281-pause-lifecycle
- **Proposal:** P-20261116-d70e
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol worker at medium effort for the scoped change and Opus CLI verifier for independent contract and evidence review. The serial subscription run keeps the pairing used for stages 262 to 279.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Rewrote the active pause in the fixture. Defined episode identity, hook delivery, unknown windows and the first resumed role.
- **Depends on:** 280-pause-accounting

## Surfacing concern

A chat learns about a provider pause from a later check-in. Repeated ticks and early clears can produce duplicate or premature resume messages.

## Objective

Record one durable repo-scoped lifecycle notice per persisted provider pause and one at the first successful role dispatch after that pause.

## Inputs (read these in your own context)

- `scripts/tick.sh`, quota gate, provider refusal and role starts.
- `scripts/budget.sh`, pause writer and expiry reader.
- `scripts/lib/lifecycle_events.py`, episode deduplication.
- `memory/proposals.jsonl`, P-20261116-d70e.

## Deliverables

1. `scripts/tick.sh`, `scripts/budget.sh` and `scripts/lib/lifecycle_events.py`: Emit the two notices through the lifecycle store.
2. `docs/tick-loop.md` and `skills/yolo/SKILL.md`: Describe what triggers each notice and how to use the pause deadline.

## Constraints

A persisted reserve or provider refusal starts an episode. Rewriting the same active pause keeps its identity. A new pause after clear has a new identity even with the same reason and deadline. Coalesce consecutive clears before a successful start into one resume on the first successful worker, verifier, fixer or referee launch. Use `unknown` when no provider window is identified. Manual budget edits are outside scope. Deliver via lifecycle hooks. Keep existing admission and wake limits. A quota probe, pace/cutoff or unknown-data deferral without a persisted pause, cap halt, failed spawn, and an operator hold alone are each insufficient to emit a pause or resume. Expiry and early clear can each precede the first real start by several ticks.

Delivery here means a lifecycle record visible through the hook. No new idle wake type is required.

## Checks

- red: bash scripts/pause-lifecycle-contract-smoke.sh
- green: bash scripts/quota-pause-clears-early-contract-smoke.sh tick_proceeds
- green: bash scripts/limit-refusal-reset-contract-smoke.sh
- green: bash scripts/wakeups-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. A repeated reserve pause yields one `dispatch_paused` notice with numeric `until_epoch`, `window` and exact `reason`. Clearing it under an operator hold yields no resume. The first successful start yields one `dispatch_resumed` for the dispatched stage, repeated ticks leave the count unchanged, and a probe-only step past yields neither event. A refusal with no usable window records the actual deadline and reason with an explicit unknown window.
2. Independently drive the real expiry path with temporary budget, quota and fake spawns. Demonstrate a failed start before a successful one and two distinct pause episodes with separate notices. Check that the existing lifecycle hook surfaces both types to its owner. Record both budgets and lifecycle rows. Verify no extra notice on a cap halt or pace, cutoff or unknown-data refusal that sets no pause. Missing evidence fails. Verify documentation and the unchanged fleet wake limits in the diff.

## Contract test

- **Test file:** `scripts/pause-lifecycle-contract-smoke.sh`
- **Assertions digest:** `sha256:c777913e1d79cac234ea0a80c15874dacf56bf0bc758224d9f42a601308403da`
- **Oracle proof:** On `5f6e226`, the red Check exited 1. After two real reserve ticks the budget contained the expected deadline and the event store contained zero pause notices. A disposable producer exercised the real event store through repeated pause, clear under hold, first dispatch, replay, probe-only substitution and provider refusal.
- **Residual risk:** The candidate must exercise failed start before successful start, time expiry and episode identity across distinct pauses. The stand-in did not establish those paths.
- **Preparation receipt:** All 3 labelled green Checks passed on `5f6e226` with isolated fixtures. See `docs/reviews/2026-12-11-wave-2-baseline.md` for the shared exclusions. Record the final replay against the committed admission revision in the preparation receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is scripts/tick.sh, scripts/budget.sh, scripts/lib/lifecycle_events.py, docs/tick-loop.md, skills/yolo/SKILL.md. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.
