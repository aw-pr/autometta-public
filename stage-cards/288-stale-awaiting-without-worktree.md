# Stage card 288: Clear failed awaiting rows even without a run worktree

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/288-stale-awaiting-without-worktree
- **Proposal:** P-20261130-b7bf
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol worker at medium effort for the scoped change and Opus CLI verifier for independent contract and evidence review. The serial subscription run keeps the pairing used for stages 262 to 279.
- **Open decisions:** Wave 2 start decisions pending.
- **Cold read:** Independent review pending.
- **Path claims:** scripts/reap-worktrees.sh

## Surfacing concern

The current cleanup runs only when the reaper visits a registered worktree. A failed or stalled stage can retain a misleading awaiting row indefinitely.

## Objective

Remove stale awaiting integration from failed, verifier_failed and stalled stages regardless of registered run-worktree presence.

## Inputs (read these in your own context)

- `scripts/reap-worktrees.sh`, consider and worktree enumeration.
- `scripts/tick.sh`, guarded state writer.
- `memory/proposals.jsonl`, P-20261130-b7bf.

## Deliverables

1. `scripts/reap-worktrees.sh`: Clean up stale terminal failure rows via the guarded writer independently of run worktree enumeration and preserve the existing dry-run mode.

## Constraints

Retain legitimate integrations, dirty evidence, refs and all other stage fields. Report each removal once and keep replay idempotent. Recheck the status and integration state at write time. Keep the existing eligibility for actual worktree removal.

## Checks

- red: bash scripts/stale-awaiting-without-worktree-contract-smoke.sh
- green: bash scripts/failed-stage-not-awaiting-contract-smoke.sh c
- green: bash scripts/reap-fix-loop-contract-smoke.sh
- green: bash scripts/merge-awaiting-recovery-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. Dry run lists stale failed, verifier_failed and stalled records with and without worktrees and preserves the state bytes. The real sweep removes only those records, retains candidate refs and dirty worktree content and is idempotent.
2. Independently review the mutation predicate in `scripts/reap-worktrees.sh` against the dispatch base. Confirm it checks current status and integration state in the write, preserves the existing guards on actual worktree deletion, and leaves completed awaiting records for the normal integration path. Cite the predicate and before/after evidence. Missing evidence fails.

## Contract test

- **Test file:** `scripts/stale-awaiting-without-worktree-contract-smoke.sh`
- **Assertions digest:** `sha256:6b18b2de485e51f48e75de65862aa0d2d190d4afd107f560b6000995d5f181f2`
- **Oracle proof:** On `5f6e226`, the red Check exited 1. The real dry run skipped the missing-worktree verifier_failed row. A disposable pre-scan stand-in found all four stale records, exercised the guarded writer, retained the completed controls and dirty evidence and passed replay.
- **Residual risk:** The independent verifier must confirm the status predicate is evaluated at write time and the main worktree-removal guards still apply.
- **Preparation receipt:** All 3 labelled green Checks passed on `5f6e226` with isolated fixtures. See `docs/reviews/2026-12-11-wave-2-baseline.md` for the shared exclusions. Record the final replay against the committed admission revision in the preparation receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is scripts/reap-worktrees.sh. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.
