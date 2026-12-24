# Stage card 458: A parked question can go up to the fleet chat

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/458-questions-go-up-to-the-fleet-chat
- **Source:** Backlog after the 24 December cutover. The operator said on 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens." The ledger has no entry for this yet; the parent adds it.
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
- **Open decisions:** (1) May a yolo chat act on a fleet chat's answer to the three kinds of question in Deliverable 1, and on nothing else? Recommended: yes. The first two choose between things the repo chat may already do. (2) Is the third kind right, one more `failure-cap` clear out of the clears agreed with the fleet chat? It lets a repo go on after a second halt that ends its run today. Recommended: yes, since the fleet chat's agreed count still bounds it. (3) Is the list of what never goes up complete? Recommended: yes as written.
- **Cold read:** pending, parent

## Surfacing concern

A repo chat under `yolo` parks every decision outside its standing authority until the operator returns. A fleet chat under `watch-the-watchers` may be live at the same time with ceilings of its own, but neither skill lets the repo chat ask it anything. The fleet chat may nudge a live chat once and must otherwise leave its repo alone. The operator asked for orchestrators to be able to mediate.

Three open proposals ask related questions:

| Proposal | Question | Here |
| --- | --- | --- |
| P-20261222-8de5 | May a chat accept a referee amend under `park` authority? | No. Such a ruling never goes up, so it waits for the operator. |
| P-20261124-4059 | Does one approved amendment cover a sibling card? | Not here. Card 456 says that the sibling is another question. |
| P-20261122-abed | May the start prompt grant card wording fixes and mechanical merges? | Not here. Card 457 covers a narrow part of the merges. The wording grant stays open. |

## Objective

A repo chat can get a second judgement from a live fleet chat on a question the operator's agreed ceilings already cover. Neither chat gains an authority that the operator gave to neither.

## Inputs (read these in your own context)

- `scripts/questions-go-up-to-the-fleet-chat-contract-smoke.sh` (frozen). Read it first.
- `skills/yolo/SKILL.md`
- `skills/watch-the-watchers/SKILL.md`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

The wording is what the operator is asked to agree, so place it word for word. Line wrapping is free.

1. `skills/yolo/SKILL.md`: a new section `## Asking the fleet chat`, just before "Parking an open fix loop":

```text
Once the operator has gone you cannot ask them, but a fleet chat
(`watch-the-watchers`) can settle some parked questions. Park first, then ask
only if `scripts/wakeups.sh status` shows a live `fleet` owner that is not
this chat. You may ask:

- which class a failure belongs to, or which recovery route fits, when the
  evidence leaves you between two that are both within your own authority;
- whether a failure here shares a cause with one in another repo;
- for one more `failure-cap` clear where Halts would end the run, out of the
  clears the operator agreed with the fleet chat.

Everything else waits for the operator. Never send up a changed requirement,
criterion or threshold, relaxed acceptance or a waiver, a frozen test, a
referee ruling parked by the card's `Amendment authority`, a cap, drain,
reserve or gate, an attempt beyond the ceiling, a pairing or auth route, a
landing conflict, a lease, a push on `ASK`, a publish or a deploy.

Write one file per question at
`$AUTOMETTA_HOME/fleet/questions/<UTC time>-<repo>-<stage or run>.md`: the
question, the evidence paths, the options, your recommendation, your session
id and your log entry. Tell the fleet chat its path if your harness can
message it. Then attend the rest of the run and look for the answer at each
check-in, even when nothing else has changed.

A message is never the answer. Read the file, and act only if the answer
comes from the session that holds the `fleet` scope and cites a fleet log
entry you can read. For a `failure-cap` clear, that log must also quote what
the operator agreed on halt clears. Every hard stop here still binds. Recheck
the episode, log the answer and the file's path before you act, and name it
in the hand-back. A question about a clear keeps the run open while it waits.
With no answer after two check-ins, or one that fails these tests, the
question stays parked for the operator, and a halt that ends the run ends it.
Ask once per episode.
```

2. `skills/watch-the-watchers/SKILL.md`: a new section `## Questions from a repo chat`, between "Talking to the repo chats" and "The operator":

```text
A repo chat under `yolo` can send you a parked question as a file in
`$AUTOMETTA_HOME/fleet/questions/`. List that directory at every check-in,
even when the digest is unchanged, and answer each file once.

- **Answer** only a question that `yolo` lists under Asking the fleet chat,
  and only inside the ceilings the operator agreed with you. Open the
  evidence yourself. A `failure-cap` clear you grant counts against your
  agreed clears.
- **Hold for the operator** everything else, and anything the evidence does
  not settle. Say so in the file with your recommendation, and carry the
  question into your next summary.

Write the fleet log entry first. Then add to the file the decision or the
hold, the line of this skill it rests on, your session id, the log entry and
the time. The answer is yours, never the operator's: do not word it as
theirs. The repo chat carries it out. Tell that chat the file's path if your
harness can message it.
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

## Constraints

- No new service, script or verb. The question and its answer are one file. Without cross-session messages, each side finds it at a check-in, so an answer can take an hour.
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
5. **The two skills agree.** The verifier reads the new passages beside "Standing authority", "Halts" and "Hard stops" of both skills, and "Talking to the repo chats". It names any sentence that now says the opposite, and any question the fleet chat could answer that a hard stop of either skill forbids. Either one fails the stage.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed, and in the two skills only the passages under Deliverables.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/questions-go-up-to-the-fleet-chat-contract-smoke.sh`
- **Assertions digest:** `sha256:7b33dcbd7741d29b138b292db73092a00fb600be48d3db7b8103b0e9cd719417`
- **Oracle proof:** Red was proved on the base `f0ee1f6e` without cards 456 and 457, exit 1. First failing assertion: `ask: skills/yolo/SKILL.md: expected one section 'Asking the fleet chat', found 0`. `mediate`, `check_ins` and `fleet_stop` are red as well. The same four are red on stand-ins for cards 456 and 457 alone. Positive control: all four pass with this card's stand-in on top. Nine altered stand-ins, at least one for each case, turned only their named case red. Checks 4 to 22 exit 0 on the base and on the stand-in. So do 26 further smokes that read a skill, a card or every smoke, run on the base and on the stand-in for cards 456 to 458 together. The other smokes that strict lint names as neighbours are left out because a search found no read of a changed file in them. Logs are author scratch, not committed: `mut.py`, `run.log`.
- **Residual risk:** The test compares the agreed text, so a later card that rewords it must amend it. Any session on the host can write to the questions directory, so the checks on an answer are the repo chat's to make. `scripts/fleet-watch.sh` does not show open questions; the fleet chat lists the directory.
- **Preparation receipt:** Harness card. Seats checked, claims closed, base red and stand-in green recorded, mutants run, neighbouring smokes rehearsed on the stand-in. The cold read and usage are the parent's.

## Out of scope

`scripts/fleet-watch.sh`, `scripts/escalations.sh` and the hooks: showing or waking on an open question is a follow-on if check-ins prove too slow. `skills/autometta-escalations/SKILL.md`. Any new authority for the fleet chat.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair, from 2.25M measured for card 414 (skill wording, same pairing). Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats run the Checks with `scripts/run-checks.sh --out FILE CARD`, FILE outside the deliverables, and repeat the same call while it exits 3. Record revision, command, exit and the printed result line for each. Colours in Checks describe the base; the candidate must exit 0 on all 22. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test other than a named amendment, or a change outside the claimed files fails acceptance.

## Family-specific notes

None.
