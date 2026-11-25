# Stage card 187: Overlap eligible siblings after their shared prerequisites land

## Metadata

- **Authored:** 2026-11-25
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/187-ready-sibling-overlap
- **Proposal:** P-20261125-be8f
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Depends on:** 186-worktree-readiness
- **Pairing rationale:** Sonnet implements the narrow graph exception. Sol verifies ancestry, scope and existing ordered landing.
- **Open decisions:** none
- **Cold read:** Claude Sonnet reviewed the four cards and frozen fixtures together. Its material findings are incorporated in the criteria. Review used 48,965 cache-inclusive tokens.

## Surfacing concern

Promo Flow 73 and 74 both depended on 72 and landed on separate files. The existing graph rejects any dependency card with claims and bars every graph member from a pipeline.

## Objective

Allow eligible adjacent siblings to use the existing worker and verifier pipeline on a proved common base.

## Inputs

- `scripts/add-stage.sh`
- `scripts/tick.sh`
- `scripts/dependency-graph.sh`
- `docs/dependency-graph.md`
- `docs/tick-loop.md`
- `templates/stage-card.md`
- `skills/autometta-run-design/SKILL.md`

## Deliverables

1. At admission allow a dependency card to declare `Dispatch: pipeline` together with non-empty path claims. Existing serial and legacy declarations retain their semantics. Reject dependency plus pipeline without claims, dependency plus claims without explicit pipeline, and dependency plus legacy Gate. Preserve serial plus claims on non-dependency cards. Queue siblings up front and leave each pending until the existing graph proves the prerequisite commits have landed on the intended base.
2. The existing pipeline may start an adjacent tail during head verification only when both cards opt in, have the same non-empty prerequisite set, their dependencies are ready, the graph is valid and claims are disjoint. Preserve route, budget, network, explicit serial, restricted path and actual-diff landing checks. A root with a serial dependent and a parent/child pair remain outside this exception.
3. Document how to plan the queue, pipeline across safe sibling boundaries, and keep shared-file batches serial. Explain provider use for the two roles actually overlapping. Two alternating worker families with cross-family verification can place the tail worker on the head verifier's provider. Preserve current provider settings. Keep output, schema and observability consumers consistent where a pipeline dispatch value is introduced.

## Acceptance criteria

1. Both seats run the frozen ready-siblings smoke, `bash scripts/serial-claims-contract-smoke.sh`, `bash scripts/dependency-graph-smoke.sh` and `bash scripts/pipeline-pair-smoke.sh`. The fixture calls real insertion, graph resolution and pipeline admission with a fake external worker. Positive overlap keeps the head first. An awaiting parent, shared file or explicitly serial sibling prevents a start.
2. The verifier independently proves non-ancestor, missing and invalid graph evidence refuse a pair. Distinct prerequisite sets, an ancestor/child pair, thin headroom and restricted paths remain ineligible. Verify every named ambiguous combination at admission and a same-provider overlap held by a real quota gate with fixture quota data. An ordered landing succeeds on disjoint actual diffs, and a conflicting actual diff is never merged automatically.
3. Verify old queue rows and legacy fixtures without the explicit opt-in keep their historical meaning. Run schema validation relevant to changed fields. Read the operator guidance through the template and run-design entry points.

Both seats run `bash scripts/ready-siblings-contract-smoke.sh` from the candidate checkout. The verifier records commands and observations for every criterion. Use disposable fixtures. The initial frozen positive path is intentionally left to the worker and independent verifier.

The baseline graph regression passed all 15 tests using the existing JupyterLab interpreter with jsonschema. In a seat where the default Python lacks that package, use `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH" bash scripts/dependency-graph-smoke.sh` or an equivalent local interpreter. No dependency installation is required on this host.

## Constraints

Keep the frozen block intact. Preserve historical cards, role boundaries, subscription routes and existing caps. Paths in committed material are repo-relative.

## Contract test

- **Test file:** `scripts/ready-siblings-contract-smoke.sh`
- **Assertions digest:** `sha256:a88347abeccbbf50b5d76c56789369a1f2a996821e733b0d3e83826a23c5196c`
- **Oracle proof:** On 32df27e queue insertion refuses the explicitly opted-in head with dependency and claims. The pre-existing serial rejection remains covered by its original frozen test. No full scheduler reference was built.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3.5M cache-inclusive tokens for one worker and verifier. Four first attempts total 12M, with 12M pooled for diagnosed retries. Recent harness pairs typically used around 2.5M. Track preparation and attendance separately.

## Dispatch envelope

Worker writes `state/envelopes/187-ready-sibling-overlap.json`. Verifier writes `state/verifiers/187-ready-sibling-overlap.json`.
