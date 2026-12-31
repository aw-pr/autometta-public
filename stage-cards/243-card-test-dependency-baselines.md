# Stage card 243: Replay subscriber dependencies and dependency-relative Checks

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/243-card-test-dependency-baselines
- **Proposal:** P-20261205-7c51
- **Also closes:** P-20261205-5c30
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

An undeclared dependency mode lets the tick link subscriber packages into worker worktrees. Card-test omits them and can report a false exit 127. A dependent card can also carry a command that legitimately changes baseline colour when its prerequisite lands.

## Objective

Replay the dependency inputs a worker normally sees through private copies, and judge dependency-relative Checks against the committed tree actually being replayed.

## Inputs

- `scripts/card-test.sh`, `scripts/card-lint.sh`, `scripts/worktree-readiness.sh`, `scripts/dependency-graph.sh`, `scripts/tick.sh`.
- `scripts/card-test-dependency-baselines-contract-smoke.sh`, `scripts/card-test-replay-contract-smoke.sh`, `templates/stage-card.md`, `docs/dispatch-contract.md`.

## Deliverables

1. `scripts/card-test.sh`: when mode is absent and the worker would receive the subscriber dependency tree, provision a fresh private tree per replay through the existing copy and symlink validation. An absent source with no declaration retains normal replay. If an implicit tree cannot safely be reproduced, report affected replay rows as WARN with the cause. Keep explicit local-copy and invalid mode results. Resolve qualified colours from recorded dependency status, integration and Git ancestry against the pinned replay HEAD. Follow dispatch landing evidence rules, including a rebased tip. When evidence is missing or invalid, emit a dependency-specific WARN and skip that qualified command. Evaluate other rows normally.
2. `scripts/card-lint.sh`: retain `- red: COMMAND` and `- green: COMMAND`. Accept `- red/green after STAGE-ID: COMMAND` when that ID appears in the card's Depends on metadata. The first colour applies to a known unlanded dependency and the second to a dependency landed on the replay HEAD. Diagnose undeclared IDs. Keep literal command text.
3. `templates/stage-card.md` and `docs/dispatch-contract.md`: document the qualified check, the replay revision, what counts as landed, uncertain-evidence WARN, and checking the intended red again after prerequisites land. Explain private-copy replay and the distinction between replay colours and candidate acceptance.

## Constraints

Path claims: `scripts/card-test.sh`, `scripts/card-lint.sh`, `templates/stage-card.md`, `docs/dispatch-contract.md`.

Arbitrary replay commands must never receive a shared writable node_modules link. Keep the named frozen oracle's red expectation and existing gate, receipt and dispatch semantics. Read subscriber evidence without changing it.

## Checks

- red: bash scripts/card-test-dependency-baselines-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/dependency-graph-smoke.sh inspect

## Acceptance criteria

1. Both seats run all Checks and require exit 0. Inspect the 243 smoke's real card-test receipts from a disposable Git subscriber. The offline fixture checks that both replay paths run the package and see its original content before mutating a private copy, the source remains unchanged, an escaping link produces a diagnostic WARN, and a no-source control preserves ordinary replay. Stage 226 supplies explicit-mode and invalid-mode controls.
2. The same receipt fixture checks missing evidence, pending, awaiting integration, completed off-base, awaiting on-base, and landed on-base. Check that an ordinary legacy red row and the frozen-test row keep their meanings, that a real colour mismatch still fails, and that lint rejects a qualified ID omitted from Depends on. The fixture uses a Codex invocation stand-in to test routing. Independent verifier reviews the normal replay entry point and execution path for isolation and diff scope from the recorded dispatch base, and reads the two prose deliverables for the rules above. These are the complete supplemental cases.

## Contract test

- **Test file:** `scripts/card-test-dependency-baselines-contract-smoke.sh`
- **Assertions digest:** `sha256:3862647548ef4a793012539f6311ec9df2393ed9d76a77c2609f9da3b8f7cf01`
- **Oracle proof:** On dev `0f65cfe`, the no-source replay control passed. With a source, both replay receipts recorded exit 127 for the installed fixture executable. Strict lint rejected the qualified check syntax, so the corresponding receipt rows were absent even after the real dependency commit reached dev. The smoke exited 1. The fixture does not probe the host Codex sandbox's access policy.

## Out of scope

Changing worker dependency linking, dispatch eligibility, frozen test classification, or a subscriber's dependency declaration to make replay succeed.

## Budget

- **Preparation allowance:** 430k cache-inclusive tokens, including pooled review.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 35 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined. Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record command, revision, exit status and observed result. The independent verifier records scope against the recorded dispatch base and the frozen digest.

## Family-specific notes

Checks are offline. Fixture replay covers host execution and Codex command routing through a local stand-in where used.

## Amendment, 31 December 2026

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. A green that does not pass there runs in the sandbox, on the host and in the sandbox again. In `scripts/card-test-dependency-baselines-contract-smoke.sh` these expectations move:

- The `rows` helper, for a green that passes: `check-N` and `sandbox-check-N` both PASS; now `sandbox-check-N` PASS and no `check-N` row. Reds, WARNs and FAILs still need both rows.

The assertions digest moves from `sha256:a192a1c58745d080ae752c5dd648140b9138bf001c0967b834062578dee12800` to `sha256:3862647548ef4a793012539f6311ec9df2393ed9d76a77c2609f9da3b8f7cf01`.
