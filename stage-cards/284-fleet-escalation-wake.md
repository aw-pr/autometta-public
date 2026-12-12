# Stage card 284: Alert the fleet owner when a repo action needs attention

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/284-fleet-escalation-wake
- **Proposal:** P-20261127-3eba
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
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Defined the episode key, age override, expired delivery and capacity controls. Increased timing slack.
- **Path claims:** scripts/lib/wakeups.py, scripts/escalations.sh

## Surfacing concern

Pending escalations can sit for hours and a live registration with a latched or expired outstanding wake can shadow the fleet owner.

## Objective

Route one bounded action to the fleet owner when an escalation remains unanswered for 30 minutes or an actionable repo wake is blocked by a stuck owner.

## Inputs (read these in your own context)

- `scripts/lib/wakeups.py`, flush, owner availability and action keys.
- `scripts/escalations.sh`, pending and processed records.
- `scripts/lib/lifecycle_events.py`, canonical live episodes.
- `memory/proposals.jsonl`, P-20261127-3eba.

## Deliverables

1. `scripts/lib/wakeups.py` and, if needed for escalation identity, `scripts/escalations.sh`: Add a fleet-owner action for pending age and stuck-owner fallback using existing reservation and transport.

## Constraints

Use creation time for the inclusive 30-minute threshold. A processed escalation is answered. Keep healthy owners preferred for ordinary events. A latched transport or outstanding batch older than the existing wake expiry makes that owner stuck. A fresh pending batch alone does not qualify. Coalesce escalation and fallback for the same live action, preserve owner latch and pending state, and retain per-chat, per-flush, cooldown and rolling caps. No new transport or polling loop.

A pending escalation still unanswered at 30 minutes goes to the fleet even with a healthy repo owner. Fallback for ordinary actions requires a latch or a pending batch older than MAX_AGE (15 minutes). Use the affected canonical repo, stage and current failure episode, matching the pending record to that episode by kind and creation time. Reject stale or ambiguous matches. For the overlap case use the temporary broker and mocked clock from the smoke. Require no duplicate for the live episode. In the no-owner case verify both no reservation and no native queue call. Also repeat with exhausted daily capacity and active cooldown. No limit changes.

## Checks

- red: bash scripts/fleet-escalation-wake-contract-smoke.sh
- green: bash scripts/action-wake-policy-contract-smoke.sh
- green: bash scripts/per-chat-wake-share-contract-smoke.sh
- green: bash scripts/wakeups-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. The fleet receives an action at 30 minutes, or via fallback for latched and expired owners. No early age, fresh pending, processed or capacity-blocked reservation. A healthy owner keeps its normal wake. Each qualifying case reserves once across another flush.
2. The independent verifier exercises one overlapping escalation and fallback episode and absence of a live fleet owner using the fixture broker. Require at most one fleet reservation across overlap, release and replay, and no transport without an eligible owner. Record the concrete action keys and state before and after. Missing evidence fails.

## Contract test

- **Test file:** `scripts/fleet-escalation-wake-contract-smoke.sh`
- **Assertions digest:** `sha256:3ab5b59f4a6741026242c1af89e86b2888ade598462c996ea9016e57bbbd8a1f`
- **Oracle proof:** On `5f6e226`, the red Check exited 1. The production writer created the pending escalation and the broker made no fleet reservation at 30 minutes. A disposable routing stand-in exercised actual broker batching and action deduplication, including latched, expired, fresh, healthy, processed and exhausted-capacity cases.
- **Residual risk:** The stand-in used a fixture-only escalation key. Canonical overlap identity, processed races and live fleet owner eligibility need independent candidate evidence.
- **Preparation receipt:** All 3 labelled green Checks passed on `5f6e226` with isolated fixtures. See `docs/reviews/2026-12-11-wave-2-baseline.md` for the shared exclusions. Record the final replay against the committed admission revision in the preparation receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is scripts/lib/wakeups.py, scripts/escalations.sh. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.

## Recovery log

- Fixer round 1, dispatched 2026-12-12T00:19:13Z on base f0f0e1741bd69ace8b90325ed92907c33b923b09. Fixed from 2f009a0a01786fe74de02857afc0fae15d7a9989 (wip/284-fleet-escalation-wake-attempt-1) in 25512eeb9d07fc7a44d8c1d5f3f96384ede27321. Internal episode metadata added a fifth front-matter key to the fixed four-key escalation document format. The writer now keeps that binding in an adjacent JSON file and removes it on acknowledgement. The broker still matches older records by creation time and rejects a binding to a different live episode.. Evidence in state/uat/284-fleet-escalation-wake/fix/1/evidence.md.
