# Stage card 390: A fleet with work and no live master chat raises one escalation

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/390-unwatched-fleet-escalates
- **Source:** Weekly backlog, 23 December 2026. Approved on 22 December 2026 under the operator's words "Approve non-policy, report after (Recommended)".
- **Proposal:** P-20261127-4625
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Scope:** scripts/tick.sh, scripts/lib/fleet_watch.py, docs/tick-loop.md, skills/watch-the-watchers/SKILL.md, scripts/unwatched-fleet-escalates-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at high effort for one new function in the tick with every rule settled below. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `0aa49ec1`; findings folded in at the commit titled "card(390): fold in the cold read": a digest that cannot be recorded or forgotten has its own row and case, the listed signals are exactly those the digest covers, the frozen test now compares the digest, the recorded file, the repo and the listed signals with the picture, `work` takes every blocked status, `unreadable` starts from a recorded digest, and overlapping fires are named as a residual risk.

## Surfacing concern

`skills/watch-the-watchers` puts one chat over the fleet, and `scripts/fleet-watch.sh` gives it a picture with a digest. Nothing watches that chat. If its lease lapses or its session ends, the picture is never read (P-20261127-4625). At `5994a536` `scripts/lib/fleet_watch.py` raises `fleet-owner-missing`, but only for whoever runs it, and nothing in `scripts/tick.sh` does.

## Objective

When the fleet has work and no fleet owner is live, the tick writes one escalation, with its desktop notification, and writes another only when the picture has changed since.

## Inputs (read these in your own context)

- `scripts/unwatched-fleet-escalates-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: `main`, from the subscriber loop to its end.
- `scripts/lib/fleet_watch.py`: `escalations`, `owner_view`, `repo_row` and `fleet_picture`.
- `scripts/escalations.sh`: `escalations_dir` and `escalation_write`.
- `docs/tick-loop.md`, "Escalations"; `skills/watch-the-watchers/SKILL.md`, "Before the operator leaves".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/tick.sh`: once a fire, as the last step of `main` after the subscriber passes and the wake-up flush, read the fleet picture and act on the table.
2. `scripts/lib/fleet_watch.py`: leave an escalation of kind `fleet-unwatched` out of the picture, so that it raises no signal and does not move the digest.
3. `docs/tick-loop.md`, "Escalations": one short paragraph on when `fleet-unwatched` is written, when it is written again and where the last digest is kept.
4. `skills/watch-the-watchers/SKILL.md`, step 4 ("Register as the fleet owner"): one sentence telling the new master to acknowledge any pending `fleet-unwatched` escalation, which does not close itself.

| At the end of a fire | Result |
| --- | --- |
| `$AUTOMETTA_HOME/wakeups/state.json` does not exist: no chat has ever registered on this host | Nothing is read or written |
| The picture cannot be read | One log line that contains `fleet picture`. The recorded digest stays |
| A fleet owner is live, or no repo has work | Forget the recorded digest, so a later spell starts afresh |
| No live owner, work, digest as recorded | Nothing |
| No live owner, work, digest not as recorded, no `fleet-unwatched` pending | Write one, then record the digest |
| The same, with one already pending | Record the digest and write nothing, so that acknowledging it settles what the picture showed by then |
| The write fails | One log line that contains `fleet-unwatched`. Do not record the digest, so the next fire tries again |
| The digest cannot be recorded or forgotten | One log line that contains `fleet-unwatched`. The escalation stands, and the next fire tries again |

"Work" is anything in flight, pending, blocked or in the `escalations` count of any row. "Live" is the `state` that the picture gives `fleet_owner`; no owner, a lapsed one and a closed one are all not live.

## Constraints

- The escalation comes from `escalation_write`: kind `fleet-unwatched`, empty stage, and `$AUTOMETTA_HOME/fleet`, the folder of the fleet logs, as its repo. Its body holds a line `Digest: <digest>` and every signal the digest covers, which is every one with `watch` true, `queue-empty` included. Each has its own line, `<scope>: <signal> <subject>`, with or without a leading `- `. A signal with `watch` false is not listed.
- The digest is recorded in `$AUTOMETTA_HOME/fleet-unwatched-digest`.
- The picture uses the quota reading the fire already took. Do not read a provider again.
- The check never changes the fire's exit status, a repo's state, a budget or a wake-up record. `scripts/lib/fleet_watch.py` still writes nothing.
- No signal, digest rule, lease, cap or cooldown changes otherwise.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/unwatched-fleet-escalates-contract-smoke.sh
- green: bash scripts/unwatched-fleet-escalates-contract-smoke.sh quiet
- green: bash scripts/fleet-watch-smoke.sh
- green: bash scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh
- green: bash scripts/wake-run-owner-contract-smoke.sh
- green: bash scripts/fleet-escalation-wake-contract-smoke.sh
- green: bash scripts/escalations-smoke.sh
- green: bash scripts/launchagent-fleet-smoke.sh
- green: bash scripts/enqueue-tick-smoke.sh

## Acceptance criteria

The worker and the verifier run all nine Checks from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **An unwatched fleet raises one escalation (P-20261127-4625).** `raised`, `owner_states` and `work`: one is written, once, for each kind of absent owner and each kind of work, every blocked status among them, with the picture's digest, the signals it covers and one notification, after every subscriber's pass.
2. **It is written again only for a changed picture.** `repeats` and `new_spell`: the rows on a pending escalation, an acknowledgement and a new spell. `not_a_signal`: the escalation does not change the picture it reports.
3. **It is quiet otherwise.** Check 2: a live owner, a fleet with no work and a host with no registration.
4. **A fault does not stop the fire or lose the escalation.** `unreadable`, `unwritable` and `unrecordable`.
5. **Guidance.** `guidance` finds both passages. The verifier reads them against the table.
6. **Nothing else moves.** Checks 3 to 9 are green. The verifier reads the diff and confirms that the check stands after the wake-up flush in `main`, that no new path reads a provider, and that a host with no registration returns before the picture is read.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/unwatched-fleet-escalates-contract-smoke.sh`
- **Assertions digest:** `sha256:8c4a7b4718a22ec0bad7c2a0da1935955c9bed4d6bcdd0a581136d4ee3bc7338`
- **Oracle proof:** At `b5ac7700`, where card 363 has landed, Check 1 exits 1. First failure, `raised: a lapsed owner and queued work: 0 fleet-unwatched escalations written, not 1`. The other nine cases for new behaviour are red too, each at its first missing piece. `quiet` is a control and passes on the base. All eleven pass on a disposable stand-in on that base, on the host (`both390b.log`) and in the Codex workspace sandbox (`sb390b.log`). Thirty-seven altered stand-ins each turned their named case red, every row of the table and the controls among them (`mut390b.log`). At `5994a536` seventeen existing smokes that read the picture, write escalations or run `main` gave the same exit on the base and on the stand-in (`regbase.log`, `reg390.log`). `budget-fail-closed-smoke.sh` exits 1 on both with the same first failure and is not a Check. The logs are author scratch, not committed.
- **Residual risk:** No lock spans the check. launchd does not overlap its own fires, but a tick run by hand beside one could write a second escalation. The check looks at the lease, not the chat: a master whose session has died is missed until its lease ends, at most 48 hours. A signal that comes and goes changes the digest each time, so an acknowledgement without a new master can be followed by another escalation. Each read inside the picture already has its own 60 second limit, but the whole has none, and a slow picture delays the end of the fire.
- **Preparation receipt:** Harness card. Seats checked, every reader of pending escalations searched for, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

Waking a chat about this, since no owner is there to wake. A repo's own missing chat (`no-live-owner`), which the escalation lists as a signal. Closing the escalation when a master registers.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for one function, one filter and two short passages. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. Homes, repositories and chats are disposable stand-ins. No network or live credentials.
