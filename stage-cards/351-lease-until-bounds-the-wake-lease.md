# Stage card 351: An agreed wake-up end is a hard end, and a task notification is not the operator

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/351-lease-until-bounds-the-wake-lease
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261219-6cb5
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** The code change is a few lines in one Python file, but it governs when an unattended chat may be woken, so Sol 6.2 works at high effort and Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network, so both default seats can run everything.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `b5c9091`. No blocker. Clarified that an explicitly released owner stays released. Noted that notification suppression in `wait` and Codex transport discovery rest on verifier inspection, as the card already assigns.
- **Path claims:** scripts/lib/wakeups.py, docs/tick-loop.md, skills/agent-orchestrator/SKILL.md, skills/watch-the-watchers/SKILL.md, scripts/lease-until-bounds-the-wake-lease-contract-smoke.sh

## Surfacing concern

On 19 December 2026 a yolo run on emergence-lab had agreed to stop at 18:00Z and had set its wake-up lease to that time. At 17:57Z the owner record showed an expiry exactly 48 hours after 17:53:24Z, when no operator prompt had arrived (P-20261219-6cb5). The stop time no longer bounded wake-ups, and the chat could not correct it.

The session transcript has a background task notification beginning `<task-notification>` queued at 17:53:19Z and taken up at 17:53:25Z, which fits the renewal at 17:53:24Z. The hook's own input was not kept, so that link is inferred from the times. The "harness nudge" the proposal also names is a silent-turn reminder attached to the turn, with no prompt text of its own.

Two faults in `scripts/lib/wakeups.py` combine:

- `lease_end` returns the later of now plus 48 hours and `lease_until`. An agreed end nearer than 48 hours is therefore lost at the next prompt.
- `observe` treats every `UserPromptSubmit` as the operator unless it begins with `[AUTOMETTA_WAKE:` or `[AUTOMETTA_CHECKIN]`. Claude Code also runs that hook for a finished background task. A probe on Claude Code 2.1.355 confirmed the text the hook receives begins `<task-notification>`, and that no payload field names the prompt's origin, so the prefix is the only signal.

The `[AUTOMETTA_CHECKIN]` half of the proposal's concern already landed with card 221.

## Objective

An end set with `enable --lease-until` stays exactly where the operator put it until it passes or the operator moves it, and a background task notification never counts as the operator.

## Inputs (read these in your own context)

- `scripts/lib/wakeups.py` (`lease_end`, `register`, `scheduled_checkin`, `observe`, `wait`, `renew`, `main`)
- `scripts/lease-until-bounds-the-wake-lease-contract-smoke.sh`, the frozen test
- `scripts/wake-lease-until-contract-smoke.sh` and `scripts/wake-lease-48-hours-contract-smoke.sh`, frozen smokes on the same surface
- `docs/tick-loop.md`, "Bounded native idle wake-ups"
- `skills/agent-orchestrator/SKILL.md` and `skills/watch-the-watchers/SKILL.md`, only the sentences named below

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/lib/wakeups.py`, to these rules. "Agreed end" means the owner's `lease_until` while it is later than now.

| Event | Agreed end ahead | No agreed end, or it has passed |
| --- | --- | --- |
| Human prompt, live owner | `expires_at` stays at the agreed end | now plus the standard 48 hours, as today |
| Human prompt, closed owner of the same chat (closed by session end; an explicitly released owner stays released, as `observe` treats it today) | reopens, `expires_at` stays at the agreed end | reopens with 48 hours, as today |
| `enable` without `--lease-until`, same chat, live or closed | `expires_at` stays at the agreed end | 48 hours, as today |
| `enable --lease-until`, same chat | the new end replaces the old, earlier or later, as today | sets the end, as today |
| `renew` from an operator terminal | `expires_at` becomes the later of its value and now plus 48 hours, and `lease_until` becomes that same time, so the next prompt neither pulls it back nor pushes it on | `expires_at` as today |
| Prompt beginning `<task-notification>` | no event | no event |

   "No event" is what a `[AUTOMETTA_CHECKIN]` prompt gets today, in both `observe` and `wait`: it does not renew, revive, reopen or register, and records no Codex transport. The Stop hook arms the next waiter as usual. The match is an exact prefix. A prompt that mentions the tag later in its text is human.
2. `docs/tick-loop.md`: correct the paragraph that says a prompt or re-registration "preserves a later operator-set end", name the `<task-notification>` prefix beside `[AUTOMETTA_CHECKIN]`, and say in the `renew` paragraph that it moves an agreed end.
3. `skills/agent-orchestrator/SKILL.md`: the sentences "Genuine user prompts renew it. Scheduled prompts beginning with `[AUTOMETTA_CHECKIN]` leave the lease alone." must allow for an agreed end and for task notifications.
4. `skills/watch-the-watchers/SKILL.md`: the `lease-ending` row advises prompting the affected chat before expiry. Say that this works only where no agreed end is in force. `renew` works in both cases.
5. `scripts/lease-until-bounds-the-wake-lease-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- Only the Path claims may change. `scripts/lib/test_wakeups.py` and every existing smoke stay unedited, and the green Checks stay green.
- Card 221's frozen case `human-prompt-keeps-lease` requires a human prompt after the end has passed to give 48 hours. The end is hard while it is ahead, not for ever.
- Cards 221 and 256 pin these phrases in `docs/tick-loop.md`: "grants the standard 48 hours", "Standard lease of 48 hours" and "at least 48 hours from now". The first is in the paragraph deliverable 2 rewrites. Keep all three.
- `LEASE`, `LEASE_MAX`, the `--lease-until` refusals, the terminal-only rule on `renew`, its output lines, the rolling caps and the state file version do not change.
- Never run `scripts/wakeups.sh` against the real controller home. Set `AUTOMETTA_HOME` to a temporary directory for every command, as the smokes do.
- Prose is British English with no em dashes and none of the words the repo bans.

## Checks

- red: bash scripts/lease-until-bounds-the-wake-lease-contract-smoke.sh
- green: bash scripts/lease-until-bounds-the-wake-lease-contract-smoke.sh new-end-replaces
- green: bash scripts/wake-lease-until-contract-smoke.sh
- green: bash scripts/wake-lease-48-hours-contract-smoke.sh
- green: bash scripts/wakeups-smoke.sh
- green: bash scripts/action-wake-policy-contract-smoke.sh
- green: bash scripts/per-chat-wake-share-contract-smoke.sh
- green: bash scripts/fleet-slot-explicit-contract-smoke.sh

## Acceptance criteria

1. Both seats run `bash scripts/lease-until-bounds-the-wake-lease-contract-smoke.sh` and it exits 0 with a `PASS` line for each of its seven cases: `prompt-keeps-end`, `reregister-keeps-end`, `passed-end`, `task-notification`, `renew-moves-end`, `new-end-replaces` and `docs`. Baseline: red at `prompt-keeps-end`.
2. Both seats run the other seven Checks and each exits 0. Baseline: all green.
3. The verifier reads `git diff <dispatch-base-sha> -- scripts/lib/wakeups.py` with the recorded SHA and confirms these cases, which are the whole of the criterion: (a) a prompt beginning `<task-notification>` returns before any state change in both `observe` and `wait`; (b) `renew` writes `lease_until` only on an owner it renews whose agreed end is still ahead; (c) nothing in the Constraints list of unchanged behaviour changed.
4. The verifier reads the diff of `docs/tick-loop.md` and the two skills against deliverables 2 to 4 and the table. Reject a sentence that still says a prompt extends an agreed end, or one that tells a chat to renew its own lease.
5. The verifier runs `git diff --name-only <dispatch-base-sha>` and finds only Path claims.

Anything else the verifier finds goes in `additional_findings` with its reproduction and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/lease-until-bounds-the-wake-lease-contract-smoke.sh`
- **Assertions digest:** `sha256:4a05797a3903244846212ce518ba3116415933dad0e8c4f2b766fbbfced88d31`
- **Oracle proof:** At `c03c05d` the smoke exits 1 at `prompt-keeps-end`: "a human prompt moved an agreed end one hour away". The case first passes its control, a human prompt giving 48 hours with no agreed end, so the hook path was reached. Run alone, `reregister-keeps-end`, `passed-end`, `task-notification`, `renew-moves-end` and `docs` are also red on the base for their own reasons. `new-end-replaces` is green there and guards existing behaviour. On a scratch stand-in all seven pass. Thirteen mutants of the stand-in were each caught, among them: either half of the change alone, `renew` clamped to the agreed end, `renew` leaving or dropping `lease_until`, the tag matched anywhere in the prompt, the end still binding after it passed, and the first agreed end always winning.
- **Residual risk:** Other automated prompts still count as human. A message from another Claude session and a scheduled prompt with no marker cannot move an agreed end while it is ahead, but either can start a fresh 48 hours after it has passed. The wait half of the no-event rule and the Codex transport are covered by criterion 3, not by a frozen case.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in, mutants and regression rehearsal ran at `c03c05d`. Cold read and usage are recorded by the parent.

## Out of scope

- Classifying cross-session messages, unmarked scheduled prompts or any other automated prompt.
- The yolo skill's lease rules, the lease length, the seven-day maximum and the `limits` verb.
- Refreshing an installed build or hooks after landing.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker and verifier pair: about ten lines of Python, three short prose edits and Checks that take under a minute together. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base; require exit 0 on the candidate. Record revision, command, exit status and observations. The verifier also confirms the frozen digest. Missing evidence, an altered frozen block or a change outside the Path claims fails acceptance.

## Family-specific notes

The Checks are offline and use temporary controller homes. Their hook wrapper replaces the headless-ancestor test, so they run the same way under `codex exec` and `claude -p`. In the run worktree `state` is a symlink to the subscriber's state; leave it alone.
