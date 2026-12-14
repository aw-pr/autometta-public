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
- **Cold read:** Independent Claude Opus 5.5, 14 December 2026, read4.review, read-only, no execution. Defined the supported grammar, diagnostic priority and runtime limits. Tightened refusals and field boundaries.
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

Read only named Markdown cards, using the filename stem as stage id. Use standard Python, no shell execution, state, config, Git, writes, queue or dispatch. Ignore environment and manifest settings even when they disagree with the command. Support a strict subset of admission. Every prerequisite must appear in this proposed batch, even if it has already landed elsewhere. Never infer external state. Deliberately refuse legacy gates, unknown dispatch values and duplicate fields even where admission tolerates them.

Accept exactly the argument order in Deliverables, with separate tokens, no abbreviation, equals form, repeated or trailing options. Only standalone `--help` exits 0 with help on stdout and empty stderr. For errors exit 2 with empty stdout and a non-empty explanation prefixed by `parallel-plan: arguments: ` for command syntax or `parallel-plan: card: ` for file, metadata and dependency errors. Validate syntax first. No traceback.

| Input | Accepted grammar and meaning |
| --- | --- |
| Pairing option | Omit for `family` or supply `--pair-on family` or `--pair-on off` once. Reject missing, repeated or other values including target. |
| Cards | One or more readable UTF-8 files ending in `.md`, relative to the caller or absolute. Accept LF and CRLF. Unique stems matching `^[0-9]{2,}[a-z]*-[a-z0-9-]+$`. |
| Fields | Throughout the file including fences, recognise column-one `- **` followed by exactly Worker, Path claims, Depends on, Dispatch or Gate ending at a colon, asterisk or end of line. Require `- **Name:** value` with non-blank value once per present field. Refuse Gate and malformed matches. Ignore indentation-prefixed lines, Worker effort, Worker wall-clock and other unrelated names. |
| Worker | Required. Case-sensitive substring Codex or GPT first, then Claude. Reject unknown families in either mode. |
| Path claims | Comma-separated relative paths. Trim whitespace and trailing slashes, deduplicate. Use letters and digits in ASCII plus dot, underscore, hyphen and slash. No empty, dot or double-dot components. |
| Depends on | Comma-separated distinct stage ids, trimmed and resolved across the batch in any order. Reject unknown ids, self edges and cycles. |
| Dispatch without dependencies | Claims alone for independent roots. Explicit serial with or without claims stores serial. A root marked pipeline with claims is accepted but stores no dispatch, just like claims alone. |
| Dispatch with dependencies | Require pipeline with claims, stacked with optional claims, or serial without claims. Each stores its declared dispatch. |

Missing Depends on means root. Missing Path claims means no claims. Missing Dispatch is valid only for claimed roots. Worker is mandatory even with off. Reject any other combination. Verifier, effort and budget fields are unnecessary.

Success exits 0 with just one JSON object. Use exactly `runtime: "unchecked"`, `pair_on` (actual selected string, family or off), `order` (input ids) and `adjacent` (one [head id, tail id, reason] per consecutive boundary). These are alternatives. A tail cannot simultaneously head another pair.

Report one reason per boundary in this planner priority. The tick checks graph membership before serial. Here serial takes priority to explain the binding instruction. This difference affects the label only.

1. For a stacked tail use `stack-head` if it does not name the head. If it does, use `stack-dispatch` when add-stage would store no head dispatch, otherwise `stacked`. Snapshot creation requires non-null stored dispatch, a passing worker, no reassessment and the adjacent pending dependant. Require the head to be the sole outstanding dependency at runtime. The head may declare serial, share claims and use the same family.
2. For pipeline, either explicit serial binds even with claims (`serial`). A dependency or being referenced makes a graph member. If either is a member require two pipeline siblings with identical non-empty dependency sets, else `graph`.
3. Equal or ancestor claims on slash boundaries give `overlap`. Then `protected` for scripts/lib or descendants on either side or scripts/tick.sh on the tail only. Then `family` for equal worker families only in family mode. Off skips only this comparison and leaves every other rule and runtime gate intact. Otherwise `pipeline`.

## Checks

- red: bash scripts/parallel-plan-contract-smoke.sh
- green: bash scripts/serial-claims-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh adm-ok

## Acceptance criteria

1. Both seats reproduce the exact adjacent reports and invalid-input refusals in the frozen smoke. The serial and stacked admission controls remain green.
2. Both seats confirm unchanged fixture bytes and paths. The verifier runs `nl -ba scripts/parallel-plan.py` and traces input handling, errors and both positive reasons against Inputs. Cite lines for dispatch precedence, graph membership, family and path checks. Trace UTF-8 and CRLF handling, relative and absolute card paths outside the checkout, unreadable input, indented lines and absent fields by file and line. Confirm strict subset differences against add-stage. Reject writes, external actions or inferred runtime readiness.
3. The verifier runs `python3 scripts/parallel-plan.py --help`. Require both option values, the default, the stored dispatch requirement, strict batch limits, reason key and planner priority including the graph difference and conditional language covering actual adjacency and availability, landed prerequisites and common tip for siblings, current snapshot and sole blocker for stacked, overlap holds, two pairing failures on either member, prior stacked attempt or run disablement, quota, budget including two p95 dispatches, operator gates and network. Require a warning that runtime target comparison is unsupported and may differ. Fail on any promise of dispatch.

## Contract test

- **Test file:** `scripts/parallel-plan-contract-smoke.sh`
- **Assertions digest:** `sha256:836324a11c7d2c65d4cd5785bb89b896a040e98dccdaee3f865101cc58969160`
- **Oracle proof:** On `516d92b6` with the revised smoke under isolated HOME, Check 1 exited 1 at roots. Python exited 2 because the entry point is absent. Checks 2 and 3 exited 0 under the same isolation. Later assertions await the planner.
- **Residual risk:** The missing command blocks later product cases. Source and help review cover side effects beyond the fixture and runtime caveats. Extra diagnostic `bash scripts/ready-siblings-contract-smoke.sh` exited 1 on base because the head lacks a dispatch base tip. The ready fixture marks the head in progress without setting dispatch_base_tip. Excluded from Checks. No runtime eligibility claim.
- **Preparation receipt:** Harness class. Claims checked and focused regressions rehearsed. Shared baseline at `71d7ea3b` (181/200 green) with named exclusions in `docs/reviews/2026-12-14-batch-309-318-baseline.md`. Admission records the exact replay commit, both seats and separate preparation usage.

## Budget

- **Preparation allowance:** Account separately in the parent preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Require zero on the candidate. The verifier checks the frozen digest and full diff against the dispatch base. Only `scripts/parallel-plan.py` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. Limit acceptance to the frozen Checks and named verifier evidence. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use disposable fixtures and an isolated HOME for both seats. No live controller, network, provider calls or GUI required. For a stacked opportunity 311 must already be pending immediately after 310 when its worker finishes. Leave worktree HEAD at the dispatch base tip for the tick to take the snapshot.
