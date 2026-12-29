# Learning log: the harness proposals ledger

The fact ledger records what a run established. The escalations folder
records what went wrong this episode. Neither records what the harness
should become. Until now that lived in the run-lessons logs under
`docs/incidents/`, which are prose: nothing can list them, nothing can tell
which ones were acted on, and a lesson from August reaches a card in
November only if someone remembers it.

The proposals ledger closes that gap. It is one append-only JSONL file,
`memory/proposals.jsonl`, committed and shared across both agent families
like `memory/facts.jsonl`. Each line is an event against a proposal: a
suggested change to the harness itself, with the evidence that prompted it,
and then the decisions and the card and commit that followed. The schema is
`schemas/proposals-ledger.json`; the gate and the only writer is
`scripts/proposals.sh` (`autometta proposals`).

The ledger is private-tier: the file stays off the public mirror, and much
of its evidence points at runs in private repositories. The schema, the
script, the skills and every card and commit that results are published,
and each card carries the id of the proposal it answers.

## The weekly cycle

Orchestration chats record proposals as they work, the operator decides at
the review, and approved proposals run as cards.

1. **During runs, record.** Every orchestration chat records as it goes,
   following `skills/autometta-learning-log`: where each kind of
   observation belongs, what earns a line (halts, harness-caused failures,
   workarounds, late or missing signals, checks that lied, missing
   guidance), how to write and commit it, and how to record a recurrence.
   The other orchestration skills point there at the moment they meet a
   lesson; on acking an escalation whose diagnosis implicated the harness,
   for instance, the chat writes a `proposed` event
   (`skills/autometta-escalations`, step 7). A verifier that noticed a
   harness defect while verifying writes a `HARNESS:` line in its
   `additional_findings`, and the chat lifts it into the ledger citing the
   artefact. Recording costs one shell command and no model turn. Nothing
   acts on a proposal when it is written.
   A chat left to attend a run alone (`skills/yolo`) records a second sort
   of lesson before it hands back: what its own guidance lacked or got
   wrong, and what it parked for want of authority. Those take a `yolo:`
   title prefix, target `skills/yolo/SKILL.md`, and cite the run log entry
   that shows the decision. The operator's overrulings at the morning
   debrief are recorded the same way.
2. **Review when due or when the operator asks.** Use
   `skills/autometta-weekly-review` to lift any `HARNESS:` line the chat
   missed (`proposals.sh unlifted`; a stage that passed never escalates, so
   nothing else would surface its line), census the last seven days of processed
   escalations so a halt or failure no chat recorded is still raised, list
   open items, read the
   evidence, merge duplicates into one cause, check the fact ledger for
   recurrence, recommend one decision per cluster, record the operator's
   yes or no. Approved items go to `autometta-run-design`,
   `autometta-card-review` and `autometta-oracle` and become cards carrying
   a `- **Proposal:** <id>` metadata line. The chat records `carded` and
   acknowledges any pending `review-due` at the end of the review.
3. **In the quiet window, run.** The cards queue like any others and the
   tick dispatches them under the usual gates, worker in one family and
   verifier in the other. The overnight block in the controller mandate and
   the weekly pace gate are the only scheduling involved. When a card lands,
   the next review records `landed` with the commit.

The tick writes a `review-due` escalation if ten fresh undecided proposals
accumulate, a fresh undecided proposal has recurred, or an unlisted
undecided proposal reaches 72 hours. A proposal is fresh if the last
notice omitted it or it has recurred since that notice. The tick waits
for acknowledgement before sending another notice.

## Why this shape

The idea comes from Google's Harness² and from Retrospective Harness
Optimization: improve the harness around the model rather than the model,
and learn from the runs you already paid for. Harness² adds a probe step
that reruns the task under each candidate edit and keeps what helped. We
leave that out, deliberately:

- **A card with a frozen oracle is the probe.** Every harness change here
  is a stage card with a contract test proven red before and green after,
  verified by the other family. The smoke suite is the regression guard. A
  second rerun loop would pay again for a check the dispatch contract
  already makes.
- **The human is the composer.** Agents proposing edits to their own harness
  is exactly what the load-bearing beliefs fence off. A proposal is a note
  to the review, never authority. Only an `approved` event lets a change
  become a card. Record it with the operator's words, subject to the standing
  yes trial, which ends on 14 January 2027. Its limits are in the Standing
  yes section of `skills/autometta-weekly-review/SKILL.md`. A `policy` item
  (caps, gates, allowances, anything the recovery policy says needs an
  explicit yes) needs that yes quoted.
- **Did it help is a ledger question.** The fact ledger's `failed-criterion`
  and `caused-by` lines over the following weeks say whether the mechanism
  recurred. The review reads them before closing an item as `landed`, and a
  cause that stopped recurring on its own is a reason to `reject`, not to
  card.

## The first fortnight

> **Dated snapshot (2026-11-22).** This section is frozen as written at the
> end of the ledger's first fortnight. Its counts and its conclusions describe
> that date, including "the review has not yet said no", which stopped being
> true in the weeks after. The figures since are under
> [Counts since the first fortnight](#counts-since-the-first-fortnight).

The ledger opened on 2026-11-08. On 2026-11-22 it held 91 proposals: 13
landed, 11 merged into another proposal as the same cause, 67 still open and
none rejected. Two approval rounds had completed the cycle, nine proposals
through seven cards:

| Approved | Card | What changed | Proposals | Attempts |
| --- | --- | --- | --- | --- |
| 2026-11-18 | [175](../stage-cards/175-bounded-hook-history.md) | A finished run's notices are collapsed in an active chat instead of replayed | 1 | 1 |
| 2026-11-18 | [176](../stage-cards/176-interrupted-dispatch-spend.md) | Usage from a quota-refused worker or an aborted Codex verifier is counted, once | 2 | 1 |
| 2026-11-18 | [177](../stage-cards/177-named-verifier-contract.md) | The verifier checks the named frozen contract from the subscriber worktree, even when the test is unchanged | 2 | 2 |
| 2026-11-18 | [178](../stage-cards/178-readiness-headroom.md) | Card preparation compares the spend estimate with the remaining token budget | 1 | 1 |
| 2026-11-22 | [179](../stage-cards/179-serial-claims.md) | An explicit serial flag holds when the card also declares path claims | 1 | 1 |
| 2026-11-22 | [180](../stage-cards/180-verifier-clock.md) | A verdict is timed from the harness's own observation of the finished verifier | 1 | 3 |
| 2026-11-22 | [181](../stage-cards/181-scoped-headroom.md) | The headroom report resolves relative and equivalent repo paths | 1 | 1 |

The first round went from approval to the last landing in about ninety
minutes, the second in a little over an hour. Card 180 fixes a fault the
ledger's own tooling depended on: `unlifted` had been reading the completion
time a verifier wrote into its own report.

Four more proposals landed without a card, as direct fixes the operator
approved in chat, which the record allows (`landed` from `approved`). Those
had no frozen test and no cross-family verifier, so they say nothing about
the gate.

What the fortnight does and does not show:

- **Recording gets used.** Ninety-one lines in fourteen days, from several
  repositories, at one shell command each.
- **Review is the constraint.** Sixty-seven items are undecided. Recording
  is running well ahead of the weekly sitting.
- **The review has not yet said no.** Every decision so far is an approval
  or a merge. Until a `rejected` event exists, the claim that the review
  filters proposals rests on the 67 it has left alone.
- **The gate did its job on harness changes too.** The verifier rejected
  card 177 once and card 180 twice before either landed. A change to the
  harness got no easier a passage than a change to a subscriber.
- **Whether it helped is still open.** Two weeks is too short for the fact
  ledger to show a mechanism staying fixed. The recurrence check described
  under "Why this shape" is the test, and it has not yet been run against
  these seven.

### Counts since the first fortnight

Counted from `memory/proposals.jsonl` on 2026-12-11, with the last event
recorded on 2026-12-10. Recount with `autometta proposals list --status
<status>`; the figures below go stale as soon as the next line is written.

| Latest status | Proposals |
| --- | --- |
| `landed` | 146 |
| `proposed` (open, undecided) | 144 |
| `merged` into another proposal | 73 |
| `rejected` | 22 |
| `approved` or `carded`, not yet landed | 0 |
| Total proposals | 385 |

A further 23 records are `dismissed` lines, which open and close in one event
and are not proposals, so the ledger holds 408 ids in all. In all, 102
proposals have been carded, across 61 distinct cards.

Two of the fortnight's observations have moved. The review has now said no:
22 proposals carry a `rejected` event. Review is still the constraint, with
144 items undecided against 67 at the fortnight. The recurrence check has not
been rerun for this note, so "whether it helped" stays open here.

## The record

One proposal is a sequence of events sharing an `id`:

| Event | Written by | Carries | Legal from |
| --- | --- | --- | --- |
| `proposed` | orchestration chat | title, kind, target, change, evidence | nothing |
| `recurred` | orchestration chat, using `recur` | evidence; status unchanged | proposed, approved, carded |
| `approved` | weekly review, quoting the operator | note | proposed |
| `rejected` | weekly review | note | proposed, approved, carded |
| `merged` | weekly review | into (the surviving id) | proposed |
| `carded` | weekly review, after `add-stage.sh` | stage_id | approved |
| `landed` | weekly review, after the landing | commit | carded, or approved when the operator had the chat fix it directly |
| `dismissed` | weekly review, with the operator's agreement | repo, evidence, note | nothing |

`dismissed` opens and closes in one event. It records a verifier `HARNESS:`
line judged to be outside the harness (the subscriber's own fixture, say),
so `proposals.sh unlifted` stops listing it without a proposal that would
never be approved. `unlifted` treats a line as lifted once a `proposed`,
`dismissed` or `recurred` event under the same repo cites its artefact
(`state/verifiers/<file>.json`, optionally with an anchor) after the
artefact's completion time; a stage re-verified since then is listed again.
That time is the harness's own observation of the finished verifier
(`verifier_completed_at` in the stage record) when its
`verifier_completed_receipt` names the report on disk, and the report's
`ran_at` otherwise (a legacy report, or one rewritten after it was observed).

`kind` is one of `script`, `skill`, `template`, `schema`, `doc`, `policy`.
`target` is one or more repo-relative paths in the autometta checkout, never
absolute. `evidence` is one or more references a reviewer can open: stage
ids, escalation ids, unattended run log ids with an entry number
(`20261116T2200Z-promo-flow#4`, a file under `$AUTOMETTA_HOME/yolo/`), facts
subjects, paths with an anchor, commit SHAs. A
proposal with no evidence is refused at the gate; one whose evidence does
not say what it claims is held or rejected at the review.

Every write carries the recording agent's identity in git author form, from
`--agent` or `$AUTOMETTA_AGENT`, obtained through `agent-whoami`. There is
no default identity, for the same reason the commit author has none: a
plausible wrong name is worse than a refused write.

The ledger is never edited or reordered. A wrong decision is corrected by
the next legal event, so an `approved` item can still be `rejected`, and a
rejected one that turns out to matter is proposed again with the new
evidence. `scripts/proposals.sh lint` checks the schema, the per-event
fields and every transition, and `scripts/proposals-smoke.sh` is its
regression coverage.

**One ledger, written from the tree that owns it.** Every verb of
`scripts/proposals.sh` selects the same ledger: `memory/proposals.jsonl`
under the effective Autometta root. That root is a usable `AUTOMETTA_ROOT`
first, then a usable `autometta_root:` in the controller config, then the
tree the script lives in (`autometta --version` names the winner). Reads
(`list`, `show`, `match`, `unlifted`, `lint`) are never guarded, so a batch
clone sees the canonical lessons, history and decisions.

To record a proposal or a decision, run the canonical writer:
`autometta proposals ...`, which runs the effective root's script, or that
root's own `scripts/proposals.sh`. A write verb (`add`, `approve`, `reject`,
`merge`, `card`, `land`, `dismiss`, `recur`) run directly from any other copy exits 1
with one stderr line before it reads a status, takes the lock or appends:

- A packaged copy, such as the Homebrew build, is not a checkout. It refuses
  and names its own `memory/proposals.jsonl`, `autometta_root` and
  `PROPOSALS_LEDGER_PATH`, even when the config names a checkout.
- A checkout that is not physically the effective root refuses and names
  both roots. That covers a batch clone and a linked worktree while another
  checkout wins resolution, whether that win comes from the environment or
  the config. A symlinked alias of the effective root is the same tree and
  may write.

A refused write is never redirected to the canonical ledger; rerun it
through the canonical writer. The fallback has one limit: with no usable
override or controller root, a checkout, linked worktrees included, resolves
to itself and writes its own local ledger, as any single checkout always
has. On a host with `autometta_root:` set, that fallback never applies to
a second clone.

A non-empty `PROPOSALS_LEDGER_PATH` names the ledger for every verb and
exempts writes from the guard; smokes use it for a temporary ledger. Use it
for nothing else, because a line written there never reaches the canonical
ledger. An empty value is treated as unset and confers no exemption.
`proposals.sh lint FILE` checks the named file rather than the selected
ledger.

## Live lesson lookup

Record a short evidence-backed check with `autometta proposals add --advice`
and select a subscriber-relative file or directory with `--applies-to`, a
capability with `--capability`, or both. Advice takes one printable line of
up to 240 UTF-8 bytes and must fit when quoted in the advisory block. Use the
source subscriber's registry key for `--repo`. An omitted key means `autometta`.
`--share-advice` requires advice and a selector and is for reusable, non-sensitive
wording. Shared output contains the advice and its opaque id. Only a local
author lookup includes an evidence reference.

`autometta lessons match REPO CARD --role author|worker|verifier [--json]`
reads the current ledger. `REPO` is the subscriber checkout or its Git
worktree. The lookup uses the registered root to identify the source
subscriber. It compares path components in Inputs, Deliverables and Path
claims and matches exact tags declared with `- **Capabilities:** tag-one,
tag-two`. It ranks local advice first, then exact paths, capability tags and
overlapping directories. Deeper matching paths rank first within the same
class. Ties use the opening event's recorded time, newest first, then id
ascending.

`autometta lessons match REPO --role orchestrator [--json]` selects advice
tagged exactly `orchestration`, regardless of path. Same-repo lessons come
first, followed by lessons shared from other repos. Each group uses the
opening time, newest first, then id ascending. Text uses the usual bounded
block. JSON lists every distinct advice text in ranking order, with only
`id` and `advice` for each entry.

The hook shows the first three lessons at every session start. At each
subsequent prompt or eligible tool call it shows up to three more, skipping
each id and advice text pair already shown to that chat. An empty or failed
lookup preserves the delivery history.

Rejected, dismissed and merged-away proposals drop out of the lookup. Of
duplicate advice texts, the best-ranked eligible record wins. A landed fix
drops out when the checkout's HEAD contains the landing commit or the
subscriber's `.autometta-vendor` records the affected targets at an Autometta
revision containing that commit. With no known revision, matching landed
advice remains eligible.

The dispatch prompt block includes at most three unique ids and fits within
300 UTF-8 bytes, including the heading and quoted advice. The lookup skips
entries that do not fit the remaining budget. Empty matches return zero
text bytes or `[]` in JSON. The worker and each verifier transport take a
fresh snapshot from the live ledger at dispatch and add it to the variable
prompt. A panel shares one snapshot. Advice is prior evidence and has no
effect on acceptance, caps or permissions. Missing or unreadable advisory
data leaves the prompt usable.

## Lesson outcomes

Each dispatch that is shown a lesson leaves a receipt in
`state/lesson-receipts/events.jsonl` in the subscriber, written by
`scripts/lesson-receipts.sh`. Receipts hold lesson ids, never advice text,
prompts or notes. The hand-over runs after any `op-fetch` refusal point.
If the launcher has published the pid, the hand-over records the exposure
before starting the provider. If the hand-over arrives first, the launcher
records it when publishing the pid, after the stage record names the new
dispatch. Neither waits for the other. Each publishes its half before
checking for the other half in a private, temporary launch directory outside
the repository. This directory holds the repository path, stage, role, pid
and the exact advisory block received by the role. One side claims the
record and removes the directory after recording. A dry run, author preview
or refusal before hand-over records nothing. A provider that fails to exec
keeps its recorded exposure.

With the ledger lock free, the recorder appends the receipt to the ledger.
With the lock held, it sets aside the resolved dispatch and lesson ids
atomically in `state/lesson-receipts/pending/` without waiting. Both count
as recording the exposure. The next writer holding the lock, reconcile or
read merges set-aside receipts in recording order before adding its own
events. Every worker start takes its own attempt ordinal in this order.
A late pid therefore takes a later ordinal even if its hand-over came first.
A rewind or redispatch is a new dispatch.

A crash before both halves are published may lose the exposure. After both
are published but before the claim, the other side records it if it has yet
to check. Otherwise it is lost. A crash after the claim and before append or
set-aside may also lose the exposure. Once appended or set aside, the
exposure survives a crash. If a crash leaves a set-aside file after its
merge, the next merge deduplicates its events. Abandoned launch directories
are never revisited.

A verifier dispatch is
identified by `<verifier_attempts>:<verifier_started_at>`. A verifier panel
writes no receipts, whether launched by the tick, read-only or a dry run; on a
stage verified by a panel the worker's exposures keep a `null` verdict.

A worker dispatch is `worker:<started_at>:<pid>`. `spawn-worker.sh` records it
as `worker_dispatch_id` on the stage record, and a requeue clears it. While the
state still holds the worker's pid, the tick writes a `bound` event for it.
When a verifier is dispatched, the worker it verifies is fixed from
`worker_dispatch_id`, and only if a `bound` event exists for exactly that
identity; the verifier start, the worker's reported ids and the verdict join
through it. With no such binding no worker exposure gains a verdict and
existing verdicts are unchanged. Nothing matches by `started_at`, pid or
position.

A role that used a displayed lesson may put `USED-LESSON: P-YYYYMMDD-xxxx` on
a line of its own in its worker notes or verifier `additional_findings`. It
is optional. An omission reads as `unreported`, and an id the role was not
shown on that dispatch is dropped. A panel artefact is ignored.

When the tick consumes an independent verifier verdict it joins that PASS or
FAIL to the worker dispatch the verifier checked and to the verifying
dispatch. The first consumed verdict for an exposure stands. A worker PASS is
never an outcome, and an exposure with no consumed verdict reports `null`.
Each consumed verdict is first pinned in `state/lesson-receipts/consumed/`
(atomic, first write wins). Events a crash kept out of the ledger are
re-appended from those records by the next tick, `reconcile` or read.

`autometta lessons outcomes REPO [--id ID] [--json]` prints one row per
exposure (lesson, run, stage, attempt, role, dispatch, `applied` or
`unreported`, verdict) or a human summary with counts and references. It reads
the receipts alone and changes no proposal. A PASS after an applied lesson is
an observation, not evidence that the lesson caused it.

## What stays where

- `memory/proposals.jsonl`: suggested harness changes and their lifecycle.
- `memory/facts.jsonl`: typed assertions about landed work, written by the
  tick (`docs/fact-ledger.md`). The review reads it; the proposals script
  never writes it.
- `$AUTOMETTA_HOME/escalations/`: this episode's decision, worked and acked
  during the week (`docs/tick-loop.md`, Escalations). An escalation is often
  the evidence for a proposal; it is not the proposal.
- `$AUTOMETTA_HOME/yolo/`: one decision log per unattended run, written by
  the attending chat before each action (`skills/yolo`). It is the evidence
  for a `yolo:` proposal and the operator's morning reading; like an
  escalation, it is not the proposal.
- `docs/incidents/*-run-lessons-log.md`: the narrative. Keep writing it when
  a run deserves the paragraph; the ledger holds the actionable line.
- `memory/retro-grade-*.md`: rubric drift, a separate weekly advisory
  (`docs/retro-grade.md`). A drift the operator wants fixed becomes a
  proposal.

The tick never writes this ledger. A proposal is a judgement about the
harness, and the loop's own writes are limited to facts about work it has
already judged.
