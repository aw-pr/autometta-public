# Stage card 285: Suppress idle token-cap wakes

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/285-idle-budget-wake
- **Proposal:** P-20261129-0f65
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
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Scoped the wake change to token-cap and retained the state-corrupt control. Defined unfinished work.
- **Depends on:** 281-pause-lifecycle

## Surfacing concern

A restored token cap legitimately recorded a breach after completed work, then spent a wake on an empty queue. The cap must still stop the next queued run.

## Objective

Reserve a budget-related run-blocked wake only while unfinished work is actually held by that halt.

## Inputs (read these in your own context)

- `scripts/lib/lifecycle_events.py`, halt event and live wake eligibility.
- `scripts/lib/wakeups.py`, action reservation.
- `scripts/budget.sh`, breach and admission paths.
- `memory/proposals.jsonl`, P-20261129-0f65.

## Deliverables

1. `scripts/lib/lifecycle_events.py`: For a token-cap halt, judge run-blocked wake eligibility from the live halt and unfinished queue together.

## Constraints

Only token-cap wakes change. Preserve all other causes, including state-corrupt when state is unreadable. Keep recorded breaches, spend latch and budget enforcement. Retain existing wake age and duplication limits. For a token-cap halt a completed queue, a truly empty queue, and unreadable queue state cannot justify a run-blocked wake. Preserve existing stage-specific wake actions.

This applies only to token-cap halts within the current action window. Count pending and in_progress rows as unfinished. Completed, failed, verifier_failed, stalled and retired rows alone do not qualify. Keep other halt reasons and the 24-hour action window unchanged. Check the fixture budget and UTC day before treating a midnight rollover as a product result.

## Checks

- red: bash scripts/idle-budget-wake-contract-smoke.sh
- green: bash scripts/action-wake-policy-contract-smoke.sh
- green: bash scripts/wakeups-smoke.sh
- green: bash scripts/budget-cap-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. A restored cap below recorded usage retains the breach and latch. While all work is complete the broker reserves zero blocked wakes. On subsequent pending work within the same live episode, admission still refuses and the broker reserves one action.
2. The independent verifier repeats the local broker case with an empty stage list, retired rows and unreadable state, then with an in-progress row. For token-cap only, confirm empty or unprovable work never wakes and unfinished work can. Prove state-corrupt still wakes with no unfinished work. Record live budget, queue and reservation rows. Missing evidence fails.

## Out of scope

Ageing an old halt outside the existing wake window and changing any budget gate.

## Contract test

- **Test file:** `scripts/idle-budget-wake-contract-smoke.sh`
- **Assertions digest:** `sha256:de9cb55d83973d442bc028ddcd875f4e97ac574771fd533367f92187d5bcc879`
- **Oracle proof:** On `5f6e226`, the red Check exited 1. The real token halt retained a breach and reserved a wake while the sole stage was completed. A disposable eligibility stand-in suppressed that reservation, kept admission blocked, and let the subsequent pending stage receive one run-blocked action.
- **Residual risk:** Review the candidate's unreadable-state handling and current episode check. The frozen control starts subsequent work within the existing wake age.
- **Preparation receipt:** All 3 labelled green Checks passed on `5f6e226` with isolated fixtures. See `docs/reviews/2026-12-11-wave-2-baseline.md` for the shared exclusions. Record the final replay against the committed admission revision in the preparation receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is scripts/lib/lifecycle_events.py. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.
