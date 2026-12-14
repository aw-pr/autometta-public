# Stage card 309: Plan serial, pipeline and stacked dispatch

## Metadata

- **Authored:** 2026-12-14
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/309-run-design-modes
- **Source:** Operator request, 14 December 2026.
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 handles the bounded change. Opus 5.5 independently checks the evidence and the limits of the conclusions. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Pending the parent's combined Claude review before admission.
- **Path claims:** skills/autometta-run-design/SKILL.md

## Surfacing concern

The run designer lists two modes and requires alternating workers even where the operator has selected a different comparison. It can rule out a valid stacked start or promise overlap that the tick refuses.

## Objective

Give both orchestration families a practical choice for each adjacent pair under existing policy.

## Inputs (read these in your own context)

- `skills/autometta-run-design/SKILL.md`, sections 2 to 4.
- `scripts/add-stage.sh`, admission and persisted dispatch.
- `scripts/tick.sh`, pipeline_pair_on, pipeline_pair_key, pipeline_try_dispatch_tail, stacked_snapshot_worker and stacked_try_dispatch_tail.
- `docs/tick-loop.md`, pipeline landing and stacked S1 to S8.

## Deliverables

1. `skills/autometta-run-design/SKILL.md` must reconcile sections 2 and 4 and give one concrete planning example for each mode. Preserve section numbers and the existing landing, recovery, spend and handover rules.

## Constraints

Guidance only. Keep cross-family verification, pins and conservative planning defaults. Never suggest changing configuration, lifting holds, overriding reserves or widening budgets to make a pair fit. Explain the difference between advice and tick enforcement. Keep all section 4 anchors checked by the frozen smoke, including a direct statement such as “off skips only worker alternation”. Replace stale absolutes throughout.

## Checks

- red: bash scripts/run-design-modes-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh skill-run-design

## Acceptance criteria

1. Section 4 teaches explicit serial for uncertain or shared scope, a claims-only independent root pair and ready siblings with explicit pipeline, identical non-empty landed dependencies and common base checks before and after cutting. Cover adjacent pending tail, graph exclusions, disjoint claims, either serial veto, tail gate and two pairing failures on either member. Distinguish the scripts/lib veto on either side from scripts/tick.sh on the tail. Preserve the conservative serial recommendation for tick edits. Keep head-first landing, actual diff checks and pair-local fallback.
2. Explain stacked for an adjacent dependant with explicit stacked dispatch, Depends on and optional claims. The current head needs recorded dispatch, a passing worker snapshot from this attempt outside reassessment, live verification and sole unlanded prerequisite status. A claims-only root lacks recorded dispatch. Cover previous stack attempt, outstanding order link, run disablement, normal start after landing, replay before verification, awaiting integration, preservation on failure or conflict and when further starts stop. Both overlaps respect operator hold, fix loop and existing overlap exclusions, repo p95 history and twice that headroom, quota, budget and network. Neither guarantees dispatch.
3. Sections 2 and 4 agree on pipeline.pair_on. Give AUTOMETTA_PIPELINE_PAIR_ON precedence over the manifest, family as default and invalid fallback, target as family refined for local models, and off as skipping only the worker comparison. Show why two Sol workers fail family and can qualify under an already configured off. Explain shared provider pressure and keep stacked separate from pipeline comparison and claims gates. The verifier runs `nl -ba skills/autometta-run-design/SKILL.md` and cites lines against the named Inputs for all three examples, gates and preserved policies. Reject contradictions even if anchors pass.

## Contract test

- **Test file:** `scripts/run-design-modes-contract-smoke.sh`
- **Assertions digest:** `sha256:9bf86d5759ea234b6e1ab6c6e2499bf77fd4ff35e07aea36e29ab09a79f11dfc`
- **Oracle proof:** At `71d7ea3b` on 14 December, host shell with isolated HOME, Check 1 exited 1 with `FAIL: 309-run-design-modes: section 4 lacks dispatch: stacked`. Check 2 exited 0. No skipped Checks.
- **Residual risk:** Vocabulary checks cannot establish the meaning of prose. Criterion 3 requires source comparison.
- **Preparation receipt:** Harness class. Author checked history, claim boundaries, negative cases, digest, strict lint and focused regressions. Disposable positive control only. Full suite, combined cold read, final integrated card-test and preparation usage receipt remain with the parent at admission.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.2M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `skills/autometta-run-design/SKILL.md` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

Independent root. Claims allow pipeline consideration. Keep the configured pairing rule and all gates. If paired, land head first on success, hold the order link through awaiting integration and check actual file disjointness before replay or landing. Stall conflicts, release the tail on head failure and keep recovery serial for that pair.

## Family-specific notes

Offline shell and Python 3 only. Use disposable fixtures, with no live state, providers, network or GUI.
