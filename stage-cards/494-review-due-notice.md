# Stage card 494: The tick says when enough proposals are waiting for a review

## Metadata

- **Authored:** 2026-12-29
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/494-review-due-notice
- **Source:** Harness review, 29 December 2026. Operator: "yes to all as recommended, card the trigger and standing yes".
- **Proposal:** P-20261229-0a0b
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Scope:** scripts/tick.sh, scripts/proposals.sh, scripts/lib/fleet_watch.py, skills/autometta-weekly-review/SKILL.md, skills/autometta-escalations/SKILL.md, docs/learning-log.md, docs/tick-loop.md, MANUAL.md, README.md, CLAUDE.md, scripts/review-due-notice-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at high effort for one new function in the tick and one read verb, with every rule settled below. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 29 December 2026, read-only at the commit that made both tests executable; no blockers. Its one finding is folded in: `age` now tests 71.9 and 72.1 hours, not 71 and 73

## Surfacing concern

The review is described as weekly, but the operator made decisions on 16 of December's first 29 days. Proposals raised since 15 December waited a median of about 37 hours for a decision, against about 8 hours from approval to landing (`memory/proposals.jsonl`, read on 29 December 2026). Nothing tells anyone that a review is worth holding.

## Objective

When enough undecided proposals have built up, the tick writes one `review-due` escalation, with its desktop notification. It stays quiet about items a past notice listed until they recur. No model is used and no agent is started.

## Inputs (read these in your own context)

- `scripts/review-due-notice-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: `check_unwatched_fleet`, the pattern to follow, and the end of `main`.
- `scripts/proposals.sh`: argument parsing, `list` and the header.
- `scripts/resolve-root.sh`; `scripts/escalations.sh`: `escalations_dir` and `escalation_write`.
- `scripts/lib/fleet_watch.py`: `escalations`.
- `docs/learning-log.md`, "The weekly cycle"; `docs/tick-loop.md`, "Escalations"; `skills/autometta-weekly-review/SKILL.md`; `skills/autometta-escalations/SKILL.md`, Procedure, step 1.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/proposals.sh`: a read verb, `due [--seen FILE]`, that prints one JSON object and writes nothing. `reasons` is the list of reason lines in the table, empty when no review is due. `undecided` lists every undecided proposal, oldest first, each with at least `id`, `kind`, `title` and `recurrences`. FILE is the record described below. Add the verb to the usage header.
2. `scripts/tick.sh`: once a fire, as the last step of `main`, after `check_unwatched_fleet`, act on the second table.
3. `scripts/lib/fleet_watch.py`: leave an escalation of kind `review-due` out of the picture, as `fleet-unwatched` is, so that it is not work, raises no signal and does not move the digest.
4. `skills/autometta-weekly-review/SKILL.md`: the review runs on a `review-due` escalation or when the operator asks, not once a week. Its last act is to acknowledge a pending `review-due`. The boundary "One review per week" becomes a rule that a review does not re-decide what an earlier one recorded. Say so in the front matter's description too. The skill keeps its name.
5. `skills/autometta-escalations/SKILL.md`, step 1: one or two sentences sending a `review-due` escalation to that skill.
6. `docs/learning-log.md`, "The weekly cycle": replace the weekly cadence and the Saturday paragraph with the trigger. Keep the heading. `docs/tick-loop.md`, "Escalations": one paragraph on when it is written, when an item counts again and where the record is kept. `MANUAL.md`: the `due` verb. `README.md` and `CLAUDE.md`: replace each "once a week".

A proposal is undecided when its latest event other than `recurred` is `proposed`. It is fresh when the record does not name it, or when it has recurred more times than the record says.

| Fresh undecided proposals | Reason line |
| --- | --- |
| Ten or more | `count: <N> undecided`, where N is the number of fresh ones |
| Any with a recurrence | `recurrence: <id> <id>` |
| Any the record does not name, first recorded 72 hours ago or more | `age: <id> <id>` |

Reasons stand in that order. Ids are separated by one space, oldest proposal first.

| At the end of a fire | Result |
| --- | --- |
| The effective root has no `memory/proposals.jsonl` | Nothing is read, written or logged |
| The ledger cannot be read | One log line that contains `review-due`. Nothing is written |
| No reason | Nothing. The record stays as it is |
| A reason, and a `review-due` escalation is pending | Nothing. The record stays as it is, so what arrived since the notice still counts after the acknowledgement |
| A reason, and none pending | Write one, then replace the record with every undecided proposal and its recurrence count |
| The write fails | One log line that contains `review-due`. The record stays, so the next fire tries again |
| The record cannot be written | One log line that contains `review-due`. The escalation stands |
| The record is missing or damaged | It names nothing |

## Constraints

- The escalation comes from `escalation_write`: kind `review-due`, empty stage, and the effective root (`autometta_resolve_root`) as its repo. Its body holds each reason on a line of its own, then every undecided proposal on a line of its own with its id and title. The summary, which becomes the desktop notification, names no proposal.
- The record is `$AUTOMETTA_HOME/review-due.json`, one JSON object of proposal id to recurrence count.
- The check never changes the fire's exit status, the ledger, a repo's state, a budget or a wake-up record. It takes no ledger lock.
- The thresholds are constants. Add no setting or environment variable.
- No proposal event, status, transition or schema changes.
- "The first fortnight" and "Counts since the first fortnight" in `docs/learning-log.md` stay as they are.
- A removal is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script. Claude Code prompts for a removal it cannot inspect, and no rule can allow it.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/review-due-notice-contract-smoke.sh
- green: bash scripts/review-due-notice-contract-smoke.sh quiet
- green: bash scripts/unwatched-fleet-escalates-contract-smoke.sh
- green: bash scripts/proposals-smoke.sh
- green: bash scripts/canonical-ledger-contract-smoke.sh
- green: bash scripts/ledger-recurrence-event-contract-smoke.sh
- green: bash scripts/escalations-smoke.sh
- green: bash scripts/escalations-census-contract-smoke.sh
- green: bash scripts/fleet-watch-smoke.sh
- green: bash scripts/orchestration-lessons-contract-smoke.sh
- green: bash scripts/run-design-batch-preparation-contract-smoke.sh
- green: bash scripts/launchagent-fleet-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **It is raised at each threshold (P-20261229-0a0b).** `count`, `recurrence`, `age`, `together` and `decided`: one escalation, once, at ten, at a recurrence and at 72 hours, and none just below or for a decided proposal.
2. **A held item stays quiet, and nothing is lost.** `held` and `arrived_later`: the rows on the record.
3. **It disturbs nothing.** `not_a_signal` and `reads_only`: the fleet picture, the ledger and a subscriber's state are unchanged, and no agent starts. Check 2 is quiet on the base as well.
4. **A fault does not stop the fire or lose the notice.** `faults`.
5. **The verb and the guidance.** `verb` and `guidance`. The verifier reads each passage against deliverables 4 to 6 and the tables.
6. **Nothing else moves.** Checks 3 to 12 are green. The verifier reads the diff and confirms that the check is the last step of `main` and that a root with no ledger returns first.
7. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/review-due-notice-contract-smoke.sh`
- **Assertions digest:** `sha256:3ffd2d8db365125cff4ff2e7658694222fec1086cd77b1e3e67ddf2b6dacd4e7`
- **Oracle proof:** At `5d1f90c4` Check 1 exits 1. First failure, `count: ten undecided: 0 review-due escalations written, not 1`. Every other case for new behaviour is red too, each at its first missing piece. `quiet` and `decided` pass there as controls. All thirteen pass on a disposable stand-in, on the host. Nineteen altered stand-ins each turned a case red: every threshold, the decided statuses, the record, a pending notice, the picture, the effective root, both log lines, the notification and an agent started by the fire. Author scratch, not committed.
- **Residual risk:** No lock spans the check, so a tick run by hand beside a scheduled one could write a second notice. An item held at a review that arrived after the notice was written is raised once more. The notice reaches a chat through the lifecycle hooks and the desktop; it does not wake an idle chat, because the wake-up broker resolves only blocked stages and halts.
- **Preparation receipt:** Harness card. Base red, stand-in and altered stand-ins recorded. The other 230 smokes that name a file either card changes, or scan the scripts or skills, ran on one uncommitted stand-in of both cards: 228 exit 0. `dependency-graph-smoke.sh` and `superseded-status-smoke.sh` exit 1 with the same failures on the base, `jsonschema` being absent from the host `python3` among them. That run covers the neighbour-check notes, and those smokes are left out of Checks for that reason. `card-test` passes on the host and in the Codex sandbox. Usage recorded by the parent.

## Out of scope

Waking or starting a chat. Approving anything without the operator (card 495). Renaming the skill. The other places that say "weekly review" as a name.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3.5M cache-inclusive tokens per worker/verifier pair. 390-unwatched-fleet-escalates, the same shape with less prose, took 3.2M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. Homes, roots and ledgers are disposable stand-ins. No network or live credentials. Never run the check against the live `$AUTOMETTA_HOME`.
