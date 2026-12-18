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
- **Cold read:** Claude Opus, read-only on 13 December 2026 (read3.review, 291). The reviewer had no shell and ran no Checks. Disposition below.
- **Seat gap:** check 2: Codex workspace-write denied `/bin/ps: Operation not permitted` during the process-group assertion in combined preflight. The independent verifier must run the entire original smoke on the host.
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

1. `scripts/spawn-verifier-panel.sh` must collect the rows below for every FAIL synthesis, including ties and missing quorum.
2. `docs/verifier-panel.md` must describe the PASS-first example and the remaining no-evidence case.
3. `docs/tick-loop.md` must describe the resulting source of panel FAIL criteria.
4. `schemas/verifier-panel.json` must describe criteria provenance and the existing runtime limitation in the criteria description only.

## Constraints

Use Opus, Sonnet, Codex order and preserve row order within each artefact. Only readable PASS and FAIL votes contribute. Keep the vote, quorum, reason prefix and first voting panellist's additional_findings for every result. With no votes retain the existing fallback text.

| Result | Required criteria |
|---|---|
| PASS | Keep the first voting panellist's complete criteria even when that voter voted FAIL. |
| FAIL | Include each FAIL row from every FAIL voter and every `NOT JUDGED` or `OPERATOR` row from either voting side. Omit PASS rows. Keep all original fields and every occurrence, including identical rows and conflicting classes on one ID. |
| FAIL without retained rows | Emit an empty array. A lone FAIL still supplies its rows. A lone ordinary PASS or zero votes supplies none. |

The tick reads the synthesis directly. Reassessment preserves individual failed rows and the tick counts each failed ID once. The panel schema's criterion enum accepts only PASS and FAIL. Runtime also routes `NOT JUDGED` and undeclared `OPERATOR` to the referee. Preserve the rows verbatim and state this schema limitation in the panel docs. Do not claim those extended reports validate. Keep declared operator criteria for the owner. Leave validation rules, consumers, single reports, provider dispatch and vote policy unchanged.

## Checks

- red: bash scripts/panel-failure-criteria-contract-smoke.sh
- green: bash scripts/panel-run-tree-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh e-unclassified

## Acceptance criteria

1. Both seats run Check 1. Require exact criteria arrays, quorum counts, vote results and first-voter findings across all 27 orderings of PASS, FAIL and absent. PASS first with two implementation failures opens the loop with one streak per ID. A lone implementation FAIL retains its repair route. A lone ordinary PASS declines as `malformed-verdict`.
2. Both seats run Check 1 through real fix_loop_on_fail and fix_loop_referee_handoff. Exact duplicate failures survive with one streak. Implementation and environment findings on ID 1 both survive and trigger `class`. With implementation failures, `NOT JUDGED` or undeclared `OPERATOR` from either voting side triggers `class`. Declared operator ID 5 from either side leaves the implementation route intact. Check 3 must preserve the unclassified decline.
3. The independent verifier runs Checks 1 to 3 on the candidate host. Check 2 must exercise the complete run-tree regression including process groups and emit `PASS: panel-run-tree-smoke` with exit 0. No partial run, replacement or sandbox GAP satisfies this requirement.
4. The independent verifier runs `git diff <dispatch-base-sha> -- scripts/spawn-verifier-panel.sh docs/verifier-panel.md docs/tick-loop.md schemas/verifier-panel.json`. Cite the source of the rows, treatment of a no-vote and the unchanged PASS and findings paths. Compare all three descriptions with Check 1. Fail for stale FAIL guidance, an unqualified validation claim, edits outside the schema's criteria description, changes to dispatch or discrepancies with the table. Trace the mixed-class and declared operator cases through `fix_loop_on_fail`, `fix_loop_referee_handoff` and `operator_criteria`. Record the trigger and IDs for each, including why the declared entry is excluded from streaks. No live referee dispatch.

## Contract test

- **Test file:** `scripts/panel-failure-criteria-contract-smoke.sh`
- **Assertions digest:** `sha256:9b94fdfe8c02c571016c3debccf50aa300b87ae87a260438517dbb3e08b58351`
- **Oracle proof:** Host Bash at `17307445` exited 1 with `PFF declined: malformed-verdict`. In a separate diagnostic run the real panel supplied the expected vote metadata for all 27 orderings. Feeding the literal expected rows directly to admission confirmed all 11 routing controls, including five class hand-offs. These controls do not establish candidate synthesis correctness.
- **Cold-read disposition:** Replaced `sha256:1b34d8b43189e445f55552c9cdabe30dd435b53c2491e774fc7427fdbe19f29e` after read3. The table settles PASS rows, ordering, lone FAIL, duplicates, findings and both extended verdicts. Check 1 now covers FAIL-first and absent-first cases and observes the class trigger at the referee dispatch boundary. Criterion 4 assigns the schema mismatch and routing trace to the independent verifier.
- **Residual risk:** Check 1 stubs provider calls, prompt rendering and the referee controller. Check 2 exercises panel launch and settlement on the host. A later change to the same spawner needs fresh regression evidence on that revision.
- **Preparation receipt:** Harness class. Host Bash on `48620fce` passed the full Check 2 and Check 3 (e-unclassified, 1 of 14 selected). Combined preflight reported a sandbox denial on Check 2. Claims reviewed and focused regressions rehearsed. Shared baseline at `f9bd1de3` (160/181 green) and named exclusions in `docs/reviews/2026-12-13-batch-290-299-baseline.md`. The admission receipt records the final revision, host and sandbox replay and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats attempt every Check from the checkout root and record revision, command, seat, exit status and outcome. Colours describe the base. The worker must pass Checks 1 and 3. For Check 2 the worker must report either the original PASS or the exact `/bin/ps: Operation not permitted` denial with stderr and exit status as GAP. Any other failure blocks acceptance. A GAP is never a PASS.

The independent verifier must replay all three original commands on the host and record exit 0 and the original PASS output for each. Verify the digest and review `git diff --name-status <dispatch-base-sha>` and the full diff against Path claims. Missing evidence, a skipped command, an altered oracle or an out-of-scope edit fails acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use Bash, Git, Python 3, jq and yq with disposable offline fixtures. No network, GUI, live controller or provider calls.
