# Stage card 237a: Dispatch reassessment in the collecting tick when gates allow

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/237a-reassess-same-visit
- **Proposal:** P-20261206-bb6a
- **Depends on:** 237-repair-role-exit-wake
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Stage 224's premium subscription seats. Sol implements the bounded harness change and Opus independently judges dispatch and preservation.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, pooled read on 6 December 2026. The independent verifier judges the cases named in Acceptance criteria. The budget control now injects a dispatch-only refusal after collection, leaving the real collection path reachable. Budget, hold, quota and network controls passed on the preparation base.

## Surfacing concern

After Cat Herdr card 27's ruling was collected at 10:48:12Z, the armed verifier waited until 10:54:06Z for another tick. Its actual run took about 1.5 minutes.

## Objective

When the tick collects a fixer result or referee ruling and arms reassessment, visit the normal verifier dispatch path once under the same repo lock.

## Inputs

- `scripts/tick.sh`
- `scripts/phat-controller.sh`
- `scripts/lib/reassessment.py`
- `scripts/fix-loop-contract-smoke.sh`
- `scripts/referee-contract-smoke.sh`
- `docs/tick-loop.md`
- `scripts/reassess-same-visit-contract-smoke.sh`

## Deliverables

1. `scripts/tick.sh`: After collection arms the same stage, re-read the stage and continue to its existing verifier dispatch gates. Enforce operator hold, provider quota, spend, network, worktree, attempt and reassessment integrity checks. A held decision stays armed with no verifier start or attempt reservation. Preserve accounting and prevent a second dispatch or opportunistic worker start in that visit.
2. `docs/tick-loop.md`: Document when a collecting visit may start the verifier and when it defers.

## Constraints

Worker edits are limited to the deliverable paths. The frozen smoke belongs to the orchestrator. Keep independent verification and existing spend, quota, recovery and admission caps. Use synthetic fixture data, isolated repositories and inert processes. British English prose.

## Checks

- red: bash scripts/reassess-same-visit-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh a-pass

## Acceptance criteria

1. Both seats run the frozen smoke through the tick visit. Its fixer and referee stand-ins produce real collector inputs. Verify the same-visit start, no duplicate on the next visit, unchanged worker envelope, and quota, network, budget and hold controls. The verifier traces integrity, attempt ceiling and terminal outcomes through the shared gate and runs the existing fix-loop regression.
2. The independent verifier requires exit 0 for the Checks on the candidate, an unchanged frozen digest and a git diff confined to the listed deliverables. The supplemental cases above bound the verdict. Record other observations as follow-ups.

## Contract test

- **Test file:** `scripts/reassess-same-visit-contract-smoke.sh`
- **Assertions digest:** `sha256:4203d4f5c02c494ff3c57637e7982c9289595df46ac6258eba0830c6c1119837`
- **Oracle proof:** Dev `0f65cfee7ac5144aaa9972bd66b1d15b971a2585`, local host, exit 1. The real collector arms reassessment for both a fixed result and a reverify ruling. The collecting tick returns while the verifier call count remains one (the original verdict).

## Out of scope

Running another fixer, landing a fresh verifier verdict or dispatching a successor as part of this collecting visit.

## Budget

- **Preparation allowance:** 430k cache-inclusive tokens including pooled cold read.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined. Ten total recovery-policy attempts include the initial attempt and remain subject to the existing caps.

## Dispatch envelope

Report the Check results, changed paths and digest. The independent verifier owns PASS.

## Family-specific notes

Both seats run local fixture commands from the worktree. Use the macOS host for the process-exit smoke. No live provider is needed.

## Referee ruling

Round 1 (correct).
Criteria: 2
Reason: The FAIL of criterion 2 is a defect in the frozen test, not in the candidate. The budget stub at line 88 of `scripts/reassess-same-visit-contract-smoke.sh` reads the armed candidate with `.reassessment.candidate // empty` through the test's yq-based `field` helper. `empty` is jq syntax. mikefarah yq v4.54.3, the only yq on the host and the one the harness itself calls, rejects it with a lexer error, so the stub always reads an empty string and always permits the dispatch it was written to refuse. The `budget` case then fails for any implementation that starts the verifier in the collecting visit, which the `open` case requires, so no valid candidate can make the red Check exit 0. The correction changes that one token to `// ""`, the form the same frozen block already uses at lines 191 and 227. Nothing else changes: the same six cases, assertions, thresholds and stand-ins. The approved meaning, a budget refusal injected at dispatch only once collection has armed reassessment, is kept and now takes effect. On copies under the round directory the referee reproduced the FAIL on the candidate, and the corrected test exits 0 on the candidate, exits 1 on the base at the `open` case, and exits 1 at the `budget` case on a copy of the candidate whose verifier path skips the budget gate.
Previous digest: sha256:e1e2f253fe6c6856794b0175d8db68e3b7c4824b962106a470a10c78c7aaab22
Current digest: sha256:4203d4f5c02c494ff3c57637e7982c9289595df46ac6258eba0830c6c1119837
Ruling: state/uat/237a-reassess-same-visit/referee/1/ruling.json
