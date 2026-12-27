# Stage card 342: Separate worker recovery attempts from fixer rounds

## Metadata

- **Authored:** 2026-12-20
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/342-recovery-counts
- **Source:** Operator review, 20 December 2026.
- **Proposal:** P-20261219-805f
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 341-loop-notices
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 handles the interaction between the decision form and two different counters. Opus 5.5 independently checks compatibility and enforcement across families.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, 20 December 2026, read-only. Clarified cumulative rounds, unavailable data and JSON values. Included the display documentation.
- **Scope:** scripts/escalations.sh, scripts/lib/reassessment.py, docs/tick-loop.md, scripts/recovery-counts-contract-smoke.sh

## Surfacing concern

After one fixer round on emergence-lab stage `211-hybrid-edge`, the escalation said `Attempt: 1 of 3, 2 left`. The plan reported implementation attempt 1. The operator needs both figures to apply the existing recovery policy. The card counter can differ from ledger starts and the policy counts fixer rounds too.

## Objective

Show the worker balance on the card and the stage's fixer rounds separately. The worker balance alone grants no permission to retry.

## Inputs (read these in your own context)

- `scripts/escalations.sh` (stage facts and scan), `scripts/lib/reassessment.py` (plan, number, recovery_ceiling and validate_decision).
- `scripts/phat-controller.sh` (recovery-plan and fixer decisions), `scripts/tick.sh` (fix_loop_stop_reason), `skills/autometta-escalations/SKILL.md` (Standard recovery policy).
- `scripts/recovery-counts-contract-smoke.sh` and the two green Checks.

## Deliverables

1. `scripts/escalations.sh`. In stage escalation facts with a positive stage `fixer_round`, put the heading `Worker recovery attempts (card only)` immediately before the existing `Attempt:` line. Keep any `Worker starts:` discrepancy directly after that line. Then print `Fixer rounds used: N` before `Pinned:`. Keep the existing attempt text, including defaults and diagnostics. Keep the existing layout without recorded rounds and in the fixed shell fallback when the entire facts scan fails. If the stage row is readable and only the card attempt is unavailable, still show recorded rounds.
2. `scripts/lib/reassessment.py`. Add four top-level integers to the JSON returned by `recovery-plan`. Mirror the existing `implementation_attempt` and `implementation_cap` as `worker_attempt` and `worker_attempt_cap`. Set `worker_attempts_left` to the cap minus that attempt, floored at zero. Set `fixer_rounds_used` to the stage row's `fixer_round`, default zero. Use that same stage source for both displays even without a loop object. It is cumulative across requeues while the row retains it.
3. In `docs/tick-loop.md` update the escalation facts paragraph and describe the four plan fields, including that the card balance alone does not authorise a retry.

## Constraints

Display only. Count against the existing card values and defaults, independent of ledger starts, verifier attempts and fixer rounds. Preserve existing plan fields and their meanings. Never put `fixer_round` at the top level of the printed plan, since its presence selects fixer validation. Leave episode binding, decision validation, state, ledgers, recovery policy, limits and enforcement unchanged. Preserve 341 and all frozen tests. Only the three deliverables may change.

## Checks

- red: bash scripts/recovery-counts-contract-smoke.sh
- green: bash scripts/escalation-file-facts-contract-smoke.sh layout
- green: bash scripts/shared-recovery-default-contract-smoke.sh controls

## Acceptance criteria

1. **Stage facts.** Worker and host verifier run `bash scripts/recovery-counts-contract-smoke.sh`. The scanned files show the exact block in deliverable 1. For `21-closed` the card reads 1 of 3, 2 left, with 2 worker starts and 1 fixer round. For `22-spent` it reads 4 of 4, 0 left, with 2 rounds and no starts line. For `23-legacy` the original default attempt and limit line stands alone (1 of 10, 9 left). Base red on the first two.
2. **Decision form.** Same seats and command. The real controller returns the four JSON integers (attempt, cap, left, rounds, with no key order requirement) as (1,3,2,1), (4,4,0,2) and (1,10,9,0) respectively. Preserve implementation figures, verifier cap 3 and balances 1, 2, 2, episode stage and status, and park route. No fixer decision key. Fixture state, cards, reports and attempt records stay byte-identical. Base red on all three plans for missing fields.
3. **Compatibility and scope.** Both seats run both green Checks, each exits 0 as on base. The host verifier runs `git diff --name-only <dispatch-base-sha> HEAD` and `git diff <dispatch-base-sha> HEAD -- scripts/escalations.sh scripts/lib/reassessment.py docs/tick-loop.md`. Require only the three deliverables, accurate cumulative and unavailable cases in prose and code, and display-only changes meeting the Constraints. Reject a breach with diff or reproducing evidence.

## Contract test

- **Test file:** `scripts/recovery-counts-contract-smoke.sh`
- **Assertions digest:** `sha256:dd30259f5093a039a92c1fff57f64b3c2739b0f27472f98fc9d248c65a135de0`
- **Oracle proof:** Author host at `2d83f47e`, `bash scripts/recovery-counts-contract-smoke.sh` exited 1. First failure was the 21-closed escalation with only `Attempt: 1 of 3, 2 left` and `Worker starts: 2 recorded, card says attempt 1`. The 22-spent file showed only `Attempt: 4 of 4, 0 left`. The 23-legacy default line matched. All three plans matched their episodes and old counters and lacked all four new fields. Both green Checks passed. A disposable stand-in passed all three cases and both greens. Subtracting fixer rounds from the plan balance then failed 21-closed with `worker_attempts_left expected 2, got 1` (exit 1).
- **Residual risk:** Synthetic failed and stalled rows exercise reporting without dispatch. Malformed metadata and other statuses rely on unchanged parsing and verifier diff review. The smoke does not exercise a live reassessment.
- **Preparation receipt:** Harness card. All fixtures are local to the replay (P-20261219-700d). Author traced consumers and rehearsed focused regressions. The batch evidence records the reviews, seat replay and usage. The frozen suite inventory and results in `docs/reviews/2026-12-20-batch-341-347-baseline.md` supply the exclusions by reference. All other cases are outside this display change, including live dispatch and loop execution. Existing reds remain baseline findings.

## Out of scope

Changing retry arithmetic, reconciling ledger discrepancies, modifying notices, rewriting existing files in the escalation queue or changing the operator's policy.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair. Initial attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run Checks serially from the checkout root. Record revision, commands, exits and final lines. The independent verifier checks the digest and full diff against the recorded dispatch base. Missing evidence or a changed frozen test fails acceptance.

## Family-specific notes

Both seats use offline disposable fixtures with Bash, Python 3, jq and yq. No provider calls, network or GUI required.
