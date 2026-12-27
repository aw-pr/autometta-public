# Stage card 367: The fleet picture shows parked stages, operator holds and a chat waiting at a question

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/367-fleet-watch-sees-parked-and-waiting
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261222-93ad
- **Also closes:** P-20261218-30e5 (the fleet-watch half; the escalation skill half belongs to card 366)
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** One read-only Python script and four table rows, with every rule settled below, so Sol 6.2 works at high effort and Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 729d7e9; findings folded in at 2ad587dc: tick timestamps pooled across logs in time order, first readable timestamp, frozen cases for the transcript tail, subagent rows, repair activity and unreadable inputs.
- **Path claims:** scripts/lib/fleet_watch.py, skills/watch-the-watchers/SKILL.md, scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh

## Surfacing concern

From 13 to 22 December 2026 seven gaps of over four hours made up 75 of about 97 hours of dead time inside runs. Six were a parked stage waiting for a decision or an environment (P-20261222-93ad). `scripts/lib/fleet_watch.py` counts blocked stages and raises no signal for them. Once the escalation was acknowledged, such a repo read `queue-empty`, one of 17 such lines on 22 December. The picture reads no operator hold, although at least seven repos had one that day, and it still counted an escalation for cat-herdr stage 88 after that stage had landed.

On 18 December two repo chats sat at a question dialog for over an hour each while their runs stood idle (P-20261218-30e5). A chat in a dialog takes no wakes. The watcher saw only `wake-unclaimed`, with no way to tell a question from a long turn.

The question is readable. Claude Code appends the `AskUserQuestion` call to the session transcript when it shows the dialog and appends the `tool_result` when the operator answers. In 21 of 226 past dialogs on this machine a `queue-operation` row stamped between those two times sits between them in the file, so the call was on disk while the dialog was open.

A sleeping host stops the tick and leaves a silence in its log. `kern.sleeptime` records only the last sleep, often a few seconds, so the log is the evidence. It cannot prove the cause: a silence of over two hours on 22 December had no matching sleep.

## Objective

One reading of `scripts/fleet-watch.sh` shows every stage parked with nobody assigned, every operator hold, every live Claude chat waiting at a question and every long silence of the tick, without a line for each idle queue.

## Inputs (read these in your own context)

- `scripts/lib/fleet_watch.py`
- `scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh`, the frozen test
- `scripts/fleet-watch-smoke.sh`, the existing regression suite
- `scripts/budget.sh`, only `budget_hold_filters`
- `scripts/lib/repair_activity.py`, only `current_view`
- `skills/watch-the-watchers/SKILL.md`, "Reading the picture" and "Idle seats"

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/lib/fleet_watch.py`, to these rules. "Digest" is the signal's `watch` value. Ages use the picture's own clock (`--now`).

| Element | Rule |
| --- | --- |
| `stage-parked`, subject the stage id, digest yes | A stage in `failed`, `stalled` or `verifier_failed` for at least `FLEET_WATCH_PARKED_SECONDS` (default 3600). Its age runs from the first of `blocked_at`, `verifier_started_at` and `started_at` that holds a readable time, so a damaged `blocked_at` falls through to the next. With none readable it counts as parked. Not raised while its fix loop is open, while `current_view` returns any repair activity for it (live, lapsed or unreadable), or while an unsettled escalation naming it is pending: each of those already has an owner or a signal |
| Row `parked` | A list of `{stage, seconds}` for those stages, `seconds` null when the age is unknown. The `blkd` cell adds the oldest known age, as in `1 (2h00m)` |
| `queue-empty` | Raised only when nothing is in flight, pending or blocked. Still one signal per repo and still in the digest, so a queue running dry moves it. The text view prints them all on one line that names the repos in alphabetical order, separated by a comma and a space |
| Settled escalation | One whose stage is `completed`, is not awaiting integration, and has a `completed_at` at or after the escalation's `created`. It raises no `escalation-waiting`, is left out of the row's count, age and "has work" test, and its id goes in the row's `settled_escalations`. Anything else stays as today, including an escalation that names no stage |
| `operator-hold` | Subject and row `hold.text` are `held since TIME`, `cutoff at TIME` or `armed for the next pause`, the wording of `budget_hold_filters`. A `scheduled` hold whose time has come is `held` since that time. Digest only when held. Row `hold` is `{state, text}` or null. The state column reads `held` for a hold in force on a repo that is neither halted nor paused |
| `chat-waiting-on-operator`, digest yes | Raised on a repo whose wake owner is a live Claude chat and which has something in flight, pending, blocked or escalated, once the question has been open for `FLEET_WATCH_QUESTION_SECONDS` (default 300). Subject is the first question, whitespace collapsed, cut to 200 characters, then ` (+N more)` when the dialog has more. The row's `owner.question` is `{text, seconds}` |
| Open question | The last `AskUserQuestion` `tool_use` in the owner session's transcript with no `tool_result` for its id and no later assistant message with a different `message.id`. Another tool's result does not answer it. Skip `isSidechain` rows, which belong to a subagent, and lines that do not parse. Read only the last mebibyte, so a question further back raises nothing |
| Transcript | `*/SESSION.jsonl` under `AUTOMETTA_CLAUDE_PROJECTS_DIR`, else `CLAUDE_CONFIG_DIR/projects`, else `~/.claude/projects`. A missing or unreadable one raises nothing and ends nothing. No Codex transcript is read |
| `tick-gap`, scope `fleet`, digest no | Pool the leading timestamps of the three most recently written tick logs, put them in time order whatever file they came from, and take two neighbours at least `FLEET_WATCH_TICK_STALE_SECONDS` apart whose later one falls in the last 24 hours. A silence that spans two files counts once. A repeated timestamp changes nothing. A log that cannot be read is skipped. One signal gives the total, the count and when the last one ended. Top-level `tick_gaps` is a list of `{start, end, seconds}`, oldest first, empty when there are none. The text never says the host slept |

2. `skills/watch-the-watchers/SKILL.md`, the signal table in "Reading the picture": one row each for `stage-parked`, `operator-hold`, `chat-waiting-on-operator` and `tick-gap`, in the table's three columns. The question row says that the chat hears nothing meanwhile, that the watcher never answers for the operator, and that it brings the question with whether the ceilings the operator agreed already cover it. The hold row says the watcher does not release it. Correct any sentence in that skill the new rules make untrue.
3. `scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- Only the Path claims may change. `scripts/fleet-watch-smoke.sh` stays unedited and green.
- The script stays read-only, offline and free of the process table. It never writes to a transcript, a budget or the controller home.
- Every existing signal, field and column keeps its name. No threshold already in the script changes.
- Never run a test against the real controller home. Set the homes to a temporary directory, as the smokes do.
- Prose is British English with no em dashes and none of the words the repo bans.

## Checks

- red: bash scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh
- green: bash scripts/fleet-watch-smoke.sh
- green: bash scripts/reassessment-smoke.sh
- green: bash scripts/per-chat-wake-share-contract-smoke.sh
- green: bash scripts/wake-lease-until-contract-smoke.sh
- green: bash scripts/lease-until-bounds-the-wake-lease-contract-smoke.sh

## Acceptance criteria

1. (P-20261222-93ad) Both seats run `bash scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh` and it exits 0 with a `PASS` line for `parked`, `landed-escalation`, `holds`, `idle-line` and `tick-gap`. Baseline: red at `parked`.
2. (P-20261218-30e5) The same run prints `PASS` for `question` and `skill`. Baseline: each is red when run alone.
3. Both seats run the other five Checks and each exits 0. Baseline: all green.
4. The verifier reads the diff of `skills/watch-the-watchers/SKILL.md` against deliverable 2. Reject a row that lets the watcher answer a question or release a hold, or that states a tick gap's cause as fact.
5. The verifier reads `git diff <dispatch-base-sha> -- scripts/lib/fleet_watch.py` with the recorded SHA and confirms two things, which are the whole of the criterion: the script opens nothing for writing, and no transcript, hold, repair claim or tick log, however damaged, can end the picture with an error (the frozen cases cover a directory in place of a file, broken lines and a hold of the wrong type; read for the rest).
6. The verifier runs `git diff --name-only <dispatch-base-sha>` and finds only Path claims.

Anything else the verifier finds goes in `additional_findings` with its reproduction and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh`
- **Assertions digest:** `sha256:f8a08bf2f7f7a8d5095d9cd8a6aa47b0e6a93c4524ac8084bf546a85a2be4c43`
- **Oracle proof:** At `bd5202a` the smoke exits 1 at `parked`: "a stage blocked for two hours with no pending escalation raised no stage-parked signal in the digest". Each of the other six cases, run alone, is also red there at its own first assertion. On a stand-in (`fleet_watch.py`, `SKILL.md`) all seven pass, on the host and in the Codex sandbox. Forty single changes to it (`mut367.py`, results in `mut367-r2.txt`), at least two per code case, were each caught; `skill` has none. Those files are author scratch, not committed.
- **Residual risk:** The transcript shape is Claude Code's own and can change without notice; the signal would then go quiet, not wrong. A permission prompt looks the same on disk as a running tool, so it is not reported. Stages parked long ago each raise a signal until the operator settles or supersedes them: six on this machine today.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in, mutants and regression rehearsal ran at `bd5202a`. Usage is recorded by the parent.

## Out of scope

- The escalation skill's rule that an attended chat writes its question down and stays free (card 366).
- Codex dialogs, permission prompts and trust prompts.
- Any change to what "live" means for a wake owner, and any new hook.
- Acknowledging settled escalations or superseding old stages.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker and verifier pair: about 140 lines in one Python file, four table rows and Checks that take about two minutes together. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base; require exit 0 on the candidate. Record revision, command, exit status and observations. The verifier also confirms the frozen digest. Missing evidence, an altered frozen block or a change outside the Path claims fails acceptance.

## Family-specific notes

The Checks are offline and use temporary homes. The question signal covers Claude chats only, because only that family's dialog has been observed on disk. In the run worktree `state` is a symlink to the subscriber's state; leave it alone.
