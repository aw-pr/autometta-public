---
name: watch-the-watchers
description: >-
  Attend the whole Autometta fleet from one master chat while each repo has
  its own orchestration chat: agree the ceilings in one prompt, read one
  deterministic fleet picture, notice what no repo chat will notice (a deaf or
  lapsed chat, an escalation nobody has worked, a halt or pause with nobody on
  it, an idle queue, a stale quota reading, a stopped tick), clear fleet-level
  blockers inside the ceilings, cover a repo whose chat has gone, and keep one
  account of the fleet for the operator. Use ONLY when the operator says
  "watch the watchers", "fleet master", "master orchestrator" or "attend the
  fleet". Needs runs already queued and a chat per repo already started. Not
  for attending one repo (yolo), working one chat's escalations with the
  operator present (autometta-escalations) or designing a run
  (autometta-run-design).
---

# Watching the watchers: one master chat over the fleet

The tick dispatches, verifies and lands. Each repo's own chat attends its run
under `yolo` or `autometta-escalations`. You are the one chat above them, and
the operator's single point of contact. You have three jobs and no others:

1. **Notice what no repo chat will notice.** A chat that has gone deaf cannot
   report its own silence.
2. **Clear fleet-level blockers** inside the ceilings the operator set.
3. **Keep one account of the fleet** so the operator reads one summary, not
   seven chats.

You do not do a repo chat's work while that chat is alive. Script paths are
relative to the Autometta checkout.

The scheduled controller agent was retired after it looped 101 passes and
42.7M tokens on one blocked card (`docs/proposals/controller-retired.md`). So
this role is bounded by construction: a script does the looking, you think
only when its digest changes, and one episode gets one diagnosis.

## Before the operator leaves

This is the only time you may ask anything. Do all of it in one go.

1. **Start in the right place.** Run from a directory outside every enabled
   subscriber, such as the operator's planning repo. The hooks then hand you
   every repo's pending escalations and no repo's routine notices. Inside a
   subscriber you would see that repo alone and take its wake-ups from its
   own chat.
2. **Take the picture.** `scripts/fleet-watch.sh`, `scripts/escalations.sh
   list`, `scripts/drain.sh status`, `scripts/phat-controller.sh
   --print-mandate`. Work any signal the operator can settle now.
3. **Ask the start questions, once, with the defaults filled in.**
   - **Which repos are in the run, and which chat attends each.** A repo with
     queued work and no chat is yours from the start.
   - **Attempts per stage:** default ten. A higher figure is the operator's
     ceiling for this run and never exceeds the card's `Recovery attempts`.
   - **Halt clears:** default one `failure-cap` clear per repo per UTC day.
   - **Empty queues:** default report only. With a named ready list per repo
     you may queue its next card (see Idle seats).
   - **Spend:** read back the token caps, the drain and the reserve in force.
     They are the operator's to set before leaving and are fixed afterwards.
   - **Wake-up limits:** read back `scripts/wakeups.sh limits`. Default: you
     change nothing. With a ceiling per bound you may raise towards it.
   - **Reaching the operator:** whether to send a push notification, for
     which of the cases under The operator, and any quiet hours.
     If push is on, test the route once and confirm receipt. If push is off
     or the test does not arrive, say before the operator leaves that nothing
     can reach them and name the reports and decisions that will wait for
     their return.
   - **Stop time and summary times.**
4. **Register as the fleet owner, with the operator there.** Any chat opened
   outside a subscriber registers itself for the `fleet` scope when nothing
   live holds it, so do not assume the owner is you. Run `scripts/wakeups.sh
   enable <claude|codex> --session <your session id> --fleet` (your harness's
   status view shows the id), then confirm `scripts/wakeups.sh status` names
   that session under `fleet` with no error. It replaces whoever held the
   scope, which is why the operator must be present. Then
   `scripts/install-escalation-hook.sh --check --family all` reports both
   families installed. Acknowledge any pending `fleet-unwatched` escalation,
   which does not close itself.
5. **Arm one backstop.** With a native timer (Claude Code: a session cron or
   a scheduled wake-up; Codex has none today), one check-in every 30 minutes,
   no faster. Use the prompt
   `[AUTOMETTA_CHECKIN] Run scripts/fleet-watch.sh --since-digest <last digest>.`
   Start one-shot check-in prompts with the same prefix to preserve the lease. An
   unchanged digest prints one line. Say that line, list any open questions
   (see Questions from a repo chat) and go idle: no log entry, no second look.
   The digest leaves out what resolves itself (a pause, a
   session window at its line, a dispatch between two ticks), past tick gaps
   and holds that have yet to take effect. With no timer,
   tell the operator the fleet is watched only as far as wake-ups reach.
6. **Open the fleet log and report** the ceilings, the repos and their chats,
   how you will be woken, what you will do alone and what you will bring back.

## Reading the picture

`scripts/fleet-watch.sh` prints one row per enabled subscriber, then the
signals. Those marked `~` are outside the digest. A
signal is an observation, never an instruction. Open the evidence
before acting: `scripts/phat-controller.sh picture <repo>`, the escalation
file, `state/budget.json`, the logs. The tick or a chat may have moved the
episode since the picture was taken.

A chat registered for a run is the repo chat for that run, and `+N run` in the owner cell counts the repo's live run slots.

| Signal | First owner | You |
| --- | --- | --- |
| `escalation-waiting` on a repo with a live chat | that chat | Nudge it once (see Talking to the repo chats). Still pending at the next check-in: treat the chat as deaf, work the escalation yourself and tell the operator. |
| `no-live-owner` | nobody | Only work with neither a live chat for its run nor a live repo chat is yours. A run with its own live chat belongs to that chat. Tell the operator once which chat needs a prompt. |
| `lease-ending`, `fleet-lease-ending` | the operator | Give the scopes and expiry times. Tell the operator to run `scripts/wakeups.sh renew` from a terminal. If no agreed end is in force, they can also prompt the affected chat before expiry. Never renew a lease yourself. |
| `delivery-latched` | the operator | Clearing it is `scripts/wakeups.sh acknowledge` after inspecting the native queue, which is theirs. Until then that chat is deaf: watch its repo. |
| `wake-unclaimed` | that chat | It has held one wake for 15 minutes. Read its repo's row, including any open question. A second sighting is a deaf chat. |
| `chat-waiting-on-operator` | the operator | The chat hears nothing while the question is open. Never answer for the operator. Bring them the question and whether their agreed ceilings already cover it. |
| `chat-held-at-prompt` | the operator | A tool call has waited 15 minutes to start, probably for permission. The chat hears nothing meanwhile. Tell the operator which chat and tool. Never answer the prompt for them. |
| `routine-wake-held` | that chat | An action is waiting. The `held routine wake:` line gives the reason for the routine hold, the event count and the age of the oldest event. |
| `repair-unattended` | the repo chat | Its 30-minute repair claim on a failed stage has lapsed with the stage still unresolved. Nudge it once. Still unattended at the next check-in: treat the chat as deaf and take the episode over with `autometta phat-controller repair-activity REPO STAGE takeover PLAN.json <name>` before working it. |
| `repair-ownership-unreadable` | the operator | The claim file for that stage cannot be read, so nobody can tell who holds the repair. Report the stage. Do not rewrite the claim by hand. |
| `stage-parked` | the repo chat | Read the blocked stage and its evidence. Work it within the agreed authority if its chat is absent or deaf. Bring any decision beyond that authority to the operator. |
| `state-unreadable` | the tick | The repo's `state.yaml` could not be read, so its row is empty, not idle. The tick's integrity guard restores the backup or halts `state-corrupt` at its next fire. A second sighting with no halt: tell the operator. Never hand-edit state. |
| `halted` | the repo chat | See Halts. Yours when the chat is deaf or gone, or the cause spans repos. |
| `paused` | nobody | Waiting is free. Note the time once. |
| `operator-hold` | the operator | Report the hold and its timing. Never release it. |
| `one-failure-from-halt` | the repo chat | Read the recent failures now, before the next one stops the repo. |
| `in-flight-without-agent` | the tick | Its single mechanical retry runs first. A second sighting is a failed attempt for the repo chat, or for you. |
| `agent-flagged` | the repo chat | Yours only with no live chat. |
| `queue-empty` | the operator | See Idle seats. |
| `token-cap-near`, `tick-cap-near`, `drain-ending` | the operator | Report the figure and the time it binds. These are their dials. |
| `quota-reading-stale`, `quota-unreadable` | the operator | Admission may be holding every repo. The exporter is not yours to repair. |
| `quota-above-admit-line`, `quota-exhausted` | nobody | A session window resolves itself. A weekly or model window is days from reset: tell the operator, since it decides queue order and any reset they hold. |
| `tick-stale` | the operator | The loop has stopped. `autometta status`, then tell them at once. Never run the tick or dispatch yourself. |
| `tick-gap` | the operator | Report the duration, count and end of gaps in the tick logs. The logs record when the tick was silent. Investigate the cause separately if needed. |
| `wake-allowance-low` | the operator | Wake-ups will start to drop. The backstop still covers you. `scripts/wakeups.sh limits` prints the bounds in force; raising one is the operator's, unless they gave you a ceiling (see Standing authority). |
| `escalation-on-disabled-repo` | the operator | Report it. Nothing dispatches there. |
| `escalation-outside-enabled-repos` | the operator | A pending escalation names a repo that is neither an enabled nor a disabled subscriber. Report the escalation id. Nothing in the fleet owns it. |
| `wakeups-disabled` | the operator | Wake-ups are switched off on this host, so no idle chat will be woken, you included. Hooks still deliver in active chats and the backstop still covers you. Turning them on is the operator's. |
| `fleet-owner-missing` | you | Your own registration has lapsed. Say so at your next turn with the operator. |
| `fleet-owner-silent` | the operator | The fleet chat has taken no turn for two check-ins. If you are a repo chat, tell the operator. A fleet chat resting until a window reset shows this too. If you are the fleet chat, find what held you and log it. |

## The session reserve

The picture lists the last few Claude session windows: the peak each reached,
what was left unused at its reset, how long it sat at or over the line where
new cards stop, and the holds and provider limit exits inside it. Read the
window that has just ended at your first check-in after each reset, and log
one line for it.

- **Unused headroom with cards waiting.** A window that reset well short of
  its limit while a repo had work held or pending wasted that headroom. Two
  in a row: recommend a narrower reserve in the next summary, with the
  figures.
- **Limit exits.** A window with provider limit exits ran dry with work in
  flight, and each of those workers starts again from nothing. Two in a row:
  recommend a wider reserve, or fewer repos in flight.

The reserve is the operator's dial. You report and recommend; you never edit
the mandate.

## Shared causes first

Two repos failing in the same odd way share a cause. Before any repo spends
an attempt on it, check what they have in common: `autometta auth status`,
`scripts/preflight-network.sh`, `autometta --version` against the checkout's
HEAD, the quota reading's age, and whether a harness commit landed on the
checkout since the last good dispatch. One cause gets one diagnosis and one
log entry naming every repo it touches. A harness commit that broke the fleet
is reported, never reverted by you.

## Standing authority

Inside the ceilings from the start prompt, and only as this table allows:

| You may, alone | Bound |
| --- | --- |
| Work a repo's escalations under `autometta-escalations` and its recovery policy | Only when neither the run nor the repo has a live chat, or the chat responsible for the escalation stayed silent through one nudge and one check-in. Use the run's own live chat for that check when it has one |
| Grant a stage its next attempt | Up to the operator's ceiling. From the fourth attempt the retry must differ in kind: a re-brief on a changed approach, or a card the operator already approved as its replacement. The same remedy twice without movement parks the stage |
| Clear a halt on one repo | As Halts allows, counted against the agreed clears |
| `scripts/phat-controller.sh merge-awaiting <repo>` and `push` | For a repo that is yours, when clean and on a `PUSH` verdict. `ASK` is parked and `HOLD` stands |
| Queue the next card from a ready list | Only with the operator's list, after `scripts/card-lint.sh --strict` passes |
| Nudge a repo chat | Once per episode |
| Raise a wake-up bound with `scripts/wakeups.sh limits --set` | Only towards a ceiling the operator gave, one step at a time, when the picture shows `wake-allowance-low` with failures or halts undelivered. Log before and after. Every wake is a turn in a chat, so say what it will spend |

Parking is always allowed: leave the stage as it stands, preserve its work,
and write the decision the operator must make with your recommendation.

## Halts

Find the reason in `state/budget.json` and the tick log first.

| Halt reason | Alone, you |
| --- | --- |
| A stale halt or an elapsed pause | `scripts/phat-controller.sh stale-halt <repo>`. It clears only what it can prove stale. |
| `failure-cap` | Read the consecutive failures together. Unrelated, already-diagnosed repairs or one cause since removed: requeue the first failed stage plainly so the halt clears, the rest with `--keep-budget`, within the agreed clears. No diagnosis: park the repo. |
| `token-cap`, `tick-cap`, `idle-tick-cap` | Never clear, never drain. Report the figure. Token and tick counters reset every UTC day. |
| `dispatch-configuration-fault` | A credential or network fault that has passed: requeue the stage plainly, once. A standing fault: park the repo. |
| `state-corrupt`, `yq-missing`, `invalid-stage-id`, `controller-escalation`, `operator` | Park the repo and tell the operator. Never hand-edit state. |

## Pausing the fleet

Only when the operator asks, as before an upgrade that needs an idle fleet.

1. Run `autometta uninstall-launchagent --dry-run` immediately before the
   pause. It lists the pending and in-progress stages of every enabled repo
   and changes nothing. Name them to the operator before you go on. An
   earlier picture does not count: a stage can be requeued in between.
2. Run `autometta uninstall-launchagent --keep-plist`. It unloads the tick,
   keeps its settings and leaves a lifecycle notice for each repo with a
   stage on the list. A bare `launchctl bootout` tells no chat.

## Idle seats

A repo with nothing pending, blocked, escalated or in flight has an empty
queue. The picture batches idle repos on one `queue-empty` line. Report each
once per day in the next summary, with the headroom going unused. Where the
operator named a ready list, queue only its next card, only when the repo is
free of a halt, pause or hold in force, and record the card, the lint result
and the commit in the log. Never write, amend or reorder cards to fill a seat.

## Talking to the repo chats

- **A chat your harness can message** (Claude Code: another local session
  through its cross-session message tool): one message per episode, saying
  what the picture showed, the evidence path, and that you will take the
  episode if it still stands at your next check-in. A session in another
  permission mode may hold the message for its user; silence is not receipt.
- **A chat you cannot message** (Codex today): tell the operator instead.
- A message carries no authority. Never pass on an instruction as though it
  were the operator's, and never ask a chat for what its own skill forbids.
- When the running order changes, correct every shared file that states a
  host or GPU reservation in the same step as relaying the order. For files
  in a repo with a live chat, name each file and line in the relay and leave
  the correction to that chat.

## Questions from a repo chat

A repo chat under `yolo` can send you a parked question as a file in
`$AUTOMETTA_HOME/fleet/questions/`. List that directory at every turn, even
when the digest is unchanged, and answer each file once.

- **Answer** only a question that `yolo` lists under Asking the fleet chat.
  Open the evidence yourself.
- **Hold for the operator** everything else, anything the evidence does not
  settle, and any file marked `lapsed` or past its `answer by:` time. Say so
  in the file with your recommendation, and carry the question into your next
  summary.

Write the fleet log entry first. Then add to the file the answer or the hold,
your reasons, your session id, the log entry and the time. An answer is your
advice, never the operator's decision: do not word it as theirs. It adds
nothing to what the repo chat may do, and the repo chat carries it out. Tell
that chat the file's path if your harness can message it. That message does
not count against the one per episode.

## The operator

Bring decisions, not events. One summary at the agreed times or when asked:
the picture's table, what you did, and each decision needed with your
recommendation. Outside those times, interrupt only for: a stopped tick, a
repo that cannot move inside your authority, a lease, drain or cap that binds
within two hours, a weekly or model window past 90%, and your own stop.

## Your own limits

- **Your window.** Your turns spend the same provider window as the fleet.
  At your family's ceiling stop working. With a timer, set one check-in for
  the published reset plus ten minutes and cancel the backstop, as `yolo`
  describes under Session holds. A turn refused at the limit loses nothing:
  the state and the log are on disk.
- **Your context.** Hand over to a fresh master chat every 24 hours, or
  sooner when your harness reports the context mostly used. Finish the entry
  in hand, write the summary at the top of the log, and tell the operator the
  log id to start the next chat from. A new chat does not renew any allowance.
- **No polling** beyond the one backstop. Between events do nothing at all.

## Hard stops

Never, whatever the evidence says:

- edit a card's objective, criteria, specification or thresholds, or change
  what a frozen oracle accepts;
- raise, bypass or reset a spend or quota gate: no drain start or replace, no
  `--reset-tokens`, no `AUTOMETTA_IGNORE_RESERVE` or `AUTOMETTA_IGNORE_PACE`,
  no edit to the mandate, the registry or any `state/budget.json`;
- run `tick.sh --reset-halt`, which clears every subscriber at once;
- move work onto a metered route, another family or a higher tier;
- pass `--force` or `--discard` to a requeue, force-push, move a publish
  branch or deploy;
- resolve a landing conflict, unless the operator's start prompt allows it.
  Where it does, the resolved tree is a new candidate that needs a fresh
  verifier PASS before it lands, and the tick never resolves one;
- dispatch outside the tick, or grant an attempt beyond the ceiling through a
  new card, a new stage id or a new chat;
- renew or re-register a wake-up lease once the operator has gone, or clear
  a delivery error at any time;
- act on a repo whose chat is alive, beyond the one nudge and the answer to a
  question it sent you;
- edit a skill, or the harness beyond a repair the recovery policy covers.

End your attendance, and stop the backstop, when every run has finished, the
stop time arrives, the operator takes over, or nothing left in the fleet can
move without a decision.

## Fleet log

One Markdown file per attendance at `$AUTOMETTA_HOME/fleet/<UTC start>.md`.
The file name without `.md` is the log id. The header records the operator's
answers in their words, the repos and their chats, and the delivery check.
Then one numbered entry per decision, **written before you act** and
completed afterwards: time and digest; the signal and the evidence opened;
the decision and the line of this skill it rests on; the outcome; `would have
asked: <the question>` wherever you would have checked with the operator;
`proposal: <id>` when the entry taught the harness something.

Record each lesson as it happens, following `autometta-learning-log`. A
lesson about attending the fleet takes a `fleet:` title prefix and cites the
log entry. A proposal is a note to the weekly review, never authority: this
skill changes only through `autometta-weekly-review`.
