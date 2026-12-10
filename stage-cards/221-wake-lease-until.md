# Stage card 221: The operator sets how long a wake-up lease lasts, and one verb renews them all

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/221-wake-lease-until
- **Proposal:** P-20261201-bce9
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. The waiter case now exercises the real wait loop with a fake clock for a ten-minute and a three-day lease.

## Surfacing concern

A wake-up lease lasts a fixed 12 hours (`LEASE` in `scripts/lib/wakeups.py`) and only a human prompt in the owning chat renews it. Three separate runs paid for that.

- On 1 December 2026 the operator set a stop time of Friday 18:00Z, 3.3 days away, and asked for wake-ups until then. No flag or limit can grant it, so the run was wake-up attended only while the operator prompted every 12 hours, and the 30-minute backstop carried the rest (P-20261201-bce9, evidence `20261130T2151Z-emergence-lab#8`).
- On 27 November 2026 a week-long run with one chat per repo and a master needed a prompt in every chat twice a day, and ten of thirteen registered owners were lapsed or closed with no notice (P-20261127-dbf8).
- The same day the autometta chat's lease lapsed at 18:17Z. The operator sent no message, yet the first 30-minute backstop check-in, a session cron prompt, passed the UserPromptSubmit hook at 18:43:54Z and re-registered the lease to 06:43:54Z the next day. A sanctioned backstop therefore extended attendance past the human-renewal bound on its own (P-20261127-6894, evidence `20261127T1723Z-autometta#3`).
- On 24 November 2026 the operator left before the yolo start questions and the wake-up lease belonged to a closed session. Attendance was backstop-only and reached a verifier failure 20 minutes late (P-20261124-2179, evidence `20261124T1815Z-promo-flow#1` and `#5`).

The four proposals are merged under P-20261201-bce9. The operator chose the design at the 1 December 2026 weekly review: "Lease-until + renew-all", approved as "Yes approve those and the policy ones" (policy item, explicit yes). It loosens the per-chat presence check on purpose, but keeps a human in the loop: only a human prompt, an explicit `enable --lease-until` and a terminal `renew` can extend a lease, and a scheduled check-in or wake-up prompt cannot.

## Objective

An operator can give a chat's wake-up lease an end time that reaches the agreed stop time (up to a fleet maximum of seven days), can renew every live chat from one terminal command, and a scheduled check-in no longer extends a lease; the yolo skill records its stop time as the lease and has a path for an operator who leaves without answering the start questions.

Definitions this card fixes, so no seat has to infer them:

- **Standard lease.** The existing 12 hours (`LEASE`). It is not made settable and the `limits` verb does not gain a key for it.
- **Fleet maximum.** Seven days (`LEASE_MAX`), counted from the moment `enable --lease-until` runs.
- **Operator-set end.** The `lease_until` field on an owner, an epoch second, written only by `enable --lease-until`. While it is later than now plus the standard lease, a human prompt or a same-session re-registration sets the owner's `expires_at` to the later of the two and never shortens it. After it has passed, the standard lease applies again.
- **`--lease-until` value.** An ISO 8601 time that names UTC: it ends in `Z` or `+00:00`. Anything else (no zone, another offset, text that is not a time) is refused. A time at or before now is refused with a message containing `past`. A time more than seven days ahead is refused with a message containing `7 days`; it is refused, not clamped. Every refusal exits non-zero and changes nothing, including the enabled flag and the state file.
- **`enable --lease-until` needs a chat.** It applies to the owner that this `enable` registers (`--session`, or `CODEX_THREAD_ID` for Codex). With no session it is refused, because there is no owner to hold the lease.
- **Human prompt.** A `UserPromptSubmit` whose prompt does not begin with `[AUTOMETTA_WAKE:` (a synthetic wake) or with `[AUTOMETTA_CHECKIN]` (a scheduled check-in). Both exclusions are prefix rules. A prompt that merely mentions the marker is human. A check-in prompt does not renew, revive a lapsed or closed owner, record a Codex transport or register a chat; it is otherwise treated as no event.
- **Live and unlatched owner.** `closed` is false, `expires_at` is after now, and `error` is empty. An outstanding `pending` wake does not stop a renewal.
- **`renew`.** Under the state lock, for every owner: a live and unlatched owner gets `expires_at` set to the later of its current value and now plus the standard lease, and the line `renewed <scope> until <UTC time as YYYY-MM-DDTHH:MM:SSZ>` is printed with the end now in force (an owner whose operator-set end is later keeps it and is still reported as renewed). Any other owner is left untouched and the line `not renewed <scope>: <reason>` is printed, the reason being exactly `closed`, `lapsed` or `delivery error latched`, checked in that order. `renew` never registers a chat and never clears an error. It exits 0 when it ran, whatever it listed.
- **Terminal only.** `renew` refuses, exits non-zero and changes nothing when `CLAUDECODE` or `CODEX_THREAD_ID` is set in its environment, and when wake-ups are disabled (message containing `disabled`).
- **Waiter bound.** The Claude waiter stops at the end of its session's live owner, less 30 seconds, rather than 12 hours after it starts. `waiter_seconds(state, session, now)` returns that figure in seconds, `0` when the session has no live Claude owner.

Decided on 1 December 2026 by the orchestrator under the operator's approval of the design ("Lease-until + renew-all"), recorded here so no seat infers them: a scheduled check-in is told apart by the `[AUTOMETTA_CHECKIN]` prefix its prompt carries, because nothing in the hook payload distinguishes it, and an unmarked scheduled prompt still renews; a time beyond the seven-day maximum is refused, not clamped; `renew` is terminal-only by a best-effort check of `CLAUDECODE` and `CODEX_THREAD_ID`, which a chat could defeat only deliberately; `renew` exits 0 whenever it ran and lists what it could not renew.

## Inputs (read these in your own context)

- `scripts/lib/wakeups.py` (`LEASE`, `live`, `register`, `observe`, `wait`, `main`)
- `scripts/lib/session_context.py` (read only: `interactive`)
- `scripts/lib/fleet_watch.py` (read only: `owner_view` and the `lease-ending` signals read `expires_at`, which keeps its meaning)
- `scripts/lib/test_wakeups.py` (read only, to keep `scripts/wakeups-smoke.sh` green)
- `skills/yolo/SKILL.md` ("Before the operator leaves", "Session holds", "What you never do")
- `skills/watch-the-watchers/SKILL.md` (setup step 4 and 5, the signal table row for `lease-ending`)
- `docs/tick-loop.md` ("Bounded native idle wake-ups", the bounds table and the paragraph after it), `docs/setup.md` (wake-up paragraph), `MANUAL.md` (the `autometta wake` row), `bin/autometta` (the `wake` usage line)
- `scripts/wake-lease-until-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/lib/wakeups.py`: add `LEASE_MAX` and the check-in prefix constant, a `lease_end(owner, now)` helper used by `register` (same-session re-registration) and by `observe` (human prompt), `enable --lease-until` as defined above (parsed and checked before any state is touched; recorded as `lease_until` and as the owner's `expires_at`), the `renew` verb as defined above, the scheduled-prompt exclusion in `observe` (every place it keys on a non-synthetic prompt: the renewal, the Codex transport capture and the registration of an unowned chat), and `waiter_seconds` used by `wait` in place of `LEASE - 30`. Synthetic wake handling is unchanged. `LEASE` stays 12 hours and out of `LIMITS`.
2. `bin/autometta`: the `wake` usage line lists `renew` and `--lease-until`.
3. `skills/yolo/SKILL.md`: (a) the stop-time question is bounded by the fleet maximum of seven days, not twelve hours, and the start prompt records the agreed stop time with `scripts/wakeups.sh enable <family> --session <id> --repo <repo> --lease-until <stop time UTC>` while the operator is still there, then confirms the owner's end in `wakeups.sh status`; (b) the backstop prompt it schedules begins with `[AUTOMETTA_CHECKIN]` and the skill says why (a check-in must not renew the lease, so the stop time stays the only bound); (c) a section "Run yolo, I'm off" for an operator who leaves without answering: take every value in force and say so, carry-over defaults to no, stop time defaults as in the start questions and never beyond the fleet maximum, and when the repo's wake-up owner is a closed or lapsed session the attending chat registers itself for the repo with `--lease-until` set to the stop time (never later) and logs it, which is the only lease move the skill allows; (d) "What you never do" keeps forbidding a renewal of a live owner's lease and says `renew` is the operator's terminal command; (e) the lines that say only a human prompt renews the lease are corrected to match.
4. `skills/watch-the-watchers/SKILL.md`: the backstop prompt begins with `[AUTOMETTA_CHECKIN]`, and the `lease-ending` and `fleet-lease-ending` row tells the operator to run `scripts/wakeups.sh renew` from a terminal or prompt the chat, still never renewing a lease itself.
5. `skills/agent-orchestrator/SKILL.md`: the line "Genuine user prompts renew it" says that a scheduled check-in does not.
6. `docs/tick-loop.md`: the wake-up section describes `--lease-until`, the seven-day maximum, `renew` (its output, its terminal-only rule), the `[AUTOMETTA_CHECKIN]` prefix, and the waiter bound; the sentence that calls the 12-hour lease unsettable and the table row "Registration and Claude waiter" are corrected.
7. `docs/setup.md` and `MANUAL.md`: one sentence each naming `enable --lease-until` and `renew` where wake-ups are described; the `autometta wake` row lists `renew`.
8. `scripts/wake-lease-until-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

Claims closure: `LEASE` and `expires_at` are read only by `scripts/lib/wakeups.py` and, for display, `scripts/lib/fleet_watch.py` and `scripts/lib/tui/render.py`, none of which changes. The prose that says a human prompt renews the lease is at `skills/yolo/SKILL.md`, `skills/agent-orchestrator/SKILL.md` and `docs/tick-loop.md`, all listed above. `skills/autometta-escalations/SKILL.md`, `skills/phat-controller/SKILL.md` and `templates/orchestrator-checklist.md` say only that a synthetic wake never renews a lease, which stays true.

## Constraints

`scripts/wakeups-smoke.sh` (39 tests) stays green and unedited. Synthetic wake prompts still cannot register a chat, renew a lease or produce events. No new state-file version: `lease_until` is an optional owner field and a state file without it behaves as today. The rolling caps, cooldown and one-outstanding-wake rule are untouched. `renew` and a check-in prompt never clear a latched error or acknowledge a pending wake. A chat session gains no way to extend a live lease beyond a human prompt and an explicit `enable --lease-until`, which the seven-day maximum bounds; the yolo skill uses the latter only to take over a closed or lapsed owner. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative, and nothing says where or how credentials are kept.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/wake-lease-until-contract-smoke.sh` and it exits 0. Baseline: red on 1 December 2026 at d1a8545, every one of its nine cases failing for the card's reason; the first failing line is `FAIL: 221-wake-lease-until: lease-until-sets-end: enable --lease-until exited non-zero for a time three days ahead`. The test asserts, with the real `scripts/wakeups.sh` and `scripts/lib/wakeups.py` against a temporary `AUTOMETTA_HOME` (the prompt hook run through a wrapper that replaces only `session_context.headless_ancestor`): (lease-until-sets-end) `enable --lease-until` sets `expires_at` and `lease_until` to the given time three days ahead; (lease-until-bounds) a time just inside seven days is accepted, and eight days, just over seven days, a past time, a zoneless time and non-time text are each refused with the stated message and leave the lease unchanged; (lease-until-needs-owner) with no session it is refused and no state file is written; (human-prompt-keeps-lease) a human prompt does not shorten an operator-set end, and after the end has passed gives the standard 12 hours; (scheduled-prompt-no-renew) a check-in prompt renews neither a live nor a lapsed lease and registers no chat, a prompt that only mentions the marker is human, and a human prompt still registers; (renew-all) with five owners (live, operator-set, closed, lapsed, latched) `renew` prints two `renewed` and three `not renewed` lines with the exact reasons, extends only the live one, never shortens the operator-set one and leaves the other three untouched; (renew-terminal-only) `renew` is refused with `CLAUDECODE` set, with `CODEX_THREAD_ID` set and while wake-ups are disabled, each leaving the lease unchanged, and works from a plain environment; (waiter-follows-lease) `waiter_seconds` follows the owner's end, about 12 hours less 30 seconds for a standard owner and about three days for an operator-set one, and is 0 for a closed or unknown session; (docs-and-skill) the skills, tick-loop doc, manual and CLI usage carry the new verbs, the marker and the seven-day maximum, and the old 12-hour wording is gone.
2. Both seats run the regressions and each exits 0, each with `AUTOMETTA_HOME="$(mktemp -d)"`: `bash scripts/wakeups-smoke.sh`, `bash scripts/action-wake-policy-contract-smoke.sh`, `bash scripts/fleet-watch-smoke.sh`, `bash scripts/verifier-tick-wake-smoke.sh`. Baseline: all four exit 0 at d1a8545 (about 1, 2, 11 and 2 seconds).
3. Verifier judgement, from the GPT seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) Reading the diff of `observe`: a check-in prompt cannot renew, revive, register or record a transport, a synthetic wake is still handled as before, and a human prompt on an owner with a later operator-set end does not shorten it. (b) Reading the diff of `main`: every `--lease-until` refusal happens before the state lock is taken or any state is written, and `renew` takes the lock once and prints one line per owner. (c) The yolo skill's "Run yolo, I'm off" section and the changed start question agree with what `enable --lease-until` and `renew` do, give the chat no way to renew a live owner's lease, and keep the stop time as the only bound on attendance. (d) The diff edits no file outside Deliverables 1 to 8 and adds no em dash, banned word, absolute path or sentence about where credentials are kept. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/wake-lease-until-contract-smoke.sh`
- **Assertions digest:** `sha256:cb032c14bae417b4890041e19880e10ae18bf9b7e64549a6f4bddf3d3753e456`
- **Oracle proof:** Nine cases, each runnable alone with `bash scripts/wake-lease-until-contract-smoke.sh <case>`. Red on 1 December 2026 at d1a8545: the six cases that call `enable --lease-until` or `renew` fail on `unrecognized arguments` or `invalid choice`, `scheduled-prompt-no-renew` fails because the base renews a live lease on a check-in prompt, `waiter-follows-lease` fails on the missing `waiter_seconds`, and `docs-and-skill` fails on the absent strings. Every case ends with a positive control (a command that must succeed), so a refusal case cannot pass on the base by an argument-parsing error alone. Risk named: the fixtures chain several steps (seeded owners, a hook wrapper, a lapsed lease) and only a green run proves they reach the code, so a throwaway reference of about sixty lines was applied to a temporary copy of `scripts/` and `bin/` only; all eight code cases passed against it, as did `scripts/wakeups-smoke.sh` (39 tests), and the copy was deleted, so nothing from it is in the tree. `docs-and-skill` has no reference and is checked by grep only. The whole test runs in well under a second per case.

## Out of scope

- Telling a scheduled prompt from a human one by a field in the hook payload. This card uses a marker the scheduler's own prompt carries; an unmarked scheduled prompt still renews. Looking for an origin field in a live Claude payload is a follow-up.
- A per-repo lease setting in the mandate or the subscriber registry, and any change to the `limits` verb.
- `renew` extending a lease past the standard 12 hours, or accepting a duration argument.
- Changing the fleet cooldown, the rolling caps, the delivery-error latch or the acknowledge verb.
- Refreshing the Homebrew install or the installed hooks after landing; that is the operator's routine upgrade.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 5M cache-inclusive tokens for one worker and verifier attempt: about eighty lines in one Python file, a verb and a flag, and prose edits in six files; the verifier runs a frozen test of a few seconds and four regressions of about 15 seconds together.

## Dispatch envelope

Worker writes `state/envelopes/221-wake-lease-until.json`. Verifier writes `state/verifiers/221-wake-lease-until.json`. The worker cites the frozen test red before the change and green after it, and each regression in criterion 2. The verifier cites its reading of criterion 3 (a) to (d).

## Family-specific notes

The Codex worker runs under workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`). The frozen test uses only temporary directories and a Claude-family owner fixture, so it needs no socket, no network and no GUI, starts no agent, and unsets `CLAUDECODE` and `CODEX_THREAD_ID` itself; the `renew-terminal-only` case sets those two variables on purpose for single commands only. The Codex verifier runs it the same way. It assumes no `claude -p` or `codex exec` ancestry because the hook wrapper replaces `headless_ancestor`.

## Amendment, 8 December 2026

Card 253 (P-20261208-ea36, approved by the operator on 8 December) makes automatic wake-up registration repo-only, so a human prompt in a directory that is not a subscriber repo no longer registers a chat through the fleet fallback. The `scheduled-prompt-no-renew-fresh` sub-case ran in a bare temporary directory and relied on that fallback. Referee round 1 on stage 253 prepared a fixture correction: two lines register the sub-case's temporary repo as a subscriber in the smoke's isolated home. No assertion, message or threshold changed, and the case still requires that a check-in prompt neither renews a lease nor registers a chat while a human prompt registers one. The operator approved it on 8 December ("Amend, then deploy all 10"). Proofs, including two mutants the corrected case rejects, are in `state/uat/253-fleet-slot-explicit/referee/1/proofs.log`. Previous digest `sha256:ad8ef274a00bc9320b1d61a9f66eccc20ab585296a4b68c258127a5027ec35ff`; new digest `sha256:e9b5994ed2cecd0bd86fe17f105481b860f39f0f83ec51fd05e1d553ae4beec8`. The corrected smoke passes on the base before card 253 and on card 253's candidate.

## Amendment, 10 December 2026

The operator made 48 hours the standard wake-up lease (P-20261208-5ceb, "keep the lease for 48 hours and we should make that the new default"). Card 256 changes the constant and the docs. This smoke pinned the 12-hour standard in five cases, so the orchestrator re-pinned it in the commit that added card 256: `human-prompt-keeps-lease`, `scheduled-prompt-no-renew`, `renew-all` and `renew-terminal-only` now expect 172,800 seconds, `waiter-follows-lease` expects a standard waiter bounded by 48 hours less its 30-second margin, and `docs-and-skill` requires `docs/tick-loop.md` to say 48 hours and to drop both 12-hour phrases. Criterion 1 above and the Oracle proof describe the 12-hour standard as it was when this card landed. No other duration changed: the 7-day maximum, the 30-second margin and the three `lease-until` cases are as they were. Previous digest `sha256:e9b5994ed2cecd0bd86fe17f105481b860f39f0f83ec51fd05e1d553ae4beec8`; new digest `sha256:cb032c14bae417b4890041e19880e10ae18bf9b7e64549a6f4bddf3d3753e456`. On dev `cef5b73` the six re-pinned cases are red and the three `lease-until` cases green. With `LEASE = 48 * 3600` and the three doc phrases changed in a scratch edit, the smoke and the 27 other smokes that mention leases or wake-ups gave no new red.
