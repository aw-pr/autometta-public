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
- **Cold read:** Claude Opus 5.5, 14 December 2026, read-only (read2.review, 309). No execution by reviewer. Added skill regressions, corrected root and stacked guidance and bounded the source review.
- **Path claims:** skills/autometta-run-design/SKILL.md

## Surfacing concern

The run designer lists two modes and requires alternating workers even where the operator has selected a different comparison. It can rule out a valid stacked start or promise overlap that the tick refuses.

## Objective

Give both orchestration families a practical choice for each adjacent pair under existing policy.

## Inputs (read these in your own context)

- `skills/autometta-run-design/SKILL.md`, sections 2 to 4.
- `scripts/add-stage.sh`, admission and persisted dispatch.
- `scripts/tick.sh`, pipeline_pair_on, pipeline_pair_key, pipeline_try_dispatch_tail, pipeline_claims_require_serial, pipeline_ready_siblings, stacked_snapshot_worker, stacked_try_dispatch_tail and both live verifier call sites.
- `docs/dependency-graph.md`, graph membership and readiness.
- `docs/tick-loop.md`, pipeline landing and stacked S1 to S8.

## Deliverables

1. `skills/autometta-run-design/SKILL.md` must reconcile sections 2 and 4 and give one concrete planning example for each mode. Preserve section numbers and the existing landing, recovery, spend and handover rules.

## Constraints

Guidance only. Keep cross-family verification, pins and conservative planning defaults. Never suggest changing configuration, lifting holds, overriding reserves or widening budgets to make a pair fit. Explain the difference between advice and tick enforcement. Keep all section 4 anchors checked by the frozen smoke, including a direct statement such as “off skips only worker alternation”. Edit only sections 2 and 4. Replace the stale two-mode introduction, unconditional alternation in the numbered gates, sibling paragraph and mechanical summary, and the blanket serial rule for cards without claims. Use the terms “recorded dispatch”, “claims-only”, “optional” and “prerequisite” in section 4.

## Checks

- red: bash scripts/run-design-modes-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh skill-run-design
- green: bash scripts/loop-policy-docs-contract-smoke.sh regress-ten-attempts
- green: bash scripts/card-test-contract-smoke.sh docs-and-skills
- green: bash scripts/quota-hold-next-card-contract-smoke.sh docs
- green: bash scripts/wake-owner-handoff-contract-smoke.sh
- green: bash scripts/prep-meter-passive-contract-smoke.sh prose
- green: bash scripts/preparation-trial-contract-smoke.sh other_skills_follow
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh 12
- green: bash scripts/card-time-check-updates-contract-smoke.sh skills_rule_retired
- green: bash scripts/readiness-headroom-contract-smoke.sh
- green: bash scripts/tick-headroom-contract-smoke.sh

## Acceptance criteria

1. Section 4 teaches explicit serial for uncertain or shared scope, a claims-only independent root pair and ready siblings with explicit pipeline, identical non-empty landed dependencies and common base checks before and after cutting. Cover adjacent pending tail, graph exclusions, disjoint claims, either serial veto, tail gate and two pairing failures on either member. Distinguish the scripts/lib veto on either side from scripts/tick.sh on the tail. Preserve the conservative serial recommendation for tick edits. Keep head-first landing, actual diff checks and pair-local fallback.
2. Explain stacked for an adjacent dependant with explicit stacked dispatch, Depends on and optional claims. The current head needs recorded dispatch, a passing worker snapshot from this attempt outside reassessment, live verification and sole unlanded prerequisite status. A root heading a stack must explicitly declare serial. Neither a claims-only root nor a root labelled pipeline records dispatch. Explain the admission asymmetry. Duplicate Dispatch lines and stacked without dependencies are refused. Otherwise roots with claims need no particular Dispatch value at the insertion check, while roots without claims need serial. Do not recommend unknown values. Dependencies forbid Gate and need exactly serial without claims, pipeline with claims or stacked with optional claims. Serial on the head vetoes pipeline only. The pipeline path vetoes do not govern stacked starts. Retain conservative advice for tick and library edits. Cover previous stack attempt, outstanding order link, run disablement, normal start after landing, replay before verification, awaiting integration, preservation on failure or conflict and when further starts stop. Both overlaps respect operator hold, fix loop and existing overlap exclusions, repo p95 history and twice that headroom, quota, budget and network. Neither guarantees dispatch.
3. Sections 2 and 4 agree on pipeline.pair_on. Give AUTOMETTA_PIPELINE_PAIR_ON precedence over the manifest, family as default and invalid fallback, target as family refined for local models, and off as skipping only the worker comparison. Show why two Sol workers fail family and can qualify under an already configured off. Explain shared provider pressure and keep stacked separate from pipeline comparison and claims gates. The verifier runs `nl -ba skills/autometta-run-design/SKILL.md` and cites lines against the named Inputs for all three examples, gates and preserved policies. Trace both live verifier call sites (artefact present with writer running, and still running without an artefact), the three root forms above and the separate path vetoes. Reject contradictory guidance in sections 2 or 4 even if anchors pass. Verify all other sections unchanged by dispatch-base diff. Record unrelated pre-existing text elsewhere as additional findings.

## Contract test

- **Test file:** `scripts/run-design-modes-contract-smoke.sh`
- **Assertions digest:** `sha256:e57e390bc1d358d60d706d05dfd8f36a9857a349c3a783460233a8aea34f91a8`
- **Oracle proof:** At `eadc0633` with the revised smoke on 14 December, host shell with isolated HOME, Check 1 exited 1 with `FAIL: 309-run-design-modes: section 4 lacks dispatch: stacked`. Checks 2 to 12 exited 0. No skipped Checks.
- **Residual risk:** Vocabulary checks cannot establish the meaning of prose. Criterion 3 requires source comparison.
- **Preparation receipt:** Harness class. Claims checked and focused regressions rehearsed. Shared baseline at `71d7ea3b` (181/200 green) with named exclusions in `docs/reviews/2026-12-14-batch-309-318-baseline.md`. Admission records the exact replay commit, both seats and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.2M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `skills/autometta-run-design/SKILL.md` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

Independent root. Claims allow pipeline consideration. Keep the configured pairing rule and all gates. If paired, land head first on success, hold the order link through awaiting integration and check actual file disjointness before replay or landing. Stall conflicts, release the tail on head failure and keep recovery serial for that pair.

## Family-specific notes

Read the skill as text. Run the named offline regressions without dispatching a role or changing any policy.
