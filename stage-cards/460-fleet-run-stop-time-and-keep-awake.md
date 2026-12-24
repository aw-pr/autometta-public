# Stage card 460: A fleet start puts the agreed stop time on each wake slot and says when keep-awake ends

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/460-fleet-run-stop-time-and-keep-awake
- **Source:** Backlog after the 24 December cutover. Carded on the operator's words of 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens."
- **Proposal:** P-20261223-61c6
- **Also closes:** P-20261223-4fed
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** skills/autometta-fleet-run/SKILL.md, scripts/fleet-run-stop-time-and-keep-awake-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 adds four short passages and qualifies one sentence in one skill against a frozen test. Opus 5.6 reads them for meaning from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, read-only at `e02c09c3`, in `coldread/c459-460.md` of the batch 447 lanes directory. Both material findings are folded in: reused chats now get the instruction and a named recovery step (criterion 1, `mismatch_is_recovered`), and the slots that must match are those the attending chats hold, so another chat's repo slot is left as it is (`watcher_reads_lease_back`, `child_sets_the_stop_time`). The wording-only strength of the frozen test is answered by the named probes in criterion 4. The evidence gaps need no change: stand-ins and mutant scripts are author scratch, not committed. The brief text in `scripts/lib/fleet_spinup.py` stays outside this card.

## Surfacing concern

Both faults come from the emergence-lab fleet start of 23 December.

- **P-20261223-61c6.** The new chat had registered its wake slot on startup with the rolling 48 hour default and no `lease_until`. Step 3 of the launch brief says to leave a slot that already names the session alone, and so does the skill ("A child that auto-registered on startup is left alone"). The brief's carried-forward terms and yolo step 4 require the expiry to equal the agreed stop time. The chat had to choose between them. `scripts/lib/wakeups.py` rolls a slot with no `lease_until` forward on each renewal, so the stop time did not bound attendance.
- **P-20261223-4fed.** The carried-forward note said `SleepDisabled 1` for a run starting at 22:00Z with a stop time the next afternoon. The only keep-awake timer reverted at 16:45Z, before the start, and the operator had already left.

At `f0ee1f6e` the skill says neither thing.

## Objective

A fleet watcher that follows the skill has the wake slot of every attending chat, newly launched or reused, ending at the agreed stop time, or tells the operator before they leave which one does not. It also tells them about any time the host is not kept awake.

## Inputs (read these in your own context)

- `scripts/fleet-run-stop-time-and-keep-awake-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- `skills/autometta-fleet-run/SKILL.md`: "Start the chats" and "Take the watch".
- `scripts/lib/fleet_spinup.py`: the `BRIEF` text, step 3, and where the notes file is appended to it. Read only.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

The wording is the worker's, one to three sentences a rule. The test wants each rule whole within one paragraph or list item.

| # | Place in `skills/autometta-fleet-run/SKILL.md` | Rule | Case |
|---|---|---|---|
| 1 | "Start the chats", with the carried-forward notes | With an agreed stop time, each repo's carried-forward note tells the chat: if the slot that names it, its repo slot or its run slot, has a `lease_until` that is not that stop time, run the enable command with `--lease-until` for its own session (with `--run <run id>` for a run slot), whatever step 3 of the brief says. | `child_sets_the_stop_time` |
| 2 | "Start the chats", the sentence that leaves an auto-registered child alone | It is qualified so that such a child is left alone only when no stop time was agreed or its `lease_until` already equals the stop time. No sentence in the skill leaves a registration alone without naming `lease_until` and the stop time. | `left_alone_is_qualified` |
| 3 | "Take the watch" | Where a stop time was agreed, the watcher reads back that `lease_until` equals it on each slot an attending chat holds: the repo slot it owns, or its run slot where another chat owns the repo. That other chat's repo slot is left as it is unless it attends this run. | `watcher_reads_lease_back` |
| 3b | "Take the watch" | A reused chat (`keep` or `exists`) gets no launch note, and any attending chat may show a mismatch. The watcher sends it the instruction (`enable` with `--lease-until` for its own session), or gives the operator that line with the attach or reconnect command, then reads the slot back, and names any slot still unmatched to the operator before they leave. | `mismatch_is_recovered` |
| 4 | "Start the chats", with the carried-forward notes | Where the run relies on host power, read when the keep-awake ends, since `SleepDisabled 1` does not say, set it against the run's scheduled start and stop time, and put any gap in front of the operator before they leave. | `keep_awake_end_is_read` |

## Constraints

- Guidance only. `scripts/fleet-spinup.sh`, `scripts/lib/` and `scripts/wakeups.sh` do not change.
- The watcher does not register a slot on another chat's behalf and does not type into its pane: the registration stays with the chat that owns the session. `skills/yolo/SKILL.md` step 4 stays true: another live chat's repo slot is left alone and the attending chat registers under its run.
- The skill names no machine path or private wrapper file for the keep-awake end time, and gives the chat no authority to hold or extend a sleep assertion.
- Every other rule of the skill stays.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/fleet-run-stop-time-and-keep-awake-contract-smoke.sh
- green: bash scripts/fleet-run-stop-time-and-keep-awake-contract-smoke.sh neighbours_kept
- green: bash scripts/fleet-spinup-trust-and-run-chats-contract-smoke.sh
- green: bash scripts/fleet-spinup-smoke.sh

## Acceptance criteria

Seat for every criterion: worker and verifier, from the checkout root, one command at a time. Criteria 1 and 2 are judged by Check 1, which exits 0, in the cases named. Baseline: each of those cases is red.

1. **Attending slots end at the agreed stop (P-20261223-61c6).** `child_sets_the_stop_time`, `left_alone_is_qualified`, `watcher_reads_lease_back` and `mismatch_is_recovered`.
2. **The keep-awake end is read before the operator leaves (P-20261223-4fed).** `keep_awake_end_is_read`.
3. **Nothing beside them is lost.** Every other Check exits 0. `neighbours_kept` passes before and after.
4. **They say what the table says.** The verifier quotes each added or changed passage beside its row, and confirms that none contradicts `BRIEF` step 3 without saying that the note overrides it, none asks the watcher to enable another chat's slot or type into its pane, and none has a chat hold or extend keep-awake. Named probes, each with its expected answer from the text alone: a new child whose `lease_until` differs runs the enable for its own session; a child whose slot already matches changes nothing; a `keep` chat that got no note still receives the instruction; a repo owned by a chat that does not attend this run keeps its repo slot unchanged while the attending chat's run slot must match.
5. **Scope and prose.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed, in the skill only the passages the Deliverables name, and the added text keeps the prose constraints.

Criteria 4 and 5 are the whole of the verifier's own judgement. Anything further goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/fleet-run-stop-time-and-keep-awake-contract-smoke.sh`
- **Assertions digest:** `sha256:2a6d509f14fb71b52ec62598b6f70914e2658fd36a83a86da1eb18e28d9ad94a`
- **Oracle proof:** Re-frozen after the cold read. At `f0ee1f6e`, Check 1 exits 1. First failure: `child_sets_the_stop_time: Start the chats: no single paragraph or list item carries the rule`. `left_alone_is_qualified` fails at the old unqualified sentence, and `watcher_reads_lease_back`, `mismatch_is_recovered` and `keep_awake_end_is_read` at their missing rules. `neighbours_kept` is a control and passes on the base. Positive control: all six pass on two uncommitted stand-ins with different wording, and the first also passes under the Codex sandbox. Forty-four mutants of the first each turned red exactly the case they should. Author scratch, not committed: `si460.py`, `alt460.py`, `mut460.py`.
- **Regression list:** `fleet-spinup-trust-and-run-chats` (which reads this skill) and `fleet-spinup` are Checks. `vendor-staleness`, `tick-headroom`, `ledger-recurrence-event`, `lesson-lookup-and-ledger-guard`, `session-start-escalations`, `loop-policy-docs` and `skill-wording-truth-ups` also exit 0 on the base and on the first stand-in and are left out: they do not read this skill. Other frozen smokes were not run.
- **Residual risk:** The launch brief's step 3 still reads "leave the registration alone"; the carried-forward note overrides it, and only when the watcher writes the note. Correcting the brief text is a change to `scripts/lib/fleet_spinup.py`, outside this card.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, controls, mutants, regression rehearsal, strict lint and card-test ran. This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- The `BRIEF` text in `scripts/lib/fleet_spinup.py` and the operator's launchers.
- `skills/yolo/SKILL.md` and `skills/watch-the-watchers/SKILL.md`.
- Any change to lease defaults or renewal.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker and verifier pair, from 1.5M measured for card 374 (skill wording, same pairing, similar size). First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE stage-cards/460-fleet-run-stop-time-and-keep-awake.md` and repeat the same call while it exits 3, with FILE outside the deliverables. Colours describe the base; require exit 0 on the candidate. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside Path claims fails acceptance.

## Family-specific notes

Everything runs offline. No Check needs the process table.
