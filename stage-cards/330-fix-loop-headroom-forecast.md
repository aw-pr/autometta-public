# Stage card 330: Stop a fix loop before a round its allowance cannot verify

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/330-fix-loop-headroom-forecast
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261215-40dc
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a bounded change to the tick's fix loop. Opus 5.5 in the other family checks the projection arithmetic, the ordering against existing stop reasons and the diff. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 19 December 2026, pool-d.review, read-only without execution. Resolved how existing reasons keep precedence at a referee's `fix` ruling, named the hand-off mapping in `fix_loop_stop`, declared and froze the ledger forecast shape, and froze the rounds-win event, other-stage rows and a loop with no verifier row.
- **Path claims:** scripts/tick.sh, scripts/lib/attempt_ledger.py, schemas/state.yaml.json, schemas/attempt-ledger.json, docs/tick-loop.md, skills/autometta-escalations/SKILL.md, scripts/fix-loop-forecast-contract-smoke.sh

## Surfacing concern

On contract-crawler stage `49-inbox-feedback` (run `run-20261215-190516`) the fix loop opened with a 9,000,000 token allowance. By the time the third fixer round was due, the loop had recorded fixers of 2,916,556 and 2,640,028 tokens and a verifier of 3,076,278, leaving 367,138 tokens. The round started anyway. Its repair was collected as `fixed` at 10,677,140 tokens of loop spend, and the loop closed on `allowance` between verdicts before any verifier could judge it (`state/uat/49-inbox-feedback/attempts.jsonl`, event `fix_loop_closed`). The operator paid for a repair the loop could not verify.

Today `fix_loop_stop_reason` in `scripts/tick.sh` stops only once recorded spend has reached the allowance. Nothing compares what is left with what the next round and its verifier are likely to cost.

The operator approved this as policy in a narrow form: before a fixer round starts, compare the allowance left with the projected cost of that round and its verifier, and escalate a shortfall early. The loop may only stop earlier than it does today, never later. No cap, allowance default or round ceiling changes.

## Objective

A fixer round inside an open fix loop does not start when the allowance left is strictly less than the projected cost of that round plus its verifier. The loop closes with a new stop reason, `forecast`, before any spend. The closed loop and its ledger event carry the allowance left and the projection, so the operator can tell this stop apart from an allowance that was used up.

## Inputs (read these in your own context)

- `scripts/tick.sh`: `fix_loop_spend`, `fix_loop_referee_handoff`, `fix_loop_close`, `fix_loop_stop_reason`, `fix_loop_stop` and `fix_loop_drive`.
- `scripts/lib/attempt_ledger.py`: `fix_loop_spend` and the `fix-loop-spend` subcommand.
- `schemas/state.yaml.json` (stage `fix_loop`) and `schemas/attempt-ledger.json` (`fix_loop_closed`).
- `docs/tick-loop.md`, the Fix loop section and its numbered list of unsuccessful stop reasons.
- `skills/autometta-escalations/SKILL.md`, the "stage that left the loop" bullet.
- `scripts/fix-loop-forecast-contract-smoke.sh`, the frozen contract test.
- `scripts/fix-loop-contract-smoke.sh`, whose fixture the contract test loads from a pinned commit.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/tick.sh`: a forecast check at each point where the tick is about to start a fixer round, and nowhere else. There are two: the tail of `fix_loop_drive`, after `fix_loop_stop_reason` returned no reason and before `pc_fixer_dispatch_gate`, and the `next == fix` branch of `fix_loop_referee_handoff`, after the existing allowance and round-ceiling checks and before `pc_fixer_dispatch_gate`. On a shortfall, record `fix_loop.forecast` on the stage and close the loop with reason `forecast` through the existing stop path (`fix_loop_stop_between_verdicts` from `fix_loop_drive`; from the hand-off, return `forecast`). Required edit: the `case "$handoff"` block in `fix_loop_stop`, which today maps only `held`, `open` and `allowance`, must map `forecast` to reason `forecast`, so the loop closes with that reason and not with the referee trigger. Add `forecast` to the reasons `fix_loop_close` accepts. The `fix_loop_closed` event for a `forecast` stop carries the same `forecast` object; other stop reasons carry none.
2. The projection, computed from this stage's cost-log rows (`state/cost-log.jsonl`). Count a row only when its `stage_id` is the stage and its `total_tokens` is a non-negative integer, as `fix_loop_spend` does. You may add a subcommand beside `fix-loop-spend` in `scripts/lib/attempt_ledger.py` or compute it in `scripts/tick.sh`.
3. `schemas/state.yaml.json`: `forecast` in the stage `fix_loop` reason enum, and an optional `fix_loop.forecast` object with exactly the four integer keys below.
4. `schemas/attempt-ledger.json`: `forecast` in the `fix_loop_closed` reason enum, and an optional `forecast` property on `fix_loop_closed`: an object with exactly the four integer keys below and no others, the same shape as deliverable 3.
5. `docs/tick-loop.md`: describe the `forecast` stop in the Fix loop section beside `allowance`: when it is checked, the projection rule, the first-round rule, and where the figures are recorded. Name it as `` `forecast` ``.
6. `skills/autometta-escalations/SKILL.md`: add `` `forecast` `` to the list of stop reasons in the "A stage that left the loop" bullet. Change nothing else in that file.

### Projection rule (closed)

| Term | Rule |
|---|---|
| `fixer_tokens` | The largest `total_tokens` of a `role: fixer` row at or after the loop's `fix_loop.cost_offset` (this loop's fixers). |
| `verifier_tokens` | The largest `total_tokens` of a `role: verifier` row for the stage anywhere in the cost log, including the verdict that opened the loop (before the offset). 0 when there is none. |
| `projected_tokens` | `fixer_tokens + verifier_tokens`. |
| `remaining_tokens` | `fix_loop.allowance_tokens` minus the loop spend the tick already computes with `fix_loop_spend`. |
| No fixer row in this loop | No projection. The round starts under today's rules. This covers the first round of every loop. |
| Shortfall | `remaining_tokens < projected_tokens`. Equality starts the round. |
| Recorded object | `fix_loop.forecast` and the `fix_loop_closed` event's `forecast` are `{"remaining_tokens", "projected_tokens", "fixer_tokens", "verifier_tokens"}`, all integers. |

Checked against stage 49's recorded rows: before round 2 the loop held one fixer row (2,916,556) and the opening verifier (2,254,912); 6,083,444 left against a projection of 5,171,468, so round 2 starts, as it did. Before round 3, 367,138 left against 2,916,556 + 3,076,278 = 5,992,834, so the loop closes on `forecast` with 8,632,862 spent instead of starting the round.

## Constraints

- **Strictly narrower.** The check runs only after every existing stop rule has let the round go ahead, so it can add a stop and never remove one. `dispute`, `no-progress`, `class` and `rounds-spent` are decided before the referee hand-off, and the forecast is checked only at the two points where a fixer is about to start, after every existing check at that point. A loop that a referee rules `fix` on has therefore already passed those reasons, and `forecast` is the only new way it can close there. `allowance`, `rounds-spent`, `no-progress`, `class`, `dispute` and every other existing reason keep their order and win when they also apply. When spend has reached the allowance the reason stays `allowance` and no `forecast` object is recorded.
- **Fixer rounds only.** Do not apply the forecast to a reassessment, to the verifier of a collected candidate, to the referee dispatch, to the verifier admission check near the end of the tick, or to the chat's `fix` verb in `scripts/phat-controller.sh`. Do not change `fix_loop_stop_reason`'s existing branches.
- No new card field, environment variable or setting. No change to any cap, `Loop allowance` default, `Fix rounds` default, `rounds_limit`, `allowance_tokens`, `consecutive_failure_cap` or budget file.
- A `forecast` stop is an unsuccessful stop like `allowance`: no referee, the stage stays `verifier_failed`, it counts once toward consecutive failures and escalates once through the existing escalation scan.
- Do not edit `scripts/escalations.sh`, `scripts/phat-controller.sh`, `templates/fixer-prompt.md` or any existing `*-smoke.sh`. Card 327 in this batch edits the fixer collection path; do not depend on its text.
- Only the Path claims may change.

## Checks

- red: bash scripts/fix-loop-forecast-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh
- green: bash scripts/fix-round-ceiling-contract-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh

## Acceptance criteria

The verifier checks each criterion except those declared in `Operator criteria`. Failure of any criterion assigned to the verifier is a failure of the stage.

1. **Shortfall closes the loop before the spend.** Seat: verifier on the host, and the worker. Command: `bash scripts/fix-loop-forecast-contract-smoke.sh`. Cases `stage-49` (the recorded stage 49 figures), `largest` (largest-row rule, including a pre-offset verifier larger than any in-loop verifier and a later smaller fixer), `referee-fix` (a referee's `fix` ruling), `other-stage` and `no-verifier` each start no fixer, leave `fixer_round` unchanged, close with reason `forecast`, carry the literal forecast object on both the state row and the `fix_loop_closed` event, count one failure and write one escalation. Base: red at these five cases.
2. **No round refused that should start.** Same command. Cases `stage-49-round-2`, `equal` (allowance left equal to the projection) and `first-round` (no fixer row in this loop, with larger rows from before it) each start exactly one fixer and leave the loop open. Base: green.
3. **Existing reasons still win, and an exhausted allowance is told apart.** Same command. Case `used-up` closes on `allowance` with no `forecast` object on the event or the state row. Case `rounds-win` (round ceiling spent) goes to the referee on `rounds-spent`, starts no round, and closes with one `fix_loop_closed` event whose reason is `rounds-spent` and which carries no `forecast`; the state row records none. Base: green.
4. **Projection inputs.** Same command. Case `other-stage` adds larger fixer and verifier rows for another stage before and inside the loop; they are not counted, and the loop closes on `forecast` with `{"remaining_tokens":4000,"projected_tokens":5000,"fixer_tokens":2000,"verifier_tokens":3000}`. Case `no-verifier` has a fixer row and no verifier row for the stage; the projection is the fixer term alone and the loop closes on `forecast` with `{"remaining_tokens":1500,"projected_tokens":2000,"fixer_tokens":2000,"verifier_tokens":0}`. The verifier also exercises by hand, with a seeded cost log, a stage row whose `total_tokens` is not an integer (not counted) and a fixer row of 0 tokens (a fixer row exists, so a projection is made). Base: red at both cases.
5. **Schemas and documentation.** Same command. The shortfall cases validate `state.yaml` against `schemas/state.yaml.json` and every ledger line against `schemas/attempt-ledger.json`. Case `stage-49` then sets the recorded forecast's `projected_tokens` to a string, and both the stage and the `fix_loop_closed` event must fail validation against their schema. Case `docs` finds `` `forecast` `` in `docs/tick-loop.md` and in `skills/autometta-escalations/SKILL.md`. The verifier also reads `git diff <dispatch-base-sha> -- docs/tick-loop.md skills/autometta-escalations/SKILL.md` against deliverables 5 and 6. Base: red at `docs`.
6. **No regression.** Seat: verifier on the host, and the worker. Commands: every green Check, then `bash scripts/referee-contract-smoke.sh`, `bash scripts/reap-fix-loop-contract-smoke.sh` and `bash scripts/tick-loop-signals-contract-smoke.sh`, one at a time. All exit 0. Base: all exit 0.
7. **Scope and ordering by diff.** Seat: verifier. Command: `git diff --name-only <dispatch-base-sha> HEAD` lists only Path claims, and `git diff <dispatch-base-sha> -- scripts/tick.sh scripts/lib/attempt_ledger.py` shows the forecast consulted only at the two fixer-start points named in deliverable 1, after the existing stop checks, with no change to any cap, default or existing stop branch. The listed smoke cases are the frozen coverage of criteria 1 to 4. The Deliverables and the projection rule table bind beyond them: a Deliverables or projection-rule row the candidate violates fails the stage when the verifier shows it with a reproducing command. Anything else the verifier finds goes in `additional_findings` with its reproduction.

## Contract test

- **Test file:** `scripts/fix-loop-forecast-contract-smoke.sh`
- **Assertions digest:** `sha256:d81b868a8d5e664aee80f90383d4a225cd580bc22dfd896a8b21602397c800a6`
- **Oracle proof:** At `69c2a725` the smoke exits 1: `stage-49`, `largest`, `referee-fix`, `other-stage` and `no-verifier` fail at "a fixer started on a projected shortfall (1 starts)", and `docs` fails at "docs/tick-loop.md does not name the forecast stop reason". Five control cases pass on the base. Three of them, `stage-49-round-2`, `equal` and `first-round`, each start one fixer there, which is the witness that their fixtures reach the fixer-start path. `used-up` closes on `allowance` with no fixer start, and `rounds-win` sends the spent ceiling to the referee and closes on `rounds-spent` with no round advance; both show today's reasons. On a scratch stand-in (never committed, not handed to the worker) all eleven cases pass. Single-gate mutants of the stand-in each turn their case red: `<=` for `<` (equal), an always-on forecast (equal, stage-49-round-2), a first-round projection from the verifier alone (first-round), the forecast before the existing stop rules (used-up, rounds-win), a `forecast` key on every close event (rounds-win, at the event assertion), a plain `allowance` reason (stage-49), in-loop verifiers only (largest), the last fixer instead of the largest (largest), rows of every stage counted (other-stage, at the forecast figures), no projection without a verifier row (no-verifier), the referee path unchecked (referee-fix), an untyped `projected_tokens` in the state schema (stage-49, state negative), no declared `forecast` on `fix_loop_closed` (stage-49, ledger negative), and either base schema (stage-49). The stage 49 figures come from contract-crawler's `state/uat/49-inbox-feedback/attempts.jsonl` and its cost log, read on 18 December 2026.
- **Residual risk:** The fixture is the fix loop's own frozen fixture at `c3c4a567`, loaded with `git show`; the run worktree must have that commit in its history, which `dev` does. The smoke seeds cost-log rows and loop figures directly instead of producing them through real verifier dispatches, whose fixture rows carry no token counts. A referee `reassess` ruling, which also leads to a verifier, is outside the approved scope and stays unchecked.
- **Preparation receipt:** Harness card. Claims closure, base red, negative-case mutants and regression rehearsal against a scratch stand-in done by the author. Cross-family cold read, both seat replays and usage are recorded by the parent before queueing.

## Out of scope

- Showing the forecast figures in the escalation file text. `scripts/escalations.sh` belongs to cards 334 and 335; the escalation written for this stop already points at `state/uat/<stage>/`, whose attempt ledger carries the figures.
- Any forecast before a referee dispatch, a reassessment or a verifier start.
- The chat's `fix` and `referee` verbs and `pc_fixer_dispatch_gate` in `scripts/phat-controller.sh`.
- Any change to a cap, allowance default, round ceiling or the readiness headroom helper.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply. The regression smokes are slow on a loaded machine (`fix-loop-contract-smoke.sh` about four minutes, `tick-loop-signals-contract-smoke.sh` about five).

## Dispatch envelope

Run every Check and the criterion 5 commands from the checkout root, one at a time. Record revision, command, exit status and last line for each. The independent verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, skipped criteria, an altered frozen block or changes outside Path claims fail acceptance. Put unrelated findings in `additional_findings`.

## Family-specific notes

The smokes build disposable Git subscribers with their own `HOME`, `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME`, and stand in for every agent with a stub `op-fetch`. No network, provider or live account access is needed. The schema assertions need a python3 with `jsonschema` and `yaml`; the fixture also looks under Homebrew's jupyterlab python.
