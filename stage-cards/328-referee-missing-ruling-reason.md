# Stage card 328: Record why a referee exited without a ruling

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/328-referee-missing-ruling-reason
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261218-9ebd
- **Capabilities:** orchestration
- **Depends on:** 327-fixer-collection-refusal-reason
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements a small change to the referee collector. Opus 5.5 checks the redaction and the unchanged failure path independently. Both use subscriptions.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 19 December 2026, pool-f.review, read-only without execution. Resolved: a later collection that finds a ruling removes `referee_exit`, a malformed credential line gets the fixed label `credential lookup failed`, and every label row is frozen with its exact label.
- **Scope:** scripts/phat-controller.sh, scripts/tick.sh, schemas/state.yaml.json, docs/tick-loop.md, scripts/referee-missing-ruling-reason-contract-smoke.sh

## Surfacing concern

On promo-flow stage 113 a referee exited without a ruling after a credential lookup failed. The stage parked with only `referee exited without state/uat/113-seventeen-planets/referee/1/ruling.json` in the attempt ledger. The escalation said the class hand-off did not open, which pointed the chat at the wrong cause.

The code at the base agrees. `pc_referee_collect` in `scripts/phat-controller.sh` sets `status=failed` and `reason="referee exited without $ruling"` and never reads the referee log. `is_instant_dispatch_configuration_fault` in `scripts/tick.sh` already recognises op-fetch's `failed to resolve NAME (op exit N)` and the other launch-fault shapes for the worker and the verifier, but the referee collector never calls it. That detector stores the raw matched line in `INSTANT_DISPATCH_FAULT_REASON`. A raw log line is never recorded as it stands, because it can repeat text from the launch command; the recorded reason is a fixed label with bounded captures.

That detector also requires the log's last write to fall within 2 seconds of the recorded start. For a referee the start is stamped before `referee.py record` and `spawn-worker.sh` run, and a real `op read` failure adds its own latency, so a credential failure can miss the window and keep the bare reason. The operator's scope is to classify the log tail with the existing shapes, so this card reuses the shapes and the 512-byte bound and drops the time window for the referee.

The incident log could not be checked. `state/logs/<stage>-referee.log` is rewritten by each round and round 2 has since run. Which shape round 1 printed is therefore unconfirmed. This card adds no new shape.

## Objective

When a referee exits without a ruling, the collector classifies the referee log with the existing dispatch-fault shapes and records one redacted reason on the stage. The reason is a fixed label that names at most an environment variable and an op exit code. Nothing else about the failed collection changes.

## Inputs (read these in your own context)

- `scripts/phat-controller.sh`, `pc_referee_dispatch` and `pc_referee_collect`.
- `scripts/tick.sh`, `is_instant_dispatch_configuration_fault`, `log_written_seconds_after_start`, `fix_loop_referee_handoff` and `fix_loop_stop`.
- `schemas/state.yaml.json`, the `referee_*` stage properties.
- `docs/tick-loop.md`, the referee section.
- `scripts/referee-missing-ruling-reason-contract-smoke.sh`, the frozen test.
- Regression smokes: `scripts/referee-contract-smoke.sh`, `scripts/fix-loop-contract-smoke.sh`, `scripts/fix-loop-follow-ups-contract-smoke.sh`, `scripts/usage-error-smoke.sh`, `scripts/fixer-collection-refusal-reason-contract-smoke.sh`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/tick.sh`: move the shape match out of `is_instant_dispatch_configuration_fault` into a function of its own that prints the first matching line of a log, trimmed as today, and fails when none matches. `is_instant_dispatch_configuration_fault` calls it and keeps every other condition, its return codes and `INSTANT_DISPATCH_FAULT_REASON` exactly as today. The pattern is unchanged.
2. `scripts/phat-controller.sh`: in `pc_referee_collect`, when the ruling file is absent:
   - When the referee log is a regular file of 1 to 512 bytes and the function from deliverable 1 finds a line, map that line to a label by the table in Constraints and set the reason to `referee exited without <ruling>: <label>`. Otherwise keep today's reason, `referee exited without <ruling>`. Apply no time window. `phat-controller.sh` already sources `tick.sh` on both the chat and the tick-repair paths, so no `scripts/lib` file is claimed.
   - In the existing state write at the end of the collection, record `referee_exit: {round, reason}` on the stage row, where round is the referee round and reason is the reason above. It describes the latest referee collection that ended without a ruling: a later missing-ruling collection overwrites it, and a later collection that finds a ruling file, whether the ruling is then applied or refused, removes the key, so the stage never shows a stale exit beside a ruling. Remove it; do not set it to null.
   - The printed result and the ledger's `referee_ruling` row carry the same reason through the existing `reason` field.
3. `schemas/state.yaml.json`: add the optional stage property `referee_exit`, an object with required `round` (integer, at least 1) and `reason` (string) and no other keys.
4. `docs/tick-loop.md`: in the referee text, describe `referee_exit`, the labels and that the raw log line is never recorded.

## Constraints

Label table. Apply it to the line the shape function from deliverable 1 matched, in this order; the first row that applies wins. The phrases match case-insensitively. Only the parts in angle brackets are taken from the line, and only when they match the given form, which is case-sensitive for NAME. N is the whole run of digits after `op exit`, so `op exit 1234` does not give 123.

| Order | Matched line contains | Label |
|---|---|---|
| 1 | `failed to resolve <NAME> (op exit <N>)`, with NAME matching `[A-Z][A-Z0-9_]{0,63}` and N one to three digits | `credential lookup failed for <NAME> (op exit <N>)` |
| 2 | `op exit <N>`, with N one to three digits | `credential lookup failed (op exit <N>)` |
| 3 | `failed to resolve` or `op exit` in any other form, such as a lower-case or missing NAME, a secret-store reference in its place, or a longer exit code | `credential lookup failed` |
| 4 | `not logged in` | `CLI not logged in` |
| 5 | `auth-route resolver failed` | `auth route resolver failed` |
| 6 | `op-fetch not on path` | `op-fetch not on PATH` |
| 7 | `requires`, later followed by `auth_mode` | `auth mode mismatch` |
| 8 | `command not found` | `command not found` |
| 9 | `no such file or directory` | `file not found` |
| 10 | Any other shape the pattern accepts (unknown, unrecognized, unexpected or invalid option or argument, or a line beginning `usage:`) | `CLI usage error` |

- The recorded reason never contains log text beyond the captures in row 1 and row 2. No environment content and no secret-store reference may appear in `state.yaml`, the attempt ledger, the round directory, the journal, controller output, lifecycle notices or escalations. Only the raw referee log keeps it.
- Use the existing shapes and the 1 to 512 byte bound. A longer log keeps today's reason. A log written any time after the start is classified. Do not add shapes, and do not change what `is_instant_dispatch_configuration_fault` accepts, `INSTANT_DISPATCH_FAULT_REASON` or how the worker and verifier paths use them.
- `referee_exit` is evidence tied to its round. `requeue-stage.sh` keeps it, as it keeps `referee_round` and `referee_tokens`. Only the referee collection sets, overwrites or removes it, as Deliverable 2 states.
- These cards add no failure-counting call: no new `budget_record_failure` call in `scripts/tick.sh` or anywhere else. Card 329 replaces the existing calls with a helper.
- The failed collection is otherwise unchanged: exit 1, `status: failed`, `next: park`, no halt, no `stall_marker`, and no change to budget gates, `consecutive_failures`, `verifier_attempts`, the stage status or the referee's token accounting.
- `scripts/lib/referee.py` keeps its own `referee exited without` result for its `apply` path. The collector checks for the ruling before calling `apply`, so that path is not reached from `pc_referee_collect`. Leave it alone.
- No change to the referee preflight, the referee prompt, `fix_loop_admission` or the escalation text.

## Checks

- red: bash scripts/referee-missing-ruling-reason-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh
- red/green after 327-fixer-collection-refusal-reason: bash scripts/fixer-collection-refusal-reason-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/usage-error-smoke.sh

## Acceptance criteria

The verifier checks each criterion except those declared in `Operator criteria`. Failure of any criterion assigned to the verifier is a failure of the stage.

1. Both seats run every Check from the checkout root on the candidate and each exits 0. The first Check is the frozen test. Its eight cases are the frozen coverage: (a) a `failed to resolve` line gives the exact labelled reason in the printed result, the ledger row and `referee_exit`; (b) an `unexpected argument` line carrying an `op://` reference and a `usage:` line carrying an API key value each give `CLI usage error`, and a sweep finds neither in any state, controller or output file outside the raw referee log; (c) a log with only a token line, and a log with an unlisted shape carrying an `op://` reference, keep today's reason and record it in `referee_exit`; (d) a log over 512 bytes ending in a `failed to resolve` line keeps today's reason; (e) a `failed to resolve` log last written 30 seconds after the start is still labelled; (f) through the tick's own fire, an oracle FAIL goes to a referee whose launch fails on an `op://` line, the stage records the labelled `referee_exit`, a pending escalation exists, the repo is not halted, and no state, controller, escalation or tick log file carries the reference; (g) one line for every row of the label table gives its exact label, including the phrases in upper case, a lower-case NAME (row 2), a secret-store reference, a four-digit exit code and a bare `failed to resolve` (row 3), and a line that fits rows 4 and 8 (row 4 wins); (h) a round 1 that exits without a ruling records `referee_exit`, and a round 2 that returns a `park` ruling removes the key. Cases a to e, g and round 1 of h also assert the unchanged failure path. The other Checks are regressions; the fourth turns green once card 327 lands.
2. The verifier runs `git diff <dispatch-base-sha> -- scripts/phat-controller.sh scripts/tick.sh` with the recorded SHA. It cites the extracted shape function and shows that the pattern and every other condition of `is_instant_dispatch_configuration_fault` are unchanged. It cites the size bound, the label mapping against each row of the table, the single state write and the absence of any new halt, counter or status change. Reject a mapping that copies text from the matched line other than the row 1 and row 2 captures. The table and Deliverables bind beyond the frozen cases: the verifier exercises by hand a collection whose ruling file is present but refused (the key must be removed). A Deliverables or table row that the candidate violates fails the stage when the verifier shows it with a reproducing command.
3. The verifier runs `git diff --stat <dispatch-base-sha>` and `git diff <dispatch-base-sha> -- schemas/state.yaml.json docs/tick-loop.md scripts/lib/referee.py`. Only the Scope paths may change. `scripts/lib/referee.py` must be unchanged. Cite the schema property and the documentation.

The listed cases are the frozen coverage, not the whole of what binds. A violation of a Deliverable or a table row, shown with a reproducing command, fails the stage under criterion 2. Anything else the verifier finds goes in `additional_findings` as a proposed follow-up with its reproduction.

## Contract test

- **Test file:** `scripts/referee-missing-ruling-reason-contract-smoke.sh`
- **Assertions digest:** `sha256:52d05bcf2485eeaa7697c7e35d980167e2a1e1ce3272d92b69f7a97cfe6375bc`
- **Oracle proof:** At `69c2a725` the frozen test exits 1 in all eight cases. (a), (b), (e) and (g) fail on the printed reason, which is the bare `referee exited without state/uat/99-ruled/referee/1/ruling.json`; (g) fails at its first row. (h) fails at round 1 for the same reason. (c) and (d) fail because the stage has no `referee_exit`. (f) fails on the missing `referee_exit`; a kept scratch run showed the base reached a `referee_ruling` row with status failed and a pending escalation, so the path is reached. In cases a to e the unchanged-path assertions passed first. The first six failures were seen in the Codex workspace seat on the base before cases g and h were added. A scratch stand-in on top of card 327's stand-in passed all eight cases. Mutants were each caught: copying the matched line (b), logging it on the tick path (f, via the controller log), dropping the size bound (d), recording only labelled reasons (c), halting the repo (a), calling the detector with its 2-second window (e), case-sensitive phrases in rows 1 and 2 (g, upper case), no row 3 (g, the reference falls to `file not found`), taking the first three digits of a longer exit code (g, `op exit 123`), accepting a lower-case NAME (g), testing row 8 before row 4 (g, two rows), keeping the earlier exit after a ruling (h) and setting it to null instead of removing it (h).
- **Residual risk:** A referee session that writes under 512 bytes and ends on a line matching a shape, such as `No such file or directory` from a tool, would be labelled `file not found`. The label is still redacted, and the size bound makes this unlikely for a session that ran. The escalation text itself does not carry the reason; that is out of scope.
- **Preparation receipt:** Harness card. Claims closure, base red, negative-case mutants and a regression rehearsal against a scratch stand-in that includes card 327's change were run by the author. The parent records the cold read, both seat replays and preparation usage.

## Out of scope

- Halting or pausing on a referee dispatch fault, and any change to the worker or verifier fault paths, including their 2-second window.
- The matched line that `halt_dispatch_configuration_fault` writes into `halt_reason` for a worker or verifier. It stays as it is; giving it the same labelled, bounded reason is a separate follow-up, not this card.
- Keeping each round's referee log. The log is still rewritten by the next round.
- Escalation wording and `fix_loop_admission.detail`. The chat finds the reason in the stage row and the attempt ledger.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record the revision, command, exit status and last line of each. Check colours describe the base; every Check must exit 0 on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, an altered frozen block or a change outside Scope fails acceptance.

## Family-specific notes

The frozen test uses a stub op-fetch on PATH as the referee launch, disposable subscribers and controller homes, and no network or provider access. Its fixture referee is in the Claude family, so the launch goes through `scripts/claude-token-log.sh` as in production.
