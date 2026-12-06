# Stage card 236: Check effective role routes before worker admission

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/236-effective-role-preflight
- **Proposal:** P-20261204-3501
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Stage 224's premium subscription seats. Sol implements the bounded harness change and Opus independently judges dispatch and preservation.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, pooled read on 6 December 2026. The independent verifier judges the cases named in Acceptance criteria.

## Surfacing concern

Stage 224 spent 2,844,473 worker tokens before its verifier refused the effective Claude local route. The family check reported subscription.

## Objective

Resolve and validate the actual worker and verifier routes before the tick starts the worker. Give the operator a no-spend check for either seat.

## Inputs

- `scripts/auth.sh`
- `scripts/auth-route.sh`
- `scripts/tick.sh`
- `bin/autometta`
- `scripts/contract-check-fails-attempt-contract-smoke.sh`
- `docs/setup.md`
- `scripts/effective-role-preflight-contract-smoke.sh`

## Deliverables

1. `scripts/auth-route.sh`: Share the spawn resolver's role precedence and safe provenance for refusals. Identify the effective manifest key or environment variable. Report a bounded reason without copying unrecognised values, credential material or refs.
2. `scripts/auth.sh`: Support `autometta auth check FAMILY --role ROLE` for worker and verifier. Keep the legacy family-only check. Apply existing route checks to the selected role, including its specific model for a Codex local check.
3. `scripts/tick.sh`: Check the selected worker and verifier's effective routes before worker admission reaches worktree creation or a start reservation. Use the same roles as the spawns. Keep the existing quota, budget, network and hold ordering constraints in each admission path.
4. `bin/autometta`: Expose the role option in help.
5. `docs/setup.md`: Document the role-specific diagnostic and when the tick checks it.

## Constraints

Worker edits are limited to the deliverable paths. The frozen smoke belongs to the orchestrator. Keep independent verification and existing spend, quota, recovery and admission caps. Use synthetic fixture data, isolated repositories and inert processes. British English prose.

## Checks

- red: bash scripts/effective-role-preflight-contract-smoke.sh

## Acceptance criteria

1. Both seats run the frozen smoke. It checks CLI precedence, role and provenance, redaction, and serial tick admission before worktree creation or spend. The verifier also traces the pipeline and stacked worker admission call sites and confirms they share the role check before start, plus checks the existing API and local plumbing against the diff.
2. The independent verifier requires exit 0 for the Checks on the candidate, an unchanged frozen digest and a git diff confined to the listed deliverables. The supplemental cases above bound the verdict. Record other observations as follow-ups.

## Contract test

- **Test file:** `scripts/effective-role-preflight-contract-smoke.sh`
- **Assertions digest:** `sha256:b89404e8db45274a33a1668ccb82c2b92f17eb5d5398b3c3ffeae5eb6f354a9b`
- **Oracle proof:** Dev `0f65cfee7ac5144aaa9972bd66b1d15b971a2585`, local host, exit 1. The family check and valid worker control pass. The explicit verifier check exits 0 despite the invalid manifest role override. The tick-only case reaches the stand-in worker with the same invalid route.

## Out of scope

Provider login, transport changes, paid fallback and verifier recovery.

## Budget

- **Preparation allowance:** 430k cache-inclusive tokens including pooled cold read.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined. Ten total recovery-policy attempts include the initial attempt and remain subject to the existing caps.

## Dispatch envelope

Report the Check results, changed paths and digest. The independent verifier owns PASS.

## Family-specific notes

Both seats run local fixture commands from the worktree. Use the macOS host for the process-exit smoke. No live provider is needed.

## Recovery log

- Fixer round 1, dispatched 2026-12-06T12:30:56Z on base 0528fea917a83f5f7bdafe58ebf83e23fcb73608. Fixed from 0ec8b371d6c2096ec11cc2248496b9277031fd0c (wip/236-effective-role-preflight-attempt-1) in 863f64406ff00d25a63d17b6f5ed0f30f8f96c19. Loss of actionable diagnostics in the legacy family-only auth check during the role-preflight refactor.. Evidence in state/uat/236-effective-role-preflight/fix/1/evidence.md.
