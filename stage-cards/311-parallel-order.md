# Stage card 311: Suggest a deterministic safe batch order

## Metadata

- **Authored:** 2026-12-14
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/311-parallel-order
- **Source:** Operator request, 14 December 2026.
- **Capabilities:** orchestration
- **Dispatch:** stacked
- **Depends on:** 310-parallel-plan
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements the Python command. Opus 5.5 independently checks ordering safety and cumulative evidence. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Pending combined Claude review by the parent before admission.
- **Path claims:** scripts/parallel-plan.py

## Surfacing concern

A same-family neighbour can hide a later pipeline partner. Moving a card forward can also cross a prerequisite, an explicit serial instruction or a competing edit.

## Objective

Offer one reproducible queue order with non-overlapping suggested pairs. Preserve the original inspection mode.

## Inputs (read these in your own context)

- `stage-cards/310-parallel-plan.md` and `scripts/parallel-plan-contract-smoke.sh`, upstream command and cumulative regression.
- `scripts/tick.sh`, pipeline_claims_overlap, pipeline_ready_siblings, pipeline_pair_on, stacked_snapshot_worker and stacked_try_dispatch_tail.
- `scripts/add-stage.sh`, dispatch and claims.

## Deliverables

1. Extend `scripts/parallel-plan.py` from 310 with `python3 scripts/parallel-plan.py --suggest [--pair-on MODE] CARD.md [CARD.md ...]`. Explain the algorithm and conditional advice in help.

## Constraints

Reuse the 310 reader, validation, unchecked runtime and pairing option, path comparisons and adjacent classification. Read named cards only. No writes, state or config reads, Git, network, queue changes or dispatch. Keep plain inspection unchanged. Apply the complete parser grammar table in 310 to suggestion mode.

| Suggestion arguments before cards | Selection |
| --- | --- |
| `--suggest` or `--suggest --pair-on family` | Compare worker families for pipeline pairs. |
| `--suggest --pair-on off` | Skip only that comparison, including when searching beyond the next card. Preserve every precedence edge and other gate. |
| Missing, repeated or unsupported pairing value | Exit 2 with useful stderr and empty stdout. |

Ignore environment and manifest overrides in both modes. A stacked tail must name a head whose dispatch would be stored. Claims-only and pipeline-labelled roots cannot supply a snapshot. A serial head can.

Build precedence edges before selecting any pair. Each dependency precedes its dependant. Preserve the input order of each pair of equal or ancestor-related claims across all claimed paths. Preserve each explicit serial card's position relative to every other card. Apply the same barrier to missing claims as a planning precaution. A barrier prevents crossing. It does not prohibit an adjacent stacked start under 310. A serial card cannot pipeline. If the combined edges cycle, fail with exit 2, useful stderr and empty stdout. Never drop a card or relax an edge.

Take the earliest remaining card in input order with all predecessors emitted. Emit it as head. Among remaining cards whose predecessors are now all emitted, choose the earliest in input order which 310 classifies with this head as pipeline or stacked. Emit that tail immediately and consume both positions. With no such candidate, leave the head single. Repeat to exhaustion. Treat earlier positions as assumed landed for planning only. This is a greedy suggestion with no claim of optimality.

On success exit 0 with just one JSON object containing exactly `runtime: "unchecked"`, `pair_on` (actual selected string, family or off), `order` (all ids exactly once) and `pairs` (selected [head id, tail id, mode] triples in order). No chain, overlapping selection or runtime assurance.

## Checks

- red: bash scripts/parallel-order-contract-smoke.sh
- red/green after 310-parallel-plan: bash scripts/parallel-plan-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh adm-no-dep

## Acceptance criteria

1. Both seats reproduce the frozen orders, pair choices and refusals with stable stdout across hash seeds and unchanged fixture files. Include the real 310 and 311 metadata, shared path and serial head. Require cumulative 310 and stacked admission Checks to pass.
2. The verifier runs `nl -ba scripts/parallel-plan.py` against the landed 310 diff. Cite lines for shared validation and classification, every precedence rule, selection after head emission, stable input ties, no tail reuse and failure before output. Trace the serial and conflict contradictions. Reject silent fallback or external effects.
3. The verifier runs `python3 scripts/parallel-plan.py --help`. Require both pairing selections and default, the greedy tie rule, serial and conflict constraints, conditional stacked exception and unchecked runtime caveats from 310. Fail on missing evidence or any claim that an order authorises dispatch.

## Contract test

- **Test file:** `scripts/parallel-order-contract-smoke.sh`
- **Assertions digest:** `sha256:4d159b013140ddf80d876809f590d2d0f86ab94255e2c1d5dd199058a7c8215a`
- **Oracle proof:** On `e15f83d6` with the revised smokes under isolated HOME, Check 1 exited 1 at tie and Check 2 exited 1 at roots. Python exited 2 for the absent entry point in each. Unchanged Check 3 previously exited 0 on `3664dffc`. Revised mode and snapshot cases await product replay.
- **Residual risk:** No landed 310 yet. Before implementing on its snapshot or landed tree, require Check 2 green and Check 1 red specifically for missing suggestion behaviour. The verifier repeats all Checks after replay onto landed 310. The initial red cannot establish those paths or prove the later fixture cases.
- **Preparation receipt:** Harness class. Author traced shared ownership and rehearsed focused host Checks. Parent cold read, sandbox, dependency evidence and final admission replay pending.

## Budget

- **Preparation allowance:** Account separately in the parent preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Require zero on the candidate. The verifier checks the frozen digest and full diff against the dispatch base. Only `scripts/parallel-plan.py` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use disposable fixtures and an isolated HOME for both seats. No live controller, network, provider calls or GUI required. If started on a snapshot, replay onto landed 310 before verification. On a refused start wait for normal dependency admission.
