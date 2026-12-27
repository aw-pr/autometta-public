# Stage card 207: Every attempt and the stage's total tokens are on record

## Metadata

- **Authored:** 2026-11-30
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/207-attempt-ledger
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 2
- **Depends on:** 200a-fix-collect
- **Dispatch:** serial
- **Pairing rationale:** The record is written from six places on the harness's own path (agent registration, the verdict, the landing commit, the requeue, the reassessment and the fixer collection), and every one of them must be unable to change a stage decision, so the worker sits at the frontier-reasoning tier: GPT Sol workers under a Claude verifier have the best first-pass record in the fleet's cost logs. High effort because the landing commit's trailer block and the fact ledger are touched. Opus 5.5 at high because the verifier has to read the diff for any path where a ledger write can stall the tick, lose history or gate a landing, and has to drive the two verbs the frozen test does not reach.
- **Open decisions:** none
- **Cold read:** Codex GPT-6.1 Sol, read-only, 30 November 2026, cards 207, 207a, 203 and 205 with their tests together. Folded in: one per-stage record shared with 201 and 202; verdict before landed; no trailer on an already-committed candidate (case land-committed); start keys on pid and started_at; S4 wording; detail-pane-only TUI checks; tag-stripped web checks; named sort and expand interactions and viewports; closed docs and code-path cases; tests confined to their own TMPDIR and HOME.

## Surfacing concern

The operator, 30 November 2026: "we need to log retries somewhere if we dont already and show them in the web dash and tui." Later the same day: "we also need total tokens at the end of each card and show it on the dashes and for audit."

This card is the record half of the draft `drafts/207-attempts-on-the-dashboard.md`, split on 30 November 2026; card 207a is the display half and depends on this one.

Checked against 0f61f04. A landing commit carries the Orchestrator, Worker and Verifier trailers and two `Co-Authored-By` lines (the trailer block in `_process_verifier_artefact`, `scripts/tick.sh`) and no token figure. `facts_record_landing` writes only `verified-by` and repair relations, nothing for spend. The data to total exists: `state/cost-log.jsonl` is append-only, survives a requeue, carries cache-inclusive `total_tokens` and `cost_usd_est` per dispatched role, and the verifier's own row is written (`costlog_emit_verifier`) before `settle_verifier_verdict` lands the stage.

Attempts are recorded in pieces, and none answers "what happened on attempt n": the card's `Recovery attempt` line advances only on a `repair` route, so a plain requeue repeats it; cost rows carry no attempt number or failure class; `state/uat/<stage>/verification-history/` is written only for a FAIL, one hash-named file per verdict with no order; `wip/<stage>-attempt-N` refs name a commit and nothing else; lifecycle events expire. `verifier_attempts` in `state/state.yaml` is not a retry count: it counts verifier dispatches against a cap of 3 and a requeue resets it.

Cards 200 and 200a add a fixer. A fixer round is counted on the stage's `fixer_round` and never raises `Recovery attempt` (200a, Constraints), and its spend is a cost row with `role` `fixer` and result `pass`, `partial`, `fail` or `stalled` (200a, Deliverable 1). Without a record of its own a fixer round would vanish from any attempt count, so the ledger records it as its own event.

`docs/proposals/fix-loop.md` proposes a second per-stage file, `fix-loop.jsonl`. This card builds the one record instead: `state/uat/<stage-id>/attempts.jsonl` is the only per-stage event log, and cards 201 and 202 append their own events to it.

Preparation was cut to the cheap checks (`memory/feedback-card-preparation-cost.md`): no code map, no reference implementation. The cold read by the other family has not yet been run.

## Objective

Every worker start, verifier start, verdict, requeue, reassessment and fixer round leaves one ordered, append-only line in `state/uat/<stage-id>/attempts.jsonl` that survives a requeue. A landed stage carries its total cache-inclusive tokens and estimated cost across every attempt and fixer round in its landing commit's trailers, in a `measured` fact in the same commit, and in a `landed` ledger line. The aggregator carries the derived figures on each stage row and for the current run, for card 207a to display. A command rebuilds the record from the cost log for stages that ran before the ledger existed.

### Design settled in this card

1. **The line.** One JSON object per line. Common fields: `v` (1); `seq` (the line's 1-based position among complete lines); `ts` (UTC, `YYYY-MM-DDTHH:MM:SSZ`, when written); `stage`; `event`; `attempt` (the number of `worker_started` lines at or before this one, 0 before any, so a fixer round or a requeue never advances it); `source` (`live` or `backfill`); `key` (a stable identity: an append whose `key` is already in the file writes nothing and exits 0). This file is the only per-stage event log: cards 201 and 202 append their own event types to it, under the same common fields, `v` and `key` rule, and write no other per-stage log. The seven types below are the ones this card writes; `schemas/attempt-ledger.json` leaves `additionalProperties` open, and an `event` value it does not know, so a later card's lines validate and every reader here skips a type it does not know rather than refusing the file.

   | `event` | Written by | Fields | `key` |
   |---|---|---|---|
   | `worker_started` | `scripts/register-agent.sh`, role `worker` | `identity`, `family`, `pid`, `started_at` (the registry entry's) | `worker_started:<pid>:<started_at>`, so a later start under a reused pid appends its own line |
   | `verifier_started` | `scripts/register-agent.sh`, role `verifier` | as above | `verifier_started:<pid>:<started_at>` |
   | `verdict` | `settle_verifier_verdict` in `scripts/tick.sh`, when it consumes the artefact, before `_process_verifier_artefact` lands or fails the stage | `verdict` (`PASS` or `FAIL`), `verifier` (identity), `failed` (a list of `{id, failure_class, defect_class, breaks}` for each criterion whose `verdict` is not `PASS`, read through `failure_details` in `scripts/lib/reassessment.py`), `report_sha256` | `verdict:<report_sha256>` |
   | `requeued` | `scripts/requeue-stage.sh`, not with `--worktree-only` | `by` (`AUTOMETTA_ACTOR`, else `unknown`) | `requeued:<ts>:<pid of the script>` |
   | `reassessed` | `pc_reassessment` in `scripts/phat-controller.sh`, after the state write that arms the stage | `by`, `route`, `candidate`, `fixer_round` (from the decision, null when absent) | `reassessed:<sha256 of the decision file>` |
   | `fixer_round` | `fix-collect` in `scripts/phat-controller.sh`, on every outcome, after the spend is accounted | `round` (the stage's `fixer_round`), `fixer` (`fixer_identity`), `started_at` (`fixer_started_at`), `outcome` (`fixed`, `dispute`, `blocked` or `none` for no valid envelope), `result` (the `fixer` cost row's result), `candidate` (the collected commit or null), `accepted` (true only when `fix-collect` exits 0) | `fixer_round:<round>:<started_at>` |
   | `landed` | `_process_verifier_artefact`, once the landing commit exists; on a PASS it is the last line, after the `verdict` | `commit`, `via` (`tick` or `backfill`), `total_tokens`, `cost_usd_est`, `attempts`, `fixer_rounds`, `by_role`, `unread_rows`, `unpriced_rows` | `landed:<commit>` |

   A line holds identities, hashes, counts and times only: no log text, no token or credential, no absolute path. Every verifier registration writes a `verifier_started` line, a panel member's (`AUTOMETTA_PANEL_MEMBER=1`) and the panel parent's included, each under its own pid. A role `fixer` or `controller` registration writes no line; the fixer's round is the `fixer_round` line.
2. **Attempts used** means the number of worker dispatches: `worker_started` lines in the ledger, and worker cost rows in the stage total. The card's `Recovery attempt` line is not used for it, because it repeats on a plain requeue. The ceiling is the card's `Recovery attempts` line, read from the stage row's `card` path, else `stage-cards/<stage-id>.md`; with no card or no line it is null, never a guess.
3. **The stage total.** `attempt_ledger.py total <repo> <stage>` sums every `state/cost-log.jsonl` row whose `stage_id` is the stage, across every attempt, requeue and fixer round, and prints `{tokens, cost_usd_est, attempts, fixer_rounds, by_role, unread_rows, unpriced_rows}`: `tokens` sums non-null `total_tokens` (cache-inclusive); `cost_usd_est` sums non-null `cost_usd_est`, null when no row has one; `attempts` counts `worker` rows; `fixer_rounds` counts `fixer` rows; `by_role` maps each row's `role` string to its token sum, so a `fixer` row is its own key; `unread_rows` counts rows with a null `total_tokens`; `unpriced_rows` counts rows with a null `cost_usd_est`. The cost log is the source; the total is dispatch spend only, and `autometta prep-usage` receipts are excluded, because nothing attributes a session receipt to one stage.
4. **The landing figures.** `attempt_ledger.py trailers <repo> <stage>` prints the trailer lines, and a landing commit the tick creates (the commit of the worker's uncommitted diff in `_process_verifier_artefact`) carries exactly them after the existing five lines:
   - `Autometta-Tokens: <tokens> (<a> attempts)`, with `attempt` singular for 1, then `, <f> fixer rounds` (`round` for 1) only when `fixer_rounds` is above 0, then `, <u> unread` only when `unread_rows` is above 0, in which case a `+` follows the figure: `Autometta-Tokens: 4200000+ (3 attempts, 1 fixer round, 1 unread)`.
   - `Autometta-Cost-Est: <usd, two decimals> USD`, only when some row has a cost; when `unpriced_rows` is above 0 a `+` follows the figure and ` (<p> unpriced)` the unit: `Autometta-Cost-Est: 3.00+ USD (2 unpriced)`.
   - Tokens are a plain integer. A stage with no cost rows gets neither line.

   A candidate that is already committed when it lands (a reassessed or `fix-collect` candidate, which `_process_verifier_artefact` finds with no diff to commit) is never amended or rewritten and gets no trailer: its total goes on the `landed` line, and its `measured` lines are appended to the FAIL spool, `state/facts-pending.jsonl`, which the next landing commit drains into `memory/facts.jsonl` as it already does.

   For a commit the tick creates, `facts_record_landing` writes, into the same commit and through `facts_append` as every fact is, a `measured` line with subject the stage id, object `total_tokens=<the trailer's figure, + included>` and source `state/cost-log.jsonl`, and a second with object `cost_usd_est=<the trailer's figure, + included>` when the cost line exists. `measured` is already in `schemas/fact-ledger.json`. The ledger's `landed` line carries the same figures. A failure to write any one of the three leaves the others and the landing as they would have been.
5. **What survives.** The ledger is never truncated, rewritten or deleted by any script, including `scripts/requeue-stage.sh`, the retention sweep and `scripts/escalations.sh`. A write never stops a caller: a failed append is logged and the caller carries on, as `recovery_report.py observe` is handled in `settle_verifier_verdict`. A line that does not parse, such as a torn final line, is skipped by every reader and does not count towards `seq`, and the next append starts on a new line.
6. **The derived figures.** `attempt_ledger.py summarise <repo> <stage>...` prints one JSON object keyed by stage id, each `{attempts_ledger, stage_totals}`, in one process for every named stage. `attempts_ledger` is null when the stage has no ledger, else `{source, attempts, ceiling, fixer_rounds, sequence, landed}`: `source` is `backfill` when any line is, else `live`; `sequence` is the verdicts in order as an array of `"P"` and `"F"`; `landed` is the last `landed` line's `{commit, total_tokens, cost_usd_est, unread_rows, unpriced_rows}` or null. `stage_totals` is design item 3's object, null when the stage has no cost rows. `scripts/aggregate-dashboard.sh` makes one `summarise` call per repo and puts both keys on each stage row, and `run_totals` on `current_run`: `{stages, attempts, fixer_rounds, tokens, cost_usd_est, unread_rows, unpriced_rows}` summed over the run's stages that have `stage_totals` (`cost_usd_est` null when none is priced). Card 207a renders these keys and computes no figure of its own.
7. **Backfill.** `scripts/attempts.sh backfill <repo> [<stage>] [--write]` rebuilds lines from `state/cost-log.jsonl` alone, for stages that have cost rows and no ledger. In file order: a `worker` row gives `worker_started`, a `verifier` row gives `verifier_started` and, for result `pass` or `fail`, a `verdict` (`PASS` or `FAIL`, `failed` and `report_sha256` null), a `fixer` row gives `fixer_round` (`round` by order, `outcome` and `accepted` null, `result` from the row); fields a row cannot supply are null. A stage whose `state/state.yaml` status is `completed` ends with a `landed` line carrying its recorded `commit` (null when absent), `via` `backfill` and design item 3's total. Every line carries `"source": "backfill"`. Without `--write` it prints the lines as JSON, one per line, each with its `stage`, and writes nothing; with `--write` it creates the ledger of each stage that has none and never appends to an existing one, so a second run writes nothing.

## Inputs (read these in your own context)

- `stage-cards/207a-attempts-display.md` (what the display reads; do not implement it)
- `docs/cost-log.md` (Schema), `docs/dispatch-contract.md` (the attribution and trailer rules), `docs/fact-ledger.md`, `schemas/fact-ledger.json`
- `scripts/tick.sh`: `settle_verifier_verdict`, `_process_verifier_artefact` (the trailer block), `facts_record_landing`, `facts_line`, `facts_append`
- `scripts/register-agent.sh`
- `scripts/requeue-stage.sh`
- `scripts/lib/reassessment.py` (`failure_details`)
- `scripts/phat-controller.sh`: `pc_reassessment` and the `fix-collect` verb card 200a adds
- `stage-cards/200a-fix-collect.md` (the `fixer` cost row, its results and the outcomes of `fix-collect`)
- `scripts/aggregate-dashboard.sh` (where stage rows and `current_run` are built)
- `bin/autometta` (how a verb reaches a script)
- `docs/observability.md`, `docs/dashboard.md` (the Schema section), `docs/proposals/fix-loop.md` (The record)
- `scripts/local-route-smoke.sh` (the landing fixture the frozen test copies), `scripts/requeue-reset-smoke.sh`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/lib/attempt_ledger.py` (new): `append`, `read`, `summarise`, `total`, `trailers` and `backfill`, each a function and a command-line subcommand (`python3 scripts/lib/attempt_ledger.py <subcommand> <repo> ...`). `append <repo> <stage> <event-json>` takes `event`, the event's fields and `key` from the JSON, fills the other common fields, applies the `key` rule and writes the line in one write; `read <repo> <stage>` prints the lines that parse, one per line.
2. `schemas/attempt-ledger.json` (new): the common fields and the seven event types, `additionalProperties` open.
3. `scripts/register-agent.sh`: a `worker_started` or `verifier_started` line after the registry entry is written, for roles `worker` and `verifier`, with the stage id taken from the card's file name, as `verifier_exit_wake.py` is given it.
4. `scripts/tick.sh`: the `verdict` line in `settle_verifier_verdict`; the trailer lines and the `landed` line in `_process_verifier_artefact`; the `measured` lines in `facts_record_landing`.
5. `scripts/requeue-stage.sh`: the `requeued` line; never removes `attempts.jsonl`.
6. `scripts/phat-controller.sh`: the `reassessed` line in `pc_reassessment` and the `fixer_round` line in `fix-collect`; a verb `attempts` forwarding to `scripts/attempts.sh`.
7. `scripts/attempts.sh` (new): `show <repo> <stage>` prints the stage's lines as a table followed by its total; `backfill` as in design item 7.
8. `bin/autometta`: `autometta attempts` reaches `scripts/attempts.sh`.
9. `scripts/aggregate-dashboard.sh`: design item 6.
10. Docs. `docs/observability.md`: the ledger, its events and keys. `docs/cost-log.md`: the cost log is not the attempt record; the stage total, what it sums and that it excludes `prep-usage` receipts. `docs/dispatch-contract.md`: the two trailers, that only a commit the tick creates carries them, and `git log --format='%(trailers:key=Autometta-Tokens,valueonly)'`. `docs/fact-ledger.md`: the `total_tokens` and `cost_usd_est` objects of `measured`, the trailing `+`, and the spool on the already-committed path. `docs/dashboard.md`: `attempts_ledger`, `stage_totals` and `run_totals`. `docs/proposals/fix-loop.md`: the section "The record" names `attempts.jsonl` as the only per-stage event log, which cards 201 and 202 append to, in place of `fix-loop.jsonl`.
11. `scripts/attempt-ledger-contract-smoke.sh`: the frozen test, authored by the orchestrator before dispatch. The worker makes it pass and does not edit its frozen block.

## Constraints

No stage's behaviour changes: every ledger, trailer and fact write happens after the decision it records and is never a condition of it, and no stage decision reads the ledger. No new daemon, database or service. Append-only: no code path truncates, rewrites or deletes `attempts.jsonl`. `schemas/state.yaml.json` and `schemas/fact-ledger.json` are unchanged; nothing is added to `state/state.yaml`. The `Recovery attempt` rules in `scripts/lib/reassessment.py` and the `fixer_round` rules of cards 200 and 200a are unchanged. The existing `Co-Authored-By` and `Autometta-Orchestrator`, `-Worker` and `-Verifier` trailers are unchanged in content and order. `verifier_attempts` and `verifier_attempt_cap` on the aggregator's output are unchanged. The aggregator makes one `attempt_ledger.py` call per repo, not one per stage. A requeue still zeroes the counters it zeroes today. British English, no em dashes, repo-relative paths in committed material. Nothing here is specific to Claude or Codex.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/attempt-ledger-contract-smoke.sh` and it exits 0. Baseline: red on 30 November 2026 at 0f61f04, as recorded under Contract test; BASELINE-PENDING for a rerun once cards 200 and 200a have landed. Fifteen cases, each runnable alone with `bash scripts/attempt-ledger-contract-smoke.sh <case>`, against throwaway repos:
   - `register`: registering a worker and then a verifier appends `worker_started` and `verifier_started` with `seq` 1 and 2, `attempt` 1, the identity and `source` `live`; registering the same pid a second later appends a second `worker_started` with `attempt` 2 and its own key; no line holds an absolute path.
   - `verdict`: `settle_verifier_verdict` on a FAIL artefact appends one `verdict` FAIL line listing the failed criterion with its `failure_class` and the artefact's sha256; settling the same artefact again appends nothing; the stage reads `verifier_failed`.
   - `land-trailer`: a PASS landing through `settle_verifier_verdict` over a fixture of three worker rows (one total-only, with a null `cost_usd_est`), three verifier rows (one with a null `total_tokens` and cost), one `fixer` row and another stage's row makes a commit whose message holds `Autometta-Tokens: 4200000+ (3 attempts, 1 fixer round, 1 unread)` and `Autometta-Cost-Est: 3.00+ USD (2 unpriced)`.
   - `land-kept`: the same landing keeps the worker as author, the two `Co-Authored-By` lines and the three `Autometta-*` role trailers.
   - `land-fact`: the landing commit's `memory/facts.jsonl` holds `measured` lines with objects `total_tokens=4200000+` and `cost_usd_est=3.00+` for the stage.
   - `land-ledger`: the ledger ends with a `landed` line whose `commit` is the landing commit, with `total_tokens` 4200000, `attempts` 3, `fixer_rounds` 1, `unread_rows` 1 and `by_role` keys `worker`, `verifier` and `fixer`.
   - `land-unwritable`: with the ledger path unwritable the landing commit is still made, carries the token trailer, and the stage reads `completed`.
   - `land-committed`: a candidate already committed in the run worktree lands unchanged, with no token trailer anywhere on `dev`; the ledger ends with a `landed` line carrying the candidate and `total_tokens` 4200000; `state/facts-pending.jsonl` holds the `measured` line `total_tokens=4200000+`.
   - `requeue`: `scripts/requeue-stage.sh` leaves the ledger byte-identical up to one appended `requeued` line whose `by` is `AUTOMETTA_ACTOR`.
   - `requeue-reset`: the same requeue still zeroes `verifier_attempts` and the token counters.
   - `torn`: a ledger with a torn final line reads as its complete lines, the next append is a new, parseable line with the next `seq`, and a second append with the same `key` writes nothing.
   - `summarise`: one call over three stages returns, for a stage with lines F, F, P, three worker starts and one fixer round under a card reading `Recovery attempts` 10, `attempts` 3, `ceiling` 10, `fixer_rounds` 1 and `sequence` `["F","F","P"]`, the fixer round leaving `attempt` at 3; for a stage with a ledger and no card, `ceiling` null; for a stage with neither ledger nor cost rows, both keys null.
   - `aggregate`: `scripts/aggregate-dashboard.sh --repo` puts `attempts_ledger` and `stage_totals` on the stage rows and `run_totals` on `current_run`, and `verifier_attempts` and `verifier_attempt_cap` read as before.
   - `trailers-clean`: `trailers` over one worker and one verifier row prints exactly `Autometta-Tokens: 1300000 (1 attempt)` and `Autometta-Cost-Est: 1.30 USD`, and over a stage with no rows prints nothing.
   - `backfill`: over a completed stage's cost rows, the dry run prints `worker_started`, `verifier_started`, `verdict` (F, F, P, with no verdict for an `aborted` verifier row), `fixer_round` and a final `landed` line carrying the recorded commit, all `source` `backfill`, and writes nothing; `--write` creates the ledger; a second `--write` leaves it byte-identical; a stage that already has a ledger is not touched.
2. Both seats run these regressions, one at a time, with `AUTOMETTA_HOME="$(mktemp -d)"` set and with `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH"` where the default `python3` lacks `jsonschema`, and each exits 0. Baseline at 0f61f04 on 30 November 2026, each exit 0: `bash scripts/local-route-smoke.sh` (19 seconds), `bash scripts/requeue-reset-smoke.sh` (1), `bash scripts/reassessment-smoke.sh` (34), `bash scripts/phat-controller-smoke.sh` (13), `bash scripts/cost-log-smoke.sh` (1), `bash scripts/aggregate-perf-smoke.sh` (3), `bash scripts/tui-smoke.sh` (21), `bash scripts/dashboard-interaction-smoke.sh` (under 1). BASELINE-PENDING, because cards 200 and 200a create them: `bash scripts/fixer-role-contract-smoke.sh`, `bash scripts/fix-collect-contract-smoke.sh`. Two are red on the base for reasons unrelated to this card and are not criteria: `bash scripts/escalations-smoke.sh` exits 1 in 4 seconds with `FAIL: 159-escalations-reach-the-operator: the scan changed process_repo's return code (got 0, expected 1)` (P-20261130-51de), and `bash scripts/state-branch-smoke.sh` exits 1 in 10 seconds, twice, with `FAIL: the tick wrote state.yaml (the stalled stage was recorded) (expected stalled, got in_progress)`. The worker leaves both files untouched; the verifier runs each on the dispatch base and on the run tree and confirms the same first `FAIL` line and no new one.
3. Verifier judgement, with fixtures of its own. Baseline: not applicable. The verifier checks each case and fails the stage on any:
   - (a) `reassess` that arms a stage, on a fixture of the verifier's own or the accepted case of `scripts/reassessment-smoke.sh`, appends exactly one `reassessed` line with the decision's `route` and `candidate`; a refused `reassess` appends none.
   - (b) `fix-collect`, on a stage built as `scripts/fix-collect-contract-smoke.sh` builds its `c-fixed`, `e-dispute` and `e-none` cases, appends one `fixer_round` line each, with `outcome` `fixed` and `accepted` true, `dispute` and false, and `none` and false, and `attempt` equal to the line before it.
   - (c) Reading the diff, the verifier confirms for each ledger, trailer and fact call it adds, in `scripts/register-agent.sh` (after the registry entry is written), `settle_verifier_verdict`, `_process_verifier_artefact`, `facts_record_landing`, `scripts/requeue-stage.sh`, `pc_reassessment` and `fix-collect`, that its failure is logged and swallowed, that it comes after the state write or exit status it records, and that no `if`, `case` or exit status in those functions reads the ledger's content or the call's result. Case `land-unwritable` is the executable instance; the verifier also runs `scripts/requeue-stage.sh` and `scripts/register-agent.sh` with `state/uat/<stage>` made a file and confirms each exits as on the dispatch base.
   - (d) The verifier lists every line the run tree adds or keeps under `scripts/` that removes, moves, truncates or opens for writing a path under `state/uat/` (`rm`, `mv`, `>`, `truncate`, `open(..., "w")`, `unlink`, `shutil.rmtree`), including in `scripts/requeue-stage.sh`, `sweep_repo_retention` in `scripts/tick.sh`, `scripts/reap-worktrees.sh` and `scripts/escalations.sh`, and confirms none of them can reach `attempts.jsonl`; the only writer is `attempt_ledger.py`'s append, which opens the file for append.
   - (e) On a fixture repo the verifier builds, whose `state/cost-log.jsonl` holds six rows for one completed stage (worker, verifier and `fixer` roles, one with a null `total_tokens` and one with a null `cost_usd_est`) and two rows for another stage, `bash scripts/attempts.sh show <fixture-repo> <stage>` prints a total equal to the verifier's own `jq` sum of that stage's non-null `total_tokens`, a per-role split that adds up to it, and the unread count; `bash scripts/attempts.sh backfill <fixture-repo> <stage>` prints that stage's lines and writes nothing.
   - (f) The documentation edits of Deliverable 10, read against the diff, state each of these as the code has it: in `docs/observability.md`, the ledger's path, the seven event types and their writers, the `key` rule, append-only, and that readers skip lines that do not parse and event types they do not know; in `docs/cost-log.md`, what the stage total sums, `unread_rows` and `unpriced_rows`, and that `prep-usage` receipts are excluded; in `docs/dispatch-contract.md`, the two trailer formats, that only a commit the tick creates carries them, and the `git log` query; in `docs/fact-ledger.md`, the two `measured` objects, the trailing `+` and the spool on the already-committed path; in `docs/dashboard.md`, `attempts_ledger`, `stage_totals` and `run_totals`; in `docs/proposals/fix-loop.md`, that `attempts.jsonl` is the only per-stage event log and cards 201 and 202 append to it.

   The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/attempt-ledger-contract-smoke.sh`
- **Assertions digest:** `sha256:03fc9a40d444e026062045657f78ca48f0f49d3e1e30b6de2cbd3c86c8fb25f8`
- **Oracle proof:** Proved red at 0f61f04 on 30 November 2026, with card 199a landed and before cards 200 and 200a land; rerun the red proof once they have. The full run exits 1 in under a second at its first case, `FAIL: 207-attempt-ledger: (register) registering a worker and a verifier wrote no ledger`. Rerun after the Codex GPT-6.1 Sol cold read of 30 November 2026, with `TMPDIR`, `HOME` and `PYTHONDONTWRITEBYTECODE` isolated. Run alone, thirteen of the fifteen cases are red for the card's reason, each in three seconds or less: `register` (no ledger written), `verdict` (no verdict line), `land-trailer` (no `Autometta-Tokens` trailer), `land-fact` (no `measured` fact), `land-ledger` (no `landed` line), `land-unwritable` (the landing is made and the stage reads `completed`, but there is no token trailer), `land-committed` (the committed candidate lands unchanged with no trailer, but there is no `landed` line), `requeue` (the ledger survives with its bytes unchanged, but no `requeued` line is appended), `torn`, `trailers-clean` and `summarise` and `aggregate` (no `attempt_ledger.py`), and `backfill` (no `scripts/attempts.sh`). Green on the base, proving their fixtures and standing as do-not-change assertions: `land-kept` (the landing through `settle_verifier_verdict` commits with the worker as author and the five existing trailer lines) and `requeue-reset` (the requeue zeroes `verifier_attempts` and the token counters). One-off probes on the same fixtures, not kept, showed the landing commit already carrying a `verified-by` line in `memory/facts.jsonl` (so the fact path runs in the fixture), `scripts/facts-lint.sh` accepting a `measured` line with object `total_tokens=4200000+` and source `state/cost-log.jsonl`, the FAIL fixture reaching `verifier_failed`, and the aggregator fixture producing a `current_run` of two stages with the card path, `verifier_attempts` 2 and `verifier_attempt_cap` 3. No throwaway reference was built, under the operator's limit on preparation (`memory/feedback-card-preparation-cost.md`). Two writers have no frozen case because their fixtures cost more than the rest of the test: the `reassessed` line in `pc_reassessment` and the `fixer_round` line in `fix-collect`, both in criterion 3. Unproven beyond red: the expected strings and figures, which come from the card and were checked by hand against the fixture rows.

## Out of scope

- Displaying anything (card 207a), and the `attempt   2 of 3` line of the TUI.
- Card 201's loop and its event types, beyond the sentence in `docs/proposals/fix-loop.md`.
- A backfill from any source but the cost log: the archived `state/uat/<stage>/attempt-N/` directories, `verification-history/`, `wip/` refs and lifecycle events. A backfilled verdict therefore has no failure classes.
- Per-attempt detail rows, the gap from a FAIL to the next start, and failure classes on the display.
- Rebuilding `scripts/lib/recovery_report.py` or `verification-history/` on the ledger.
- Writing totals into commits or facts that already landed, and rewriting any landing commit.
- A `landed` line from `merge-awaiting`: the landing commit, its trailers and its `landed` line are made at the PASS, before any integration.
- Preparation, cold-read and attendance usage in the stage total.
- Setting `AUTOMETTA_ACTOR` in the orchestration skills.
- Changing the attempt ceiling, the fixer round limit or the `verifier_attempts` cap of 3.

## Budget

- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 8M cache-inclusive tokens for one worker and verifier attempt, against a fleet median of 7.8M per landed stage for a Sol worker under an Opus 5.5 verifier. The card touches about sixteen files, most with a few lines each; its weight is the library and the landing path. The verifier's clock covers the twelve regressions in criterion 2 and the two verb fixtures of criterion 3.

## Dispatch envelope

Worker writes `state/envelopes/207-attempt-ledger.json`. Verifier writes `state/verifiers/207-attempt-ledger.json`. The worker cites the output of the frozen test, red before the change and green after it, and of each regression in criterion 2, and says for each hook whether it runs after the decision it records and why it cannot change it.

## Family-specific notes

The Codex worker runs under workspace-write, which cannot write git metadata: the frozen test builds its commits and worktrees in throwaway repos under its own temporary directory. The frozen test and the regressions export a temporary `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME`, start no agent, and need no network and no GUI.

## Recovery log
- Attempt 1: worker dispatched 2026-11-30T19:34:40Z on base 72cbdce (GPT-6.2 Sol); verifier FAIL 20:04:30Z (Claude Opus 5.5), criterion 4 only, implementation class: the facts_ledger_enabled opt-in was dropped at landing. Preserved 57925c9. Repair by the orchestration chat, candidate 6f7c39c (one child, scripts/tick.sh, gate restored), evidence state/uat/207-attempt-ledger/repair-2-evidence.md; a dispatched fixer was refused by its quota gate (P-20261130-7a0f). Next: attempt 2 by reassess, repair route.

## Amendment, 23 December 2026

Card 386 (P-20261130-c2c3) adds two cases to the frozen block. The operator approved it on 22 December 2026 ("Approve non-policy, report after"). A subscriber adopts the fact ledger by having a `memory/` directory, and every fixture in this card's test had one, so the test passed with the opt-in gate removed.

- `noadopt-diff`: a landing that commits the worker's diff in a repo without `memory/` still writes its token trailer and its `landed` line, and creates no `memory/` in the commit or the checkout.
- `noadopt-committed`: a landing of an already committed candidate in such a repo leaves no fact in `state/facts-pending.jsonl`.

Where this card describes the `measured` facts of a landing, in `memory/facts.jsonl` or in the spool, that applies only to a repo that has adopted the ledger. The fifteen earlier cases are unchanged. Digest before: `sha256:eb6b2de014f3d9d39e0324ede4c1efa3f9063d7a5b9e8875d9e4c8138e9ea52c`. Digest after: `sha256:03fc9a40d444e026062045657f78ca48f0f49d3e1e30b6de2cbd3c86c8fb25f8`.
