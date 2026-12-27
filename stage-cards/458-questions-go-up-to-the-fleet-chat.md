# Stage card 458: A parked question can go up to the fleet chat

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/458-questions-go-up-to-the-fleet-chat
- **Source:** Backlog after the 24 December cutover. The operator said on 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens." The ledger has no entry for this yet; the parent adds it. The operator approved every open decision on this card as recommended on 24 December 2026 at 22:27Z: "accept your recomedations". The record is under Operator decisions.
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 456-answers-from-another-chat, 457-routine-landing-conflicts
- **Scope:** skills/yolo/SKILL.md, skills/watch-the-watchers/SKILL.md, scripts/questions-go-up-to-the-fleet-chat-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 places agreed wording against a frozen test. Opus 5.6 reads it from the other family for conflicts with the rest of the skill. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 24 December 2026, read-only at `0fa43868`. Folded in by the commit titled `card(458): fold in the cold read`: the extra halt clear is gone, an answer is advice only, and a question lapses at a clock time.

## Surfacing concern

A repo chat under `yolo` parks every decision outside its standing authority until the operator returns. A fleet chat under `watch-the-watchers` may be live at the same time with ceilings of its own, but neither skill lets the repo chat ask it anything. The fleet chat may nudge a live chat once and must otherwise leave its repo alone. The operator asked for orchestrators to be able to mediate.

Three open proposals ask related questions:

| Proposal | Question | Here |
| --- | --- | --- |
| P-20261222-8de5 | May a chat accept a referee amend under `park` authority? | No. Such a ruling never goes up, so it waits for the operator. |
| P-20261124-4059 | Does one approved amendment cover a sibling card? | Not here. Card 456 says that the sibling is another question. |
| P-20261122-abed | May the start prompt grant card wording fixes and mechanical merges? | Not here. Card 457 covers a narrow part of the merges. The wording grant stays open. |

## Objective

A repo chat can get a second judgement from a live fleet chat on a question inside the repo chat's own authority. Neither chat gains any authority.

## Inputs (read these in your own context)

- `scripts/questions-go-up-to-the-fleet-chat-contract-smoke.sh` (frozen). Read it first.
- `skills/yolo/SKILL.md`
- `skills/watch-the-watchers/SKILL.md`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

The operator agreed this wording, so place it word for word. Line wrapping is free.

1. `skills/yolo/SKILL.md`: a new section `## Asking the fleet chat`, just before "Parking an open fix loop":

```text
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
```

2. `skills/watch-the-watchers/SKILL.md`: a new section `## Questions from a repo chat`, between "Talking to the repo chats" and "The operator":

```text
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
```

3. The same file, "Hard stops": the bullet on a live chat's repo becomes

```text
- act on a repo whose chat is alive, beyond the one nudge and the answer to a
  question it sent you;
```

4. Step 5 of "Before the operator leaves", the check-in. In `skills/yolo/SKILL.md` it reads

```text
`scripts/phat-controller.sh picture <repo>`, and read any question file you
have open (see Asking the fleet chat). Nothing changed: one line, no log
entry, idle again.
```

   and in `skills/watch-the-watchers/SKILL.md`

```text
Say that line, list any open questions (see Questions from a repo chat) and
go idle: no log entry, no second look.
```

### How the new text meets the old

| Retained text | What decides |
| --- | --- |
| `yolo`: "This is the only time you may ask anything" | It stands for the operator. The new section's first sentence says so |
| `yolo`: park when the evidence does not settle the class | The chat parks first. An answer then settles the class or route, and the new section names those rules |
| `yolo`, Halts: a second `failure-cap` halt ends the run | It stands. A halt clear never goes up |
| `yolo`, Hard stops: the run ends when nothing can move without a decision | The new section names this rule. An open question counts as something that can move until it lapses, one hour at most. Every other ending applies at once |
| `watch-the-watchers`: never act on a repo whose chat is alive | The bullet itself names the exception |
| `watch-the-watchers`: one message per episode | The new section says that the notice of an answer does not count |
| `watch-the-watchers`: on an unchanged digest go idle | Step 5 itself adds the look at open questions |

## Constraints

- No new service, script or verb. The question and its answer are one file. Without cross-session messages each side finds it at its next turn, so a question may lapse unanswered.
- The tables, the Never list and the standing authority in `skills/yolo/SKILL.md` stay as they are. Card 271's test pins them.
- Every other line of both skills stays as it is.

## Checks

- red: bash scripts/questions-go-up-to-the-fleet-chat-contract-smoke.sh
- red/green after 456-answers-from-another-chat: bash scripts/answers-from-another-chat-contract-smoke.sh
- red/green after 457-routine-landing-conflicts: bash scripts/routine-landing-conflicts-contract-smoke.sh
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/yolo-park-card-defect-contract-smoke.sh
- green: bash scripts/yolo-stale-quota-contract-smoke.sh
- green: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh
- green: bash scripts/escalations-and-yolo-guidance-contract-smoke.sh
- green: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/context-handover-contract-smoke.sh
- green: bash scripts/cap-and-hold-verbs-contract-smoke.sh
- green: bash scripts/routine-share-shows-contract-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/wake-lease-until-contract-smoke.sh
- green: bash scripts/wake-run-owner-contract-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/fleet-watch-sees-parked-and-waiting-contract-smoke.sh
- green: bash scripts/unwatched-fleet-escalates-contract-smoke.sh
- green: bash scripts/paused-tick-is-announced-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The repo chat knows what it may ask, how, and what counts as an answer.** `ask`.
2. **The fleet chat knows what it may answer and what it holds.** `mediate` and `fleet_stop`.
3. **Each side looks at every check-in.** `check_ins`.
4. **Neighbours stay green.** Checks 2 to 22. Check 4 shows that the pinned tables and lists of `skills/yolo/SKILL.md` did not move.
5. **The two skills agree.** The verifier reads the new passages beside "Standing authority", "Halts" and "Hard stops" of both skills, and "Talking to the repo chats". It names any sentence that now says the opposite, and any question the fleet chat could answer that a hard stop of either skill forbids. It checks each row of the table under Deliverables. Either one fails the stage.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed, and in the two skills only the passages under Deliverables.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/questions-go-up-to-the-fleet-chat-contract-smoke.sh`
- **Assertions digest:** `sha256:e765c3d18c9189ea34d3f23ad5a335d9891c9cd07c2f65a0e2f20c628b40d0fe`
- **Oracle proof:** Red was proved on the base `f0ee1f6e` without cards 456 and 457, exit 1. First failing assertion: `ask: skills/yolo/SKILL.md: expected one section 'Asking the fleet chat', found 0`. `mediate`, `check_ins` and `fleet_stop` are red as well. The same four are red on stand-ins for cards 456 and 457 alone. Positive control: all four pass with this card's stand-in on top. Twelve altered stand-ins, at least one for each case, turned only their named case red. Checks 4 to 22 exit 0 on the base and on the stand-in. So do 26 further smokes that read a skill, a card or every smoke, run on the base and on the stand-in for cards 456 to 458 together. The other smokes that strict lint names as neighbours are left out because a search found no read of a changed file in them. Logs are author scratch, not committed: `mut.py`, `final.log`.
- **Residual risk:** The test compares the agreed text and exercises neither chat, so criterion 5 carries the meaning. A later card that rewords it must amend the test. Any session on the host can write to the questions directory, so the checks on an answer are the repo chat's to make. `scripts/fleet-watch.sh` does not show open questions; the fleet chat lists the directory.
- **Preparation receipt:** Harness card. Seats checked, claims closed, base red and stand-in green recorded, mutants run, neighbouring smokes rehearsed on the stand-in. The cold read and usage are the parent's.

## Out of scope

`scripts/fleet-watch.sh`, `scripts/escalations.sh` and the hooks: showing or waking on an open question is a follow-on if check-ins prove too slow. `skills/autometta-escalations/SKILL.md`. Any new authority for either chat, halt clears included.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair, from 2.25M measured for card 414 (skill wording, same pairing). Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats run the Checks with `scripts/run-checks.sh --out FILE CARD`, FILE outside the deliverables, and repeat the same call while it exits 3. Record revision, command, exit and the printed result line for each. Colours in Checks describe the base; the candidate must exit 0 on all 22. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test other than a named amendment, or a change outside the claimed files fails acceptance.

## Family-specific notes

None.

## Operator decisions

The parent put each question to the operator with its recommendation. The operator answered all of them on 24 December 2026 at 22:27Z: "accept your recomedations".

| Question | Answer |
| --- | --- |
| May a yolo chat act on a fleet chat's advice about the two kinds of question in Deliverable 1, and on nothing else? | Yes |
| May the fleet chat grant one more `failure-cap` clear after a second halt? | No. It is left out, and a second halt still ends the run |
| Is the list of what never goes up complete? | Yes, as written |
| How long does a question wait before it lapses to the operator? | One hour |
