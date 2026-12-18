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
- **Recovery attempt:** 2
- **Amendment authority:** park
- **Path claims:** scripts/effort-flags-smoke.sh, scripts/claude-chrome-smoke.sh, scripts/mcp-isolation-smoke.sh, scripts/state-writable-smoke.sh
- **Pairing rationale:** Operator selected Sol 6.2 for the scoped change and Opus 5.5 for independent verification, both high effort on subscription via CLI.
- **Open decisions:** none
- **Cold read:** Claude Opus, 13 December 2026, read-only (batch review `read2.review`, 292). The reviewer inspected source only. The author ran the controls below.

## Surfacing concern

Stub dispatches can still emit real lifecycle events. A stale caller Claude snapshot can also hold the Chrome fixture before it captures argv.

The canonical proposals log records approval of both IDs at 19:56:56 UTC on 13 December. The planning snapshot contains their proposed events only. The wider standalone quota work in P-20261211-cccc is separate. Only Chrome needs its own Claude snapshot here. The harness supplies fresh quota to the other three smokes.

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

In each script export AUTOMETTA_HOME and PHAT_CONTROLLER_HOME to the same directory under its existing tmp tree before spawning. Keep the EXIT cleanup. Chrome must exercise normal admission with a current fetched_at and usable windows. Preserve all existing stubs, assertions, flags, frozen blocks and the Chrome and state-writable NONE markers. No new quota bypass, provider calls or changes to dispatch, lifecycle or quota readers.

## Checks

- red: bash scripts/smoke-isolation-contract-smoke.sh
- green: bash scripts/smoke-isolation-contract-smoke.sh regression
- green: bash scripts/smokes-isolate-controller-home-contract-smoke.sh static

## Acceptance criteria

1. Both seats run the Checks. All four smokes complete their original assertions with fresh fixture readings. All spawns in a smoke, including the effort panel, see the same private home under that smoke's temporary tree. Caller homes stay empty.
2. The default Check also gives Chrome stale caller quota. Its workers must see a fresh private Claude snapshot and complete the original GUI, manifest and token cases. The harness supplies a private 20% hold reserve, so a missing controller mandate cannot silently disable this check.
3. The independent verifier runs `git diff <dispatch-base-sha> -- scripts` and inspects the four complete scripts. Record file and line evidence for each item below. Missing evidence or a violation fails acceptance.
   - Confirm each home and the Chrome quota directory are inside the existing temporary tree, removed by EXIT on success and failure. Confirm original argv assertions, stubs and panel calls remain intact.
   - Confirm Chrome itself exports AUTOMETTA_CLAUDE_LIVE_READ=0 before spawning, even without the harness. Record the fixture utilisation and timestamp source. All declared windows must have low usage below the fixture hold threshold and be current. Check the original subscription gate still runs without new overrides in any smoke. The existing effort-only reserve override may remain.
   - Compare the effort and MCP block digests on the dispatch base and candidate using `scripts/check-contract-test-gate.sh print` for each file. Confirm both NONE markers remain unchanged in the diff.

## Contract test

- **Test file:** `scripts/smoke-isolation-contract-smoke.sh`
- **Assertions digest:** `sha256:16fc2381c446b6f091fbcafa99f21a5b82eee42bed4962a28d3b44d199ee76d5`
- **Oracle proof:** On `9167207c` with the revised probe the default Check exited 1 at effort-flags with inherited or split controller home. Running the same smoke with `quota` independently rejected Chrome for both inherited homes and a missing private fresh Claude snapshot.
- **Residual risk:** The probe checks that argument two is an absolute fixture repo ending in `/repo`. It assumes no landing order with 296. The verifier checks the copied worker, verifier and panel interfaces against their call sites on the actual base. A changed interface invalidates the probe and must be reported before judging isolation. Criterion 3 covers details the outer environment can mask.
- **Preparation receipt:** Harness class. Claims close at the four fixture setups. Spawn and quota consumers need no edits. Both labelled regressions passed again on `9167207c` with disposable homes, fresh quota and live reads off. Claims reviewed and focused regressions rehearsed. Shared baseline at `f9bd1de3` (160/181 green) and named exclusions in `docs/reviews/2026-12-13-batch-290-299-baseline.md`. The admission receipt records the final revision, host and sandbox replay and separate preparation usage.

## Cold read disposition

The first oracle (`sha256:e31c6fded32ec667d4779ef7d1c40655567da535d2962820a16551780e1630df`) lacked a passing isolation control. Its regression mode checks the original assertions only. The revised probe requires one home per smoke and a panel witness. An allowlist excludes host admission flags, mandate, stale limit and clock. The Chrome worker probe rejects bypass flags and mandate substitution.

On `9167207c` with the revised probe, a disposable copy of all four smokes exported one controller directory per temporary tree. Chrome alone added a private snapshot with 1% usage, current fetched_at and future resets for both windows, with live reads off. The unmodified default Check on that copy exited 0 despite caller settings AUTOMETTA_RESERVE_GATED=1, AUTOMETTA_IGNORE_RESERVE=1, AUTOMETTA_IGNORE_PACE=1, a foreign mandate, a zero stale limit and a clock set to epoch second 1. Adding AUTOMETTA_IGNORE_RESERVE=1 inside the Chrome copy made the quota case exit 1 with `Chrome admission override`. No control edits ship.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is scripts/effort-flags-smoke.sh, scripts/claude-chrome-smoke.sh, scripts/mcp-isolation-smoke.sh, scripts/state-writable-smoke.sh. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.

## Recovery log

- Attempt 1 started at 2026-12-13T20:57:59Z on `7e2ac418cb67018b179e7aea541a5b4c79ffc66f`. The worker passed the three Checks and returned partial. The contract gate refused the annotation on card 101's digest before independent verification. One fixer round disputed the refusal and the referee upheld the dispute. The frozen block was unchanged. Evidence is in `state/uat/292-smoke-isolation/attempt-1/`. The candidate is preserved at `wip/292-smoke-isolation-attempt-1` (`51b9e9cc17ba846c5cddd826a46549a9ee305687`). Commit `4cae131a406a783b4da70dfaa0d6864ffd4da81d` moved the annotation without changing the digest. Attempt 2 retains the existing charges and limits.
- Attempt 2 starts from the corrected dispatch base. Restore only the four deliverables from `51b9e9cc17ba846c5cddd826a46549a9ee305687` unchanged. Confirm the four paths match the preserved candidate byte for byte and no other path differs from the new base. If a deliverable has changed on the base since attempt 1, stop and report the overlap. Leave card 101 and the gate alone. Run every Check and the required contract gate on the restored candidate. Fresh independent verification must cover all three criteria, including the full script review.
