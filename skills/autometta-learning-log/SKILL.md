---
name: autometta-learning-log
description: >-
  Where and how an Autometta orchestration chat records what the harness
  should learn, at the moment it is learnt: halts, failed attempts, dead or
  silent agents, workarounds, late or missing signals, checks that lied, and
  skill guidance that was missing or wrong, each as one line in the
  proposals ledger (memory/proposals.jsonl) for the weekly self-improvement
  review. Use whenever an Autometta run, card, requeue or escalation shows
  the harness itself costing time, attempts or tokens; when the operator
  says "log this", "log an issue", "note it for the weekly review", "record
  a proposal", "where do I log this", "bank the lesson"; and before any
  Autometta orchestration chat hands back or ends. Referenced by yolo,
  autometta-escalations and the other autometta skills. Not for deciding
  proposals (autometta-weekly-review) or for changing the harness mid-run.
---

# Recording what the harness should learn

The weekly review (`autometta-weekly-review`) can only tune out what someone
wrote down. A halt cleared, a workaround applied or a failure repaired in the
moment and never recorded comes back next week. This skill says where each
kind of observation goes and how to write it, for Claude and Codex chats
alike, in the Autometta checkout or any subscriber repo. The contract behind
it is `docs/learning-log.md`.

## Record as you go

Write the line when the diagnosis is in hand, before the next action. Not at
the end: a chat that saves its lessons for the hand-back loses them to a
session limit, a compaction or the next wake-up. It costs one shell command.
Recording never replaces or delays the repair the recovery policy allows;
write the line, then carry on.

## Where each thing goes

| You saw | It goes to | How |
| --- | --- | --- |
| A harness defect, gap or recurring friction | `memory/proposals.jsonl` in the Autometta checkout | `autometta proposals add`, below |
| A `HARNESS:` line in a verifier artefact | the same ledger, citing the artefact | the same command |
| A lesson about attending a run unattended | the same ledger, title prefixed `yolo:`, target `skills/yolo/SKILL.md` | the same command |
| This episode's decision: repair, requeue, amendment | the card's `Recovery log` and the escalation's ack note | `autometta-escalations`, `autometta-requeue` |
| A decision an unattended chat took or parked | the run log under `$AUTOMETTA_HOME/yolo/` | `yolo` |
| The story of a bad run, when it deserves the paragraph | `docs/incidents/<date>-<repo>-run-lessons.md`, with a table of ledger ids | by hand |
| A defect in the subscriber's own code, tests or card | that subscriber: a re-brief, a card or its own backlog | never the Autometta ledger |
| A fact about landed work | `memory/facts.jsonl` | the tick only, never by hand |
| A design decision or cross-family note that asks for no change | `memory/<type>-<slug>.md` and `memory/INDEX.md` (`memory/adopters/<repo>/` for an adopter) | `memory/README.md` |

The ledger is the only list the review decides from. A lesson written only
in an incident file, a yolo log, a handoff or a harness-private memory
directory is never decided. Incident files and yolo logs are evidence; the
ledger line is the item. The ledger is private-tier (held off the publish
head); `docs/incidents/` is published, so an incident file carries no private
data.

## What earns a line

One proposal per cause, when any of these happened:

- **A halt.** Any `halt_reason`, unless a cap stopped the run exactly where
  the operator agreed it should. Say what cleared it and what it cost. A halt
  that behaved as designed but stopped work the operator wanted (a cap below
  the queued cards' spend, a blind hour when the reset time was knowable, a
  failure cap tripped by one shared cause) is a tuning item of kind `policy`.
- **A failed attempt whose cause was not the worker's code**: the card
  template, card review, the oracle, the verifier prompt, a gate, a fixture
  or the tick.
- **A dead or silent agent** beyond the tick's one mechanical retry, or a
  retry that should never have been needed.
- **A workaround.** You or an agent stepped round the harness to get on: a
  fallback path, a step run by hand that the tick should own, a manual state
  edit, an override variable.
- **A signal** that came late, twice or never: a notice, a wake-up, an
  escalation.
- **A check that lied.** Lint passed what `add-stage.sh` refused, a smoke
  printed PASS over an error, a gate checked less than its doc says.
- **A skill that let you down.** Guidance missing, wrong or contradicting
  another skill; a decision you had to reason out from nothing.
- **A recurrence** of something already in the ledger (see Duplicates).

Leave out a plain implementation defect in the worker's diff, a quota hold or
pause that resolved itself as expected, a one-off transient the preflight
caught, and anything the subscriber owns. When you cannot tell whether the
harness is at fault, record it and say so in `--change`: the review rejects a
weak line cheaply, and cannot decide one that was never written.

## How to write it

```sh
autometta proposals add --agent "$(agent-whoami --model '<model id>')" \
  --title "<the change, not the symptom>" \
  --kind <script|skill|template|schema|doc|policy> \
  --target <autometta path>[,<path>] \
  --change "<what happened and what it cost; what to change; why>" \
  --evidence <ref>[,<ref>] \
  [--repo <subscriber registry key>] [--stage <stage-id>] [--run run-YYYYMMDD-HHMMSS] \
  [--advice "<one-line check>"] [--applies-to <path>] [--capability <tag>] [--share-advice]
```

- **Identity.** Claude: `agent-whoami --model '<model id from your
  preamble>'`, quoted. Codex: `agent-whoami` with no argument. A non-zero exit
  means the helper does not know your model: stop and tell the operator,
  never type an identity by hand. Pass it inline as above; an exported
  variable does not survive between tool calls in every harness.
- **Which ledger.** Every verb uses `memory/proposals.jsonl` under the
  effective root: a usable `AUTOMETTA_ROOT`, else `autometta_root:` in
  `$AUTOMETTA_HOME/config.yaml`, else the script's own tree. Write through the
  canonical writer: `autometta proposals`, from anywhere, or that root's own
  `scripts/proposals.sh`. Invoking a batch clone's or another worktree's
  `scripts/proposals.sh` directly still reads the canonical ledger, but a
  write verb there refuses with exit 1, names both roots and is never
  redirected; rerun it through the launcher. The Homebrew copy refuses to
  write even when the config names a checkout. Only with no usable override
  or controller root does a checkout write its own local ledger. A non-empty
  `PROPOSALS_LEDGER_PATH` names a ledger and lifts the guard; keep it for
  temporary test ledgers, since lines there never reach the canonical one.
  Check the root once per session: `grep '^autometta_root:'
  "${AUTOMETTA_HOME:-$HOME/.autometta}/config.yaml"`.
- **title**: the change in under about 80 characters ("Pause a limit refusal
  to the window reset, not a blind hour"), not the symptom ("worker paused
  for an hour"). The `yolo:` prefix is only for lessons about attending a run
  unattended.
- **kind**: `policy` for caps, gates, allowances and anything that widens
  what a chat may do alone; those need the operator's quoted yes at review.
- **target**: repo-relative paths in the Autometta checkout, never absolute
  and never the subscriber's files. If you do not know the fix, name the
  surface you would open first and say so in `--change`.
- **change**: lead with what happened and its cost (time lost, attempts
  used, tokens spent, a run stopped), then the change and why. A reviewer
  who never saw the run must be able to decide from this and the evidence.
  No secrets, tokens, customer figures or home paths.
- **evidence**: what a reviewer can open: a stage id, an escalation id, a
  yolo log id with its entry (`20261116T1955Z-contract-crawler#4`),
  `state/verifiers/<stage>.json#additional_findings`, an archived attempt
  under `state/uat/<stage>/attempt-<n>/`, a `memory/facts.jsonl` subject, a
  commit SHA, a path with an anchor. A requeue purges the live envelope and
  verifier artefact, so record after the attempt is archived and before the
  requeue, citing both the live artefact (which marks its `HARNESS:` lines as
  lifted) and the archive (which survives the purge).
- Use `--repo` whenever the observation came from a subscriber. Use the
  filename stem of its subscriber registry entry, usually the repo basename.
  Use `--stage` when one stage shows it and
  `--run run-YYYYMMDD-HHMMSS` when you know it. A yolo log id belongs in
  `--evidence`; it is not a run id.
- **advice** is a practical check supported by the evidence. Use one printable
  line of up to 240 UTF-8 bytes. Give it a subscriber-relative file or
  directory with `--applies-to`, an exact card tag with `--capability`, or both.
  Advice stays scoped to the source subscriber by default. Use `--share-advice`
  only for reusable wording that contains no private details. Sharing requires
  advice and at least one selector.

The command prints the new id. Quote it wherever the lesson is mentioned:
the yolo log entry, the ack note, the incident table, the hand-back.

When the next orchestration chat should do something differently straight
away, add `--advice "<one line>" --capability orchestration`. Put the action
in the advice and the incident in `--change`. Every live orchestration chat
for the repo picks up advice at its next prompt or eligible tool call, three
lessons at a time. Add `--share-advice` to reach every repo's chats. Advice
stops showing once the checkout contains the fix.

For example, a Codex chat recording a missed wake could run:

```sh
autometta proposals add --agent "$(agent-whoami)" --repo emergence-lab \
  --title "Report exhausted wake-up allowances" --kind script \
  --target scripts/lib/wakeups.py --evidence P-20261201-555f \
  --change "A run went over an hour without a progress wake. Show when the allowance resets." \
  --advice "Check the routine wake-up allowance when progress wakes stop." --capability orchestration
```

## Duplicates and recurrence

Look before adding: `autometta proposals list` prints every open item's
title, and `autometta proposals list --status all | grep -i '<word>'` finds
closed ones.

- **Same cause, still open:** record a recurrence on the proposed, approved
  or carded item. This adds evidence, is counted by `list` and never changes
  the status. Use `--note` to describe the new occurrence and its cost.

  ```sh
  autometta proposals recur <id> --agent "$(agent-whoami)" --evidence <ref>[,<ref>] \
    [--repo <subscriber registry key>] [--stage <stage-id>] [--run run-YYYYMMDD-HHMMSS] \
    [--note "<new occurrence and its cost>"]
  ```

  Evidence citing a verifier artefact lifts its `HARNESS:` lines only when
  `--repo` names the repo the artefact came from. Without `--repo`, the
  citation is filed under the Autometta root's own name.
- **Same cause, already landed or rejected:** record it again and say so. A
  fix that did not hold, or a rejection the new evidence overturns, is what
  the review most needs to see.
- **The same thing twice in one session:** one line, both pieces of
  evidence.

## Before the chat ends

At a yolo hand-back, when an escalation batch is done, when a design or card
session closes, or when the operator says they are leaving:

1. **Sweep.** What cost an attempt, a halt, a workaround, or a question no
   skill answered? Record whatever is not yet in the ledger.
2. **Lift.** `autometta proposals unlifted` lists uncited `HARNESS:` lines
   across the fleet. Lift those from stages you worked; leave the rest to
   the review.
3. **Lint.** `autometta proposals lint` must print PASS.
4. **Commit, path-limited, on `dev` only.** In the Autometta checkout, and
   only when `git -C <checkout> branch --show-current` prints `dev`:

   ```sh
   git -C <checkout> commit --author="$(agent-whoami --model '<model id>')" \
     -m "memory(proposals): <ids> <what they are about>" -- memory/proposals.jsonl
   ```

   Never `git add -A` or `git commit -a` there; the tick may be landing in
   the same checkout. Lines other chats left uncommitted go in the same
   commit, and each keeps its own `agent` field; say so in the message. On
   another branch, or if the commit is refused, leave the lines and say so
   in the hand-back: the weekly review commits what it finds.
5. **Report the ids** you recorded in the hand-back or your last message.

## Boundaries

- A proposal is a note to the weekly review, never authority. Recording one
  does not license a harness edit, except a repair the recovery policy
  already allows for this stage (`autometta-escalations`). When the operator
  asks for a change directly in the chat, record `approve` with their words,
  make it, then `land` it with the commit.
- Only `autometta proposals` writes the ledger. Never edit, reorder or
  delete a line; the next legal event corrects a wrong one.
- The tick, the workers and the verifiers never write it. A verifier writes
  `HARNESS:` lines; an orchestration chat lifts them.
