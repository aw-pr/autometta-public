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
- **Recovery attempt:** 3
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

Attempt 2 started at 01:12:26 UTC on 26 November 2026 from `70abff9d`. Worker PASS, independent verifier FAIL at 01:29:24. C1 passed. C2 and C3 failed on three narrow cases; partial-write recovery, concurrent writers, read-only panels, refused members, accounting and the cross-run query all passed. The tick preserved `wip/189-lesson-outcome-receipts-attempt-2` at `adafb0792cad766be4502485a02392cc168fda8d`. The card, frozen smoke, logs, envelope and verdict are checksummed in `state/uat/189-lesson-outcome-receipts/attempt-2/`, with the verifier's drivers kept beside them unchecksummed. The verdict's `HARNESS:` line is recorded as `P-20261126-fccc`. The operator approved this third and final attempt on 26 November 2026 with an estimated 6M cache-inclusive tokens beyond the pooled retry allowance. Acceptance and the frozen digest remain in force. A third failure parks the stage.

## Re-brief for attempt 2

Restore the implementation files from the preserved commit relative to its parent, retaining this card and the current frozen smoke from the dispatch base. The outcomes reader, ordinary worker and verifier flow, optional feedback and historical envelopes already passed the cited checks. Concentrate changes and ordinary regression tests on these three specific integration failures. Preserve the successful behaviours through the public CLI.

1. Record a panel exposure only for the individual member whose actual role invocation received that specific advisory block. The panel's synthesis alone cannot establish the other members' exposures. Exercise a mixed panel, including a refused invocation, successful members with and without reported use, and an ordinary missing vote. Preserve the exposure if delivery is established even when no verdict follows. An operator's read-only panel and every dry-run path must leave the event store untouched, including when a previous panel dispatch and new lesson exist for the same stage.
2. Bind the worker identity to its actual dispatch while the tick still has a unique authoritative registration. Carry that exact binding through verifier consumption and recovery. Recover only when identity is established; unmatched or ambiguous dispatches retain an unknown verdict. Do not fall back to a timestamp prefix or a previous matching stage. Probe two worker starts in the same second, an unrecorded replacement and replay after the worker PID is cleared.
3. Preserve enough durable information at the consumption boundary to finish a partially written group of outcome receipts after restart, including when the stage has already landed. Detect short writes and handle or reconcile truncated output under concurrent writers. Keep recovery idempotent, stage accounting and decisions independent of receipt storage, and uncertainty explicit if durable evidence is unavailable. Use the smallest persistent record that binds this consumed verdict to these exposures. Reconcile through a real subsequent tick or the ordinary read path, without requiring an operator command or re-dispatch.
4. Both seats run the frozen outcome smoke and the scoped receipt regression. The independent verifier repeats the first verdict's scenarios with fresh disposable state and stub providers, using actual spawn, panel and tick-consumption paths. Compare the event ledger before and after a read-only panel, a refused member, partial append and restart. Check the same-second replacement, two concurrent writers, the independent verdict, and the budget counters. A helper-only pass is insufficient for these boundaries. Record commands and actual results, including fresh output for each failed case. No live provider is needed inside a regression fixture.

## Re-brief for attempt 3

Apply the preserved change as a patch onto the dispatch base: `git diff adafb079^ adafb079 | git apply`. Do not check out whole files from the preserved commit: `scripts/tick.sh` gained stage 190 since attempt 2, and copying it would revert that stage. The patch applies cleanly onto `a53b3de`. Line numbers below refer to the preserved commit. Keep this card and the current frozen smoke from the dispatch base. Everything else the second verdict checked already passed: keep it, and confine changes and new regressions to these three defects. Reproduce each one red before the fix and green after it.

1. **Missing vote after delivery.** A panel member whose invocation received the advisory block and then exited non-zero before writing a vote currently records no exposure, because recording waits for a live process at the deadline, an artefact or exit 0 (`scripts/spawn-verifier-panel.sh:227-244,255-302`, `scripts/lesson-receipts.sh:383-405`). Delivery is established when the member's role invocation actually starts with that block. Record its exposure then, with a null verdict until an independent verdict is consumed. A member refused before invocation still records nothing, and the dry-run, preview and `--read-only` panel paths must still write nothing after this change. Add a regression for each.
2. **Panel dry run writes receipts.** `AUTOMETTA_DRY_RUN=1 scripts/spawn-verifier.sh` on a completed-panel stage delegates to the panel before the dry-run guard (`scripts/spawn-verifier.sh:575-585,636-639`) and appended two exposures under the completed panel's dispatch ID. Every dry-run and preview path must leave the event store byte for byte unchanged. Fix this by suppressing receipt writes on every dry-run path; do not reorder panel delegation. The dry run's member invocations and synthesis artefact predate this card, belong to the undecided `P-20261126-fccc`, and are out of scope for both seats.
3. **Same-second replacement joins the old binding.** When a replacement worker shares `started_at` with an earlier bound worker and its start receipt is missing, `bind-worker` returns without superseding the old binding and the later lookup selects it by timestamp (`scripts/tick.sh:4118-4125`, `scripts/lesson-receipts.sh:238-256,283-311,399-405`). The earlier attempt's exposures moved from null to PASS. A consumed verdict joins only the exact worker dispatch it verified. A dispatch whose binding cannot be established leaves its own exposures and every earlier attempt's exposures unchanged, and a timestamp match alone never establishes one. The regression must assert that an earlier attempt's null verdict stays null after a replacement passes, not only that a recorded FAIL survives.

Both seats run the frozen outcome smoke, `scripts/lesson-receipts-smoke.sh` and `scripts/lesson-receipts-panel-smoke.sh`. The independent verifier repeats the second verdict's three failing scenarios with fresh disposable state and stub providers through the real spawn, panel and tick-consumption paths; the drivers are under `state/uat/189-lesson-outcome-receipts/attempt-2/verifier-drivers/`. Earlier passing scenarios need only a spot check unless the diff against the preserved commit reaches the files they cover. Record commands and fresh output for each case.

## Final disposition

Attempt 3 started at 17:18:13 UTC on 26 November 2026 from `68415db`. The worker reported PASS. Independent verification failed C2 and C3 at 17:27:14. Dry-run and read-only panels now leave the event store unchanged, and a same-second replacement that records its binding no longer joins the earlier attempt. Two cases remain. Panel delivery is still inferred from liveness, an artefact or exit 0, so a Codex member refused before exec is counted and an SDK member that received the block and exited non-zero is not. When the replacement's binding is also missed, the tick still consumes the verdict and the lookup falls back to the earlier binding with the same `started_at`. The worker log records that it skipped the red-first reproduction and the verifier drivers this re-brief required. The tick preserved `wip/189-lesson-outcome-receipts-attempt-3` at `beeafbb10bba07d8ba5f8bdd63f90c640b1f355c`. All three attempt archives are under `state/uat/189-lesson-outcome-receipts/`. The last pair used 3,958,811 cache-inclusive tokens and the three pairs about 19.6M. The stage is parked at its three-attempt cap. Recommended next step: a redesign as two smaller cards, one where each spawn path writes the delivery receipt at prompt hand-over, one where a verdict joins only a recorded binding with no `started_at` fallback.

Superseded on 26 November 2026 with the operator's approval by `192-lesson-receipts-core` (receipts for ordinary dispatches, a verdict joined only to the recorded worker dispatch) and `193-panel-lesson-receipts` (per-member panel receipts written at hand-over). Its frozen `scripts/lesson-outcomes-contract-smoke.sh` stays as it is; 192 turns it green.
