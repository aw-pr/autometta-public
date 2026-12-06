# Stage card 238: Establish when the reaper can remove a referee candidate

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/238-referee-worktree-investigation
- **Proposal:** P-20261206-48ed
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, 6 December. No blocking findings. The verifier judges the substantive evidence in criterion 2.
- **Pairing rationale:** Codex works the defined cases on subscription. Claude independently checks the evidence and scope before landing. Both seats use the CLI.

## Surfacing concern

Both first-round rulings lost their worktree. The runtime scripts could come from a different checkout than the candidate; a candidate SHA alone cannot identify which reaper ran.

## Objective

Establish when the reaper can remove a referee candidate.

## Inputs

- `docs/reviews/review-20261206-batch-evidence.json`
- `scripts/reap-worktrees.sh`
- `scripts/reap-fix-loop-contract-smoke.sh`
- `scripts/lib/repair_activity.py`

## Deliverables

Write `docs/reviews/referee-worktree-investigation.md` with sections Revision evidence, Two episodes, Reproduction, Recommendation. Supply a self-contained offline reproduction command or shell block that constructs disposable repositories, runs the production scripts/reap-worktrees.sh entry point with the fixture repo as its first argument, and records actual output for each case. Read the compact incident input and retained evidence where available; identify the strongest supported runtime revision or range. Mark what cannot be retrospectively established.

## Constraints

Work in the batch clone. Keep runtime settings, live subscriptions and the host installation intact. Private operational evidence belongs under the private review directory. The orchestrator owns the frozen test.

## Checks

- red: bash scripts/referee-worktree-investigation-contract-smoke.sh

## Acceptance criteria

1. Worker and independent verifier run `bash scripts/referee-worktree-investigation-contract-smoke.sh`. Baseline: exit 1 at the assertion below. Candidate: exit 0 with every case executed.
2. The verifier reads the deliverables and uses `git diff <dispatch-base-tip> HEAD` with the recorded immutable base. Check the following evidence and fail on a missing case, unsupported conclusion or an out-of-scope change. Trace both preserved candidates, their first and second referee rounds and the separate candidate/runtime revisions. Independently replay the documented commands for a registered live referee, an exited one with an uncollected ruling, and a closed collected episode. Compare the recorded results with the command outputs and report whether the incident reproduces under each tested revision. A negative result is valid with the tested state, source limits and next discriminating check. Only this report is worker-owned.

## Contract test

- **Test file:** `scripts/referee-worktree-investigation-contract-smoke.sh`
- **Assertions digest:** `sha256:6eb01994bb59b92b23eef7ba0ccf1819b7d75f18321008568260ef022281e041`
- **Oracle proof:** On batch baseline `0f65cfe`, exit 1: missing review report. The independent verifier judges the substance as specified in criterion 2.

## Out of scope

Publishing, deploying the result to other repos and changing spend, authority or retention policy.

## Budget

- **Worker wall-clock:** 35 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 4.3M cache-inclusive tokens, rounded from the batch clone worker and verifier medians of 2.42M and 1.84M. Preparation checkpoint 10 percent. Existing quota and budget gates apply.

## Dispatch envelope

Record observed outputs and evidence for each criterion. The independent verifier owns the verdict.
