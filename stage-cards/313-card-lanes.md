# Stage card 313: Prepare isolated worktrees for parallel card authors

## Metadata

- **Authored:** 2026-12-14
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/313-card-lanes
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements the standalone helper. Opus 5.5 independently verifies the offline fixtures and diff. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Pending the parent's combined independent Claude review. No review or execution by Claude claimed.
- **Path claims:** scripts/card-lanes.sh

## Surfacing concern

Operator request of 14 December 2026. P-20261128-2d08 provides background only. Manual setup risks assigning the same checkout twice or disturbing unfinished drafts.

## Objective

Preview a batch of card authoring lanes and create them only on explicit request.

## Inputs (read these in your own context)

- `scripts/tick.sh` for existing Git worktree conventions and separate dispatch ownership.
- `scripts/reap-worktrees.sh` for cleanup boundaries.
- `skills/autometta-run-design/SKILL.md` for parallel preparation.

## Deliverables

1. New executable `scripts/card-lanes.sh` with usage and no other integration.

## Constraints

Run `bash scripts/card-lanes.sh [--create] REPO PARENT BATCH LANE...`. Require a Git worktree root with committed HEAD and an existing physical destination directory outside that checkout. Resolve both physically. Require one or more distinct lane names. Batch and lane names each match `^[a-z][a-z0-9-]*$`. Pin the source HEAD once. Ignore uncommitted content. Plan by default with no writes to either tree or Git metadata.

On success print one JSON object on stdout with mode plan or created, base (full commit ID) and lanes in argument order. Each entry has exactly name (lane), branch (`cards/BATCH-LANE`) and path (absolute `PARENT/BATCH-LANE`). Validate the complete list before creation in either mode. Reject existing refs at those branch names, occupied paths including dangling links and registered destinations. Invalid input or collision means diagnostic on stderr and non-zero with no creation.

Create only new linked worktrees with new branches from the pinned commit. Never force, clean, prune, reset, remove or reuse. On unexpected Git failure stop non-zero, identify any completed lanes and failed destination on stderr and preserve partial work. No agent launch, queue, integration, push or controller action.

## Checks

- red: bash scripts/card-lanes-contract-smoke.sh
- red: bash scripts/card-lanes-contract-smoke.sh create
- red: bash scripts/card-lanes-contract-smoke.sh refuse
- green: bash scripts/card-lanes-contract-smoke.sh control

## Acceptance criteria

1. Both seats verify the exact two-lane preview and creation receipts, Git registrations, branches and clean committed contents with a spaced parent. The dirty source, including staged and untracked work, survives. The Git control creates a disposable linked worktree.
2. Both seats verify duplicate, invalid, traversal, aliased in-tree, occupied second destination, existing second branch and repeat creation refusals without partial additions or loss of drafts.
3. The independent verifier runs `nl -ba scripts/card-lanes.sh` and reviews the dispatch-base diff. Cite lines for single base resolution, complete preflight including dangling links and registered paths, plan purity, non-forcing creation, partial Git failure reporting and absence of destructive commands, dispatch and queue writes. Fail any missing or contradictory witness.

## Contract test

- **Test file:** `scripts/card-lanes-contract-smoke.sh`
- **Assertions digest:** `sha256:2975bb93e81672bba9b60c5ecfc419a8e0360db72464e05bedf39752cab51a54`
- **Oracle proof:** At `71d7ea3b` plan, create and refuse each exited 1 at missing scripts/card-lanes.sh after source setup. The isolated Git control exited 0.
- **Residual risk:** The fixture cannot force concurrent Git failures. Criterion 3 checks the error path. No transactional rollback promised.
- **Preparation receipt:** Harness class. Claims reviewed against existing consumers. Focused Checks rehearsed with isolated HOME. Shared full baseline, sandbox replay, admission and usage receipt pending with the parent.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `scripts/card-lanes.sh` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use only the disposable Git fixtures in Checks. No changes to real worktrees, controller or provider state.
