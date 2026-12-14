# Stage card 310: Explain adjacent opportunities in a proposed batch

## Metadata

- **Authored:** 2026-12-14
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/310-parallel-plan
- **Source:** Operator request, 14 December 2026.
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements the Python command. Opus 5.5 independently checks the tick rules and read-only boundary. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Pending combined Claude review by the parent before admission.
- **Path claims:** scripts/parallel-plan.py

## Surfacing concern

Before admission, an operator can see disjoint files but miss an explicit serial instruction, a graph edge or the difference between a possible overlap and a proven start.

## Objective

Explain every adjacent boundary in the supplied order without consulting or changing a queue.

## Inputs (read these in your own context)

- `scripts/add-stage.sh`, claims, dependency and dispatch parsing.
- `scripts/models.sh`, agent_family_for_identity.
- `scripts/tick.sh`, pipeline_try_dispatch_tail, pipeline_ready_siblings, pipeline_claims_require_serial, pipeline_pair_on, stacked_snapshot_worker and stacked_try_dispatch_tail.
- `scripts/dependency-graph.sh`, membership and landing evidence.

## Deliverables

1. New `scripts/parallel-plan.py`, invoked as `python3 scripts/parallel-plan.py [--pair-on MODE] CARD.md [CARD.md ...]`. Include the reason key, assumptions and unchecked gates in help.

## Constraints

Read only named Markdown cards, using the filename stem as stage id. Use standard Python, no shell execution, state, config, Git, writes, queue or dispatch. Ignore environment and manifest settings even when they disagree with the command. Only scheduling fields are needed.

| Input | Accepted grammar and meaning |
| --- | --- |
| Pairing option | Omit for `family` or supply `--pair-on family` or `--pair-on off` once. Reject missing, repeated or other values including target. |
| Cards | One or more readable Markdown files. Unique stems matching `^[0-9]{2,}[a-z]*-[a-z0-9-]+$`. |
| Fields | Scan whole lines beginning at column one throughout the file, including fences. Use `- **Name:** value` once per scheduling field. Reject malformed or repeated scheduling lines and legacy Gate. Ignore unrelated fields and prose. |
| Worker | Required. Case-sensitive substring Codex or GPT first, then Claude. Reject unknown families in either mode. |
| Path claims | Comma-separated relative paths. Trim whitespace and trailing slashes, deduplicate. Use letters and digits in ASCII plus dot, underscore, hyphen and slash. No empty, dot or double-dot components. |
| Depends on | Comma-separated distinct stage ids, trimmed and resolved across the batch in any order. Reject unknown ids, self edges and cycles. |
| Dispatch without dependencies | Claims alone for independent roots. Explicit serial with or without claims stores serial. A root marked pipeline with claims is accepted but stores no dispatch, just like claims alone. |
| Dispatch with dependencies | Require pipeline with claims, stacked with optional claims, or serial without claims. Each stores its declared dispatch. |

Reject all other combinations and input errors with exit 2, useful stderr and empty stdout. These are planning rules. Admission remains separate.

Success exits 0 with just one JSON object. Use exactly `runtime: "unchecked"`, `pair_on` (actual selected string, family or off), `order` (input ids) and `adjacent` (one [head id, tail id, reason] per consecutive boundary). These are alternatives. A tail cannot simultaneously head another pair.

Apply the following precedence.

1. For a stacked tail use `stack-head` if it does not name the head. If it does, use `stack-dispatch` when add-stage would store no head dispatch, otherwise `stacked`. Snapshot creation requires non-null stored dispatch, a passing worker, no reassessment and the adjacent pending dependant. Require the head to be the sole outstanding dependency at runtime. The head may declare serial, share claims and use the same family.
2. For pipeline, either explicit serial binds even with claims (`serial`). A dependency or being referenced makes a graph member. If either is a member require two pipeline siblings with identical non-empty dependency sets, else `graph`.
3. Equal or ancestor claims on slash boundaries give `overlap`. Then `protected` for scripts/lib or descendants on either side or scripts/tick.sh on the tail only. Then `family` for equal worker families only in family mode. Off skips only this comparison and leaves every other rule and runtime gate intact. Otherwise `pipeline`.

## Checks

- red: bash scripts/parallel-plan-contract-smoke.sh
- green: bash scripts/serial-claims-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh adm-ok

## Acceptance criteria

1. Both seats reproduce the exact adjacent reports and invalid-input refusals in the frozen smoke. The serial and stacked admission controls remain green.
2. Both seats confirm unchanged fixture bytes and paths. The verifier runs `nl -ba scripts/parallel-plan.py` and traces input handling, errors and both positive reasons against Inputs. Cite lines for dispatch precedence, graph membership, family and path checks. Reject writes, external actions or inferred runtime readiness.
3. The verifier runs `python3 scripts/parallel-plan.py --help`. Require both option values, the default, the stored dispatch requirement, the reason key and conditional language covering actual adjacency and availability, landed prerequisites and common tip for siblings, current snapshot and sole blocker for stacked, overlap and retry holds, pairing configuration, quota, budget including two p95 dispatches, operator gates and network. Fail on any promise of dispatch.

## Contract test

- **Test file:** `scripts/parallel-plan-contract-smoke.sh`
- **Assertions digest:** `sha256:2cf18dd1016914421d161a16deb31e307756f5b7f1bf94c697b3048d2b8ee205`
- **Oracle proof:** On `e15f83d6` with the revised smoke under isolated HOME, Check 1 exited 1 at roots. Python exited 2 because the entry point is absent. Unchanged Checks 2 and 3 previously exited 0 on `71d7ea3b`. Revised mode and snapshot cases await product replay.
- **Residual risk:** The missing command blocks later product cases. Source and help review cover side effects beyond the fixture and runtime caveats. Extra diagnostic `bash scripts/ready-siblings-contract-smoke.sh` exited 1 on base because the head lacks a dispatch base tip. Excluded from Checks. No runtime eligibility claim.
- **Preparation receipt:** Harness class. Author traced the single new path and rehearsed focused host Checks. Parent cold read, sandbox and final admission replay pending.

## Budget

- **Preparation allowance:** Account separately in the parent preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Require zero on the candidate. The verifier checks the frozen digest and full diff against the dispatch base. Only `scripts/parallel-plan.py` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use disposable fixtures and an isolated HOME for both seats. No live controller, network, provider calls or GUI required. This serial head may supply a snapshot to 311.
