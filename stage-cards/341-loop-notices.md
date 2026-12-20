# Stage card 341: Tell the attending chat when a fix loop opens and closes

## Metadata

- **Authored:** 2026-12-20
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/341-loop-notices
- **Source:** Batch 341 to 347, 20 December 2026.
- **Proposal:** P-20261201-3945
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 follows the state writer through routine wake reservation. Opus 5.5 independently checks episode identity, suppression and the action boundary.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, 20 December 2026, read-only. Clarified requeue, episode replacement, digest coalescing and the two documentation locations.
- **Path claims:** scripts/tick.sh, scripts/lib/lifecycle_events.py, scripts/lib/wakeups.py, docs/tick-loop.md, scripts/loop-notices-contract-smoke.sh

## Surfacing concern

Stage 203 entered repair on an implementation FAIL. The tick correctly withheld escalation, but the attending chat only learnt of the loop from the operator.

## Objective

Give the chat one routine notice when each bounded fix loop opens and one when it closes, with the recorded reason. Count durable lifecycle records emitted through the tick state writer. A requeue that deletes a loop is outside this scope. Do not infer a close from disappearance. An open loop replaced by a different open episode gets just the new opening. Existing coalescing and delivery limits still determine how many native wakes reach a chat.

## Inputs (read these in your own context)

- `scripts/tick.sh` (`state_apply_json`, `fix_loop_open`, `fix_loop_close`) and the stage's `fix_loop` in `schemas/state.yaml.json`.
- `scripts/lib/lifecycle_events.py` (`stage_changes`, `emit`, `actionable`) and `scripts/lib/wakeups.py` (`KINDS`, `eligible_events`, `reserve_next`, `render_digest`).
- `docs/tick-loop.md` (routine notices) and `scripts/loop-notices-contract-smoke.sh` (frozen).

## Deliverables

1. In `scripts/tick.sh`, let the post-write lifecycle comparison see loop boundaries even when the masked status stays `in_progress`. Keep raw blocked timestamp handling and the open-loop status mask intact. Avoid launching the producer on spend or round changes alone.
2. In `scripts/lib/lifecycle_events.py`, publish `fix_loop_opened` on entry to open and `fix_loop_closed` on open to closed for the same loop. Compare before and after per stage. Use the existing durable emitter with repo, stage, kind and an episode keyed by run and `opened_at`. Include stage, run_id, a readable summary and the subscriber's state.yaml evidence path. Copy the exact close reason into `reason` and the summary for every stop including `passed`. No separate `result` is required. A coalesced digest may retain only the latest summary. The durable close record is authoritative.
3. In `scripts/lib/wakeups.py`, admit both kinds through the existing routine route. Keep them non-actionable. Preserve the separate blocked action when a failed loop parks.
4. In `docs/tick-loop.md`, update both the Lifecycle notices list and the routine capacity paragraph. Explain frequency, close reason, coalescing and the separate parked-stage alert. Distinguish these notices from the attempt ledger and the existing non-waking collection notice.

## Constraints

Keep the state writer's advisory, best-effort delivery. No new escalation, direct send, wake exemption or change to repair policy. The frozen test is read-only. Change only deliverables 1 to 4.

## Checks

- red: bash scripts/loop-notices-contract-smoke.sh
- green: bash scripts/per-chat-wake-share-contract-smoke.sh

## Acceptance criteria

The independent verifier judges all three criteria. Failure of any criterion fails the stage.

1. **One pair per loop.** Both seats run `bash scripts/loop-notices-contract-smoke.sh`. Open, pass, reopen on the same stage and run, then park yield four distinct routine records with the specified identity and evidence. The close reasons are `passed` and `allowance`. Masked updates, reverification, a closed edit, replay and a neighbouring dispatch add none.
2. **Suppression and routing.** Same command. No escalation file from the writer or premature blocked notice for stalled, failed or verifier_failed inside the loop. Parking still emits one actionable stage_blocked alongside the close. For each loop record in isolation both families reserve routine capacity with the stage and kind visible and the close reason visible on close. A zero routine hourly cap holds it. A seen event stays suppressed after cooldown.
3. **Regression and scope.** Both seats run `bash scripts/per-chat-wake-share-contract-smoke.sh` (exit 0). The verifier runs `git diff "$dispatch_base" HEAD` using the recorded dispatch SHA and checks deliverables 1 to 4 and Constraints, including the actual open and close calls, the boundary comparison for a replaced episode, no producer invocation for a change only to spend or round, generic reason copy, unchanged gate policy and documentation. These cases and diff are the full review scope.

## Contract test

- **Test file:** `scripts/loop-notices-contract-smoke.sh`
- **Assertions digest:** `sha256:126b60bda1fd5e907ef59ed6d4eee80c908b3018ecfa07fd1a2eef22fe776483`
- **Oracle proof:** At `2d83f47e`, `bash scripts/loop-notices-contract-smoke.sh` exits 1 at `open expected ['fix_loop_opened'], got []`. State readback shows open twice, closed passed and closed allowance. Pass and reopen emit nothing. Park emits only stage_blocked. Every quiet case prints its persisted status and an empty event list. A disposable copy with loop-aware comparison, transition emission and routine admission passed the same command, including both families, cap, replay and neighbour cases. No stand-in shipped.
- **Residual risk:** The fixture drives the tick's state writer with stage rows and stops at wake reservation. No live agents or native delivery. The rehearsal covers boundaries hidden by the status mask. Native receipt remains outside this contract.
- **Preparation receipt:** Harness card. Claims traced through the writer, producer and wake consumer. Strict lint, base red, scratch positive and green regression run locally. Author lesson P-20261219-700d checked. Neither Check needs a sibling checkout. The batch evidence records seat replay, shared baseline and preparation usage.

## Out of scope

Native transports, attempt ledger changes, new settings and old contracts. Unrelated suites and baseline exclusions are recorded separately in `docs/reviews/2026-12-20-batch-341-347-baseline.md`. Neither Check is excluded.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M (6,000,000) cache-inclusive tokens per worker/verifier pair. Initial attempt plus at most nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run both Checks from the checkout root. Both must exit 0 on the candidate. Record revision, commands, exits and witnesses. The verifier checks the digest and diff independently. Missing evidence or frozen edits fail acceptance. Put unrelated findings in `additional_findings`.

## Family-specific notes

Both seats use local Bash, jq, yq and Python 3 with disposable controller homes. No credentials or network required.
