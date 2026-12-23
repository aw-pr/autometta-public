# Verification gate model

This document deepens the verification logic behind [Step 4: Acceptance command](dispatch-contract.md#step-4-acceptance-command) and [Step 5: Verifier handoff](dispatch-contract.md#step-5-verifier-handoff). The seven-step protocol remains canonical in [The seven steps](dispatch-contract.md#the-seven-steps).

## Acceptance criterion design

Good acceptance criteria are structural, machine-checkable, and single-judgement.

- Structural means each criterion points to a concrete artefact or rule, for example file existence, required section presence, or banned-token absence.
- Machine-checkable means a verifier can run deterministic checks without inventing interpretation.
- Single-judgement means each criterion can produce one PASS or FAIL outcome without compound ambiguity.

A stage card should define criteria so each one can map to one check and one evidence line.

## Verifier report format

Verifier output should be criterion-by-criterion, with explicit evidence.

- `Criterion N: PASS|FAIL|NOT JUDGED|OPERATOR` (see [Verdict values](#verdict-values))
- Evidence with file and line references for each judgement.
- Each FAIL entry names its `failure_class` (`environment`, `card`, `oracle` or `implementation`, in repair order), describes the wider set of cases in `defect_class`, and cites the criterion, rule or constraint in `breaks`.
- Each breached constraint and each failed required check gets a separate FAIL entry, numbered from the end of the card's criteria. Quote the constraint or name the check in `breaks`.
- Findings outside the card's criteria, rules and constraints belong in `additional_findings` and change no verdict.
- In a single verifier report, `overall` is FAIL exactly when at least one criteria entry is FAIL or NOT JUDGED. In an individual panellist artefact, `overall` is FAIL exactly when at least one criteria entry is FAIL. Panel synthesis uses the panel vote.

The schemas keep the classification fields optional for compatibility. Recovery plans and reports show `unclassified` for each absent field.

### Verdict values

`schemas/verifier.json` admits four values for a criterion's `verdict`. `overall` is still only `PASS` or `FAIL`.

| Verdict | Meaning | Effect on `overall` in a single report |
|---|---|---|
| `PASS` | The criterion is met. | None. |
| `FAIL` | The criterion is unmet. Carries `failure_class`, `defect_class` and `breaks`. | FAIL. |
| `NOT JUDGED` | The verifier could not judge the criterion. The evidence says why, and what would let it judge. No `failure_class`. | FAIL. |
| `OPERATOR` | The card assigns the criterion to the operator. The evidence says what the operator should check. No `failure_class`. | None, when the card declares it. |

A card hands criteria to the operator with one metadata line listing their numbers, for example `- **Operator criteria:** 2, 9`. The verifier records `OPERATOR` for exactly those and judges every other criterion. An `OPERATOR` entry for a criterion the card does not declare is treated as `NOT JUDGED`.

### Intake by the tick

The tick keeps a byte copy of the original report at `state/uat/<stage-id>/verifier/verifier-report.json` before either intake check, preserving the first copy if the report is read again. Before a later verifier dispatch, the launcher moves the non-empty evidence directory to the next numbered `state/uat/<stage-id>/verifier-archive/<n>/`, following the highest number present, and both the move and the report copy are best effort, with failures logged while dispatch and verdict settlement continue.

The tick does not trust the report's own arithmetic. When it consumes a verifier artefact (`consume_verifier_artefact` in `scripts/tick.sh`), two checks run before the verdict is settled. The verdict correction applies to a single verifier's report only; a panel synthesis keeps its vote.

| Step | When | What the tick does |
|---|---|---|
| Failure-class request | `overall` is FAIL and a FAIL entry has no valid `failure_class` | Asks once per verifier dispatch, through `spawn-verifier.sh --classify`, for the missing `failure_class`, `defect_class` and `breaks`, and merges the answer into those entries only. The request cannot change a verdict: if the artefact changes during the call, the original is restored. The stage attempt ledger records `failure_class_ask_started`, then `failure_class_asked` with its outcome, and `failure_class_collected` when the merge lands. |
| Verdict correction | A report says `overall: PASS` while holding a `NOT JUDGED` entry or an undeclared `OPERATOR` entry | Rewrites `overall` to FAIL (`verifier-intake` in `scripts/lib/reassessment.py`). The stage then takes the ordinary FAIL path. |

Whenever either step rewrites the artefact, the verifier's own bytes are kept beside it as `state/verifiers/<stage-id>.as-written.json`.

What follows a corrected or `NOT JUDGED` verdict:

- A FAIL that contains a `NOT JUDGED` entry is not an implementation defect, so no fixer is sent. Where the card's fix loop settings allow a loop, the tick hands the stage to the referee with trigger `class`; otherwise it stays `verifier_failed` for the chat.
- A FAIL that holds a `NOT JUDGED` or `OPERATOR` entry and no `FAIL` entry queues no `failed-criterion` fact. Its other entries may be PASS.
- On a PASS, the declared operator criteria are recorded on the stage as `operator_criteria`, and the landing or awaiting-integration notice names them for the operator to check. The stage lands without waiting for that check.

This report is an input to the orchestrator, it is not an autonomous decision artefact.

## Failure budget and re-brief policy

For a manually driven pass-1 stage, the default failure budget is one re-brief at the same tier, then surface.

- First failure: orchestrator re-briefs once, preserving the same stage boundary.
- Second failure: orchestrator surfaces to the user, with evidence and unresolved blockers.

This keeps stage churn bounded and prevents indefinite retry loops.

The automated loop distinguishes mechanical recovery from a verifier rejection. A dead worker may receive a bounded recovery attempt; a verifier FAIL whose failed criteria are all implementation defects first goes to the bounded [fix loop](tick-loop.md#fix-loop). When no loop opens, or the loop ends without a PASS, the stage is left `verifier_failed` for an operator decision. A FAIL does not authorise the tick to change criteria or retry until green. Preserve the prior attempt and use the [requeue procedure](../skills/autometta-requeue/SKILL.md) before another authorised dispatch.

## Cross-family verification default

Cross-family pairing is the default gate posture: worker in one family, verifier in another.

The named memory entries for stage 0 document why, same-family author and orchestrator missed style faults, while cross-family verification detected them quickly. Same-family verification is permitted only with an explicit rationale in the stage card metadata.

## Verifier and orchestrator role separation

The verifier judges criteria and reports evidence. The orchestrator owns integration, re-brief decisions, and final commit actions.

This separation keeps responsibilities clear:

- Verifier: run checks against the dirty working tree, produce evidence, return verdict via the `overall` field of the artefact JSON.
- Orchestrator: read full diff, reconcile intent versus output, branch on `overall`, and either commit (PASS) or surface for operator review (FAIL).

For the full operational sequence, see [Step 6: Orchestrator integration](dispatch-contract.md#step-6-orchestrator-integration) and [Step 7: Commit](dispatch-contract.md#step-7-commit).

## Commit-on-verifier-pass branching (pass-2)

The pass-2 tick (`scripts/tick.sh`) operationalises Step 7's "orchestrator commits, not worker" rule by branching on the verifier artefact's `overall` field:

- `overall: PASS`: the orchestrator commits the worker's changes in the run worktree with `--author=<worker-identity>`, co-author attribution for orchestrator and verifier, and `Autometta-*` role trailers. The commit subject is `<stage-id>: <summary>`, with the summary taken from the stage card's title line. The stage moves to `completed`; its separate integration record says whether the commit reached base.
- `overall: FAIL`: no accepted delivery commit. Unless the fix loop takes the FAIL, the stage moves to `verifier_failed`. The tick preserves the attempt on a `wip/<stage>-attempt-<n>` branch when possible and retains the run worktree for review. A preservation commit records failed work; it is not a passing delivery.
- Missing / malformed `overall`: treated as FAIL (fail-safe). Same handling as FAIL.
- Clean working tree on PASS: logged as the worker-self-commit path, retired by card 7 (2026-05); stage marked `completed` without erroring so a subscriber on a pre-card-7 worker prompt still lands.

The worker prompt explicitly forbids `git commit` so the dirty-tree contract holds. The verifier prompt explicitly states that the verifier reads the dirty tree (not a committed snapshot) and that the `overall` field drives the orchestrator's commit decision.

**PASS is not proof of integration.** The tick fast-forwards a passing run when possible. If base moved, it may rebase a disjoint change under the integration guards. Work that cannot land safely remains `integration.state: awaiting`, with its branch and worktree retained. Check that record and the current base before declaring the change available to a dependent stage. See [worktree-per-run dispatch](dispatch-contract.md#worktree-per-run-dispatch).

## Family-specific verification notes

### Codex worker detail

For Codex headless dispatch, stdin redirection from `/dev/null` is mandatory at dispatch time. This is a worker-family detail that protects the gate from false timeout signals caused by stdin waits.

### Future scope boundary

Pass-2 loop artefacts are outside the pass-1 verifier contract. References to `state.yaml`, `autometta tick`, the tick loop, `budget.sh`, and `schemas/` should remain explicitly labelled as pass-2 concerns when a verifier is checking a pass-1-only stage.
