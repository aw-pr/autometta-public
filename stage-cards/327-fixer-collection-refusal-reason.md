# Stage card 327: Keep the reason and the envelope when a fixer round is refused

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/327-fixer-collection-refusal-reason
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261215-1067
- **Also closes:** P-20261217-fc4d, P-20261217-495e, P-20261218-e053
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements a bounded change across the collection path, the ledger rows and one prompt. Opus 5.5 checks the redaction and the unchanged paths independently. Both use subscriptions.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 19 December 2026, pool-f.review, read-only without execution. Resolved: unknown keys that are not plain names are counted, never quoted; clauses join with semicolons; missing keys cover the common fields; the nested, type, combined and missing-field clauses are frozen exactly; the no-value rule is scoped to refusal reasons; and a reason beside `outcome: fixed` is stated.
- **Path claims:** scripts/lib/reassessment.py, scripts/phat-controller.sh, scripts/tick.sh, scripts/lib/lifecycle_events.py, schemas/state.yaml.json, templates/fixer-prompt.md, docs/tick-loop.md, docs/observability.md, scripts/fixer-collection-refusal-reason-contract-smoke.sh

## Surfacing concern

Four times in four days a fixer announced `fixed`, the tick's collection refused its envelope on a schema error, and the reason was lost: contract-crawler 49 (extra `result` and `limitations` keys, 2.9M tokens), explainer-batch 81, autometta-batch 326 (`notes` under `fixed`, 0.4M tokens) and aegis 03 (`notes` as a string). Each time the chat saw `Fixer finished: fixed`, the ledger showed a `fixer_round` with `outcome: none`, and the round directory held only `fixer.log`.

The code at the base agrees:

- `inspect_fix_envelope` in `scripts/lib/reassessment.py` returns `status: refused` (or `missing` when the status was not `fixed`) with `reason` set to the validator's own message. On a host without the Python `jsonschema` package it is the CLI's stderr, which quotes the offending value and, for a `oneOf` failure, the whole envelope. Checked on 18 December: `notes:"X"` yields `X: 'X' is not of type 'array'` followed by a dump of every envelope field.
- `pc_fix_collect_locked` in `scripts/phat-controller.sh` puts that reason only into a `note` it prints and journals on the chat path. The tick-repair path drops it. `pc_record_fixer_collection` maps every status other than fixed, dispute or blocked to `outcome: none` and has no reason or envelope field. `fix_collected` in `scripts/tick.sh` projects only round, outcome and candidate from `.fix_loop.collection`.
- The rejected envelope is not in a scratch directory, as an earlier read of the code supposed (`$scratch/envelope` is the inspection result). It stays at `state/fixers/<stage>.json` until the next `fix` moves it to the next round's `stale-envelope.json`. A refused last round, or a loop that closes, leaves nothing in the refused round's own directory.
- `heartbeat.sh` publishes `fixer_finished` when it reaps the process, before collection. `lifecycle_events.py` reads the raw `status` and announces `Fixer finished: fixed`. A notice is write-once, so `fixer_finished` can never carry the collected result.
- `templates/fixer-prompt.md` lists the keys each status needs but not that other keys are refused. `schemas/fix-envelope.json` forbids `notes`, `validation`, `disputes` and `blocked_reason` under `fixed`, and allows `notes` and `validation` only under `dispute`, both as arrays.

## Objective

After a refused fixer collection, the round's durable record names the refusal reason and keeps the rejected envelope. The lifecycle notices separate what the fixer claimed from what the tick collected. The fixer prompt states which keys and types each status accepts. No cap, gate or round accounting changes.

## Inputs (read these in your own context)

- `scripts/lib/reassessment.py`, `validate_fix_schema` and `inspect_fix_envelope`.
- `scripts/phat-controller.sh`, `pc_record_fixer_collection` and `pc_fix_collect_locked`.
- `scripts/tick.sh`, `fix_loop_drive` (the `fix_collected` event).
- `scripts/lib/lifecycle_events.py`, `emit`, `_agent_event` and `main`.
- `schemas/fix-envelope.json`, `schemas/state.yaml.json` (`fix_loop.collection`) and `schemas/attempt-ledger.json`.
- `templates/fixer-prompt.md`.
- `docs/tick-loop.md`, the fix loop and attempt ledger sections, and `docs/observability.md`, the fixer notices.
- `scripts/fixer-collection-refusal-reason-contract-smoke.sh`, the frozen test.
- Regression smokes: `scripts/fix-collect-contract-smoke.sh`, `scripts/fix-loop-contract-smoke.sh`, `scripts/fixer-role-contract-smoke.sh`, `scripts/fixer-role-follow-ups-contract-smoke.sh`, `scripts/fixer-envelope-contract-smoke.sh`, `scripts/attempt-ledger-contract-smoke.sh`, `scripts/catch-up-collapse-contract-smoke.sh`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/lib/reassessment.py`: when an envelope fails `schemas/fix-envelope.json`, `inspect_fix_envelope` returns a reason built by the grammar in Constraints, on both validator routes (the Python package and the CLI fallback). The `refused` or `missing` status it returns today is unchanged. An absent envelope file gives the fixed reason `no fix envelope was written` in place of the exception text, which carries the absolute path. The other refusal reasons keep their current text. Wrong dispatch, predates dispatch and unreadable JSON quote no envelope value. Missing failed criteria lists failed-criterion identifiers, which come from the recovery plan, not from the rejected envelope.
2. `scripts/phat-controller.sh`:
   - In `pc_fix_collect_locked`, when the collection status is `refused` or `missing` and `state/fixers/<stage>.json` is a regular file (not a symlink), copy its bytes to `state/uat/<stage>/fix/<round>/rejected-envelope.json` before the round ends. Copy, never move: the next `fix` still moves the original to `stale-envelope.json` as today.
   - `pc_record_fixer_collection` adds two keys to the `fixer_round` row: `reason` and `envelope`. `reason` is the collection's refusal reason when the tick did not collect a fixed, dispute or blocked result, and null otherwise. For an envelope refusal it is the reason from deliverable 1. For a candidate refused after a valid envelope, or a fixed envelope with no change, it is the existing refusal note passed through `redact_stage_paths`, with whitespace collapsed to single spaces and cut to 240 characters, as `fix_loop_record_decline` does. `envelope` is the repo-relative path of the retained copy, or null when none was kept. `outcome` keeps today's values: it records the status the envelope claimed, not what collection decided. A non-null `reason` may therefore sit beside `outcome: fixed`, when a valid `fixed` envelope's candidate is refused or changed nothing. A schema-refused envelope records `outcome: none`, as today.
   - On the tick-repair path, write the same two values into `.fix_loop.collection` as `reason` and `envelope`.
   - After every collection, on both paths, publish one `fixer_collected` lifecycle notice through `scripts/lib/lifecycle_events.py` (deliverable 4).
   - The chat path prints and journals the redacted reason where it prints the validator message today. The missing-envelope note still names the fixer log path.
3. `scripts/tick.sh`: the `fix_collected` event carries `reason` and `envelope` from `.fix_loop.collection`, null when absent.
4. `scripts/lib/lifecycle_events.py`:
   - A finished fixer whose fresh envelope status is fixed, dispute or blocked gets the summary `Fixer finished: claimed <status>; collection pending`. Its `result` stays the raw status. Other roles and the unknown case are unchanged.
   - A new `main` mode publishes the `fixer_collected` notice. The notice is keyed on stage, round and fixer start time and carries `stage`, `round`, `claimed`, `collected`, `reason`, `evidence` and `summary`. `claimed` is the envelope's status when it is fixed, dispute or blocked, else null. `collected` is the collection outcome: fixed, refused, dispute, blocked or none. `evidence` is the round directory. The summary has the form `Fixer round <N> collected: <collected>; the fixer claimed <claimed or nothing>`, with `; reason: <reason>` appended when there is a reason.
   - Do not add the kind to `scripts/lib/wakeups.py`: the notice is delivered by the lifecycle hook and wakes no chat.
5. `schemas/state.yaml.json`: `fix_loop.collection` accepts optional `reason` (string or null) and `envelope` (string or null).
6. `templates/fixer-prompt.md`: add the four lines in Constraints, each as its own line, after the line that begins `Use strings for criterion identifiers`.
7. `docs/tick-loop.md`: in the fix loop and attempt ledger text, describe the retained `rejected-envelope.json`, the `reason` and `envelope` keys and the `fixer_collected` notice.
8. `docs/observability.md`: where it lists the fixer notices, add `fixer_collected` and say that `fixer_finished` reports the fixer's claim.

## Constraints

Refusal reason grammar for a schema failure. The reason is the applicable clauses in table order, joined by `; ` (a semicolon and a space). It names only top-level keys that are plain names (below), the envelope's status when that status is one of the three allowed values, counts and the fixed phrases below. It never contains an envelope value, a quotation mark, a brace or a bracket.

| Order | Condition | Clause |
|---|---|---|
| 1 | Top-level keys not in the schema's `properties` | `unexpected keys: <keys>`, where `<keys>` lists the plain names and then, when any unknown key is not a plain name, `1 other key` or `<N> other keys` as its last item |
| 2 | `status` missing or not fixed, dispute or blocked | `status: expected fixed, dispute or blocked` |
| 3 | Keys present that the status's branch forbids | `not accepted with status <status>: <keys>` |
| 4 | Required keys absent: the fields every status requires (`stage_id`, `round`, `fixer_identity`, `started_from`, `status`) and those the status's branch requires | `missing keys: <keys>` |
| 5 | A key accepted for the status whose top-level JSON type differs from the schema | `<key>: expected <array, string, integer or object>`, one clause per key |
| 6 | Any other schema failure, such as a nested item, a length or a pattern | `<top-level key>: does not match schemas/fix-envelope.json` when the failing key is known, else `envelope does not match schemas/fix-envelope.json` |

The names in `<keys>` are sorted and joined by `, `. A plain name is made only of ASCII letters, digits, `_`, `.` or `-` and is 1 to 64 characters long. Any other unknown key, including an empty one, is counted and never quoted: an envelope whose only unknown key is `a"{` gives `unexpected keys: 1 other key`, and one with `result` and two such keys gives `unexpected keys: result, 2 other keys`. Clauses 3 to 6 name only keys from the schema. A key reported by clause 1 or 3 is not reported again by a later clause. Clause 6 applies only when clauses 1 to 5 found nothing.

The four prompt lines, verbatim:

```text
The tick checks the envelope against schemas/fix-envelope.json before it accepts the round. A key not listed for your status, or a value of another type, refuses the whole envelope and the round's work is not collected.
With `fixed`, write only stage_id, round, fixer_identity, started_from, status and criteria. Do not add notes, validation, disputes, blocked_reason or any other key.
With `dispute`, write only stage_id, round, fixer_identity, started_from, status and disputes, optionally with criteria, notes and validation. notes is an array of strings. validation is an array of objects, each with command and observed.
With `blocked`, write only stage_id, round, fixer_identity, started_from, status and blocked_reason.
```

- The reason recorded for a refused or missing envelope surfaces no envelope value. This covers the ledger rows, `state.yaml`, the journal, controller output, the tick log, lifecycle notices and escalations. Of the refused envelope, only `rejected-envelope.json` and the existing `stale-envelope.json` hold its values. A schema refusal uses only the grammar above; the other reasons are as Deliverables 1 and 2 state. What the collector prints and journals today for a valid `dispute` or `blocked` envelope, such as its claims, evidence and blocked reason, is unchanged.
- These cards add no failure-counting call: no new `budget_record_failure` call in `scripts/tick.sh` or anywhere else. Card 329 replaces the existing calls with a helper.
- Keep the prompt paragraph that ends `Never ask for approval.` immediately followed by the paragraph that begins `As your final action`. Stage 308's smoke pins that adjacency.
- Keep `fixer_finished`'s `result` as the raw envelope status. Stage 200's smoke, `scripts/lib/test-escalation-context.py` and `scripts/lib/test_wakeups.py` read it.
- Keep `fix_collected` and `fixer_round` outcome values, the round counter, `refs/autometta/fixes/<stage>/refused-<round>`, the stop reasons, caps, gates and the fixer log copy as they are today. Keys are only added.
- No change to `schemas/fix-envelope.json`, `scripts/lib/wakeups.py` or `schemas/attempt-ledger.json`. The ledger schema allows additional keys.
- Use existing dependencies only. The CLI fallback route must produce the same reason as the package route.

## Checks

- red: bash scripts/fixer-collection-refusal-reason-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/fixer-role-contract-smoke.sh
- green: bash scripts/fixer-role-follow-ups-contract-smoke.sh
- green: bash scripts/fixer-envelope-contract-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh
- green: bash scripts/catch-up-collapse-contract-smoke.sh

## Acceptance criteria

The verifier checks each criterion except those declared in `Operator criteria`. Failure of any criterion assigned to the verifier is a failure of the stage.

1. Both seats run every Check from the checkout root on the candidate and each exits 0. The first Check is the frozen test. Its four cases are the frozen coverage: (a) the exact reason for extra keys, `notes` as a string and as an array under `fixed`, `notes` as a string under `dispute` (the array type row), a nested extra key (clause 6 with its key), unknown keys that are not plain names (one with a quotation mark and a brace, one of 65 characters, beside named ones of 64 characters and with `.`, `-` and `_`), the same unsafe key alone, two clauses at once, a missing common field (`fixer_identity`), `round` as a string (the integer row) and an envelope never written, through both validator routes, plus a valid control, every reason within the character allowlist including `;`; (b) a refused round 1 and a fixed round 2 through the tick's own fire, covering the ledger rows, the retained envelope, the unchanged stale copy, the `fixer_collected` notices, a sentinel sweep and the state schema; (c) the `fixer_finished` claim label and the unchanged unknown summary; (d) the four prompt lines. The other Checks are regressions that are green on the base.
2. The verifier runs `git diff <dispatch-base-sha> -- scripts/phat-controller.sh scripts/lib/reassessment.py` with the recorded SHA. It traces the chat path of `pc_fix_collect_locked` and cites the lines where the redacted reason reaches stdout and the journal, where the envelope copy is made and why a symlinked or absent envelope is not copied. It also cites the reason recorded for a candidate refused after a valid envelope and for a fixed envelope with no change. Reject a path that writes a validator message to any surface. The grammar binds beyond the frozen cases: the verifier exercises by hand the rows no case freezes (the `string` and `object` type rows, clause 6 without a known key, and a missing status-specific key) and the other Deliverables. A Deliverables or grammar row that the candidate violates fails the stage when the verifier shows it with a reproducing command.
3. The verifier runs `git diff --stat <dispatch-base-sha>` and `git diff <dispatch-base-sha> -- docs/tick-loop.md schemas/state.yaml.json scripts/tick.sh scripts/lib/lifecycle_events.py templates/fixer-prompt.md`. Only the Path claims may change. Cite the documentation of the new keys and notice, and confirm that `wakeups.py`, `fix-envelope.json` and `attempt-ledger.json` are untouched.

The listed cases are the frozen coverage, not the whole of what binds. A violation of a Deliverable or a grammar row, shown with a reproducing command, fails the stage under criterion 2. Anything else the verifier finds goes in `additional_findings` as a proposed follow-up with its reproduction.

## Contract test

- **Test file:** `scripts/fixer-collection-refusal-reason-contract-smoke.sh`
- **Assertions digest:** `sha256:41c9a2fd4d0b7de74b546e9ec2807e1c3a8ebfc26fdb023c70ffb8f26b6a4cca`
- **Oracle proof:** At `69c2a725` the frozen test exits 1 in all four cases. (a) fails at `(a package extra-keys)`: the reason is the validator's own message, `Additional properties are not allowed ('limitations', 'result' were unexpected)`. Every other refused row also gets a validator message there, and the absent-envelope row would fail on `[Errno 2] No such file or directory` with the absolute path. (b) reaches collection and lands round 2, then fails because `fix_collected` round 1 has `outcome: refused` but no `reason` or `envelope`. (c) fails on the summary `Fixer finished: fixed`. (d) fails on the first missing prompt line. A scratch stand-in passed all four cases on both validator routes. Mutants were each caught: copying every envelope (b), moving instead of copying (b, stale copy), a reason on a collected round (b), relabelling the unknown summary (c), refusing a valid envelope (a), and, after the cold read, each single gate of the grammar against the stand-in, all in (a): naming every unknown key (unsafe-keys, the sentinel in the key's text), a 65-character name limit (unsafe-keys), joining clauses with a comma (two-clauses), requiring only the branch's keys (missing-common), dropping the integer type row (round-type), dropping the type clause (dispute-notes-string), dropping clause 6's key (nested) and always writing `keys` (unsafe-key-only). The same four base failures were seen in the Codex workspace seat (`codex sandbox -P :workspace`) on the base before the cold-read rows were added.
- **Residual risk:** The chat path of `fix-collect` and the candidate-check refusal are judged by criterion 2 from the diff, not by a frozen case. The reason is redacted at its source, so both paths inherit it. Case b's sweep includes the escalations directory, but no escalation is written when round 2 lands, so that part of the sweep is not exercised; card 328's tick case covers an escalation sweep for the referee.
- **Preparation receipt:** Harness card. Claims closure, base red, negative-case mutants and a regression rehearsal against a scratch stand-in were run by the author. The parent records the cold read, both seat replays and preparation usage.

## Out of scope

- Any change to the fix envelope schema, the round ceiling, the loop allowance, stop reasons, caps or gates.
- Wake-up policy for the new notice (`scripts/lib/wakeups.py`).
- Referee collection (card 328).
- P-20261211-a382, a Claude fixer fixture for the controller's `$(...)` capture. That is a different seam in `scripts/verifier-launch-hygiene-contract-smoke.sh`, and one card carries one digest.
- Rewriting historical ledger rows.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record the revision, command, exit status and last line of each. Check colours describe the base; every Check must exit 0 on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, an altered frozen block or a change outside Path claims fails acceptance.

## Family-specific notes

The frozen test needs the jsonschema CLI on PATH and a Python with the jsonschema and yaml packages (found as `python3` or under `brew --prefix jupyterlab`), as `scripts/fix-loop-contract-smoke.sh` does. It builds disposable subscribers and controller homes, and uses stub fixers. No network or provider access is needed.
