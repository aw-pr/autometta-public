# Stage card 420: Failure and first-attempt reports show what landed only after a failure

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/420-reports-show-recovered-failures
- **Source:** Weekly backlog, 23 December 2026. The operator's words of that day: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261223-6949
- **Capabilities:** orchestration
- **Path claims:** scripts/failures-history.sh, scripts/first-attempt-history.sh, docs/observability.md, docs/dashboard.md, scripts/reports-show-recovered-failures-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 changes two read-only reports to a settled output. Opus 5.6 checks the counting rules from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at 8f9a727b; findings folded in at the commit titled "card(420): fold in the cold read": re-brief counts come from the landing commit, `read_only` compares every repo file, `classes` covers `unread_rows` and a mismatched ledger, the fleet constraint names what the existing aggregator reads and writes, and the receipts are named. One finding was wrong: a verifier panel writes one cost row, not one per member

## Surfacing concern

Cards 350 to 405 had seven verifier FAILs and one verifier that died without a verdict. All of them landed. At `c9e37d52`, `autometta failures` prints "(none)" twice and "Total tokens lost (6d): 0" for that batch. Leaving landed stages out of the lost figure is right (`scripts/adjudicated-spend-smoke.sh`), but nothing says that they were left out.

`autometta first-attempts` counts `wip/` refs, which exist only in the clone that ran the stage. On the same history one clone calls 355, 378, 381 and 394 clean and the other calls 366, 380 and 392 clean. The attempt ledger is no cure: `state/` is gitignored, so it is just as local. What does travel is on the commits: the `Autometta-Tokens` trailer, present since stage 202, counts attempts and fixer rounds, and a referee's change to a card or test is a commit of its own.

## Objective

The failure report lists every stage that landed after a failure, with the cause and the extra spend. The first-attempt report judges a stage from evidence that every clone has, and labels what it can only see locally.

## Inputs (read these in your own context)

- `scripts/reports-show-recovered-failures-contract-smoke.sh` (frozen). Read it first: it fixes the wording of the new printed lines. Spacing between the columns of a recovered row is yours.
- `scripts/failures-history.sh` and `scripts/first-attempt-history.sh`.
- `scripts/lib/attempt_ledger.py`, to read and reuse only: `cost_rows`, `read`, `format_trailers`, `record_verdict`.
- `docs/observability.md`, "First-attempt history" and the two paragraphs that name `failures-history.sh`. `docs/dashboard.md`, the paragraph that names it.

## Deliverables

1. `scripts/first-attempt-history.sh`: judge each landed stage by the first table. `--json` keeps its keys and adds `fixer_rounds`, `referee_changes`, `evidence` and `local` to each stage. The table keeps its six columns and the `first-attempt clean:` line, and four lines follow it, as the smoke prints them.
2. `scripts/failures-history.sh`: add a RECOVERED FAILURES section after the existing output, and `recovered_stages` to `--json`, for one repo and for `--fleet`, by the second and third tables.
3. `docs/observability.md` and `docs/dashboard.md`: say what clean now means, which figures are local to a checkout, and that the failure report also reads each repo's cost log and attempt ledgers. Correct the sentence that says it reads only the aggregated JSON. Two to four sentences in each place.

### Evidence for a first attempt

| Stage's landing commit | `wip_attempts` | `fixer_rounds` | `referee_changes` | `evidence` |
| --- | --- | --- | --- | --- |
| Has an `Autometta-Tokens` trailer | Attempts in the trailer less one, never below zero | Fixer rounds in the trailer, else 0 | Distinct round numbers among `STAGE: referee round N (...)` commits that are ancestors of the landing commit | `landing` |
| Has none | Local `wip/` commits, as now | null | null | `wip` |

The two re-brief counts follow the same split. For a stage with the trailer, `rebriefs` counts the `## Re-brief` headings of its card as it stood in the landing commit, and `controller_rebriefs` counts only re-brief commits that are ancestors of the landing commit. A card edited in one checkout, or a commit on a side branch, then changes nothing. For a stage without the trailer both counts stay as they are now.

A stage is clean when `wip_attempts`, `rebriefs`, `controller_rebriefs`, `fixer_rounds` and `referee_changes` are all zero or null. A stage whose unchanged candidate passed a second verifier is therefore clean: the worker's first attempt landed.

`local` is null when this checkout has no `state/uat/STAGE/attempts.jsonl`. Otherwise it holds `verifier_dispatches` and `referee_dispatches`, the numbers of `verifier_started` and `referee_dispatched` events. It never affects `first_attempt_clean`.

### A recovered stage

It is a stage whose status is `completed` and whose cost log rows include one that did not pass, or a fixer or a referee. Those rows are its extra dispatches for `event_at`, the latest `ts` among them. List it when `event_at` falls in the window that the DISPATCH FAILURES section uses (from midnight UTC six days ago, that second included), newest first across all repos.

| Field | Value |
| --- | --- |
| `id`, and `repo` with `--fleet` | The stage and its repo |
| `failures` | Each row that did not pass, in log order: `role`, `result` and `classes` |
| `fixer_rounds`, `referee_rounds` | Fixer and referee rows |
| `extra_tokens` | `total_tokens` over all the stage's rows except its last worker row and its last verifier row. A verifier panel writes one verifier row for all its members, so a panel that passed is not extra |
| `unread_rows` | How many of those rows have null `total_tokens`. When it is above zero the printed figure, and the printed total, end in `+` |

### The cause of a failed verdict

`classes` is a list for a verifier row with `result: fail`, and null for every other row. Match a stage's failed verifier rows with the FAIL verdicts in its attempt ledger, in order.

| Ledger | `classes` |
| --- | --- |
| Holds as many FAIL verdicts as there are failed rows | The distinct `failure_class` values of that verdict, sorted: `card`, `environment`, `implementation`, `oracle` |
| The same, but the verdict names no class | `unclassified` |
| Holds a different number, or does not exist | `unrecorded` |

## Constraints

- `stage_failures`, `dispatch_failures`, their two sections and `Total tokens lost (6d)` do not change. Recovered spend is never added to the lost figure.
- With `--fleet`, the new code opens the cost log and attempt ledgers of enabled repos only. The existing call to the aggregator stays as it is: it also reads disabled subscribers and writes its own data files in the controller's home.
- Neither report writes a file in any repo.
- `scripts/aggregate-dashboard.sh`, `scripts/lib/attempt_ledger.py` and the landing trailers do not change.
- `scripts/first-attempt-history-smoke.sh` (card 155) stays green unedited.

## Checks

- red: bash scripts/reports-show-recovered-failures-contract-smoke.sh
- green: bash scripts/first-attempt-history-smoke.sh
- green: bash scripts/adjudicated-spend-smoke.sh
- green: bash scripts/repo-ticker-smoke.sh
- green: bash scripts/fleet-ticker-smoke.sh
- green: bash scripts/fleet-lights-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all seven Checks from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **Clones of one history agree (P-20261223-6949).** `agree` compares two clones, one with the `wip/` refs, side commits, an edited card and ledgers and one without. `from_landing` gives the figures per stage. `legacy` covers a landing with no trailer.
2. **Local evidence is labelled.** `local` and `table`: a second verifier or a referee is counted from the ledger, shown as this checkout's own record, and null without a ledger.
3. **A recovered failure is listed with its cause and cost (P-20261223-6949).** `shapes`: a fixer round, a referee with no fixer, a verifier that died and a refused worker. `classes`: one cause, several, none named, none recorded and a ledger whose count differs, and `unread_rows`. `text` and `none`: the printed section.
4. **Nothing else is listed, and the old figures stand.** `scope` and `fleet`. `read_only`: no repo file changes. The verifier quotes the line that keeps the new code from opening a disabled repo's cost log and ledgers. Checks 2 to 7 are green.
5. **The documents say what the code does.** The verifier reads the changed paragraphs of `docs/observability.md` and `docs/dashboard.md` against the diff and quotes the line of code behind each statement of a rule.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Path claims changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/reports-show-recovered-failures-contract-smoke.sh`
- **Assertions digest:** `sha256:30d1ea9445610d4eb60b41a8e1b7e5d3b84e429d80f09cdd9df6f319ac25d998`
- **Oracle proof:** At `c9e37d52` Check 1 exits 1 and all twelve cases are red. First failure, `agree: 20-clean differs between two clones of one history`. `read_only` is red there only because the new section is missing. All pass on a disposable stand-in, on the host and in the Codex sandbox. Thirty-eight altered stand-ins each turned their named case red. Checks 2 to 7 exit 0 on the base and on the stand-in, as do `scripts/dashboard-economics-contract-smoke.sh` and `scripts/small-truth-ups-contract-smoke.sh`. On copies of the two build clones' records the stand-in lists the seven FAILs and the dead verifier named above, and the two clones differ on no stage they share. The receipts are author scratch, not committed: `m420.py` (the altered stand-ins), `reg420.list` and `reg.si420.*.log` (the existing smokes) and the stand-in `si420`, in `scratch-reports` beside the author lanes.
- **Residual risk:** 147 stages landed before the trailer existed. They are still judged from local `wip/` refs, so clones can differ on them, and the report counts them on a line of their own. The trailer counts a worker that a provider limit refused as an attempt, so such a stage reads as not clean. Each member of a verifier panel records its own start, so `verifier_dispatches` for a panel stage counts members. A second verifier or a referee that changed nothing leaves no trace on a commit, so only the clone that ran the stage can report it.
- **Preparation receipt:** Harness card. Seats checked, readers of both reports searched for, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

The dashboard, the tickers and the aggregator. Adding verifier and referee counts to the landing trailer. Any change to what counts as lost. `autometta retro-grade`.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair. Measured comparable: card 389, a similar size of script change with a new frozen smoke, took 4.0M in one attempt. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. Homes and repositories are disposable. No network or live credentials.
