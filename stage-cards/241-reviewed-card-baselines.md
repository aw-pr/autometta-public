# Stage card 241: Prove fixture reachability and pin card review baselines

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/241-reviewed-card-baselines
- **Proposal:** P-20261130-127e
- **Also closes:** P-20261122-020e, P-20261110-4407, P-20261206-d8f3
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Stage 224 seats and subscription routes. Sol implements the bounded harness change and Opus independently checks production entry points and the accompanying guidance.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, pooled read on 6 December 2026. The independent verifier judges the cases named in Acceptance criteria.

## Surfacing concern

A fixture can produce the intended FAIL message before reaching the state it claims to test. Moving dev and carried pass counts also produced false failures. Stage 231 used an absent queue property to exercise a fallback path. Its orchestrator-authored amendment is supplied on the preparation base and is a green regression here.

## Objective

Require evidence of fixture reachability per case, a stable diff base, and literal baseline command results. Catch the reviewed moving-dev scope command at strict lint.

## Inputs

- `scripts/card-lint.sh`, `scripts/card-baseline-guidance-contract-smoke.sh`, `scripts/attempts-split-contract-smoke.sh`.
- `skills/autometta-card-review/SKILL.md`, `skills/autometta-oracle/SKILL.md`, `stage-cards/231-attempts-and-fix-rounds-columns.md`.

## Deliverables

1. `scripts/card-lint.sh`: diagnose direct `git diff --name-only dev` scope checks in literal Checks commands, with or without a following HEAD. Use a single `scope-base` finding and point to a stable base. Ignore quoted example strings and pathspecs.
2. `skills/autometta-card-review/SKILL.md`: prefer the recorded dispatch SHA for scope, with the dev/HEAD merge base as a fallback only while it still identifies the fork point. Require every literal acceptance command to be run as written on the pinned planning revision. Record seat, environment, exit and observed passed/failed/skipped counts where reported, including any explicit environment needed to realise a stated count.
3. `skills/autometta-oracle/SKILL.md`: for each real-script fixture, record a witness from production output, state, or a separately identified navigation/control probe showing the asserted path was reached. For later cases masked by an earlier red, collect witnesses separately. Record the command, base, actual red and any environment gap distinctly.

## Constraints

Path claims: `scripts/card-lint.sh`, `skills/autometta-card-review/SKILL.md`, `skills/autometta-oracle/SKILL.md`.

The 231 amendment is orchestrator-owned. Keep existing Checks syntax, contract gates and frozen digests intact.

## Checks

- red: bash scripts/card-baseline-guidance-contract-smoke.sh
- green: bash scripts/attempts-split-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh

## Acceptance criteria

1. Both seats run all Checks and require exit 0 on the candidate. The strict lint oracle requires one targeted finding per direct moving-dev case and clean results for pinned and merge-base forms, a quoted example and a pathspec named dev.
2. The verifier reads the two edited skills against Deliverables 2 and 3 and records a passage for each obligation. Scope is exactly Deliverables 1 to 3 from the recorded dispatch base. These are the complete supplemental cases.

## Contract test

- **Test file:** `scripts/card-baseline-guidance-contract-smoke.sh`
- **Assertions digest:** `sha256:06df1d06337abff8cc5b8689a4f5ea8afda2872cdca1df6f0efa79df2c42c1d3`
- **Oracle proof:** On dev `0f65cfe`, all four clean controls reached strict JSON lint and passed. The direct moving-dev control got exit 0 and zero findings, producing exit 1 from the smoke. The amended stage 231 check separately reaches the actual aggregator queue and is green on this baseline.

## Out of scope

Changing dashboard behaviour, older acceptance criteria, or card-test replay syntax.

## Budget

- **Preparation allowance:** 430k cache-inclusive tokens, including pooled review.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 35 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined. Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record command, revision, exit status and observed result. The independent verifier records scope against the recorded dispatch base and the frozen digest.

## Family-specific notes

Checks are offline. Fixture replay covers host execution and Codex command routing through a local stand-in where used.
