# Stage card 240a: Keep controller homes inside smoke fixtures

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/240a-offline-smoke-homes
- **Proposal:** P-20261206-a05f, P-20261206-3d96
- **Depends on:** 240-offline-smoke-discovery
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Stage 224 subscription seats. GPT-6.2 Sol implements the bounded harness change and Claude Opus 5.5 judges the frozen behaviour independently.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, pooled read on 6 December 2026. The independent verifier judges the cases named in Acceptance criteria.

## Surfacing concern

On this Mac the six stage 211 probes fail even though fixture homes are exported before library load. Bare BSD `mktemp -d` chooses the system temp directory despite the probe's `TMPDIR`. The two ticker smokes set only the legacy home while the caller's canonical home takes precedence.

## Objective

Run the six library-load probes and both ticker smokes in the suite environment, with fixture-owned controller homes.

## Inputs

- `scripts/pipeline-pair-smoke.sh`
- `scripts/envelope-migration-smoke.sh`
- `scripts/budget-cap-smoke.sh`
- `scripts/idle-tick-smoke.sh`
- `scripts/landing-dispatch-smoke.sh`
- `scripts/state-branch-smoke.sh`
- `scripts/repo-ticker-smoke.sh`
- `scripts/ticker-fit-smoke.sh`
- `scripts/hermetic-smokes-contract-smoke.sh`
- `stage-cards/211-hermetic-smokes.md`
- `scripts/offline-smoke-homes-contract-smoke.sh`

## Deliverables

1. `scripts/pipeline-pair-smoke.sh`: Use an explicit temporary directory template beneath the caller-provided temp directory for the initial private home. Keep both exported names aligned before the first library load and keep existing cleanup.
2. `scripts/envelope-migration-smoke.sh`: Use an explicit temporary directory template beneath the caller-provided temp directory for the initial private home. Keep both exported names aligned before the first library load and keep existing cleanup.
3. `scripts/budget-cap-smoke.sh`: Use an explicit temporary directory template beneath the caller-provided temp directory for the initial private home. Keep both exported names aligned before the first library load and keep existing cleanup.
4. `scripts/idle-tick-smoke.sh`: Use an explicit temporary directory template beneath the caller-provided temp directory for the initial private home. Keep both exported names aligned before the first library load and keep existing cleanup.
5. `scripts/landing-dispatch-smoke.sh`: Use an explicit temporary directory template beneath the caller-provided temp directory for the initial private home. Keep both exported names aligned before the first library load and keep existing cleanup.
6. `scripts/state-branch-smoke.sh`: Use an explicit temporary directory template beneath the caller-provided temp directory for the initial private home. Keep both exported names aligned before the first library load and keep existing cleanup.
7. `scripts/repo-ticker-smoke.sh`: Export the fixture controller under both names for all ticker invocations.
8. `scripts/ticker-fit-smoke.sh`: Pass both names for every ticker fixture invocation, including the width and NOW checks.

## Constraints

Keep fixture cases, tick and ticker production code, controller precedence and historical digests. Use an offline test environment. British English prose. The orchestrator supplies the frozen smoke on the dispatch base.

## Checks

- red: bash scripts/offline-smoke-homes-contract-smoke.sh

## Acceptance criteria

1. Both seats run the frozen smoke. The six probes must each reach library load with both home variables pointing inside the fixture temp directory. Both ticker smokes must pass including their NOW assertions under an inherited controller home. The inherited controller must stay empty. The verifier checks the worker diff is limited to fixture home setup and existing frozen blocks are unchanged. Record other findings as follow-ups.

## Contract test

- **Test file:** `scripts/offline-smoke-homes-contract-smoke.sh`
- **Assertions digest:** `sha256:4319343c43cbf8fa0914ea0a169eb80e19f9a8d96231c519a27d7450a6fe91c5`
- **Oracle proof:** On `0f65cfe`, `homes` exits 1 at `home-pipeline-pair inherited a controller home at library load`, and each of the six stage 211 probes fails when run alone. `tickers` exits 1 in repo-ticker at `target frame carries its own live stage (got missing)`.

## Out of scope

Live subscriber state, publication, billing routes and cap changes.

## Budget

- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined. Preparation checkpoint 430k tokens. Ten total worker attempts including the initial attempt, subject to existing caps and recovery policy.

## Dispatch envelope

Record the check results, scope and frozen digest. The independent verifier owns PASS.

## Family-specific notes

Use the offline fixtures from the batch worktree. Claude verifies outside the Codex worker sandbox.
