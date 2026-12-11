# Stage card 230: Each chat has its own routine wake allowance, and a held routine wake shows

## Metadata

- **Authored:** 2026-12-03
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Original draft:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/230-per-chat-wake-share
- **Proposal:** P-20261201-555f
- **Also closes:** P-20261201-6333
- **Depends on:** 229-tick-loop-signals
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 3 December 2026 ("why dont we split model families like normal?"): cross-family pairing, Codex worker on the OpenAI subscription and Claude verifier, run from the autometta-batch clone. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on `scripts/lib` work: the change reaches the reservation order in `scripts/lib/wakeups.py`, where a wrong count either starves a chat or lets one chat spend the whole fleet allowance. Claude Opus 5.5 verifies because this card changes harness scripts, where the run-design default is a premium Claude verifier: a cheap tier that games a harness smoke games every later run.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, read-only shared review on 3 December 2026.

## Surfacing concern

The routine wake allowance is counted across the whole fleet, so the chat that is busiest uses the pool and every other chat goes without.

- On 30 November 2026 the autometta orchestration chat used all 24 routine wakes in a rolling day. On 1 December 2026 emergence-lab's live run (170 worker finished, verifier PASS, landed, 188 started) produced five eligible routine events for a live, error-free owner and none was reserved until a slot freed at 11:26Z. The operator noticed before the chat did (P-20261201-555f, evidence `20261130T2151Z-emergence-lab#11` and `170-metrics-chart`).
- The operator approved the proposal on 1 December 2026 and, as an interim step, raised the fleet limits in the host's `wakeups/limits.json` (hourly 200, daily 2000, routine hourly 120, routine daily 1500, card hourly 20) so the pool could not be reached for two weeks. That hides the defect rather than fixing it: it also removes the bound that stops one chat spending the provider window.
- On 1 December 2026 the batch chat last received the 212 landing. Its routine 213 and 214 batch stayed queued when 215 failed at 14:34 UTC, with no wake error, and the operator alerted the chat about half an hour later. The picture and `wakeups.sh status` showed no held wake, its age or the reason, so nobody could tell a quiet fleet from a held one (P-20261201-6333, evidence `stage-cards/215-landing-correctness.md` and `scripts/lib/wakeups.py`).

The operator decided on 3 December 2026 ("yes"): the routine daily cap applies per owning chat at 24 a day by default; the fleet-wide caps stay as a backstop at their current raised values and are not lowered; the per-chat default lives in code and is overridable in `limits.json` under a new key; and a routine wake that is held undelivered while an action is waiting is shown with its reason and age in the fleet picture and in `wakeups.sh status`. P-20261201-555f was approved on 1 December 2026 and P-20261201-6333 on 3 December 2026 (weekly review item B8).

## Objective

One busy chat can never starve another chat's routine wakes, and a routine wake that is held while an action waits is visible, with its reason and age, in `scripts/wakeups.sh status` and in the fleet picture.

Definitions this card fixes, so no seat has to infer them:

- **Chat.** What `chat_key(owner)` in `scripts/lib/wakeups.py` returns: the pair (`family`, `session`). A chat that owns several scopes is one chat and has one share, as it already has one place in the reservation order and one outstanding wake.
- **A chat's routine count.** The number of entries in `state["attempts"]` with `class` other than `action`, inside the rolling 24 hours the code already keeps, whose `session` equals the chat's `session` and whose `family`, when the entry records one, equals the chat's `family`. `reserve` writes `family` on every new attempt; an older entry without it counts by `session` alone.
- **The per-chat routine daily cap.** A new entry in `LIMITS`, key `chat_routine_daily_cap`, constant `CHAT_ROUTINE_DAILY_CAP = 24`, allowed range 0 to 10000 (as `routine_daily_cap`). It therefore appears in `wakeups.sh limits` under `in_force`, `defaults` and `allowed`, is settable with `--set chat_routine_daily_cap=N`, and is refused outside its range by the same validation as every other key. With 0, no chat receives a routine wake.
- **Routine selection.** In `reserve_next`, a chat whose routine count has reached `chat_routine_daily_cap` is skipped for the routine class only: the loop moves on to the next owner (`continue`), it does not stop the class (`break`). Action reservations ignore the per-chat cap entirely.
- **Fleet backstop.** The fleet-wide `routine_hourly_cap`, `routine_daily_cap`, `hourly_cap`, `daily_cap`, `card_hourly_cap` and `cooldown_seconds` keep their meaning and their code, and still stop every chat when reached. The code defaults do not change. The host's `limits.json` is not read, written or cleared by this stage; lowering or clearing it is the operator's step after landing.
- **A held routine wake.** An eligible routine event (the same eligibility `eligible_events` applies: kind in `KINDS`, within `MAX_AGE`, after the owner's registration, not already seen, not an action) for a live owner that `reserve_next` did not reserve at the time of the call. The helper `held_routine(state, events, now)` in `scripts/lib/wakeups.py` returns one row per live chat with at least one such event, and changes nothing in `state`. A row has `scope` (the first of the chat's scopes holding a held event, in registration order), `family`, `session`, `events` (the number held), `oldest_age_seconds` (now minus the oldest held event's `created_at`, a whole number), `reason` and `action_waiting`.
- **Reason.** The first that applies, in this order, as exactly one of these strings: `delivery error latched` (any owner of the chat has an `error`), `outstanding batch` (any owner of the chat has a `pending`), `fleet cooldown` (the fleet's last attempt is within `cooldown_seconds`), `chat cooldown` (the chat's last send is within `cooldown_seconds`), `fleet hourly cap`, `fleet daily cap`, `fleet routine hourly cap`, `fleet routine daily cap`, `chat routine daily cap`, `card hourly cap` (every held event is for a card at its cap), `debounce` (the newest eligible batch is under `DEBOUNCE` seconds old). When none applies the helper emits no row, because nothing is held.
- **Action waiting.** `action_waiting` is true when the chat has an eligible action episode not yet reserved, or when its outstanding batch has `class` `action` and has not been acknowledged. The fleet picture treats a held routine wake as needing a look only when it is true.
- **`wakeups.sh status`.** Still prints the state as JSON, and adds a top-level key `held_routine` holding the rows (an empty list when none). It reads the lifecycle events the way `flush` does (`records(repos())`) and writes nothing. When the events cannot be read the key is `null`, never an invented empty list.
- **Fleet picture.** `scripts/lib/fleet_watch.py` carries the same rows in the picture under `wakeups.held_routine` (computed from the state file and the lifecycle events of the enabled repos, with no write), prints one line under the existing `wakes` line for each row, of the form `held routine wake: <scope name> <family> <reason>, <n> events, oldest <span>` followed by ` (action waiting)` when `action_waiting`, and adds, for each row with `action_waiting`, a watched signal `routine-wake-held` whose scope is the repo name and whose subject is the session. A row without `action_waiting` is shown but raises no signal.

## Inputs (read these in your own context)

- `scripts/lib/wakeups.py` (`LIMITS`, `limits`, `chat_key`, `eligible_events`, `reserve_next`, `reserve`, `flush`, `main`'s `status` branch)
- `scripts/wakeups.sh`
- `scripts/lib/fleet_watch.py` (`fleet_picture`, `render`, the `wakeups` block near the `wake-allowance-low` signal)
- `scripts/lib/lifecycle_events.py` (`records`)
- `scripts/lib/test_wakeups.py` (the cap, limits and ordering tests: `test_hourly_and_daily_caps_persist_across_restart_and_owner_changes`, `test_operator_limits_replace_the_defaults_only_while_the_file_is_valid`, `test_limits_verb_refuses_a_value_outside_its_range_and_changes_nothing`, `test_one_flush_wakes_one_chat_unless_the_operator_allows_more`)
- `scripts/fleet-watch-smoke.sh` (the wake fixture and the picture assertions)
- `docs/tick-loop.md` ("Bounded native idle wake-ups": the limits paragraph and the bounds table)
- `skills/watch-the-watchers/SKILL.md` (where it lists the picture's signals, if it does)
- `scripts/per-chat-wake-share-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/lib/wakeups.py`: the `chat_routine_daily_cap` limit and its code default, the per-chat skip in `reserve_next`, `family` written on every new attempt in `reserve`, the `held_routine` helper, and the `held_routine` key in the `status` output, all as defined above. No other limit, constant or code path changes.
2. `scripts/lib/fleet_watch.py`: the `wakeups.held_routine` rows, the printed line and the `routine-wake-held` signal, as defined above. The picture stays read-only.
3. `scripts/lib/test_wakeups.py`: new cases for the per-chat cap and the held rows (the closed list in criterion 3's seat note is the verifier's; the worker adds its own proofs beside the existing ones). Existing assertions are not weakened.
4. `docs/tick-loop.md`: in the limits paragraph, `chat_routine_daily_cap` joins the settable names; in the bounds table, a row `Routine within one chat | 24 per rolling 24 hours (chat_routine_daily_cap)`; a sentence that the fleet totals remain a backstop; and a sentence naming `held_routine` in `wakeups.sh status` and the fleet picture.
5. `skills/watch-the-watchers/SKILL.md`: only if it lists the picture's signals or the wake line, one added mention of `routine-wake-held` and the held-wake line. If it lists neither, leave the file unchanged and say so in the envelope.
6. `scripts/per-chat-wake-share-contract-smoke.sh`: the frozen test, authored by the orchestrator in the batch clone before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

Path claims: `scripts/lib/wakeups.py`, `scripts/lib/fleet_watch.py`, `scripts/lib/test_wakeups.py`, `docs/tick-loop.md`, `skills/watch-the-watchers/SKILL.md`, `scripts/per-chat-wake-share-contract-smoke.sh`.

The wake-up safety model is unchanged: one outstanding wake per chat, the fleet cooldown, the digest limits, action priority and the lease rules. Without the new key set, a fleet with one chat behaves as on the base, because the per-chat default equals the fleet routine default (24). `limits.json` is read only through the existing `limits()` validation, so a malformed or out-of-range file still changes nothing. `status` and the fleet picture write nothing, take no lock the `flush` path does not already take, and never reset a safety counter. No new dependency, daemon or file. No test or seat reads or writes the host's `wakeups` directory; fixtures use `AUTOMETTA_HOME` in a temporary directory. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative.

## Checks

- red: bash scripts/per-chat-wake-share-contract-smoke.sh
- green: bash scripts/wakeups-smoke.sh

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/per-chat-wake-share-contract-smoke.sh` and it exits 0. Baseline: red on preparation revision `584e397`; see Oracle proof. The test uses fixture wake-up state, lifecycle events and `limits.json` under a temporary `AUTOMETTA_HOME`, with the real `scripts/lib/wakeups.py`, `scripts/wakeups.sh` and `scripts/lib/fleet_watch.py`, and starts no agent. Its cases are a closed list: (limit-key) `wakeups.sh limits` lists `chat_routine_daily_cap` with default 24 and allowed range 0 to 10000, `--set chat_routine_daily_cap=5` is stored and reported in force, and values 10001, -1 and `many` are refused with nothing changed; (busy-chat) with fleet limits raised as in the operator's file and one chat already holding 24 routine attempts in the day, a second chat with an eligible routine event is reserved, and the first chat's next routine event is not; (chat-count) the count is per chat, not per scope, so a chat owning two scopes shares one allowance, and an old attempt with no `family` counts by `session`; (fleet-backstop) with the per-chat cap untouched and the fleet `routine_daily_cap` reached, no chat is reserved, and the fleet limits file is byte-identical before and after; (action-unaffected) a chat at its per-chat routine cap still has an eligible action reserved; (zero) `chat_routine_daily_cap=0` reserves no routine wake and still reserves an action; (held-status) `wakeups.sh status` shows a `held_routine` row with the reason, the age and `action_waiting` for each of: a chat with an outstanding action batch and a queued routine event (`outstanding batch`, `action_waiting` true), a chat inside its cooldown (`chat cooldown`), a chat at its per-chat cap (`chat routine daily cap`), and a chat with a latched error (`delivery error latched`), each with the age of its oldest held event, and shows an empty list when nothing is held, and the state file is byte-identical before and after the call; (held-picture) the fleet picture JSON carries the same row under `wakeups.held_routine`, its text carries the `held routine wake:` line, the `routine-wake-held` signal appears for the row with `action_waiting` and not for a row without it, and the picture writes nothing; (docs) `docs/tick-loop.md` names `chat_routine_daily_cap`, the table row and `held_routine`.
2. Both seats run each listed regression offline and require exit 0: `bash scripts/wakeups-smoke.sh`, `bash scripts/action-wake-policy-contract-smoke.sh`, `bash scripts/wake-lease-until-contract-smoke.sh`, `bash scripts/verifier-tick-wake-smoke.sh`, `bash scripts/fleet-watch-smoke.sh`. Each runs with a fresh temporary `AUTOMETTA_HOME`, `PHAT_CONTROLLER_HOME` set to a temporary directory, and `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`. Baseline: see the measured preparation receipt below; any regression red on the dispatch base is run on the base and on the run tree and must show the same first failing line and no new one.
3. Verifier judgement, from the Claude verifier seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) Reading the diff, the per-chat skip in `reserve_next` is a `continue` that leaves the action class and the other chats untouched, and the fleet checks (`daily_cap`, `hourly_cap`, `routine_hourly_cap`, `routine_daily_cap`, `card_hourly_cap`, cooldown) are as on the base. (b) `held_routine` and the `status` branch change nothing in `state`, take no write path and do not call `save`. (c) The `docs/tick-loop.md` paragraph, table row and sentences say what the Definitions above say, with no claim the code does not keep, and the host's `limits.json` is nowhere read or edited by the diff. (d) The diff edits no file outside Deliverables 1 to 6 and adds no em dash, banned word or absolute path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

**Preparation regression receipt.** Preparation baseline in the offline Codex workspace-write seat on `584e397`, with the approved preparatory test changes present: 5 green (all listed regressions).

## Contract test

- **Test file:** `scripts/per-chat-wake-share-contract-smoke.sh`
- **Assertions digest:** `sha256:adc9ace8adb6b38c2163f72bad685c39eb782c236352d8c9c2bc62d37a970828`
- **Oracle proof:** Base `584e397` returned exit 1. A chat with 24 routine attempts received another wake; the default cap key and held_routine summary were absent. Fleet backstop and action controls passed.


**Cold-read disposition.** The new attempt family is a deliverable, confirmed on a fresh reservation. The status fixture dates its held event and checks elapsed seconds, the signal and read-only state.

## Out of scope

- Lowering, clearing or editing the host's `wakeups/limits.json`; clearing it is the operator's step after this lands (`wakeups.sh limits --clear`).
- Any new recovery that releases a held wake early or bypasses a cap. P-20261201-6333 asked for "bounded recovery inside the existing wake limits"; this stage only surfaces the held wake, and a recovery path is a separate decision.
- Changing the fleet-wide caps' code defaults, the cooldown, the debounce, the lease rules or the digest format.
- Per-chat shares for the action class or for the hourly caps.
- The lifecycle hooks and the Claude waiter.

## Budget

- **Preparation allowance:** 10% of the one-attempt estimate, including the shared cold read.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 5M cache-inclusive tokens for one worker and verifier attempt: one limit key and one skip in a 700-line module, a read-only helper with eleven reason branches, a status key, a picture block and a signal, new unit cases, and two prose edits; the verifier runs the frozen test and five regressions and reads one reservation loop.

## Dispatch envelope

Worker writes `state/envelopes/230-per-chat-wake-share.json`. Verifier writes `state/verifiers/230-per-chat-wake-share.json`. The worker cites the frozen test red before the change and green after it, and each regression in criterion 2. The verifier cites, for criterion 3 (a) and (b), the lines of the `continue` and of the helper it read.

## Family-specific notes

The Astra worker uses Codex workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`); the Claude verifier runs through `claude -p` outside the worker sandbox, and judges with the same offline commands. The frozen test runs offline without a GUI. `test_wakeups.py` already models a sandbox that cannot bind an AF_UNIX socket; new cases keep to that fixture.
