# Stage card 419: A chat can see its routine wake share, and is told when it is spent

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/419-routine-share-shows
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261223-eec2
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 414-author-fixer-and-cutover-guidance
- **Scope:** scripts/lib/wakeups.py, scripts/lib/test_wakeups.py, skills/yolo/SKILL.md, scripts/routine-share-shows-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at high effort for a change in the wake broker, where a slip silences or floods chats. Opus 5.6 independently checks that no wake is added and no bound moves.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

Card 230 gave each chat its own share of routine wakes, `chat_routine_daily_cap`, 24 in a rolling day. On 22 and 23 December 2026 an attended run of eight stages used its 24 in about thirteen and a half hours. After that three landings and the end of the run sent no wake, and one push waited 16 minutes for the 30-minute backstop. The operator had raised the fleet bounds for the run, but nothing showed that this one had stayed at 24. `scripts/wakeups.sh status` names the cap only once a wake is already held, and the start check in `skills/yolo/SKILL.md` looks at the fleet's caps only.

## Objective

A chat's routine wake share, and the moment it is spent, are visible to that chat before it relies on it.

## Inputs (read these in your own context)

- `scripts/routine-share-shows-contract-smoke.sh` (frozen). Read it first.
- `scripts/lib/wakeups.py`: `chat_key`, `chat_routine_count`, `render_digest`, `reserve_next`, `reserve`, and the `status` branch of `main`.
- `scripts/per-chat-wake-share-contract-smoke.sh`: what card 230 froze, to read only.
- `skills/yolo/SKILL.md`: step 4 of the start check, "Check that events can reach you".

## Deliverables

1. `scripts/lib/wakeups.py`, status: a top-level key `routine_share` with one row for each live chat, whatever number of scopes it owns.

| Field | Value |
| --- | --- |
| `family`, `session` | The chat, as `chat_key` gives it |
| `used` | Its routine wakes in the last 24 hours, counted as `chat_routine_count` counts them |
| `cap` | `chat_routine_daily_cap` in force |
| `next_free_at` | `null` while `used` is under `cap`, or when `cap` is 0. Otherwise the UTC time, such as `2026-12-24T11:38:00Z`, at which enough wakes are a day old for one more to be sent. After a cap is lowered that is not the oldest one. |

2. `scripts/lib/wakeups.py`, wake text: a routine wake that brings the chat's count to its cap carries one added line. It says how many of how many are used, as in `24 of 24`, gives the time of the next free one, and says that until then routine events wait for the chat's own backstop while confirmed actions still wake it.
3. `skills/yolo/SKILL.md`, step 4: read this chat's row under `routine_share`. A stage uses about three routine wakes, and a fix loop more. Compare what is left with three times the number of queued stages, and if it is short tell the operator, who may raise `chat_routine_daily_cap` or accept that landings wait for the backstop.

## Constraints

- No bound changes, no default changes, and no wake is added: the line travels on a wake that was going out anyway.
- An action wake never carries the line, and a spent share still never stops one.
- A wake stays within `MAX_MESSAGE`, and the line is not what gets cut.
- `status` still writes nothing. Its other keys keep their names and values.
- Only the operator raises a cap. The skill gives the chat no authority to do so.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/routine-share-shows-contract-smoke.sh
- green: bash scripts/routine-share-shows-contract-smoke.sh quiet_before action_quiet
- green: bash scripts/per-chat-wake-share-contract-smoke.sh
- green: bash scripts/wakeups-smoke.sh
- green: bash scripts/action-wake-policy-contract-smoke.sh
- green: bash scripts/wake-run-owner-contract-smoke.sh
- green: bash scripts/wake-delivery-gaps-contract-smoke.sh
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- red/green after 414-author-fixer-and-cutover-guidance: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all nine Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **The share shows (P-20261223-eec2).** Check 1: `status_share`, `status_spent`, `lowered_cap`, `zero_cap` and `shared_chat` hold the table in Deliverable 1.
2. **The chat is told once.** Check 1: `last_wake` and `last_wake_fits`. Check 2: a wake that leaves room says nothing, and an action wake goes out past a spent share without the line.
3. **The start check asks.** Check 1, `yolo_check`. The verifier quotes the added passage and confirms that it gives the chat no authority over a cap.
4. **Nothing else moved.** Checks 3 to 9 stay green.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only files under Scope changed. It reads the diff and confirms that no value in `LIMITS` and no reservation condition changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/routine-share-shows-contract-smoke.sh`
- **Assertions digest:** `sha256:0c9f703997d5379570f62f9f31c714c81456b436cc5c5659232a1390e885f0cd`
- **Oracle proof:** At `7c1cc006` Check 1 exits 1: `status_share: status has no routine_share list`. The other four status cases fail the same way, `last_wake` and `last_wake_fits` for want of the line, and `yolo_check` because step 4 does not read `routine_share`. `quiet_before` and `action_quiet` are controls and pass on the base. All ten pass on a disposable stand-in, on the host and in the Codex worker sandbox. Fifteen altered stand-ins each turned their named case red (`mut419.log`). 29 existing smokes that exercise wakes or name the yolo skill exit 0 on the base and on the stand-in (`reg419.log`). Card 414's frozen test gives the same result in each of its cases with and without the change, on a tree without 414's own edits. The logs are author scratch, not committed.
- **Residual risk:** Three wakes for a stage is a rule of thumb from one run, which used 24 for eight stages and two fix loops. If the last wake itself is lost, the chat learns of the spent share only from `status`.
- **Preparation receipt:** Harness card. Seats checked, consumers of the wake text and of `status` searched for, base red and stand-in green recorded, mutants run, existing wake and yolo smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

Raising the default share, a separate notice when it is spent, the fleet picture, and `docs/tick-loop.md`, which another build clone owns.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for one status key, one line of wake text and one passage of a skill. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside the named files fails acceptance.

## Family-specific notes

Use Bash and Python 3. Everything runs offline in a private controller home, and no native wake is sent. No Check needs the process table.
