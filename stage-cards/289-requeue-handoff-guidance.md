# Stage card 289: Bind requeue and rehearsal to durable handoffs

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/289-requeue-handoff-guidance
- **Proposal:** P-20261210-b0ac, P-20261117-e5b5, P-20261117-1f69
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
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Protected section headings through 282 and required a source hash comparison after measurement.
- **Depends on:** 282-repo-halt-reset

## Surfacing concern

An uncommitted re-brief was missing from dispatch_base_tip, a same-group replacement verifier vanished, and interim worker output invalidated orchestration-owned rehearsal.

## Objective

Give the requeue operator a sequence that binds a durable card, surviving tick and final worker handoff to evidence.

## Inputs (read these in your own context)

- `skills/autometta-requeue/SKILL.md`, Procedure and verifier FAIL repair.
- `scripts/requeue-stage.sh` and `scripts/phat-controller.sh`, provenance and recovery consumers.
- `templates/launchagent.plist.tpl`, tick process-group survival.
- `memory/proposals.jsonl`, P-20261210-b0ac, P-20261117-e5b5 and P-20261117-1f69.

## Deliverables

1. `skills/autometta-requeue/SKILL.md`: Put the committed re-brief and pairing edits before requeue, direct operators to a scheduled tick or a proven detached lifecycle, and bind measurements to worker exit, final envelope and captured source.

## Constraints

Keep existing lock, attempts and budget guidance and the scoped reset from 282. Make the pairing instructions chronologically consistent. An interim passing test or the envelope file while its writer still runs is insufficient. Record source revision and bytes or hashes before measurement, and check they match afterwards. Do not add a new tick launcher or alter escalation guidance.

Use the scheduled fleet LaunchAgent as the normal route. Confirm the re-brief and pairing before requeue, then check queued identities against the committed card before any start. Compare source hashes after the measurement and discard stale evidence. The verifier checks heading compatibility and command order against the landed 282 revision.

## Checks

- red: bash scripts/requeue-handoff-guidance-contract-smoke.sh
- green: bash scripts/escalations-and-yolo-guidance-contract-smoke.sh policy_control
- green: bash -n scripts/requeue-stage.sh

## Acceptance criteria

1. Both seats run the Checks. The real skill requires the re-brief and pairing to be committed on the dispatch base before requeue, explains reassessment, gives scheduled or proven detached tick guidance, and requires a final handoff and source binding before orchestration-owned measurements.
2. The independent verifier reads Procedure and the repair steps in order and checks the commands against the requeue, reassessment and launchd interfaces. Record the next action for a dirty re-brief, a same-process-group manual tick and an interim passing worker message. Fail if any path permits an uncommitted dispatch base, claims disown alone proves survival or starts measurement before the completed handoff. No live requeue, manual tick or measurement is part of verification.

## Contract test

- **Test file:** `scripts/requeue-handoff-guidance-contract-smoke.sh`
- **Assertions digest:** `sha256:47b41ac9ac50ff5a222e31bda1ab237a0e047906ee754c1a6099235a5d17699a`
- **Oracle proof:** On `5f6e226`, the red Check exited 1. The checked-in skill lacked the pre-requeue committed re-brief instruction. A disposable wording control passed the ordering, process group, final envelope and source hash assertions.
- **Residual risk:** The oracle measures the actual skill text. The independent verifier must judge the normal and repair flows for contradictory timing rules.
- **Preparation receipt:** All 2 labelled green Checks passed on `5f6e226` with isolated fixtures. See `docs/reviews/2026-12-11-wave-2-baseline.md` for the shared exclusions. Record the final replay against the committed admission revision in the preparation receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is skills/autometta-requeue/SKILL.md. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.
