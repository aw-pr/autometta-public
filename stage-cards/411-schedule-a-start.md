# Stage card 411: A verb sets and moves a scheduled start

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/411-schedule-a-start
- **Source:** Weekly backlog, 23 December 2026. The proposal is still `proposed`. The operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261222-782c
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 399-paused-tick-is-announced
- **Scope:** scripts/hold.sh, scripts/budget.sh, bin/autometta, schemas/budget.json, docs/tick-loop.md, MANUAL.md, scripts/schedule-a-start-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium for one verb beside three that share its argument, lock and error rules. Opus 5.6 independently checks that no provider or quota pause can be cut short.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at 2ff47d93; findings folded in at the commit titled "card(411): fold in the cold read": the end of a limit under a scheduled start is kept in `dispatch_pause.limit_until`, a limit with the same end as the start is told apart by its reason, `covered` and `schema` are new cases, the row in the table of verbs is checked, and `record_pause_window` is placed in `scripts/tick.sh`.

## Surfacing concern

An operator often wants queued cards to start at a later time. No verb does that at `5994a536`. `autometta hold --at` is the opposite: it stops new work at a time and needs a release. Chats have used the internal `budget_pause_until` by hand with the window `scheduled`. On 22 December 2026 a start had to be moved. `budget_pause_until` keeps the notice episode of a pause that is still active, so the new time was never announced, and the chat deleted `dispatch_pause` from `budget.json` by hand first.

## Objective

`autometta schedule REPO --at UTC` sets or moves the time at which a repo's queued work starts, and the repo's chats hear each new time. It never sets a start before the end of a provider or quota pause that was in force when a start replaced it, or of a refusal in `pause_windows`.

## Inputs (read these in your own context)

- `scripts/schedule-a-start-contract-smoke.sh` (frozen). Read it first.
- `scripts/hold.sh`, whole file: `hold --at` has the time format and the lock wait to share
- `scripts/budget.sh`: `budget_pause_until`, `budget_publish_pause_lifecycle`, `budget_pause_active`, `budget_hold_detail`, `budget_write_atomic`
- `scripts/tick.sh`, to read only: `record_pause_window` keeps the end of a provider refusal in `pause_windows`. `quota_gate_family_dispatch` keeps the end of a quota pause only in `paused_until`. `quota_pause_clear_if_reset` clears early a pause whose reason starts with `quota reserve: `.
- `docs/tick-loop.md`: section (c), "Lifecycle notices", and the row for `autometta hold` in the table of verbs

## Deliverables

1. `scripts/hold.sh`, `scripts/budget.sh` and `bin/autometta`: the verb, by the rules in Constraints.
2. `MANUAL.md`: a row for `autometta schedule REPO --at UTC` that starts with that command and says that a second run can move the start, that an `operator hold` is left alone, that a time before a `provider or quota pause` ends is refused, and that REPO may be a `registry name`.
3. `docs/tick-loop.md`: a paragraph in section (c) that starts `**Scheduled start.**`, says the same with the literal `operator_hold`, and says that no new agent starts before the time, `a verifier included`. A row in the table of verbs. The `dispatch_paused` entry under "Lifecycle notices" names the verb.
4. `schemas/budget.json`: the descriptions of `paused_until` and `paused_reason` also cover a scheduled start and name `autometta schedule` or `scheduled start`. Declare `dispatch_pause`, which the runtime already writes and the schema refuses today: `id`, `until_epoch`, `window` and `reason`, required; `notified`, `started` (an object with `stage` and `role`) and the new `limit_until`, optional; nothing else.

## Constraints

`autometta schedule REPO --at YYYY-MM-DDTHH:MM[:SS]Z [--reason TEXT]`, options in either order:

| Situation | Result |
| --- | --- |
| No pause, or one that is over | `paused_until` is the time. Exit 0. |
| A scheduled start is set | It moves, earlier or later. Exit 0. |
| The same time and reason again | Nothing written, no notice, exit 0. |
| The time is before a limit that is still to end: an active pause that is not a scheduled start, `dispatch_pause.limit_until` while any pause is active, or the `until` of an entry in `pause_windows` | Exit 1. Standard error gives the latest such end in UTC to the second. Nothing changes. |
| The time is that end or later | As for no pause. |
| An operator hold in any state | `operator_hold` is untouched. The output adds `operator hold: ` and the text of `budget_hold_detail`, because nothing starts while a hold is in force. |
| No REPO or no `--at`, a time that is past, malformed or not on the calendar, an option twice or unknown, a reason that is blank or has a line break | Usage on standard error, exit 2, nothing changes. |
| `budget.json` is missing, unreadable or cannot be replaced | Exit 1, nothing changes, no notice. |

- An active pause is a scheduled start when `dispatch_pause.window` is `scheduled` and `dispatch_pause.reason` equals `paused_reason`. That includes one that a chat set or moved by hand before this card. The reason matters because `budget_pause_until` keeps the old episode when a limit replaces a start, and both can end at the same second.
- A start replaces the pause fields, so `dispatch_pause.limit_until` keeps the end of the limit under it: the later of the active limit's end and the `limit_until` already there. Each later move carries it on. It is absent when no such limit is still to end.
- The stored reason is `scheduled start`, or `scheduled start: TEXT`. The prefix keeps an operator's text from being read as a quota reserve reason.
- Each new time or reason gets a new `dispatch_pause` with its own id and window `scheduled`, and so one `dispatch_paused` notice with that time. Nothing else in `budget.json` changes.
- Success prints `scheduled start: <UTC to the second>` on a line of its own.
- REPO, the 60 second wait for the lock and its release follow `hold`.
- No change to `budget_pause_until`, to when a pause ends, to any quota rule or to `scripts/tick.sh`.

## Checks

- red: bash scripts/schedule-a-start-contract-smoke.sh
- green: bash scripts/cap-and-hold-verbs-contract-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/pause-lifecycle-contract-smoke.sh
- green: bash scripts/quota-pause-clears-early-contract-smoke.sh
- green: bash scripts/quota-hold-visibility-contract-smoke.sh
- green: bash scripts/budget-cap-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all the Checks from the checkout root, one at a time. Named cases belong to Check 1.

1. **One verb sets and moves the start (P-20261222-782c).** `set` covers both time formats, a reason, a registry name and the order of options. `move` covers later, earlier, a new reason, the same again, and a start that a chat set or moved by hand. Both count one new notice for each new time.
2. **An operator hold stays as it is.** `hold` compares it in five states, for a start that is set and one that is moved.
3. **No limit is cut short.** `limits` covers a provider refusal, a quota reserve pause, a limit under a scheduled start, one that replaced a start, one found only in `pause_windows`, and limits that are over. `covered` moves a start back after it replaced a quota pause, directly and after more moves, and has a limit with the same end as the start, two limits, and one that was lifted.
4. **It is a real pause.** `starts` checks that dispatch is paused before the time and open after it, that a new UTC day does not drop it, and that the first start is announced.
5. **Bad input and failed writes change nothing.** `usage`, `unsaved` and `lock`. `lock` shows the wait, not its 60 second end: the verifier cites the lines that make `schedule` use the same wait as `hold`.
6. **It is documented.** `guide` checks the usage text, the manual and both places in `docs/tick-loop.md`. `schema` checks that `schemas/budget.json` declares what the verb writes. The verifier reads the schema changes for accuracy.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only files in Scope changed.

The named cases and Checks settle criteria 1 to 5 and the documents in 6. The two readings named in 5 and 6 and criterion 7 are the verifier's own, and this list is the whole of them. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/schedule-a-start-contract-smoke.sh`
- **Assertions digest:** `sha256:d7a560aab230ac1eb5005873a67d811f7cd1a8177a96bafb2d8203edc991e15f`
- **Oracle proof:** Red on `5994a536`, exit 1, without card 399, which is not a cause of the failure. Every case fails because the verb or its text is absent. The first line starts `FAIL: 411-schedule-a-start: set: a minute: schedule exited 1: unknown command: schedule`. An uncommitted stand-in on top of the one for card 399 passes all eleven cases on the host and in the Codex sandbox. Each of 36 mutants of it fails the case for its rule. Logs are author scratch, not committed.
- **Residual risk:** A quota pause that a start replaced no longer clears early when its window resets, so the start cannot move before the published reset even if quota is back sooner. A limit that a chat overwrote by hand before this card cannot be known. A stage in flight when the start is set finishes its worker, and its verifier then waits for the time. To start sooner, move the time to the next minute: there is no verb to cancel. `starts` calls the budget functions the tick uses and does not run a whole tick. `scripts/lib/fleet_watch.py` calls every pause that is not a quota reserve a provider limit, so the fleet picture mislabels a scheduled start.
- **Preparation receipt:** Harness card. Seats checked, scope closed over the readers of `paused_until` and `dispatch_pause`, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

- The wording of a scheduled pause in `scripts/lib/fleet_watch.py` and the tickers.
- A verb that cancels a scheduled start.
- Repeating or per-stage schedules.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for one verb in an existing script. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. Colours in Checks describe the base; the candidate must exit 0 on all of them. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered test fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. The registry, homes and budgets are disposable. Never run `autometta schedule` on a real subscriber.
