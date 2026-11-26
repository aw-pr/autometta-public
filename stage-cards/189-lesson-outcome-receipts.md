# Stage card 189: Link applied advice to an independently observed attempt outcome

## Metadata

- **Authored:** 2026-11-25
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/189-lesson-outcome-receipts
- **Proposal:** P-20261125-24de
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 2
- **Dispatch:** serial
- **Depends on:** 188-live-lesson-lookup
- **Pairing rationale:** Sonnet integrates the role receipts. Sol independently checks attempt isolation, replay and honest unknowns.
- **Open decisions:** none
- **Cold read:** A pooled independent Sonnet review clarified subscriber identity, byte limits, ranking and attempt/outcome provenance. The two cards and fixtures incorporate those findings.

## Surfacing concern

The operator asked whether a model that uses advice should record the outcome against the lesson. This card records what was shown, optional self-reported use, and the outcome supplied independently by the harness. It gives the weekly review a per-lesson history.

## Objective

Give the weekly reviewer a trustworthy record of which lessons were shown and used on each attempt and what the verifier observed.

## Inputs

- `scripts/tick.sh`
- `scripts/spawn-worker.sh`
- `scripts/spawn-verifier.sh`
- `scripts/spawn-verifier-panel.sh`
- `templates/worker-prompt.md`
- `templates/verifier-prompt.md`
- `skills/autometta-weekly-review/SKILL.md`
- `docs/learning-log.md`
- `bin/autometta`

## Deliverables

1. Record the IDs actually included in the delivered role prompt. Append local subscriber events under `state/lesson-receipts/events.jsonl`, keyed by run ID, stage ID, durable worker attempt, role, role dispatch ID and lesson ID. Events are shown, applied and outcome. One weekly row represents one lesson exposure on one actual role dispatch. Use the worker-start registration for the attempt association and retain the ordinal associated with that start; a rewind or redispatch gets its own dispatch identity. Keep dry-run and author preview read-only. Capture the selection at dispatch; a later ledger edit cannot change what was shown. Use the harness's actual dispatch identity, including across retries or multiple verifier dispatches. Do not record prompt text, model reasoning or private evidence.
2. A role that uses a displayed lesson can add one standalone `USED-LESSON: P-YYYYMMDD-xxxx` line per used lesson in its existing worker notes or verifier additional findings. Omission means unreported. Only consume IDs shown to that role on that dispatch. No mandatory response, extra model call, per-card questionnaire, or change to the verdict schema. Keep HARNESS findings separate. Route CLI, SDK and panel results through the appropriate actual receipt; do not attribute a panellist's use to everyone.
3. When the harness consumes an independent verifier verdict, join its PASS or FAIL to the matching worker attempt and verifying dispatch. An outcome is indexed by the exposed role and dispatch, including when that role was the worker; it carries the verifier_dispatch_id of the accepted independent verdict. Take only the verdict actually consumed for that attempt. Duplicate consumption leaves the first accepted verdict for that verifying dispatch intact. Until that evidence is available return null. A worker PASS is never sufficient. Preserve role identity and stable attempt associations through requeue, repeated ticks, interruption and replay. Use atomic or locked writes, deterministic deduplication and idempotent recovery; observational failures must preserve dispatch, budget and verdict handling.
4. Add `autometta lessons outcomes REPO [--id ID] [--json]` and wire it into weekly review. Each JSON row identifies the exposure, application (applied or unreported) and independent verdict (PASS, FAIL or null). Provide a concise human summary with counts and usable references for inspection. Aggregate by lesson ID without changing the proposal's lifecycle. A PASS following application is an observation, not evidence that the advice caused the PASS.

## Acceptance criteria

1. Both seats run the frozen outcomes fixture. Duplicate events yield one row per exposure. Unknown IDs cannot create an application. A later passing retry cannot rewrite the previous failure. An incomplete attempt has an unknown verdict.
2. The independent verifier exercises the normal worker, verifier and tick event paths on disposable state with stubbed external providers. Capture an actual role prompt, a reported ID, an unreported exposure and an independent verdict. Cover omitted feedback in older envelopes, a worker PASS with verification pending, and an ID reported by a different role or dispatch. A preview or refused admission must not count as shown. Inspect a panel or its shared aggregation path for correct attribution.
3. Replay the same consumption, restart after a partial write boundary, and run two independent writers concurrently. Prove no lost or double-counted exposures, no cross-attempt join, no proposal transition, and unchanged role verdict and spend handling. Confirm the weekly reviewer can query one lesson across run IDs, with evidence of both application and outcome without a claim of causality.

Both seats run `bash scripts/lesson-outcomes-contract-smoke.sh` from the candidate checkout. Record commands, observed results and any missing evidence. Fixtures run locally without provider spend.

## Constraints

Use the existing Git and filesystem architecture and both model families. Keep prior frozen contracts and the normal dispatch and independent verification boundaries. Existing operator gates remain in force.

## Contract test

- **Test file:** `scripts/lesson-outcomes-contract-smoke.sh`
- **Assertions digest:** `sha256:c1e4ff0740be810f21e02ac46d90db3ef110e4ad73f71ce0b9f21ea76bda0323`
- **Oracle proof:** Base CLI has no lessons outcomes entry point. Fixture events use literal expected observations, including a contradictory later verdict on a different attempt. Independent dispatch-to-verdict evidence is required on the candidate.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3.5M cache-inclusive tokens per worker/verifier pair, based on the recorded 2.00M stage 184 and 2.05M and 2.50M stage 185 attempts. The two new first attempts total 6.5M, with up to 6.5M pooled for diagnosed retries under the existing repo cap. Preparation checkpoint 10% of estimated first-attempt spend.

## Dispatch envelope

Write the worker envelope to `state/envelopes/189-lesson-outcome-receipts.json` and the independent verdict to `state/verifiers/189-lesson-outcome-receipts.json`.

## Recovery log

Attempt 1 started at 00:44:06 UTC on 26 November 2026 from `a4f2f575`. Worker PASS, independent verifier FAIL at 01:06:45. C1 passed. C2 and C3 failed on real panel and tick boundaries. The tick preserved `wip/189-lesson-outcome-receipts-attempt-1` at `888f993f56616c42562b9418cc0ef08016a7ea52`. The old card, frozen smoke, logs, envelope and verdict are checksummed in `state/uat/189-lesson-outcome-receipts/attempt-1/`. The worker and verifier together used 9,848,563 cache-inclusive tokens. This commit re-briefs the second worker attempt. Acceptance and the frozen digest remain in force.

## Re-brief for attempt 2

Restore the implementation files from the preserved commit relative to its parent, retaining this card and the current frozen smoke from the dispatch base. The outcomes reader, ordinary worker and verifier flow, optional feedback and historical envelopes already passed the cited checks. Concentrate changes and ordinary regression tests on these three specific integration failures. Preserve the successful behaviours through the public CLI.

1. Record a panel exposure only for the individual member whose actual role invocation received that specific advisory block. The panel's synthesis alone cannot establish the other members' exposures. Exercise a mixed panel, including a refused invocation, successful members with and without reported use, and an ordinary missing vote. Preserve the exposure if delivery is established even when no verdict follows. An operator's read-only panel and every dry-run path must leave the event store untouched, including when a previous panel dispatch and new lesson exist for the same stage.
2. Bind the worker identity to its actual dispatch while the tick still has a unique authoritative registration. Carry that exact binding through verifier consumption and recovery. Recover only when identity is established; unmatched or ambiguous dispatches retain an unknown verdict. Do not fall back to a timestamp prefix or a previous matching stage. Probe two worker starts in the same second, an unrecorded replacement and replay after the worker PID is cleared.
3. Preserve enough durable information at the consumption boundary to finish a partially written group of outcome receipts after restart, including when the stage has already landed. Detect short writes and handle or reconcile truncated output under concurrent writers. Keep recovery idempotent, stage accounting and decisions independent of receipt storage, and uncertainty explicit if durable evidence is unavailable. Use the smallest persistent record that binds this consumed verdict to these exposures. Reconcile through a real subsequent tick or the ordinary read path, without requiring an operator command or re-dispatch.
4. Both seats run the frozen outcome smoke and the scoped receipt regression. The independent verifier repeats the first verdict's scenarios with fresh disposable state and stub providers, using actual spawn, panel and tick-consumption paths. Compare the event ledger before and after a read-only panel, a refused member, partial append and restart. Check the same-second replacement, two concurrent writers, the independent verdict, and the budget counters. A helper-only pass is insufficient for these boundaries. Record commands and actual results, including fresh output for each failed case. No live provider is needed inside a regression fixture.
