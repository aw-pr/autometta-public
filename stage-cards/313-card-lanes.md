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
- **Cold read:** Claude Opus 5.5, 14 December 2026, read-only (read1.review, 313). No execution. Isolated branch collisions, added both-mode refusal and safety checks, clarified boundaries and assigned remaining evidence to criterion 3.
- **Path claims:** scripts/card-lanes.sh

## Surfacing concern

Operator request of 14 December 2026. P-20261128-2d08 provides background only. Manual setup risks assigning the same checkout twice or disturbing unfinished drafts.

## Objective

Preview a batch of card authoring lanes and create them only on explicit request.

## Inputs (read these in your own context)

- `scripts/tick.sh` for existing Git worktree conventions and separate dispatch ownership.
- `scripts/reap-worktrees.sh` for cleanup boundaries.

## Deliverables

1. New executable `scripts/card-lanes.sh` with usage, callable with macOS Bash 3.2. Inline Python 3 is permitted. No other integration.

## Constraints

Run `bash scripts/card-lanes.sh [--create] REPO PARENT BATCH LANE...`. Require a Git worktree root with committed HEAD and an existing physical destination directory outside every registered worktree and the common Git directory. Resolve both physically, including aliases. Reject equality and descendants. Unrelated entries in PARENT are allowed and must survive. Require one or more distinct lane names. Batch and lane names each match `^[a-z][a-z0-9-]*$`. Pin the source HEAD once. Ignore uncommitted content. Plan by default with no writes to either tree or Git metadata.

On success print one JSON object on stdout with mode plan or created, base (full commit ID) and lanes in argument order. Each entry has exactly name (lane), branch (`cards/BATCH-LANE`) and path (absolute `PARENT/BATCH-LANE`). Validate the complete list before creation in either mode. Reject existing refs at those branch names, occupied paths including dangling links and registered destinations. On preflight refusal in either mode exit non-zero, leave stdout empty and make no writes to the trees, scratch or Git metadata. Include the applicable standalone word on stderr. Check branch before path when both collide.

| Diagnostic | Condition |
| --- | --- |
| invalid-source | Not a worktree root or no committed HEAD |
| invalid-parent | Missing or not a directory |
| unsafe-parent | Inside or equal to a protected root |
| invalid-batch | Bad batch name |
| invalid-lane | No lanes or a bad lane name, including option-like names after BATCH |
| duplicate-lane | Repeated lane |
| existing-branch | Local branch already exists |
| occupied-path | Existing destination entry including a dangling link |
| registered-path | Absent destination still registered by Git, even if prunable |

This helper must honour registrations as found. Pruning belongs to the separate reaper.

Create only new linked worktrees with new branches from the pinned commit. Never force, clean, prune, reset, remove or reuse. On unexpected Git failure stop non-zero, identify any completed lanes and failed destination on stderr and preserve partial work. No agent launch, queue, integration, push or controller action.

## Checks

- red: bash scripts/card-lanes-contract-smoke.sh
- red: bash scripts/card-lanes-contract-smoke.sh create
- red: bash scripts/card-lanes-contract-smoke.sh refuse
- red: bash scripts/card-lanes-contract-smoke.sh safety
- green: bash scripts/card-lanes-contract-smoke.sh control

## Acceptance criteria

1. Both seats verify the exact two-lane preview and creation receipts, Git registrations, branches and clean committed contents with a spaced parent. The dirty source, including staged and untracked work, survives. The Git control creates a disposable linked worktree.
2. Both seats verify the executable bit and both modes of every diagnostic in the table. Include the empty-parent second-branch collision, dirty repeat, occupied second lane, dangling link, missing detached registration, alias to source, linked subtree and common Git directory. Compare the disposable tree including Git metadata before and after plans and refusals. Preserve drafts and unrelated contents.
3. The independent verifier runs `nl -ba scripts/card-lanes.sh` and reviews the dispatch-base diff. Record file and line evidence for each item. Fail missing or contradictory evidence.
   - Trace physical path comparisons, including component boundaries, a separate common Git directory and all registered worktrees. Confirm no pruning or implicit repair. Check that every lane passes preflight before the first write.
   - Trace a plan and a refusal through all commands for transient writes, optional Git locks and writes outside the fixture. Confirm Bash 3.2 compatibility and one pinned HEAD, including if HEAD advances during creation.
   - Trace a failed second Git add. Confirm non-forcing creation, non-zero exit, stderr naming successful lanes and failed destination, preservation of partial work and no further creation. Reject destructive commands, queue writes, dispatch, integration or pushes.

## Contract test

- **Test file:** `scripts/card-lanes-contract-smoke.sh`
- **Assertions digest:** `sha256:207737effc7685dad42105aa8352701e0c9723cf64ddb3a27089647d47b84b7c`
- **Oracle proof:** On `a456a812` with the revised smoke, plan, create, refuse and safety each exited 1 at missing scripts/card-lanes.sh after source setup. The isolated Git control exited 0, including the empty-parent branch and missing registration fixtures. Inventory detected config, index, scratch and draft mutations.
- **Residual risk:** Snapshots cannot establish transient writes, ordering, external effects or concurrent failures. Criterion 3 covers these by inspection. No transactional rollback promised.
- **Preparation receipt:** Harness class. Claims checked and focused regressions rehearsed. Shared baseline at `71d7ea3b` (181/200 green) with named exclusions in `docs/reviews/2026-12-14-batch-309-318-baseline.md`. Admission records the exact replay commit, both seats and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `scripts/card-lanes.sh` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use only the disposable Git fixtures in Checks. No changes to real worktrees, controller or provider state.
