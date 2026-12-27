# Stage card 262: An escalation file states the facts a chat needs to triage

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/262-escalation-file-states-the-facts
- **Proposal:** P-20261127-2af6
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. One writer function gains four lines of derived text with exact markers, and the cases are exact, so medium worker effort and no frontier tier.
- **Open decisions:** none
- **Cold read:** GPT-6.2 Sol (Codex, read-only) on 11 December 2026, pooled with cards 262 to 271. Spend fallback: the usable-row rule is now on the card (no usable row gives `unavailable`, never `at least 0`; booleans, floats and strings are unread) and the oracle freezes null, string, boolean and no-usable-row fixtures. Card resolution: the card now names the tick's three built-in fallbacks and says configured globs give `unavailable` by design; the extra directories go to criterion 2. Malformed facts (minor): a partial pin is `not pinned`, a malformed criteria entry is `unavailable`, whitespace in names folds to one space; criterion 2 reads them. Timing (minor): a serial rerun decides the session-start hook's one-second check; no Check needs process inspection.

## Surfacing concern

An escalation for a failed, verifier_failed or stalled stage carries its summary, the worker envelope's status and notes, and the paths of the verifier artefact and the logs. It does not say which attempt failed or how many remain, where the failed work is pinned, what the stage has spent or which criteria failed. Every chat re-derives those from the card, `state/state.yaml`, the cost log and the artefact before it can decide anything, and a chat supervising several repos cannot triage from the file at all (P-20261127-2af6, evidence: the 27 November escalation for stage 194).

## Objective

When the harness writes an escalation for a stage in `failed`, `verifier_failed` or `stalled`, the file states, directly under its summary line, the attempt and the attempts left, the pin, the spend and the failing criteria, and says `unavailable` for any fact it cannot read. Every other part of the file, and every other kind of escalation, is unchanged.

## Inputs (read these in your own context)

- `scripts/escalations.sh`: `escalation_write` (the one writer) and `escalations_scan` (its caller for stage episodes)
- `scripts/alert-statuses.sh` (`AUTOMETTA_ALERT_STAGE_STATUSES`, the alert kinds)
- `scripts/lib/attempt_ledger.py`: `cost_rows` (the cost-log line reader to reuse; `total` and `sum_cost_rows` are not used, because they sum booleans and fail on a string)
- `scripts/lib/reassessment.py`: `field`, `failure_details` (card metadata reading and the word `unclassified`)
- `scripts/tick.sh`: `record_preservation_pin` (where `wip_branch`, `wip_commit` and `wip_worker_started_at` are written) and `recovery_attempt_available` (how the tick reads `Recovery attempt` and `Recovery attempts`)
- `schemas/verifier.json` (`criteria[]`: `id`, `name`, `verdict`, `failure_class`)
- Readers of the file: `scripts/hooks/session-start-escalations.sh` (`parse_escalation`), `scripts/lib/fleet_watch.py` (`flat_yaml`, `escalations`), `scripts/hooks/escalation-context.py`
- `docs/tick-loop.md`, section Escalations; `skills/autometta-escalations/SKILL.md`, step 2 of the procedure
- `scripts/escalation-file-facts-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/escalations.sh`, `escalation_write`: when the stage id is non-empty and the kind is one of `AUTOMETTA_ALERT_STAGE_STATUSES`, write the facts block below. Nothing else in the file changes. The block is worked out when the file is written; `escalations_scan` and its callers pass nothing new.
2. `docs/tick-loop.md`, section Escalations: name the four labels, where they come from, and that a fact that cannot be read is written `unavailable`, never as zero. Write each label literally on one line (`Attempt:`, `Pinned:`, `Spent:`, `Failed criteria:`).
3. `skills/autometta-escalations/SKILL.md`, step 2 ("Read each one, with its evidence"): one sentence saying the file states `Attempt:`, `Pinned:`, `Spent:` and `Failed criteria:` under the summary, so the chat reads them there and still checks current state before acting.

### Where the block goes

Directly after the summary line, separated from it by one blank line and followed by the existing content (the fix-loop admission line when there is one, then the detail, worker envelope, verifier artefact and evidence lines) exactly as today. The front matter keeps its four keys (`repo`, `stage`, `kind`, `created`) in that order and gains none. The summary stays the first non-blank body line, which `session-start-escalations.sh` shows as the headline. Front matter is left alone because `parse_escalation` and `flat_yaml` read it by key and a list of criteria is not a flat value.

### The facts block

Four facts, in this order, one line each, except that failing criteria add one line per criterion:

| Line | Written when | Source |
| --- | --- | --- |
| `Attempt: N of M, K left` | The stage's card has exactly one valid `Recovery attempt` line (N) and exactly one valid `Recovery attempts` line (M), each a positive integer of at most six digits. K is M minus N, and 0 when N is at least M. | The card: the stage row's `card` path when set, otherwise the first of `stage-cards/<stage>.md`, `docs/stages/<stage>.md` and `examples/self-host/<stage>.md` that exists, all under the repo root (the tick's built-in fallbacks, in its order). A card found only through a repo's configured `stage_card_globs` is not looked up and gives `unavailable`. This is the count the tick's retry gate and the fix loop's round limit read, and the one the orchestration chat advances for a repair. |
| `Attempt: unavailable` | No card, or either line missing, duplicated or not a valid number. No default is assumed. | |
| `Pinned: <wip_branch> at <wip_commit>` | The stage row has non-empty `wip_branch`, `wip_commit` and `wip_worker_started_at`, and `wip_worker_started_at` equals the row's `started_at`. | `state/state.yaml`, as `record_preservation_pin` writes it. |
| `Pinned: not pinned` | The row has no pin, only part of one (any of the three fields missing or empty), or its pin belongs to an earlier attempt (`wip_worker_started_at` differs from `started_at`; a requeue keeps the old pin on the row). | |
| `Pinned: unavailable` | The stage row cannot be read. | |
| `Spent: T tokens` | Every cost-log row for the stage has a usable `total_tokens`: a JSON integer of 0 or more (not a boolean, float, string or null). T is their sum across every role and attempt. | `state/cost-log.jsonl`, rows whose `stage_id` is the stage, read with `attempt_ledger.py cost_rows` (lines that are not JSON objects are skipped and are not rows). Never the stage row's `tokens` field. |
| `Spent: at least T tokens` | At least one row for the stage is usable and at least one is not (its `total_tokens` is missing, null, a boolean, a float or a string). T is the sum of the usable rows. | |
| `Spent: unavailable` | No cost log, no row for the stage, no usable row for the stage (never `at least 0 tokens`), or the log cannot be read. | |
| `Failed criteria:` then one `- <id> <class>: <name>` line per criterion | The verifier artefact parses as JSON and its `criteria` is an array with at least one criterion whose `verdict` is `FAIL` or `NOT JUDGED`. `<class>` is the criterion's `failure_class`, `unclassified` when a `FAIL` has none, and `not judged` for a `NOT JUDGED` criterion. Criteria are listed in artefact order. `PASS` and `OPERATOR` criteria are not listed. Evidence text is not copied. Any run of whitespace in a name, newlines included, is written as one space, so each criterion stays on one line. | The artefact the writer already resolves: the row's `verifier_artefact`, otherwise `state/verifiers/<stage>.json`. |
| `Failed criteria: none` | The artefact's `criteria` array has no `FAIL` or `NOT JUDGED` criterion. | |
| `Failed criteria: no verifier artefact` | The artefact file does not exist. | |
| `Failed criteria: unavailable` | The file exists but is not JSON, has no `criteria` array, or an entry of that array is not an object with an `id` and a `name`. | |

## Constraints

Path claims: `scripts/escalations.sh`, `docs/tick-loop.md`, `skills/autometta-escalations/SKILL.md`.

- `scripts/tick.sh` does not change. `escalations_scan` already runs after the tick's transitions and pins in the same turn, so every fact is on disk when the file is written. `scripts/phat-controller.sh` does not change; its `controller-blocking` and `controller-nonblocking` files get no block because their kind is not an alert status.
- A fact that cannot be read never stops the file being written and never makes `escalations_scan` or `escalation_write` exit non-zero. Each fact falls back to its own marker on its own; a failure in one does not blank the others. No fact is ever written as a guessed zero or a default.
- Halt escalations (`kind: halted`) and controller escalations are byte-for-byte as today apart from their timestamps.
- Existing content keeps its text and its order: front matter keys, summary, admission line, detail, `Worker envelope:` with `status:` and `notes:`, `Verifier artefact:`, `Evidence:`. The file name, the episode ledger, `list`, `show` and `ack` are unchanged.
- Do not add a front matter key, and do not start a facts line with `repo:`, `stage:`, `kind:` or `created:`: `flat_yaml` reads every `key: value` line in the file, first one wins, and `stacked-start-contract-smoke.sh` greps for the exact line `stage: "<id>"`.
- Reuse `attempt_ledger.py cost_rows` to read the cost log rather than parsing lines again, and apply the usable-row rule above to what it yields; adding nothing to that file is the expectation. If it truly has to change, stop and say so in the envelope: it is not in the Path claims.
- The file is written once per episode, so `escalation-context.py`'s per-file digest still changes only when a new file appears.
- In `docs/tick-loop.md`, keep the new text inside the Escalations section, before the next `###` heading.
- British English, no em dashes, none of the repo's banned words.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). Four of them read a claimed file: `retry-after-reap-smoke.sh`, `commit-run-summary-contract-smoke.sh` and `budget-fail-closed-smoke.sh` run `escalations.sh`, and `escalations-and-yolo-guidance-contract-smoke.sh` reads the escalations skill. They are not Checks; the verifier confirms their first failures are unchanged.

## Checks

- red: bash scripts/escalation-file-facts-contract-smoke.sh
- green: bash scripts/escalations-smoke.sh
- green: bash scripts/session-start-escalations-smoke.sh
- green: python3 scripts/lib/test-escalation-context.py
- green: bash scripts/fleet-watch-smoke.sh
- green: bash scripts/tick-loop-signals-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh
- green: bash scripts/collect-missing-failure-class-contract-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/tui-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/operator-guidance-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's nine cases are the whole of its coverage.
   - `attempt`: the card's `Recovery attempt` 3 of 10 gives `Attempt: 3 of 10, 7 left` while the attempt ledger, the wip ref and `verifier_attempts` all say otherwise; 10 of 10 gives `0 left`.
   - `attempt_unavailable`: no card, and a card with no `Recovery attempts` line, each give `Attempt: unavailable`.
   - `pinned`: a pin recorded for this attempt gives `Pinned: <wip_branch> at <wip_commit>`.
   - `not_pinned`: an earlier attempt's pin left on the row, and no pin at all, each give `Pinned: not pinned`.
   - `spent`: two usable rows plus a null, a string and a boolean row give `Spent: at least 1500000 tokens` and not the row's `tokens`; fully usable rows give the exact sum; a stage whose only row has no token count, and a stage with no rows, each give `Spent: unavailable`.
   - `criteria`: `FAIL` with and without a class and `NOT JUDGED` are listed with `implementation`, `unclassified` and `not judged`, `PASS` and evidence are not; no artefact, an artefact with no `criteria` array, and one that is not JSON give their markers.
   - `layout`: the whole body of one verifier_failed file matches the grammar, block between summary and admission line; the front matter has exactly its four keys.
   - `other_kinds`: halt and controller escalations carry no facts line and the halt body is unchanged.
   - `docs`: the tick-loop Escalations section names the four labels and `unavailable`; the escalations skill names the four labels.
2. The independent verifier confirms from the diff against the recorded dispatch base that no file outside the Path claims changed and that `scripts/tick.sh`, `scripts/phat-controller.sh` and `scripts/lib/attempt_ledger.py` are untouched. It reads the code for what the oracle does not freeze: the rows `Pinned: unavailable` and `Failed criteria: none`, the card lookup through `docs/stages/` and `examples/self-host/`, a partial pin, a malformed `criteria` entry, whitespace folding in names, and the rule that one fact's failure leaves the others standing. It runs `bash scripts/retry-after-reap-smoke.sh`, `bash scripts/commit-run-summary-contract-smoke.sh`, `bash scripts/budget-fail-closed-smoke.sh` and `bash scripts/escalations-and-yolo-guidance-contract-smoke.sh` to confirm each first failure is unchanged from base. It reads Deliverables 2 and 3 against the code and fails the stage on a statement the code contradicts. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/escalation-file-facts-contract-smoke.sh`
- **Assertions digest:** `sha256:d9f5b27c4c21a007bf944209dbae798193db191ca95536f590330aa8bd86c74d`
- **Oracle proof:** On dev `08131bb` with `AUTOMETTA_HOME` exported to a temporary directory, each case run alone: `attempt` exits 1 at "missing line [Attempt: 3 of 10, 7 left]" with no facts line in the file; `attempt_unavailable` at "missing line [Attempt: unavailable]" (no card); `pinned` at "missing line [Pinned: wip/31-verdict-attempt-1 at <sha>]"; `not_pinned` at "missing line [Pinned: not pinned]" (earlier attempt's pin); `spent` at "missing line [Spent: at least 1500000 tokens]" (re-proved after the cold read added the string, boolean and no-usable-row fixtures); `criteria` at "missing line [Failed criteria:]"; `layout` at the body diff, whose only difference is the eight missing block lines between summary and admission line, so the expected rest of the body is today's layout; `docs` at "the tick-loop Escalations section does not name [Attempt:]". `other_kinds` passes, as a regression guard should. Every red reached the scan: six files were written in each run (four stages, one halt, one controller note). Positive control: a stand-in of about eighty lines in `scripts/escalations.sh` plus the two doc sentences, in a scratch copy outside the repo, passes all nine cases, and every Check above is green against it with the four known reds' first failures unchanged. Mutants of the stand-in: ignoring `wip_worker_started_at` fails `not_pinned`; treating unread cost rows as read, no rows as zero, summing a boolean as 1, writing `at least 0 tokens` when no row is usable, or reusing `attempt_ledger.py total` (which fails on the string row and so writes `unavailable`) fails `spent`; reading a missing `criteria` array as empty fails `criteria`; defaulting a missing `Recovery attempts` to 10 fails `attempt_unavailable`; counting attempts from another source fails `attempt`; writing the block for every kind fails `other_kinds`; putting the block after the admission line fails `layout`.

## Out of scope

Showing the facts anywhere else (the session-start hook headline, the fleet watcher, the TUI, the dashboard). Changing the attempt ledger, the cost log or the verifier schema. Back-filling facts into escalation files already written. Verifying that the wip ref still exists in git (the state record is the source). Cost in USD. Changing which statuses escalate.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and use temporary directories; the oracle takes about ten seconds. No Check needs host process inspection. `session-start-escalations-smoke.sh` holds the hook to under one second over 100 files; this card does not change the hook, so a red there at "the hook took ...s on 100 escalations, limit 1s" is decided by a serial rerun on an idle host and, if it persists, judged as unchanged from base when the base gives the same red. The oracle sources `scripts/escalations.sh` with `IFS=$'\n\t'`, as `escalations-smoke.sh` does, so `"${AUTOMETTA_ALERT_STAGE_STATUSES[*]}"` joins the statuses with newlines, not spaces: test membership by looping over `"${AUTOMETTA_ALERT_STAGE_STATUSES[@]}"` (`docs/lessons.md`, gotcha 12). `escalation_write` runs in a subshell and its body is one redirected `{ ... } > "$tmp" || return 1` group, so a failing command inside it loses the whole file; compute the facts so that every failure ends in its marker. The fixture repo is a real git repository with the wip refs present, so an implementation that also checks the ref is not penalised.

The dashboard and the TUI show "attempt N/10" from the attempt ledger's worker starts (card 207a). The escalation deliberately uses the card's `Recovery attempt` instead, because that is the count the tick and the fix loop enforce and it includes repairs made without a worker dispatch; the two can differ, and the oracle's `attempt` case is built so they do.

## Amendment, 18 December 2026

Card 334 (P-20261213-946a and P-20261214-aea4, approved by the operator on 18 December) makes an escalation show the effective recovery default when a card's metadata is absent, and flag a card attempt counter that differs from the recorded worker starts. This smoke pinned the earlier display in two cases, so the orchestrator re-pinned both in the commit that added card 334, with the operator's approval ("yes amend both 262 cases and accept both tmux forms"). `attempt-unavailable`: fixture `34-garbled`, which has `Recovery attempt: 2` and no `Recovery attempts` line, now expects `Attempt: 2 of 10, 8 left (default limit)` in place of `Attempt: unavailable`; the no-card fixture `33-bare` still expects `Attempt: unavailable`. `layout`: the exact body for `31-verdict` now has `Worker starts: 2 recorded, card says attempt 3` directly after the `Attempt:` line. Deliverable 1 above and the Oracle proof describe the display as it was when this card landed. No other assertion changed. Previous digest `sha256:90573280c0820686c39a178efa2884bcf608a492e32fbd99597325fee0640317`; new digest `sha256:d9f5b27c4c21a007bf944209dbae798193db191ca95536f590330aa8bd86c74d`. On the batch base `69c2a725` the two re-pinned cases are red and the other seven green. Against a scratch stand-in of card 334 all nine cases pass.
