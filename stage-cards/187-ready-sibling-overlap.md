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
- **Recovery attempt:** 3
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
- **Assertions digest:** `sha256:33e3548a9b0286dae1088307d007fe03be3397d26ac2eab26fe2433962aa7410`
- **Oracle proof:** On 32df27e queue insertion refuses the explicitly opted-in head with dependency and claims. The pre-existing serial rejection remains covered by its original frozen test. No full scheduler reference was built.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3.5M cache-inclusive tokens for one worker and verifier. Four first attempts total 12M, with 12M pooled for diagnosed retries. Recent harness pairs typically used around 2.5M. Track preparation and attendance separately.

## Recovery log

Attempt 1 started at 17:52:55 UTC on 26 November 2026 from `bf04c202`. Worker PASS, independent verifier FAIL at 18:08:46 on C1, C2 and C3. All four required smokes passed in both seats; refusals, the dependency graph, headroom, quota gating, disjoint landing and conflict escalation passed. The tick preserved `wip/187-ready-sibling-overlap-attempt-1` at `e9ea9a4815190b433fa5df47c6a81b1d84267396`. The card, frozen smoke, logs, envelope and verdict are checksummed in `state/uat/187-ready-sibling-overlap/attempt-1/`. The pair used 4,463,408 cache-inclusive tokens. The verdict's two `HARNESS:` lines are recorded as `P-20261126-b8e4` and `P-20261126-c4d1`. Attempt 2 is a repair under the standing recovery policy, with acceptance, the frozen digest and the pairing unchanged.

## Re-brief for attempt 2

Apply the preserved change as a patch onto the dispatch base: `git diff e9ea9a48^ e9ea9a48 | git apply`. It applied cleanly at `cd088d4`. Do not check out whole files from the preserved commit. Keep this card and the frozen smoke from the dispatch base. Everything else the verdict checked passed; confine changes and new regressions to these three defects, and reproduce each one red before the fix and green after it, citing both outputs in the envelope.

1. **A second Dispatch line is ignored.** A card with `- **Dispatch:** pipeline` followed by `- **Dispatch:** serial` was admitted as pipeline and its tail started (`scripts/add-stage.sh:199-216,273-274`, `scripts/tick.sh:1304-1315,1505-1514`). Refuse a card carrying more than one Dispatch line at admission, leaving the queue bytes unchanged, and add the case to an ordinary regression.
2. **A tail paired on a moved base lands ahead of its head.** With `dev` moved after the head's dispatch, the tail started at a different `dispatch_base_tip`, the head recorded `integration.state=awaiting`, and the tail's PASS merged into `dev` before the head (`scripts/tick.sh:1527-1537,1648-1671`). Pair a tail only when its base tip equals the head's recorded `dispatch_base_tip`; otherwise leave it pending for ordinary serial dispatch. A tail never lands while its head's integration is awaiting or unresolved; it waits behind the head. The landing-order defect in `scripts/tick.sh:1688-1703` predates this card (`P-20261126-b8e4`); fix only what this pair path needs.
3. **Run-design guidance contradicts itself.** `skills/autometta-run-design/SKILL.md:64-69` still tells operators to use a legacy Gate for any card reading another stage's output, which admission now refuses for dependency cards; point it at `Depends on`. Lines 31-37 and 80-85 say alternating workers put the overlapping roles on different provider windows, contradicting the Ready siblings section at 103-112 and the same-provider quota case; make all three agree that the tail worker can share the head verifier's provider and is held by the ordinary quota gate.

Both seats run the four required smokes again. The independent verifier repeats the duplicate-Dispatch and moved-base scenarios with fresh disposable fixtures through real admission and the real pair path, spot-checks the earlier passing cases, and reads the run-design skill and template through as an author would.

Attempt 2 started at 18:16:02 UTC on 26 November 2026 from `a435caf`. Worker PASS, independent verifier FAIL at 18:33:03 on C2 and C3; C1 passed. All three attempt-1 defects are fixed: duplicate Dispatch lines are refused, a tail on a moved base stays pending, and the run-design guidance agrees. The tick preserved `wip/187-ready-sibling-overlap-attempt-2` at `e22128748aff6d2a7f22657f9c50eca219015b95`, which contains attempt 1's work plus the repairs. Archive checksummed in `state/uat/187-ready-sibling-overlap/attempt-2/`. The pair used 8,255,286 cache-inclusive tokens. The verdict's `HARNESS:` line is `P-20261126-57c0`. Attempt 3 is the final attempt; it exceeds the pooled retry allowance, and the operator approved it with about 5M cache-inclusive tokens on 26 November 2026.

## Re-brief for attempt 3

Apply the preserved change as a patch onto the dispatch base: `git diff e2212874^ e2212874 | git apply`. It applied cleanly at `a435caf`. Do not check out whole files. Keep this card and the frozen smoke from the dispatch base. Reproduce each defect red before the fix and green after it, and cite both outputs in the envelope; an envelope without them is incomplete. Confine changes and new regressions to these four defects.

1. **Base moves during admission.** The verifier advanced `dev` during network preflight, after the tip comparison; the tail worktree was cut on the new tip and the pair ran with unequal tips (`scripts/tick.sh:1594-1601,1653-1683,2297-2301`). After cutting the tail worktree, compare its actual HEAD with the head's recorded `dispatch_base_tip`; on a mismatch remove the worktree, spawn nothing, and leave the tail pending.
2. **merge-awaiting lands a tail past its head.** With the head awaiting on a conflict and the tail awaiting on a disjoint diff, `scripts/phat-controller.sh merge-awaiting` merged the tail, because the pair link was deleted at cleanup (`scripts/tick.sh:1900-1910,3376-3383`, `scripts/phat-controller.sh:1114-1134,1142-1173`). Keep the head-before-tail relation until the head has landed, and have every landing path, merge-awaiting included, leave a dependent tail awaiting while its head is unlanded.
3. **The tip check applies to legacy pairs.** Historical claims-only rows with no `dispatch` field were refused after `dev` moved, where the unchanged HEAD started them (`scripts/tick.sh:1529-1547,1594-1601`). Apply the tip check only to opted-in dependency sibling pairs; legacy claims-only pairing keeps its previous behaviour exactly.
4. **Schema lags the new phase.** The state written by the awaiting-head transition fails validation because `head-awaiting` is absent from `pipeline_pair.phase` (`scripts/tick.sh:1729-1738`, `schemas/state.yaml.json:43-46`). Add it, and validate a state file from each new transition in an ordinary regression.

Both seats run the four required smokes again. The independent verifier repeats these four scenarios with fresh disposable fixtures through real admission, the real pair path and merge-awaiting, spot-checks the earlier passing cases, and validates the full state after each pair transition.

## Dispatch envelope

Worker writes `state/envelopes/187-ready-sibling-overlap.json`. Verifier writes `state/verifiers/187-ready-sibling-overlap.json`.

## Final disposition

Attempt 3 started at 19:18:26 UTC on 26 November 2026. The worker reported PASS. Independent verification failed C2 at 19:35:17; C1 and C3 passed. Attempt 2's four defects are fixed: the post-cut tip check, merge-awaiting holding a tail behind a conflicted head, legacy claims-only pairs and the schema enum. Three cases remain. A tail fast-forwards to `dev` when its head ends `verifier_failed` with no integration record. Bulk merge-awaiting lands sibling edits to distinct hunks of one file, bypassing the file-overlap escalation. A missing head `dispatch_base_tip` skips both tip guards. The tick preserved `wip/187-ready-sibling-overlap-attempt-3` at `a87e0a39073eb6d564153e98c1e6bd6da42822dd`. All three attempt archives are under `state/uat/187-ready-sibling-overlap/`. The three pairs used 4,463,408, 8,255,286 and 5,450,546 cache-inclusive tokens. The verdict's `HARNESS:` line is `P-20261126-94ff`. The stage is parked at its three-attempt cap. Recommended next step: a redesign card whose rule is that a tail lands only after its head has landed, and otherwise drops to serial, with an oracle built on real worktrees.

Superseded on 26 November 2026 by `194-ready-siblings-land-in-order`, which the operator approved as one card: pairs only, a failed head releases its tail, and head-first landing for every pipeline pair. It states the admission, formation and landing rules as tables, and its frozen oracle asserts every row with real worktrees. This card's frozen `scripts/ready-siblings-contract-smoke.sh` is left untouched and stays red by design.

## Amendment, 23 December 2026

Card 436 (P-20261222-782d, approved on 23 December 2026 under the operator's words, "yes to the ten frozen blocks and 391 and approced all you list"). In `scripts/ready-siblings-contract-smoke.sh`, the following assertions now print a distinct FAIL line and exit 1 when false. Bash 3.2 ignores the failure of bare tests under `set -e` in these positions.

- `[[ "$paired" == yes && -e "$repo/spawned" ]]`
- `[[ "$paired" == no && ! -e "$repo/spawned" ]]`

The fixture now records the head's dispatch base tip, as card 195 requires. With this fixture correction the ready pair starts, the three refusals still hold, and the smoke is no longer red by design as stated in the earlier disposition.

The conditions and expected values are unchanged.

Digest before `sha256:a88347abeccbbf50b5d76c56789369a1f2a996821e733b0d3e83826a23c5196c`. Digest after `sha256:33e3548a9b0286dae1088307d007fe03be3397d26ac2eab26fe2433962aa7410`.
