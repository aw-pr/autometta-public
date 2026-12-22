# Stage card 368: Close three gaps in wake-up delivery

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/368-wake-delivery-gaps
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261117-c08d
- **Also closes:** P-20261127-3f2b, P-20261222-02c5
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 367-fleet-watch-sees-parked-and-waiting
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Three bounded changes to one Python broker and one hook, each with its rules settled below, so Sol 6.2 works at high effort and Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 729d7e9; findings folded in at 4db4e4aa: one delivery record per recipient, `unreadable` kept apart from `resolved`, frozen cases for malformed `decisions` and a released reservation, and the run slot moved to card 379.
- **Scope:** scripts/lib/wakeups.py, scripts/hooks/escalation-context.py, scripts/wake-delivery-gaps-contract-smoke.sh

## Surfacing concern

- **P-20261127-3f2b.** On 27 November 2026 a verifier FAIL reached a chat through its prompt hook and was worked, then woke the same chat about ten minutes later. The hook keeps its own record of what it showed and the broker never reads it. The frozen test reproduces this on the base.
- **P-20261222-02c5.** Cards 221 and 351 stopped check-ins and task notifications counting as the operator. A message from another Claude session still does. Every one recorded in this machine's transcripts, 14 in all, opens with the sentence `Another Claude session sent a message:`, a new line and a tag. Claude Code's hook documentation confirms that such messages run the prompt hook.
- **P-20261117-c08d.** A stage failed on 16 November and its chat was never woken. The state kept 24 attempts and no error, so nothing could say why. `held_routine` explains routine wakes only, and only while they are held. With no live owner the broker returns before it looks at any event.

## Objective

No chat is woken for a notice it has already been shown or renewed by a message no person wrote, and the wake state says of every action notice whether it still stands, who was told and what holds it.

## Inputs (read these in your own context)

- `scripts/lib/wakeups.py`
- `scripts/hooks/escalation-context.py`
- `scripts/wake-delivery-gaps-contract-smoke.sh`, the frozen test
- `scripts/lib/lifecycle_events.py`, only `live_wake_episode`, `halt_episode` and `records`
- `docs/tick-loop.md`, "Bounded native idle wake-ups"

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. **Notices a hook has shown (3f2b).** After `scripts/hooks/escalation-context.py` prints its context, the lifecycle notices printed in full count as seen by that chat (family and session) in every wake slot it holds.

| Rule | Detail |
| --- | --- |
| Effect | No later wake to that chat carries the notice, for as long as the event could still wake it: up to `ACTION_MAX_AGE`, where `seen` today is pruned after 15 minutes |
| Not affected | Another chat's wake, the fleet owner's fallback for a stuck chat, and aged escalations |
| Not counted | Notices behind the `+N more` line or folded into the history summary |
| Failure | Best effort. A busy wake lock, a missing wake state or any error leaves the hook's output and exit unchanged and never waits. The hook never creates the wake state. A missed mark costs one repeated wake |

2. **Messages from another session (02c5).** A prompt that begins with exactly `Another Claude session sent a message:`, a newline and `<` is treated as a check-in is today: it registers, renews and reopens nothing. The sentence without the tag, or the text later in a prompt, is human.

3. **What became of an action notice (c08d).** The wake state keeps `decisions`, keyed by event id, updated on every broker pass while wake-ups are enabled, including when no owner is live. One row is one notice. It says whether the decision behind it still stands, and holds one delivery record per recipient, so a chat the hook told and the fleet owner a wake later reached each keep their own outcome. `status` prints `decisions`, and `undelivered_actions`.

| Row field | Meaning |
| --- | --- |
| `kind`, `repo`, `stage`, `created_at` | From the event. Only action notices get a row, and a decision already resolved when first seen gets none |
| `eligible_at` | The first pass that considered it. It never moves |
| `at` | When the row was last decided |
| `scope`, `family`, `session` | The slot and chat the notice is routed to now, or null with no live owner. This is the route, not a recipient |
| `status` | `open` (the decision is still live), `unreadable`, `resolved` (the queue or budget was read and the decision has ended) or `expired` (past `ACTION_MAX_AGE`, so no lifecycle wake can carry it). `resolved` and `expired` are final. `unreadable` is not: the next readable pass decides again |
| `reason` | Why nobody has been told yet. Null once a wake carries it or its routed chat was shown it, after a `failed` wake (that chat is not offered it again), and on a resolved row. An expired row keeps its last one |
| `deliveries` | A list, oldest first, of `{outcome, at, scope, family, session, batch}` |

| Delivery `outcome` | Meaning |
| --- | --- |
| `reserved` | In a wake that has not been claimed. `batch` names it. Every other outcome but `hook` replaces this one in the same record |
| `received` | The Claude waiter claimed that wake, or the Codex marker prompt arrived |
| `unclaimed` | A Claude reservation was released unclaimed. The notice may be offered again, which is a new record with its own batch |
| `failed` | The native queue refused the wake |
| `hook` | The prompt hook showed it to a chat that holds a live slot. `batch` is null. One per chat |

   **Unreadable is not resolved.** `live_wake_episode` returns nothing both when a decision has ended and when it cannot tell. Record `unreadable`, with reason `state unreadable`, when the `state.yaml` or `budget.json` it depends on is missing, does not parse or has the wrong shape: `stages` not a list of objects, the stage's id listed twice, its `integration` neither an object nor null, `halted` not a boolean, or a halt with no readable time or reason. Leave which notices can wake a chat exactly as it is.

   `reason` for an open row nobody carries is the first that holds after the pass has made its reservations, in this order: `no live owner`, `registered later` (the owner registered after the event), `delivery error latched`, `outstanding batch`, `chat not listening`, `fleet cooldown`, `chat cooldown`, `fleet hourly cap`, `fleet daily cap`, `debounce`, else `next flush`.

   `undelivered_actions` lists, each with its `id`, the rows that are not `resolved` and have no `received` or `hook` delivery. Keep the newest 200 rows by `created_at` and none older than seven days. A malformed `decisions` value or row is dropped and rebuilt, and never costs a wake or a `status`: it is a record and not a safety counter.
4. `scripts/wake-delivery-gaps-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- Only the Scope paths may change. `scripts/lib/test_wakeups.py` and every existing smoke stay unedited, and the green Checks stay green.
- No cap, cooldown, debounce, lease length, digest size or freshness rule changes. No event wakes a chat that it could not wake before. The state file version stays 1 and a state written before this card loads.
- `status` and the fleet picture never write.
- The documentation lines for `decisions` and the new prefix belong to the cards that own `docs/tick-loop.md` and the skills. Do not edit those files.
- Never run `scripts/wakeups.sh` against the real controller home. Set `AUTOMETTA_HOME` to a temporary directory for every command, as the smokes do.
- Prose is British English with no em dashes and none of the words the repo bans.

## Checks

- red: bash scripts/wake-delivery-gaps-contract-smoke.sh
- green: bash scripts/wakeups-smoke.sh
- green: bash scripts/action-wake-policy-contract-smoke.sh
- green: bash scripts/per-chat-wake-share-contract-smoke.sh
- green: bash scripts/fleet-escalation-wake-contract-smoke.sh
- green: bash scripts/idle-budget-wake-contract-smoke.sh
- green: bash scripts/fleet-slot-explicit-contract-smoke.sh
- green: bash scripts/lease-until-bounds-the-wake-lease-contract-smoke.sh
- green: bash scripts/wake-lease-until-contract-smoke.sh
- green: bash scripts/escalation-context-smoke.sh
- green: bash scripts/bounded-hook-history-smoke.sh
- green: bash scripts/catch-up-collapse-contract-smoke.sh

## Acceptance criteria

Both seats run `bash scripts/wake-delivery-gaps-contract-smoke.sh`. It exits 0 and prints the `PASS` line named in criteria 1 to 3. Baseline: red at `hook-shown`, and each other case is red when run alone.

1. (P-20261127-3f2b) `PASS hook-shown`.
2. (P-20261222-02c5) `PASS peer-prompt`.
3. (P-20261117-c08d) `PASS decisions`.
4. Both seats run the other eleven Checks and each exits 0. Baseline: all green.
5. The verifier reads `git diff <dispatch-base-sha> -- scripts/lib/wakeups.py scripts/hooks/escalation-context.py` with the recorded SHA and confirms these cases, which are the whole of the criterion: (a) the hook's mark takes the wake lock without waiting and its errors are swallowed; (b) a prompt from another session returns before any state change in both `observe` and `wait`; (c) recording decisions happens after reservation, under the same lock, and cannot add, drop or reorder a reservation; (d) each return of nothing in `live_wake_episode` that means "cannot tell" yields `unreadable`. The frozen cases cover every shape deliverable 3 lists except two: a halt with no readable time or reason, and a `state.yaml` damaged while a `token-cap` halt depends on it. Read for those.
6. The verifier runs `git diff --name-only <dispatch-base-sha>` and finds only Scope paths.

Anything else the verifier finds goes in `additional_findings` with its reproduction and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/wake-delivery-gaps-contract-smoke.sh`
- **Assertions digest:** `sha256:9e12a82aa7aaeacd7e5ee3fe87d07c6a6c14b38f9c7255a8a21860e0be920c95`
- **Oracle proof:** At `bd5202a` the smoke exits 1 at `hook-shown`: "a blocked notice the hook had shown woke the same chat". The case first passes its control, an unseen action waking its chat, so the broker was reached. Run alone, `peer-prompt` is red because a session message renewed a lease, and `decisions` because `status` has none. On a stand-in (`wakeups.py`, `escalation-context.py`) built on card 367's, all three pass, on the host and in the Codex sandbox. Thirty-seven single changes (`mut368.py`, `mut368d.py`, results in `mut368-r2.txt`, `mut368d.txt`) were each caught, one of them only after its case was tightened. Those files are author scratch, not committed.
- **Residual risk:** The session-message text is taken from recorded transcripts, not from a captured hook payload. An unmarked scheduled prompt still counts as human. A notice a chat with no wake slot was shown leaves no delivery record. A `reserved` record older than a few minutes means a chat that was offered a wake and has not taken it.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in, mutants and regression rehearsal ran at `bd5202a`. Usage is recorded by the parent.

## Out of scope

- A wake slot for one run (card 379, which depends on this one).
- Decisions for routine notices, and any change to `held_routine`.
- Unmarked scheduled prompts, and any other automated prompt.
- The fleet picture, the installed hooks' entries and any skill.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker and verifier pair: about 160 lines across two Python files, three rule tables to trace and Checks that take about three minutes together. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base; require exit 0 on the candidate. Record revision, command, exit status and observations. The verifier also confirms the frozen digest. Missing evidence, an altered frozen block or a change outside the Scope paths fails acceptance.

## Family-specific notes

The frozen test and the hook wrapper replace the headless-ancestor lookup, so they run the same way under `codex exec` and `claude -p`. `scripts/wakeups-smoke.sh` falls back to a fixture inode where the sandbox denies a socket bind. In the run worktree `state` is a symlink to the subscriber's state; leave it alone.
