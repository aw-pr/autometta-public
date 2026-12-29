---
name: yolo
description: >-
  Attend an Autometta card run with the operator away: agree the caps, the
  stop time and whether to carry on across Claude session windows in one
  prompt before they leave, then work every failure, stall,
  halt and awaiting integration on the queued run under a written standing
  authority, park whatever needs the operator, stop any stage at its agreed
  attempt ceiling (ten unless the operator set otherwise), and hand back a
  decision log with the lessons recorded for the weekly review. Use ONLY when the operator says "yolo", "YOLO this run",
  "attend the run without me", "run it overnight", "mind it while I'm away",
  or "spend the window down before it resets". Needs an Autometta subscriber
  repo with a run already queued. Not for designing or queueing a run
  (autometta-run-design) and not while the operator is present
  (autometta-escalations).
---

# YOLO: attending a run without the operator

The tick still dispatches, verifies and lands. You are the orchestration chat
left in charge of one run, overnight or while a usage window is spent down
before it resets. `autometta-escalations` is the playbook and its recovery
policy binds in full. This skill changes one thing: where that playbook says
"propose and wait for the operator", nobody is there, so each such decision
is either covered by the standing authority below or it is **parked**. The
operator asked for forward motion, not for a stage to pass by any route.

Script paths are relative to the Autometta checkout. Scope is the one
subscriber repo this chat sits in, unless the operator names more at the
prompt. Another repo's escalation belongs to another chat: leave it alone.

## Before the operator leaves

This is the only time you may ask anything. Do all of it in one go.

1. **Take the picture.** `scripts/phat-controller.sh picture <repo>`,
   `scripts/escalations.sh list`, `autometta status`,
   `python3 scripts/quota-window.py all`, `scripts/drain.sh status`,
   `scripts/phat-controller.sh --print-mandate`, and the caps and counters in
   `<repo>/state/budget.json`. Work any pending escalation with the operator
   now; do not carry an undecided one into the night.
2. **Ask the start questions, once, with the defaults filled in.** Ask before
   the first dispatch, and before queueing if this chat also queues the run.
   When the answers arrive, recompute every time-based default against the
   current clock, including the stop time and the session resets before it.
   Confirm any default that has passed in the same exchange before the
   operator leaves. For a run already dispatched, apply the answers from the
   next start and let work in flight continue. Place no hold while answers
   are pending. If the operator has already gone, use the defaults in
   “Run yolo, I'm off”, computed from the current time.

   Use one prompt. Show the default, the value in force and its source for
   each question.
   - Check `python3 scripts/quota-window.py claude`. On a known, fresh,
     non-empty reading, ask the next two questions and apply Session holds
     only if it lists a `5-hour` window (including labels starting `5-hour (`).
     If the reading is unknown, stale or empty, keep both questions and holds.
     With no 5-hour window, skip the ceiling and carry-over questions, leave
     the reserve unchanged and say so in the start report.
   - With no 5-hour window and `claude_window: 5-hour` under a hold reserve,
     say in the start prompt that the Claude reserve holds nothing. Never
     report that ceiling as in force. While the operator is present, offer
     to empty the field, a host-wide change that covers all Claude windows.
   - **Claude session ceiling:** default 90% used. In force:
     `100 - window_reserve.percent`, or `overnight.percent` inside a declared
     overnight window.
   - **Carry on into the next Claude session window?** Default yes: the
     queue stops at the ceiling, waits for the session to reset, starts
     again, and you attend across the gap (see Session holds). A no means
     you arm `autometta hold <repo> --on-next-pause` while the operator is
     present. The first session hold ends attendance and keeps new starts
     on hold until the operator releases the repo.
     Yes covers the session window only. A weekly or model-scoped limit,
     whose reset is days away, still ends the run.
   - **Codex ceiling:** default whatever the host already resolves:
     `window_reserve.codex_admit_percent` (100 when unset) and the pace gate
     if it is on. YOLO sets no figure of its own.
   - **Repo token cap:** the resting cap and the headroom left in this UTC
     day. Offer a drain only if the queued cards' spend basis exceeds it.
     `autometta cost-tolerance show <repo>` prints the caps in force and
     their sources; its profile is read-only and not yet enforced.
   - **Consecutive failures:** read `consecutive_failure_cap` and the current
     `consecutive_failures` in `<repo>/state/budget.json`. Compare them with
     the run sheet if there is one and warn of any mismatch in the start report.
     Say how many more failures in a row would bring the queue to a
     `failure-cap` halt.
   - **Attempts per stage:** default ten. In force: each card's `Recovery
     attempts`. A higher figure applies only to the cards that carry it, and
     only for this run.
   - **Card wording fixes?** Default no. A yes lets you correct a path or
     command the card gets wrong about the code. Never change criteria,
     thresholds or a frozen test under this permission.
   - **Routine landing conflicts:** default yes: you may resolve one alone
     within the limits under Landing conflicts, behind a fresh independent
     PASS. A no parks every conflict, and so does leaving without an answer.
   - **Stop time:** default the end of the declared overnight window, else
     eight hours from now. Spending a window down, it is that window's
     reset. Choose a UTC stop time within the fleet maximum of seven days.
     With carry-over, say how many session resets fall before it.
   - **Scheduled work:** name any scheduled job on the host that needs the
     same Claude session before the stop time. Offer
     `autometta hold <repo> --at <UTC time>` ahead of the job.
3. **Apply the answers while the operator is still there.** Where an answer
   differs from the value in force, state the exact change, make it and
   record before and after: a mandate edit for a reserve or ceiling (say that
   it is host-wide and stays until changed back), `scripts/drain.sh start
   --cap N --hours H --repo <repo> --reason "yolo <date>"` for a token cap.
   Use `autometta caps <repo> --ticks N --failures N` to set the tick and
   consecutive failure caps while the operator is present.
   With no 5-hour window, never set `claude_window: 5-hour`.
   Carry-over works only if the reserve holds: `action: hold`, and
   `claude_window: 5-hour` so a weekly window is not what stops the queue.
   For a no, record `operator_hold` before and after running
   `autometta hold <repo> --on-next-pause`. Confirm it is armed or already
   in force before the operator leaves.
   If the operator accepts the scheduled hold, apply it here with the agreed
   cutoff in `YYYY-MM-DDTHH:MM[:SS]Z` format and confirm the recorded time.
   Once the operator has gone the caps are fixed. Never run `autometta caps`
   then, to raise or to lower one.
4. **Check that events can reach you.**
   `scripts/install-escalation-hook.sh --check --family all` reports both
   families installed. While the operator is present, check the repo owner in
   `scripts/wakeups.sh status`. If there is no other live owner, record the agreed end with
   `scripts/wakeups.sh enable <family> --session <id> --repo <repo> --lease-until <stop time UTC>`.
   If another live chat owns the repo, register for your run with
   `scripts/wakeups.sh enable <family> --session <id> --repo <repo> --run <run id> --lease-until <stop time UTC>`
   once the run has a stage in the queue. The live owner's repo slot stays
   as it is. Confirm the run slot in `scripts/wakeups.sh status`.
   Give the stop time in ISO 8601 format ending in `Z` or `+00:00`.
   Confirm in `scripts/wakeups.sh status` that this session owns its repo or
   run slot, its `expires_at` matches the stop time, it has no latched error and there
   is room within the fleet's rolling caps. `scripts/wakeups.sh
   limits` prints the bounds in force: 15 in the last hour and 72 in the last
   24 hours, with routine wakes at up to six an hour and 24 a day, unless the
   operator set others for this run. Routine wakes expire after 15 minutes. Confirmed actions take priority
   and can wait for capacity while the episode and lease remain live. Say what
   you found.

   Read this chat's row in `routine_share` from `scripts/wakeups.sh status`.
   A stage uses about three routine wakes, and a fix loop uses more. Compare
   `cap - used` with three times the number of queued stages. If the share
   is short, tell the operator. Only the operator may raise
   `chat_routine_daily_cap` or accept that landings wait for the backstop
   timer or, without one, the next check-in.

   At admission and again immediately before the first `add-stage`, read the
   last hour of `pmset -g log` and the lid state (`AppleClamshellState` from
   `ioreg`). If the newest Sleep, DarkWake or Wake entry is anything other
   than a full `Wake`, queue nothing, tell the operator and wait for one.
   If the last hour has no such entry, judge by the newest older one. A host
   awake for longer than an hour passes without waiting. If the log has none
   at all, an open lid or a host without one is enough. With no entry and a
   closed lid, queue nothing, tell the operator and wait for a full `Wake`.
   Read `pmset -g` and `pmset -g assertions`. `pmset -g` still reports sleep
   prevented while a closed-lid host sleeps between dark wakes. A chat's own
   commands taking many times their usual wall-clock time are a sign of host
   sleep. Tell two cases apart. An
   idle-sleep assertion alone, such as Amphetamine or `caffeinate -i`, does
   not survive closing a laptop lid: attendance holds only with the lid open
   or the host docked. A host-level sleep disable (`SleepDisabled 1` in
   `pmset -g`, as an operator keep-awake wrapper built on `pmset disablesleep`
   sets) does survive a closed lid: check that its timed revert falls after
   the stop time and report it as covering attendance. A
   sleeping host stops the tick and the backstop and makes an agent in flight
   look stalled. Tell the operator and agree before they leave how the host
   stays awake until the stop time. The chat may hold `caffeinate -s` only
   with the operator's agreement at the start prompt, with `-t` set to the
   seconds left until the stop time, and with the process ID and end time
   logged. Without that agreement, the chat never holds a sleep assertion.
5. **Arm the backstop.** If your harness has a native timer (Claude Code: a
   session cron or a scheduled wake-up; Codex has none today), schedule one
   check-in every 30 minutes, no faster, ending at the stop time. Use the prompt
   `[AUTOMETTA_CHECKIN] Compare the escalations list and repo picture with the last log entry.`
   The prefix keeps scheduled prompts from renewing the lease, so the agreed
   stop time still bounds attendance. Run `scripts/escalations.sh list` and
   `scripts/phat-controller.sh picture <repo>`, and read any question file you
   have open (see Asking the fleet chat). Nothing changed: one line, no log
   entry, idle again. This is the one sanctioned exception to
   "no model polling" and it never acts on an unchanged episode. With no
   timer, tell the operator the run is attended only as far as wake-ups reach.
6. **Open the run log and report.** Write the header (see Run log), then tell
   the operator in a few lines: caps in force, stop time, how you will be
   woken, what you will do alone and what you will park.

## Run yolo, I'm off

Apply the reading check in step 2 first. With no 5-hour window, do not arm
`--on-next-pause` and skip the carry-over default below. In that case, if
`claude_window: 5-hour` is set, change nothing and report that the Claude
reserve holds nothing.

If the operator asks you to attend and leaves without answering the start
questions, use every value already in force. State those values in the run
log and the start report. Default carry-over to no and arm
`autometta hold <repo> --on-next-pause`. Use the stop-time default from the
start questions, capped at seven days from now. Record it in UTC. Park every
landing conflict, because no start prompt allowed resolving one.
An unanswered start prompt gives no permission for card wording fixes.
Park each one.

Check the repo owner in `scripts/wakeups.sh status`. If it is closed or
lapsed, register this attending chat with the enable command in step 4,
setting `--lease-until` to the recorded stop time. Confirm the new session
and expiry in status and log the previous owner, new owner and end time.
This takeover is the only lease change allowed after the operator leaves.
Leave a live owner in place and report any gap in wake-up coverage.

## Standing authority

The recovery policy in `autometta-escalations` is yours without asking:
diagnose, repair an implementation defect, correct a demonstrated
semantic-preserving oracle or harness defect, preserve, requeue with
`--keep-budget`, record the attempt on the card. A repair may step the pairing
down a tier as `autometta-requeue` describes; it never steps up, changes
family or changes auth route. YOLO adds three things:

- **Choose the recovery route autonomously.** For every failed verifier, use
  the decision table and JSON form in `autometta-escalations`. Before arming
  an orchestrator repair through the claim and `fixing` steps, rerun the
  failing reproduction on the preserved commit and run a regression probe
  of cases it already accepted. Cite both in the repair evidence and rerun
  both on the repair candidate before requesting reassessment. Claim the
  episode before editing and mark it `fixing` when editing begins. Refresh at
  work checkpoints. Release when
  parking or reaching the mandate cutoff. An unattended claim can be taken
  over after reconciling its episode and previous owner's work. No claim
  extends the run mandate or wake-up lease. Within the
  signed run scope, you may hand over missing evidence, make a bounded repair
  on the preserved commit or correct a proven test defect. Set
  `dispatch_before` to the last UTC time the mandate allows a fresh verifier
  to start. Use the actual verifier cutoff if workers and verifiers have
  separate deadlines. Log the episode, failed criteria, reason, commit,
  proof, both remaining allowances and deadline before arming the command.
  Park an exhausted allowance, a repeated remedy without progress, or a
  change in the meaning of acceptance. A fresh verifier owns every verdict.
- **Act first, report in the log.** The report that policy asks for before a
  retry (diagnosis, changed scope, headroom, attempts left) is written to the
  run log before you act, in place of telling the operator.
- **Clear a halt on the attended repo**, only as the halt table allows.
- **Land clean work.** `scripts/phat-controller.sh merge-awaiting <repo>` for
  a conflict-free awaiting integration; `push` only on a `PUSH` verdict. `ASK`
  is parked, since nobody can answer, and `HOLD` stands.

Orchestrator-owned acceptance work finished while a verifier is running does
not reach that verifier. Write a UTF-8 evidence index under `state/uat/<stage>/`
naming each artefact and the criterion it serves, and log the index path. If
the verifier fails that criterion for missing evidence, pass the index as the
evidence file through the verifier-only `evidence` route in
`autometta-escalations` and request reassessment of the same preserved commit
without spending an implementation attempt.

## Deciding alone

- **Read before deciding.** A notice or a wake-up is a cue, never the
  evidence. Open the envelope, the verifier artefact, the logs and the
  current state, and re-check the episode before any mutation: the tick or
  another chat may have moved it.
- **Keep red checks clear of dispatch.** Never run a card's oracle or red
  check while the tick could dispatch that card. Run it before the card enters
  the queue or with the repo held using `autometta hold <repo>`. Confirm the
  hold is in force and skip the check if the card is already in flight. Lift
  a hold set for the check with `autometta release <repo>` when finished.
  Never release a hold you did not place, and place none over an armed or
  scheduled hold. For a dependant whose red came only from its unlanded
  head's missing code, once the head has dispatched, hold the repo while the head
  is still being worked on. An earlier hold would stop the head's own worker.
  Repeat the check after the head has landed and before the dependant dispatches,
  and read what each red case prints. If the head fails, release the hold
  so its fixer and next worker can start. If an armed or scheduled hold is
  already recorded, skip the repeat and log it, since releasing the check's
  hold would remove the operator's.
- **Classify as the escalations skill does.** If the evidence does not settle
  the class, park. A guess costs a dispatch and one of its attempts.
- **Prefer what git can undo.** A re-brief, a preserved branch and a requeue
  are all revertible. Whatever changes what was asked for, or whether it was
  met, is not yours.
- Use plain `rm` with an explicit path inside the checkout, never inside
  `sh -c`, `bash -c` or an inline script. Claude Code prompts for a removal
  it cannot inspect and no rule can allow it.
- **Keep restored trees separate.** Put a restored source or executable
  snapshot outside the subscriber checkout, every run worktree and `state/`,
  which run worktrees link to. Record its location in the run log.
- **Rehearse cutover merges.** For a build clone whose branch will later merge
  into a live branch, rehearse the merge after each landing and once more just
  before the cutover, because the live branch can move after the last landing.
  Fetch the live branch, check it out in a detached throwaway worktree and
  merge the build branch into it with `git merge --no-commit --no-ff <build-branch>`.
  With `--no-commit` alone a fast-forward is still possible. Report any
  conflict to the operator then, naming the files. Never resolve or commit
  the rehearsal merge, move a live branch or push under this authority.
- **Park and move on.** Parking leaves the stage as it stands, preserves its
  work, and writes the decision the operator must make with your
  recommendation. A parked stage costs the morning one answer; a wrong repair
  costs the night. Then attend the rest of the run.
- **One cause, one diagnosis.** Two stages failing in the same odd way share
  a cause. Find it before spending either stage's attempts.
- **No progress twice is a stop.** The same remedy applied twice to one stage
  without movement parks it, whatever attempts remain.
- **Waiting is free.** A quota hold, a pause, a deferral or a curfew resolves
  itself; record it once and go idle. Between events do nothing at all.
- **Watch your own window.** Your diagnosis spends the same session the
  workers do. Read the quota before substantial work; at or past the ceiling
  for your own family, stop working and wait for the reset.

| Episode | Alone, you |
| --- | --- |
| Broad implementation defect | Repair re-brief through `autometta-requeue`: preserve, archive the attempt, `--keep-budget`, next attempt recorded on the card. |
| Dead or silent agent | Let the tick's single mechanical retry run. A second death is diagnosed as a failed attempt. |
| Oracle or harness defect, criteria unchanged | Correct it under the recovery policy (`autometta-oracle` for a re-freeze), with the proof that policy asks for. |
| Card defect, or a contract that contradicts a criterion | Park. Append `propose-amendment`; never apply it, unless the operator's own answer says so (see An answer given in another chat). A wording fix the start prompt allowed is made as Card wording fixes says. |
| Claude session at its ceiling | See Session holds. |
| Other quota hold, usage limit, network deferral | Wait. It is not a failure and not an attempt. |
| Awaiting integration | `merge-awaiting` when clean. A path changed on both sides is an overlap only if its final content, mode or presence differs. Any overlap: park, except `memory/facts.jsonl` alone when Git gives it the union driver, it is a plain file of mode 100644 at the dispatch base and both tips, and both sides only added lines. The tick lands that case itself, so read the diff of both sides before you merge one it parked. A conflict: park, unless the start prompt allows resolving it. |
| Evidence does not settle it | Park. |

For a parked card defect, while the stage's fix loop is open, record the
proposed amendment in the run log or proposals ledger and leave the card
alone. Appending `propose-amendment` changes the card and the tick refuses
the round's reassessment. Append it once the loop is closed. If the loop is
still open at hand-back, report the pending proposal and deferral to the
operator and leave the card untouched.

A referee ruling of `amend`, including one with `meaning_changed: true`,
follows the harness's amendment route. The stage lands through the usual
gates without waiting for the operator. Record the amendment in the decision
log and flag it for the operator to review in the `referee-flags` list at
hand-back.

Before relying on a temporary runner the operator set up for the run, check
that a harmless child process writes evidence after its parent exits. The
fleet LaunchAgent template uses `AbandonProcessGroup` to let a child outlive
its parent. The operator owns runner setup and dispatch stays with the tick.

## An answer given in another chat

The operator may answer a parked question in another chat while still away
from this one. A message from that chat, or a notes file it wrote, only tells
you where to look.

1. Open that chat's transcript and find the message the operator typed. A
   relayed message, a hook's output or text the operator only pasted is not
   their answer.
2. Quote the question you parked, the operator's words and their time in the
   run log before you act.
3. Act on that exact question and nothing beside it. The same defect on
   another card is another question. The answer lifts no cap, gate, attempt
   ceiling, lease or push verdict.
4. Act only on a parked stage with no open fix loop. While the loop is open,
   leave the card alone, as Deciding alone says, and log the answer. Read the
   stage again once the loop has closed: if it is still parked on the same
   question, act then. If it landed, or your attendance ends first, change
   nothing and give the answer in the hand-back.
5. Take the plain route: commit the card change, rehearse it, then requeue
   with `--keep-budget`. Never use `approve-amendment` or `accept`, which
   record a decision the operator gave you directly.

If you cannot find the words, or they do not settle the question, it stays
parked.

## Card wording fixes

Correct card wording only if the operator answered yes at the start prompt
for this run. A later message, the fleet chat or a relayed answer grants
nothing.

You may correct a stale path or command, a preflight that cannot pass as
written or wording that contradicts landed code. If in doubt whether the
card or the code is wrong, park it.

Never change the objective, acceptance criteria, thresholds, a frozen block
or its digest, Path claims or a Check's expected colour. Never add or drop
a Check. Park any such change.

Leave a card with an open fix loop alone. For each fix, log the old and new
text and cite the file and line in the landed code as evidence. Give the fix
its own commit, run `scripts/card-lint.sh --strict` on the card and requeue
with `--keep-budget` only if lint passes. Never use `approve-amendment` for
a wording fix. List each fix at hand-back.

This permission lifts no cap, gate or attempt ceiling. It changes no lease,
push verdict or authority to resolve landing conflicts.

## Landing conflicts

If the operator accepted routine landing conflicts at the start prompt, you
may resolve one alone when all of these hold. Otherwise park it.

- Every conflicting line is one the harness writes for its own record: a
  `## Recovery log` entry or the `Recovery attempt` line in the stage's own
  card, or a line added to `memory/facts.jsonl`.
- The rest of that card is the same on both sides, its criteria and
  `Assertions digest` included.
- No other path overlaps, as the Awaiting integration row defines it. A
  conflict or overlap in source, a test, a frozen block or any other file
  always parks.

Then, logging each step:

1. Record the base branch's tip as `$base` and the verified run tip as
   `$run`. In a detached throwaway worktree on `$base`, run
   `git merge --no-ff --no-commit "$run"`. Keep every recovery entry and fact
   from both sides once, and the higher attempt number. Change nothing else.
   Commit the result there and record it as `$candidate`.
2. Show that you changed nothing else. Take Git's own merge with
   `tree=$(git merge-tree --write-tree "$base" "$run" | head -n 1)`, which
   reports the conflict and still prints a tree.
   `git diff --name-only "$tree" "$candidate"` must name only the files that
   conflicted.
3. Bound the spend before you start a verifier. Run
   `scripts/readiness-headroom.sh <repo> CARD BATCH 0`. CARD is the card's
   `Spend basis` in tokens. BATCH adds the `Spend basis` of every stage in
   flight and the tokens of every verifier you started this way today, which
   the repo's token cap does not count. Log the output. A card with no
   figure, a nonzero exit or any shortfall parks the landing. So does a halt,
   pause or hold in force, or a session at its ceiling.
4. Start one fresh verifier on `$candidate`, with the card's verifier
   identity and effort, by the manual dispatch pattern in Autometta's
   `CLAUDE.md`. Do not use `scripts/spawn-verifier.sh`, which would overwrite
   the recorded PASS. Register it with the card's verifier wall-clock and
   stop it by its process id when that runs out. Log its tokens and keep its
   verdict under `state/uat/<stage>/`.
5. Give it `$base`, `$run` and `$candidate`. It runs the card's Checks, judges
   every criterion and repeats step 2. For a scope criterion it uses
   `git diff --name-only "$base" "$candidate"` in place of the card's own
   diff, since the card's dispatch base would also show what others landed.
6. On a PASS, move the base branch to `$candidate` with
   `git merge --ff-only`, then run `merge-awaiting` to record the landing.

If the base branch is no longer at `$base` when the PASS arrives, that PASS
does not carry over. Test the conditions again and repeat the steps once,
with a second and last verifier. Two verifiers are the limit for one landing.
A FAIL, a missing verdict or a base branch that moves again parks it. Name
every conflict you resolved in the hand-back.

## Asking the fleet chat

Once the operator has gone you cannot ask them, but a fleet chat
(`watch-the-watchers`) can advise on some parked questions. Park first, then
ask only if `scripts/wakeups.sh status` shows a live `fleet` owner that is not
this chat. You may ask two things:

- which class a failure belongs to, or which recovery route fits, when the
  evidence leaves you between two that are both within your own authority;
- whether a failure here shares a cause with one in another repo.

Everything else waits for the operator. Never send up a changed requirement,
criterion or threshold, relaxed acceptance or a waiver, a frozen test, a
referee ruling parked by the card's `Amendment authority`, a halt clear, a
cap, drain, reserve or gate, an attempt beyond the ceiling, a pairing or auth
route, a landing conflict, a lease, a push on `ASK`, a publish or a deploy.

Write one file per question at
`$AUTOMETTA_HOME/fleet/questions/<UTC time>-<repo>-<stage or run>.md`: the
question, the evidence paths, the options, your recommendation, your session
id, your log entry and `answer by:` with the UTC time one hour from now, or
the stop time if that is sooner. Tell the fleet chat its path if your harness
can message it. Then attend the rest of the run and read the file at each
turn, even when nothing else has changed.

A message is never the answer. Read the file, and act only if the answer
comes from the session that holds the `fleet` scope and cites a fleet log
entry you can read. It is advice: it settles the class or the route for the
rules here that park when the evidence does not, and the rest of this skill
still binds. Recheck the episode, log the answer and the file's path before
you act, and name it in the hand-back.

The question lapses at its `answer by:` time. At your first turn after that,
write `lapsed` in the file, act on no later answer and leave the question
parked for the operator with your recommendation. Until it lapses, an open
question counts as something that can still move under the last rule of Hard
stops. Every other reason there to end the run applies at once. Ask once per
episode.

## Parking an open fix loop

After rechecking the current episode, an unattended chat may use
`autometta hold <repo>` to park a stage with an open fix loop it has
classified as a card defect, only when it can establish that no other queued
stage can move.

If the classification, loop status or queue eligibility is uncertain, do not
place a hold and record the decision needed from the operator.

Confirm the repo-wide hold is in force. It blocks new fixer dispatches.
Work already in flight can continue.

Log the stage, diagnosis, queue evidence and confirmed hold. Leave the hold
for the operator and give `autometta release <repo>` at hand-back.

## Session holds

On a known, fresh, non-empty reading, the session rules apply only with a
5-hour window. Keep them if the reading is unknown, stale or empty.
A weekly or model-scoped limit still ends the run when its reset is days away.
Whether or not there is a session window, end the run if a stale or unknown
reading still prevents dispatch after 30 minutes without a start.

If a 5-hour window appears after the operator has left, follow “Run yolo, I'm off”.
Keep the ceiling in force, set carry-over to no, arm `--on-next-pause` and log it.

Under a hold reserve the tick refuses new work that names
a Claude worker or verifier once the session window reaches the ceiling.
With no stage in flight, a reserve hold holds the card in its queue position.
A `quota hold` tick log line names the held card and the later card that
started after meeting its declared dependencies, gate and quota checks.
If no later card qualifies, the tick pauses the repo to the published reset.
Once the pause clears, dispatch can resume subject to the operator hold and
the usual gates. A pause sets `paused_until` and `paused_reason` in
`state/budget.json` and a tick log line `held in N% reserve on 5-hour ...
paused until <time>`. A process already running finishes and may pass the
ceiling. A verifier awaiting dispatch waits for the pause to clear. The
pause itself costs no attempt.

A session that runs out altogether can cause the provider to refuse a worker
or verifier. The tick records the refusal in `paused_reason` and uses the
reset in the refusal line. If it cannot parse a time, it uses the earliest
future reset of an exhausted window in that provider's fresh quota reading.
Either deadline is capped at six hours. When the line has no usable time
and there is no usable reading, the tick pauses for one hour before retrying.

For either carry-over choice, record a stale or unknown quota reading. If
it still prevents dispatch after 30 minutes without a start, end the run.
A tick-by-tick refusal can leave the operator hold armed.

If carry-over was declined, before signing off for that refusal, run
`autometta hold <repo>` and confirm `operator_hold.state` is `held`. If
confirmation fails, alert the operator that dispatch may resume. Log the
result and leave release to the operator with `autometta release <repo>`.

With carry-over agreed:

- **Take the restart time from the record.** Read the pause deadline in epoch
  seconds, window and reason from the `dispatch_paused` lifecycle notice.
  Check the current deadline and reason with
  `jq '.paused_until, .paused_reason' state/budget.json`.
  For a provider refusal, use the recorded deadline and check the tick log for
  its source. A capped or fallback pause can expire before the provider resets.
  For a Claude reserve hold, also read the `5-hour` window's `resets_at` from
  `python3 scripts/quota-window.py claude`. If both times are available, use
  the later one for the check-in. A reserve pause is cleared early if a fresh
  reading shows its named window is outside the hold reserve, so dispatch can
  resume before the recorded time. Refusal pauses run to their recorded deadline.
  Record the hold once with the window and utilisation when known, the recorded
  deadline in UTC and the time you chose.
- **Schedule one check-in at that clock time plus ten minutes**, which
  allows two ticks at the default interval. If this chat runs on Claude, its
  turns spend the same session: finish the entry in hand, cancel the
  30-minute backstop, and set a single one-shot timer for the absolute time
  (Claude Code: a non-recurring session cron pinned to that minute, hour and
  date, which is host local time, so convert from UTC). Start the prompt with
  `[AUTOMETTA_CHECKIN]` and only schedule it if it falls before the stop time.
  Read back the fire time the harness reports and log it. Do not chain shorter timers across
  the gap: a turn that fires while the session is exhausted is refused and
  the chain ends there. A chat on another family keeps its backstop and
  adds the one-shot.
- A fleet `quota_window_cleared` notice can arrive before dispatch. If
  carry-over is agreed and you are still attending, check your own run,
  reserve and stop time. Keep the scheduled check-in while dispatch is
  outstanding. Other runs receive the same notice.
- The `dispatch_resumed` lifecycle notice identifies the first successful
  role launch after the pause clears. If the hook delivers it before the
  timer, treat it as the same check-in and cancel the timer once you confirm
  the start. An expired deadline or an early clear can still leave a dispatch
  waiting at another gate.
- **At the check-in** confirm `paused_until` has cleared and a dispatch has
  started, then arm the backstop again. If the tick has paused again (a
  second blind hour, or a fresh reading still inside the reserve), take the
  new time the same way and schedule once more; a third pause in a row ends
  the run. The exporter is not yours to repair.
- If the window at its limit is not the session (a weekly window, a
  model-scoped one, or a provider refusal that names either), the reset is
  days away: end the run.
- A hold extends neither the stop time nor the wake-up lease.
- If your own turn is refused at the limit, nothing is lost. The state and
  the log are on disk; read both again at your next turn before acting.

With carry-over declined, the tick applies the armed operator hold at the
first session-reserve pause or provider limit refusal. Hand back then. The
queue stays stopped for new workers and fixers across the reset. Running
work can finish, verify and land under the usual gates. Record when the hold
took effect and tell the operator how to lift it with `autometta release <repo>`.

For a timer the operator set up or asked for outside the harness, read back
its absolute fire time once it is armed and log it. A `launchctl submit` job
is not one-shot by itself because launchd restarts it after it exits. After
the fire time, check that the timer delivered once and was removed, and log
the delivery and removal results.

## Halts

Find the reason in `state/budget.json` (`halt_reason`, `halt_reasons`,
`breaches`) and the tick log before anything is requeued.
`autometta tick --reset-halt <repo-path>` resets counters for one enabled
subscriber and keeps any active spend halt latched. With no repo path the
command covers all enabled subscribers and accepts the explicit
`--reset-tokens` option. Both forms require the operator. The per-repo routes
available to a YOLO chat are `scripts/phat-controller.sh stale-halt <repo>`
and a plain `requeue-stage.sh` (without `--keep-budget`) on the affected stage,
under the conditions below.

The table describes unattended action. Its reference to a fleet-wide
reset for tick caps applies to older installations. On this build the
operator can clear a tick cap early for one subscriber with the scoped
command above. In either case the unattended chat waits for the UTC reset.

| Halt reason | Alone, you |
| --- | --- |
| A stale halt or an elapsed pause | `stale-halt <repo>`. It clears only what it can prove stale. |
| `token-cap` | Never clear, never drain. Token and tick counters reset every UTC day. If the next reset falls after the stop time, end the run. |
| `tick-cap`, `idle-tick-cap` | The same wait. Clearing it sooner needs the fleet-wide reset. |
| `failure-cap` | Diagnose the consecutive failures together. One shared cause, removed by a repair the policy already allows: requeue the failed stages, the first plainly so the halt clears and the rest with `--keep-budget`, once per run. Unrelated causes, no diagnosis, or a second `failure-cap` halt: end the run. |
| `dispatch-configuration-fault` | Read the fault line. A credential or network fault that has passed (`scripts/preflight-network.sh` succeeds, `autometta auth check <family>` passes): requeue the stage plainly, once. A standing fault (unknown option, missing executable, auth route): end the run. Never change a route, a mode or a pairing to get past it. |
| `state-corrupt`, `yq-missing`, `invalid-stage-id`, `controller-escalation`, `operator` | End the run. Never hand-edit state. |

## Hard stops

**The last agreed attempt ends a stage.** Count every worker dispatch as the
escalations skill does. The ceiling is ten, or the figure the operator
agreed at the start prompt where the card's `Recovery attempts` allows it.
When a stage's attempt at the ceiling fails there is no further attempt: not
when the diagnosis is certain, not through a new pairing, a new card, a new
stage id or a new chat. A stricter limit on the card still wins. From the
fourth attempt a retry must differ in kind from those before it: a re-brief
on a changed approach, never the same remedy again. Preserve the work, park the stage and
everything that depends on it, and go on attending whatever is independent.

Never, whatever the evidence says:

- edit a card's objective, criteria, specification or thresholds, or change
  what a frozen oracle accepts, unless the operator's own answer to that
  parked question says so (see An answer given in another chat). A wording
  correction that Card wording fixes allows, by a yes at the start prompt, is
  the one other exception and reaches no criterion, threshold or frozen test;
- raise, bypass or reset a spend or quota gate: no drain start or replace,
  no `--reset-tokens`, no `AUTOMETTA_IGNORE_RESERVE` or `AUTOMETTA_IGNORE_PACE`,
  no mandate edit after the operator has gone;
- move work onto a metered route, another family or a higher tier;
- pass `--force` or `--discard` to a requeue, force-push, move a publish
  branch or deploy;
- resolve a landing conflict, unless the start prompt allows it. Where it
  does, the resolved tree is a new candidate that needs a fresh verifier PASS
  before it lands, and the tick never resolves one;
- queue a card the operator did not queue, or dispatch outside the tick,
  except a verifier that Landing conflicts allows, at most two per landing;
- renew a live owner's lease or replace its registration after the operator
  leaves. `scripts/wakeups.sh renew` is the operator's terminal command;
- clear a delivery error;
- edit this skill, or the harness beyond a repair the recovery policy covers.

End the run, and stop the backstop, when the run finishes, the stop time
arrives, the operator returns, a halt table row says so, a session hold
arrives with carry-over declined, or nothing left in the run can move
without a decision.

## Run log

One Markdown file per run at `$AUTOMETTA_HOME/yolo/<UTC start>-<repo>.md`
(`~/.autometta` by default; for example `20261116T2200Z-promo-flow.md`). The
file name without `.md` is the log id, cited the way an escalation id is. The header records the operator's cap answers in their words, the
stop time, the queue at the start and the delivery check. Then one numbered
entry per decision, **written before you act** and completed afterwards:

- time and trigger (notice, escalation id, backstop check-in);
- evidence opened and the class you settled on;
- options considered, the decision and the line of this skill it rests on;
- outcome, filled in once known;
- `would have asked: <the question>` wherever you would have checked with
  the operator had they been there;
- `proposal: <id>` when the entry taught the harness something, recorded
  there and then (see Recording what the run taught).

## Hand-back

For a recovery pilot, run `autometta phat-controller recovery-report REPO
--since UTC_START`. It reports the first ten recorded verifier failures from
that time, including fresh-worker recoveries and unresolved cases. Recheck
new failing criterion IDs against the actual verdict for additional defects
within an existing criterion. Compare recorded role tokens, unknown usage
and time to independent PASS. Include the normal attendance and preparation
receipts separately.

When the run ends, or at the operator's first prompt, put a summary at the
top of the log and give it in the chat. List first every action you took on
an answer given in another chat, with the words quoted, so the operator can
overrule it. Then: what landed, with commits; what is
parked, each with the decision needed and your recommendation; attempts used
per stage; spend against each cap (`state/cost-log.jsonl`); every halt cleared
and why; any cap change or drain still in force; how each event reached
you (wake-up, backstop or not at all); and the proposal ids recorded. List every flagged referee amendment
(`phat-controller referee-flags REPO --since UTC_START`) with the stage and its
proof for the operator, and say which stages the fix loop repaired without a
chat and which it parked. A stage the fix loop is still working is not yours
to requeue. Name any operator hold still held, scheduled or armed and give
the release command in the hand-back.

### Hand over a long attendance

For a multi-day attendance, hand over to a fresh chat at the second
compaction or after eight hours of attendance in this chat, whichever comes
first. Write the hand-back summary so far and give the successor a start
prompt with the run log, caps, UTC stop time, queue position, open items and
lease mechanics from step 4 under Before the operator leaves. The successor
inherits the existing standing authority and stop time.

The predecessor stops its timers and ends its session so its wake-up
registration closes. From the fresh chat, the successor registers its own
wake-ups for the repo with `scripts/wakeups.sh enable` as in step 4, using its
own session ID and the original `--lease-until` stop time. Explicit `enable`
can replace another session's registration if it is closed, expired or has
no outstanding wake. It refuses to replace a live owner with an outstanding
wake until the owner closes or the wake is acknowledged. Follow the hard
stop on replacing a live owner after the operator leaves. Confirm the
successor's ownership and expiry in `scripts/wakeups.sh status`, then arm its
backstop if available.

### Context handover

Losing track of a pending verdict after compaction is a warning to check the
record. A fresh chat is optional at a stage boundary if you have lost context.
The [Hard stops](#hard-stops) and mandatory timing in
[Hand over a long attendance](#hand-over-a-long-attendance) take precedence,
even with a stage open.

Leave an in-flight verifier running. In the run log, record the stage, evidence
paths, attempts used, pauses and next action. Pass that log, the caps and the
original UTC stop time. Recheck live state against the record and account for
the actual verdict and any pause before acting on recovery. The handover alone
never justifies a restart or acknowledgement.

Leave a live owner in place and report any gap in wake-up coverage. This
optional advice grants no wake or lease authority. A fresh reader cannot take
over attendance, re-register or assume coverage on the strength of the brief.

### Snapshot attendance usage

Record the UTC attendance start and transcript paths in the run log at
admission. Take a receipt at each landing and at hand-back. Use the same start
for both snapshots and add a source for each attendance session used by the
run, including chats resumed in a new transcript.

```sh
autometta prep-usage --since "$attendance_started_utc" --until "$snapshot_utc" \
  --source attendance codex "$attendance_transcript"
```

Record attendance alongside the admission preparation and cold-read receipt
and the dispatch ledger totals for this run's attempts. Compare cache-inclusive
`total_tokens` and list-price `cost_usd_est` in USD where available. Include
any unknown balances or prices in the run log. See
[Session receipts](../../docs/cost-log.md#session-receipts).

## Recording what the run taught

Record each lesson in the proposals ledger as it happens, following
`autometta-learning-log`, so the weekly review can tune out the halts and
failures that cost the night. Do not save them for the hand-back: a session
limit or a dropped wake-up can end your attendance first. At the hand-back,
run that skill's sweep, lint and commit, and list the ids in the summary. A
harness lesson is recorded as that skill describes. A lesson about attending
unattended takes a `yolo:` title prefix and cites the log entry:

```sh
scripts/proposals.sh add --agent "$(agent-whoami --model '<your model id>')" \
  --title "yolo: <the change to the guidance, not the symptom>" \
  --kind <skill|policy> --target skills/yolo/SKILL.md \
  --change "<what to change and why>" \
  --evidence <log id>#<entry>,<stage id>[,<escalation id>] \
  --repo <subscriber basename>
```

The ledger accepts only a queued run id of the form `run-YYYYMMDD-HHMMSS`
in `--run`, as recorded in the stage's `run_id` in `state/state.yaml`. The
YOLO log id already goes in `--evidence`, so omit `--run` from this template.

Record one per cause, when:

- a decision had no guidance here and you had to reason it out (`skill`);
- guidance here led to a wasted dispatch or a wrong action (`skill`);
- you parked something for want of authority and the answer looks routine.
  That is `policy`: widening what YOLO may do alone is the operator's call;
- a signal arrived late or never, or a cap bound in a way nobody intended
  (`script` or `policy`, targeting the surface at fault).

At the debrief, when the operator overrules a logged decision, record that
too, quoting them. A proposal is a note to the review, never authority: this
skill changes only through `autometta-weekly-review`, and never from inside
a run.
