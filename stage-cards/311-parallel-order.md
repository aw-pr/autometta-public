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
- **Cold read:** Independent Claude Opus 5.5, 14 December 2026, read4.review, read-only, no execution. Froze shared metadata and tested barriers and option order. Assigned snapshot checks, replay and overlap recovery.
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

Reuse the 310 reader, validation, unchecked runtime and pairing option, path comparisons and adjacent classification. Read named cards only. No writes, state or config reads, Git, network, queue changes or dispatch. Keep plain inspection unchanged. Inherit 310’s strict subset and diagnostic prefixes. Require `--suggest` exactly once as the first argument for suggestion mode. Only the optional two-token pairing option may follow it before the cards.

| Suggestion arguments before cards | Selection |
| --- | --- |
| `--suggest` or `--suggest --pair-on family` | Compare worker families for pipeline pairs. |
| `--suggest --pair-on off` | Skip only that comparison, including when searching beyond the next card. Preserve every precedence edge and other gate. |
| Missing, repeated or unsupported pairing value | Exit 2 with useful stderr and empty stdout. |

Ignore environment and manifest overrides in both modes. A stacked tail must name a head whose dispatch would be stored. Claims-only and pipeline-labelled roots cannot supply a snapshot. A serial head can.

Build precedence edges before selecting any pair. Each dependency precedes its dependant. Preserve the input order of each pair of equal or ancestor-related claims across all claimed paths. Preserve each explicit serial card's position relative to every other card. Apply the same barrier to missing claims as a planning precaution. A barrier prevents crossing. It does not prohibit an adjacent stacked start under 310. A serial card cannot pipeline. If the added ordering edges cause a cycle, exit 2 with empty stdout and an explanation starting `parallel-plan: order: `. This intentionally rejects even a valid inspection batch when a claimless dependant precedes its head. Invalid dependency graphs remain card errors. Never drop a card or relax an edge.

Take the earliest remaining card in input order with all predecessors emitted. Emit it as head. Among remaining cards whose predecessors are now all emitted, choose the earliest in input order which 310 classifies with this head as pipeline or stacked. Emit that tail immediately and consume both positions. With no such candidate, leave the head single. Repeat to exhaustion. Treat earlier positions as assumed landed for planning only. This is a greedy suggestion with no claim of optimality.

On success exit 0 with just one JSON object containing exactly `runtime: "unchecked"`, `pair_on` (actual selected string, family or off), `order` (all ids exactly once) and `pairs` (selected [head id, tail id, mode] triples in order). No chain, overlapping selection or runtime assurance.

## Checks

- red: bash scripts/parallel-order-contract-smoke.sh
- red/green after 310-parallel-plan: bash scripts/parallel-plan-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh adm-no-dep

## Acceptance criteria

1. Both seats reproduce the frozen orders, pair choices and refusals with stable stdout across hash seeds and unchanged fixture files. The smoke embeds the serial head and shared path inside the digest. The verifier also runs `python3 scripts/parallel-plan.py --suggest stage-cards/310-parallel-plan.md stage-cards/311-parallel-order.md` on the admitted cards and records the single stacked pair with runtime unchecked. The parent confirms both cards are tracked on the dispatch base before admission. Require cumulative 310 and stacked admission Checks to pass.
2. Only after 310 lands and any tick replay succeeds, the verifier records the landed revision and runs `nl -ba scripts/parallel-plan.py` against the diff from that base. Cite lines for shared validation and classification, every precedence rule, selection after head emission, stable input ties, no tail reuse and failure before output. Trace the serial, missing-claim and conflict contradictions and exclusion of a tail with another unmet prerequisite. Confirm iteration order is independent of hash order beyond the two tested seeds. Reject silent fallback or external effects.
3. The verifier runs `python3 scripts/parallel-plan.py --help`. Require exit 0, stdout naming `--suggest`, empty stderr, both pairing selections and default, the greedy tie rule, serial and conflict constraints, claimless barrier, conditional stacked exception, shared-path replay risk and unchecked runtime caveats from 310. Fail on missing evidence or any claim that an order authorises dispatch.

## Contract test

- **Test file:** `scripts/parallel-order-contract-smoke.sh`
- **Assertions digest:** `sha256:52fbb6cca8dcd5408b75b3a09fd742728ed1ce2a729b6cdea86ff684f760216c`
- **Oracle proof:** On `516d92b6` with the revised smokes under isolated HOME, Check 1 exited 1 at tie and Check 2 exited 1 at roots. Python exited 2 for the absent entry point in each. Check 3 exited 0 under the same isolation. Later assertions await the planner.
- **Residual risk:** Shared-path replay can stall even for edits to different hunks. A suggested stacked pair proves neither snapshot availability nor safe replay. The current red cannot isolate suggestion behaviour until 310 exists.
- **Preparation receipt:** Harness class. Claims checked and focused regressions rehearsed. Shared baseline at `71d7ea3b` (181/200 green) with named exclusions in `docs/reviews/2026-12-14-batch-309-318-baseline.md`. Admission records the exact replay commit, both seats and separate preparation usage.

## Budget

- **Preparation allowance:** Account separately in the parent preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Require zero on the candidate. The verifier checks the frozen digest and full diff against the dispatch base. Only `scripts/parallel-plan.py` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. Limit acceptance to the frozen Checks and named verifier evidence. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use disposable fixtures and an isolated HOME for both seats. No live controller, network, provider calls or GUI required. The dependency colour describes admission against landed state. On the first implementation attempt, whether on a snapshot or landed 310, the worker must first see Check 2 pass and Check 1 fail specifically because 310 lacks suggestion mode. If either baseline differs, stop before edits and report the revision and outputs for diagnosis. Never repair 310 in this seat.

For a stacked start, 311 must be pending immediately after 310 before the 310 worker exits with HEAD still at its dispatch tip. A refused start leaves ordinary dependency admission. Only the tick replays the returned work after 310 lands. The verifier then repeats all Checks. Neither seat rebases or resolves conflicts.

Both stages edit the same file. If it changed between snapshot and base and 311 touched it, expect `stacked-rebase-overlap`. The tick stalls and disables further stacked starts for that run. The orchestrator checks preserved work and attempt history before any authorised ordinary requeue from landed 310 under existing caps. Count the launched worker against ten, with no extra attempt for the stall. Hold for escalation if preservation or authority is unclear.
