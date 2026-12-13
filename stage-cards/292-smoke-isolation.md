# Stage card 292: Isolate controller homes and the Chrome smoke quota

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/292-smoke-isolation
- **Proposal:** P-20261211-90d1, P-20261211-126b
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** scripts/effort-flags-smoke.sh, scripts/claude-chrome-smoke.sh, scripts/mcp-isolation-smoke.sh, scripts/state-writable-smoke.sh
- **Pairing rationale:** Operator selected Sol 6.2 for the scoped change and Opus 5.5 for independent verification, both high effort on subscription via CLI.
- **Open decisions:** none
- **Cold read:** Pending independent Claude review by the batch owner before admission.

## Surfacing concern

Stub dispatches can still emit real lifecycle events. A stale caller Claude snapshot can also hold the Chrome fixture before it captures argv.

## Objective

Keep all four smokes' lifecycle writes private and make Chrome admission independent of caller quota.

## Inputs (read these in your own context)

- `memory/proposals.jsonl`, P-20261211-90d1 and P-20261211-126b.
- `scripts/resolve-root.sh` and `scripts/lib/lifecycle_events.py`, controller home selection.
- `scripts/quota-window.py` and `scripts/spawn-worker.sh`, snapshot format and admission.
- `scripts/smokes-isolate-controller-home-contract-smoke.sh`, existing home check.

## Deliverables

1. `scripts/effort-flags-smoke.sh` isolate worker, verifier and panel in one private controller home.
2. `scripts/claude-chrome-smoke.sh` isolate both roles and supply a fresh low-use Claude snapshot in a private AI_QUOTA_DIR with live reads disabled.
3. `scripts/mcp-isolation-smoke.sh` isolate both roles for default and named configurations.
4. `scripts/state-writable-smoke.sh` isolate both roles across the existing family cases.

## Constraints

In each script export AUTOMETTA_HOME and PHAT_CONTROLLER_HOME to the same directory under its existing tmp tree before spawning. Keep the EXIT cleanup. Chrome must exercise normal admission with a current fetched_at and usable windows. Preserve all existing stubs, assertions, flags and frozen blocks. No new quota bypass, provider calls or changes to dispatch, lifecycle or quota readers.

## Checks

- red: bash scripts/smoke-isolation-contract-smoke.sh
- green: bash scripts/smoke-isolation-contract-smoke.sh regression
- green: bash scripts/smokes-isolate-controller-home-contract-smoke.sh static

## Acceptance criteria

1. Both seats run the Checks. All four smokes complete their original assertions with fresh fixture readings. Each worker and verifier sees matching private homes under the smoke's temporary tree. Caller homes stay empty.
2. The default Check also gives Chrome stale caller quota. Its workers must see a fresh private Claude snapshot and complete the original GUI, manifest and token cases. The verifier checks the full diff for unchanged assertions including the panel, cleanup and normal quota admission. Record the two existing block digests before and after with `scripts/check-contract-test-gate.sh print` on the effort and MCP scripts.

## Contract test

- **Test file:** `scripts/smoke-isolation-contract-smoke.sh`
- **Assertions digest:** `sha256:e31c6fded32ec667d4779ef7d1c40655567da535d2962820a16551780e1630df`
- **Oracle proof:** On `48620fce` the default Check exited 1 at effort-flags with inherited or split controller home. Running the same smoke with `quota` independently rejected Chrome for both inherited homes and a missing private fresh Claude snapshot.
- **Residual risk:** An empty caller home alone could hide a skipped dispatch. The probe observes copied spawn entry points before cleanup and requires both roles and each original success line.
- **Preparation receipt:** Harness class. Claims close at the four fixture setups. Spawn and quota consumers need no edits. Both labelled regressions passed on `48620fce` with disposable homes, fresh quota and live reads off. The historical effort failure in `docs/reviews/2026-12-11-wave-2-baseline.md` is covered here with valid future resets. Batch owner to attach the independent review, usage and final admission replay.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is scripts/effort-flags-smoke.sh, scripts/claude-chrome-smoke.sh, scripts/mcp-isolation-smoke.sh, scripts/state-writable-smoke.sh. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.
