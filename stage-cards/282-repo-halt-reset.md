# Stage card 282: Scope an explicit halt reset to one subscriber

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/282-repo-halt-reset
- **Proposal:** P-20261116-69a1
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
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Added live lock contention and reverse flag order. Specified canonical targets, busy refusal and operator guidance.
- **Depends on:** 280-pause-accounting, 281-pause-lifecycle

## Surfacing concern

The CLI can clear every enabled subscriber when only one repo's exhausted tick or failure counters were diagnosed.

## Objective

Allow an explicit reset of one enabled repo's halt and polling counters, preserving spend-based latches and recorded breaches.

## Inputs (read these in your own context)

- `scripts/tick.sh`, main and reset_halts_mode.
- `scripts/budget.sh`, budget_reset_halt.
- `skills/autometta-requeue/SKILL.md`, unhalt-only guidance.
- `memory/proposals.jsonl`, P-20261116-69a1.

## Deliverables

1. `scripts/tick.sh`: Accept one repo argument to `--reset-halt` with no fallback to fleet mode for an invalid target.
2. Update `skills/autometta-requeue/SKILL.md`, `MANUAL.md`, `docs/tick-loop.md`, `bin/autometta` help and `skills/yolo/SKILL.md` to distinguish the scoped form and the retained spend latch. Keep unattended authority unchanged.

## Constraints

Retain the no-argument fleet form and its explicit token-reset option. The scoped form refuses `--reset-tokens` and refuses disabled, unknown or absent repos. Require a path resolving to exactly one enabled registration by canonical path. Reject duplicates and either argument order for a scoped token reset. Fail closed on a live repo lock before mutation. Preserve every other repo byte-for-byte.

Keep the Procedure, Before re-queuing a verifier FAIL and Related unhalt-only case headings in the requeue skill intact. The following guidance card reads those anchors.

## Checks

- red: bash scripts/repo-halt-reset-contract-smoke.sh
- green: bash -n scripts/tick.sh
- green: bash scripts/budget-cap-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. The scoped CLI clears the selected tick/failure counters, keeps spend and breach evidence, and keeps a spend halt latched. Unauthorised targets and a scoped token-reset request fail closed. The existing no-argument fleet form still resets enabled repos only.
2. The independent verifier also holds the target lock using a live PID in a disposable fixture and runs the scoped CLI. Require a refusal and compare all budget hashes before and after. Check that the documented command and diff preserve the explicit legacy token-reset path. Missing lock evidence fails acceptance.

## Contract test

- **Test file:** `scripts/repo-halt-reset-contract-smoke.sh`
- **Assertions digest:** `sha256:3a7b87d7895d671207f8c850c537f0429838aa99e28f2db820cf7fc8a820ed4a`
- **Oracle proof:** On `5f6e226`, the red Check exited 1. The CLI returned unknown flag for a registered target path. A disposable argument and scope stand-in exercised the real reset against a tick halt and a spend halt, preserved other subscriber budgets, refused invalid targets and the scoped token qualifier, and passed the fleet control.
- **Residual risk:** The original disposable control failed on a live lock. The lock-aware control passed the same assertion. The verifier must prove that a busy repo fails closed.
- **Preparation receipt:** All 2 labelled green Checks passed on `5f6e226` with isolated fixtures. See `docs/reviews/2026-12-11-wave-2-baseline.md` for the shared exclusions. Record the final replay against the committed admission revision in the preparation receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is scripts/tick.sh, skills/autometta-requeue/SKILL.md, docs/tick-loop.md, MANUAL.md, bin/autometta and skills/yolo/SKILL.md. Verify all five guidance surfaces in the diff, including unchanged unattended authority. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.
