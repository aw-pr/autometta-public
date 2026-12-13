# Stage card 291: Carry panel failures into the fix loop

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/291-panel-failure-criteria
- **Proposal:** P-20261211-c7ff
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Both seats use subscription. Sol handles the bounded shell change and Opus independently checks the failure path and evidence.
- **Open decisions:** none
- **Cold read:** Pending independent Claude review by the operator before admission.
- **Path claims:** scripts/spawn-verifier-panel.sh, docs/verifier-panel.md, docs/tick-loop.md, schemas/verifier-panel.json

## Surfacing concern

The docs review found that a PASS voter in the first seat can hide both FAIL voters. The tick declines an otherwise eligible repair as malformed-verdict. This is a reproduced fixture defect, with no reported live incident.

## Objective

Make a panel FAIL carry the actual failed criteria into ordinary fix-loop admission.

## Inputs (read these in your own context)

- `scripts/spawn-verifier-panel.sh`, run_panel and panellist_vote.
- `scripts/tick.sh`, collect_missing_failure_classes and fix_loop_on_fail.
- `scripts/lib/reassessment.py`, verifier_intake, split_verifier_criteria and failure_details.
- `docs/verifier-panel.md`, `docs/tick-loop.md` and `schemas/verifier-panel.json`, descriptions of criteria provenance.

## Deliverables

1. `scripts/spawn-verifier-panel.sh` must retain the failed rows from FAIL voters in a FAIL synthesis, including distinct findings sharing an ID.
2. `docs/verifier-panel.md` must describe the PASS-first example and the remaining no-evidence case.
3. `docs/tick-loop.md` must describe the resulting source of panel FAIL criteria.
4. `schemas/verifier-panel.json` must reflect that source in the criteria description only.

## Constraints

Claims review found that the tick consumes the synthesis directly. Reassessment already splits failed rows and retains classification details. Leave both consumers, single verification, dispatch, vote policy and schema validation rules unchanged. No fabricated failure when there is no FAIL voter. Never replace a real class with a guessed implementation label.

## Checks

- red: bash scripts/panel-failure-criteria-contract-smoke.sh
- green: bash scripts/panel-run-tree-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh e-unclassified

## Acceptance criteria

1. Both seats run Check 1. PASS, FAIL, FAIL with implementation defects 1 and 2 retains both failed rows including evidence and supplied classification fields. Real fix_loop_on_fail opens with one streak for each ID. Two distinct implementation and environment reports on ID 1 both survive.
2. Both seats use Checks 1 to 3. A PASS and a FAIL with one absent voter yield a tie FAIL retaining the failure. A lone PASS yields a no-quorum FAIL without invented failures. PASS, PASS, FAIL retains the first PASS criteria. Preserve quorum counts and reason prefixes, the run-tree regression and the unclassified decline.
3. The independent verifier uses `git diff <dispatch-base-sha>` to check all three provenance descriptions against Check 1, including that no quorum without failed evidence cannot manufacture a repair. Fail for stale first-voter guidance on FAIL, schema rule changes or a discrepancy with the observed outcomes.

## Contract test

- **Test file:** `scripts/panel-failure-criteria-contract-smoke.sh`
- **Assertions digest:** `sha256:1b34d8b43189e445f55552c9cdabe30dd435b53c2491e774fc7427fdbe19f29e`
- **Oracle proof:** On `48620fce` the red Check exited 1. With PASS first, the real fix loop declined the majority FAIL as malformed-verdict. PASS and no-quorum controls passed. Supplying both literal failed rows directly in a disposable control opened the loop with both streaks, then the original tie synthesis lost its failure.
- **Residual risk:** A first-FAIL shortcut silently loses the other finding, particularly when IDs coincide. Check 1 covers both distinct and shared IDs. It stubs providers and stops at admission.
- **Preparation receipt:** Harness class. Host Bash in the isolated planning worktree on `48620fce`. Panel run-tree exited 0 with PASS. The e-unclassified subcase exited 0 (1 of 14 selected). The scoped rehearsal excludes unrelated contracts. The historical suite in `docs/reviews/2026-12-11-wave-2-baseline.md` predates this base. Full batch regression, independent review and admission replay remain with the operator.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit status and outcome. Colours describe the base. All must exit zero on the candidate. The independent verifier checks the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff against Path claims. Missing evidence, a skip, altered oracle or out-of-scope edit fails acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use Bash, Git, Python 3, jq and yq with disposable offline fixtures. No network, GUI, live controller or provider calls.
