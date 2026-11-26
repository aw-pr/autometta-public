# Stage card 190: Reserve overnight wake capacity for decisions

## Metadata

- **Authored:** 2026-11-26
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/190-action-wake-capacity
- **Proposal:** P-20261126-54d6
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Sol handles the broker and compatibility work. Sonnet independently drives the real broker against disposable fleet state.
- **Open decisions:** none
- **Cold read:** Pooled Sonnet review (34,066 cache-inclusive tokens) identified ambiguity about mixed counters, handoffs and the old freshness boundary. The clarified rules below and frozen controls address those findings.

## Surfacing concern

At 01:29 GMT card 189 needed repair. Five fleet reservations and four appearances of that card were already in the rolling hour. The card window had only three seconds of overlap with event freshness before the failure expired. An earlier Viewer run found the 24-hour fleet allowance exhausted for the night. Higher ceilings are for decisions; increasing routine traffic would reproduce the problem.

## Objective

Wake the appropriate orchestration chat for a still-actionable incident at the next available broker reservation across a busy fleet.

## Inputs

- `scripts/lib/wakeups.py`
- `scripts/lib/lifecycle_events.py`
- `scripts/lib/test_wakeups.py`
- `scripts/wakeups-smoke.sh`
- `templates/stage-card.md`
- `docs/tick-loop.md`

## Deliverables

1. Apply 15 wake reservations per rolling hour and 72 per rolling 24 hours across the fleet. Within those totals allow routine batches up to 6/hour and 24/day and four routine appearances of the same repo/card per hour. Unused routine capacity is available to actions. Charge once per reservation before native delivery; a multi-row digest consumes one reservation. An action consumes only total capacity; a routine consumes both total and routine capacity and one appearance for each represented routine card. Count legacy untyped history conservatively toward the total and routine limits. Retain the previous rolling history, lease, registration boundary, one outstanding per chat, native transport error latch, 120s cooldown, debounce and digest bounds.
2. Give eligible actions precedence across different owners as well as within one digest. Break ties fairly across chats. Actions cover a stage requiring repair, an unresolved halt requiring attention, awaiting integration, and a landed stage where the queue explicitly needs an orchestrator to prepare or admit a successor. The existing stage and budget transitions supply authoritative confirmation. Ordinary starts, passes, completed runs, automatic progression and routine quota-clear broadcasts remain routine. Coalesce related notices for one decision. A routine event must never be delivered out of its own allowance disguised as an action, and a routine backlog from one chat must not take the last eligible slot ahead of another chat’s action. Homogeneous batches are sufficient.
3. Support the optional literal card line `- **Landing action:** queue-successor`; documented authors use it only for an expected preparation or restack handoff. The marker is the positive handoff signal. A matching merged commit qualifies while that card is the latest admitted row in its repo and the same run has no other pending or in-progress card. A subsequent admission resolves the request even when it starts a new run. Propagate the marker at admission or read the equivalent declared intent from the exact card. Treat absence as ordinary. Ordinary final landings, a successor already admitted or running, or a newer run superseding the handoff remain routine or resolved. Include the marker in genuine admission or landing evidence. Never infer a missing human step solely from an empty queue.
4. Retain undelivered actions across a full fleet/routine capacity window, broker restart and the ordinary 15-minute expiry, within the existing live registration. Retention is measured from the original event and does not renew a lease. Honouring a capacity hold requires neither a second model nor an escalation ack. Recheck the exact episode against current state before spending an action wake. A retry, a different attempt, halt clearance or completed integration supersedes an older episode. Missing or untrustworthy evidence cannot justify a stale action. Send each represented live episode once; do not mark an omitted actionable row delivered if the digest was full. A replacement or expired owner never receives pre-registration history through deferred delivery. Use existing file-backed state and lifecycle records, keep bookkeeping bounded, and preserve active-session hook semantics and normal tick cadence.
5. Update the wake policy in the operator docs, setup guidance and skills that quote limits or freshness. Make the reservation class observable in wake status and explain how historical rows count.

## Acceptance criteria

1. Both seats run `bash scripts/action-wake-policy-contract-smoke.sh` and `bash scripts/wakeups-smoke.sh`. The exact 4-of-5 incident wins over another owner’s normal start. Limits accept their final available slot and refuse the next one. The permitted 15th hourly and 72nd daily action reservations are real selections, and the lower routine limits still bind. Keep existing regression coverage valid, adjusting ordinary tests only to reflect the approved separation of total and routine.
2. The verifier independently exercises synthetic fleet traffic via actual dispatch or flush using an isolated controller and native transports stubbed. Prove both hourly and daily saturation, four identical-card routine appearances, distinct actionable episodes of that card, and fair action selection across owners. Show that a mixed input or lower limits cannot turn routine traffic into an extra reservation. Cover rolling release and legacy state across reload. Keep evidence of counts, event IDs and reservations.
3. Exercise stage repair, active versus cleared halt, awaiting versus landed integration, genuine marked landing with a waiting queue versus an unmarked terminal landing and an already queued successor. Drive a marked card through its normal admission or lifecycle entry point. Show that after a capacity hold an unresolved action older than 15 minutes is sent once, a resolved action is suppressed, an older attempt cannot borrow a new attempt’s status, and a normal event still expires. Exercise deduplication across restart, an outstanding chat and the original lease boundaries. Confirm omitted decision rows can be served later. Add focused deterministic regression coverage as needed for these specific cases.

## Constraints

Use local synthetic fixtures with native side effects stubbed. Preserve role dispatch, budgets, quota, repo registrations, real wake counters and previous frozen tests. Keep routine notifications useful for fresh legacy records. The verifier independently runs the checker against the named candidate in its actual worktree and records observations from each boundary.

## Contract test

- **Test file:** `scripts/action-wake-policy-contract-smoke.sh`
- **Assertions digest:** `sha256:f5bf588508ef72cb6fbfc594a6a89dba587a71d04da364ed40d605f684759b99`
- **Oracle proof:** On base 64d8a7d the routine boundary and resolved controls pass, while the 4-of-5 replay, deferred unresolved action and final combined-capacity slots fail for the expected reasons. Fixtures use stage transitions and the normal persistent broker flush. Full green evidence is required from the implementer and independent verifier.

## Budget

- **Worker wall-clock:** 55 minutes
- **Verifier wall-clock:** 35 minutes
- **Spend basis:** Estimate 4M cache-inclusive tokens for one new policy pair and another 4M as an initial retry planning allowance. Recent harness pairs varied considerably; cost may exceed this estimate. The live 600M cap had 575,812,762 tokens of headroom at preparation. This stage is independent of 185 and 189.

## Dispatch envelope

Worker writes `state/envelopes/190-action-wake-capacity.json` and verifier writes `state/verifiers/190-action-wake-capacity.json`.
