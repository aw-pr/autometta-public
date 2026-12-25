---
name: autometta-requeue
description: >-
  Safely re-queue an Autometta stage for a fresh worker dispatch after a
  verifier FAIL, a killed/dead agent, a card re-brief, or a stale run
  worktree/branch left standing by a prior attempt. Use whenever a stage
  must run again and the previous attempt left anything behind: a run
  worktree/branch, envelopes under state/envelopes/ (or the legacy
  state/handoffs/) or state/verifiers/, a live agent, or a sticky halt in
  state/budget.json.
  Symptoms this fixes: "worker envelope status=pass, proceeding to verifier
  dispatch" immediately after a re-queue (verifier sent at unfixed code),
  and `git worktree add` refusing because a run worktree/branch from a
  prior attempt is still standing.
---

# Autometta stage re-queue

A tick trusts per-stage state on disk. Re-queuing by hand goes wrong in two
specific ways:

1. **Stale worker envelope.** `state/envelopes/<stage>.json` (or, for a
   subscriber still vendoring a pre-card-104 worker prompt, the legacy
   `state/handoffs/<stage>.json`) from the previous round still says
   `status=pass`, so the next tick skips dispatching a worker and sends the
   verifier straight at the old code. The verifier fails again and the stage
   lands in `verifier_failed`, terminal until a human intervenes. The
   envelope must be purged along with the verifier artefact, both per-stage
   logs, and any `state/active-agents/` registration.
2. **A run worktree/branch left standing.** Under worktree-per-run dispatch
   (backported 2026-08-14; see `memory/adopters/emergence-viewer/
   feedback-worktree-dispatch-thinned-preflight.md`), a FAILed or stalled
   stage leaves its `../<repo>-run-<stage>` worktree and `autometta/<stage>`
   branch standing for inspection. `git worktree add` refuses to cut a fresh
   one over it, so it must be removed before re-dispatch, once its work is
   preserved or the operator explicitly authorises discarding it.
   (Before that backport, trap 2 was uncommitted worker WIP dirtying
   `repo_root` itself, which the tick's dirty-tree halt refused to dispatch
   over; that no longer applies since dispatch never touches `repo_root`.)

## Recovery allowance and evidence

The standard orchestration policy allows ten total implementation attempts per stage,
including the initial worker and any orchestrator repair; a recorded operator limit wins. Follow
`autometta-escalations` to diagnose and record the actual attempt number before
requeue. This script resets per-attempt counters, not the recovery allowance.
Archive the failed envelope, verifier artefact and logs under a numbered
`state/uat/<stage>/attempt-<n>/` directory first, and preserve useful work with
the existing preserve verb. Use `--keep-budget` for standing-policy retries,
so halt/failure/spend gates are not cleared. Never blindly retry worker FAIL.

A requeue is wrong while the tick's fix loop owns the next round: a stage whose
verifier FAIL is on implementation criteria is repaired by the fixer, up to
`Fix rounds`, inside the `Loop allowance`, and a chat requeue would race it
and spend an attempt the loop was about to use. A stage that has left the loop
(see `autometta-escalations`) is requeued as before, and the fixer rounds
already used count towards the ten attempts.

If the failure, death or halt behind this requeue was the harness's doing,
or the verifier artefact carries a `HARNESS:` line, record it with
`autometta-learning-log` after archiving and before running the script: the
purge removes the live artefact the proposal should cite.

## Procedure

Keep the subscriber ineligible for dispatch while preparing and checking the
requeue. Use an operator dispatch hold that survives the requeue's halt reset.

Before running `requeue-stage.sh`, commit the re-brief and any pairing edits
on the dispatch base branch if the card needs changes. Append the re-brief
below the existing card, preserve its canonical headings and cite the
preserved `wip_commit`.
`autometta phat-controller rebrief <repo> <stage-id> <file|->` appends and
commits the brief on the checked-out branch. Confirm it is the dispatch base
branch before using the command.

Confirm the base tip contains the intended re-brief and pairing by reading
the committed card with `git show "$base_tip:$card_path"`, where `card_path`
is relative to the repo root. If the card has uncommitted edits or a commit
was refused, resolve the issue and verify the base again before requeue.
Reassessment via `phat-controller reassess` compares the current card with
the card at `dispatch_base_tip`. A re-brief left uncommitted at dispatch is
absent from that base and can be refused as a change outside the allowed
appendix.

For a changed pairing, set the queued identities under the tick lock as
described in the repair steps below.

Run the mechanical script to reset the stage and retain the repo's halt and
consecutive failure state.

```sh
autometta/scripts/requeue-stage.sh --keep-budget <repo-root> <stage-id>
```

It removes any run worktree/branch left by a prior attempt at this stage,
kills any live agent registered against it, purges every per-stage
artefact the tick could misread as progress, resets the stage record to
`pending` (zero attempts, null pids/timestamps/token counters) and clears
`current_stage` if it pointed at the stage.

Without `--keep-budget`, the plain form clears the repo's halt and consecutive
failures when the spend caps permit it. While a spend cap (tokens or work ticks)
is exhausted, the plain form resets the stage, leaves the halt latched and exits
3, naming the caps.

```sh
autometta/scripts/requeue-stage.sh <repo-root> <stage-id>
```

Wait for the next UTC window when token spend still reaches the cap. For a
diagnosed tick or failure halt, see [the unhalt-only
procedure](#related-unhalt-only-case). Never clear the halt by hand.

**It refuses (exit 5, naming the files and full commit SHAs) when the
worktree or run branch holds unpinned work.** This includes uncommitted
changes (staged or unstaged) and untracked files outside `state`, even when
a `wip_commit` is recorded, and commits reachable from the worktree HEAD or
run branch which no surviving ref carries. The run branch, the stage's own
stacked snapshot and worktrees' HEADs do not pin commits. It also
refuses if Git cannot read status, list refs or walk history.

The existing ignored-file check also applies. If no `wip_commit` is recorded
for the attempt and the run worktree has an ignored file (a deliverable outside `.gitignore`'s reach,
per card 110) with an mtime after the stage's `started_at`, the script stops
before touching anything and lists the paths, because removing the worktree would
discard that attempt's work for good. Preserve it first (`tick.sh`'s
`preserve_failed_work`, or `phat-controller.sh preserve <repo> <stage-id>`)
and run the same command again. If the worktree is missing or its HEAD is
detached, pin the listed commits by hand on a surviving ref. To drop the
listed files and commits on purpose, pass `--discard`. Neither `--force`
nor `--keep-budget` lifts the refusal.

```sh
autometta/scripts/requeue-stage.sh --discard --keep-budget <repo-root> <stage-id>
```

The ignored-file check is skipped when `started_at` is missing or unparsable
(nothing to call "newer" than) and when a `wip_commit` is already recorded, because a preserved
attempt's ignored files are expected to still be sitting in the worktree and
are not a reason to refuse.

After requeue, compare the pending stage's `worker` and `verifier` identities
in `state/state.yaml` against the committed card before any start. Keep
dispatch held if either differs and resolve the mismatch under the tick
lock. Leave other state and budget edits to the scripts.

Once the queue check passes and dispatch is authorised, release the
temporary hold and wait for the next eligible scheduled tick. Use the fleet
LaunchAgent, whose `AbandonProcessGroup=true` setting lets the dispatched
worker or verifier survive the tick's exit. Avoid starting a manual tick
in the chat tool's process group. Use a manual tick only under a proven
detached lifecycle. Test process-group survival with a harmless child that
writes evidence after both the tick and the launching tool exit. Disown
alone is insufficient to prove survival, even with stdin redirected.

For any orchestration-owned rehearsal, require a completed worker handoff.
Wait until the worker has exited and the final envelope is present.
Use the current attempt's worker PID or recorded exit to confirm completion,
then read its final worker envelope. An interim passing test or an envelope
from a live worker is insufficient.

Capture the source revision and source hashes before measurement.
You can record the source bytes in place of hashes. Include uncommitted
deliverables and run the measurement against the captured source. Compare
source hashes after measurement and confirm the source revision still
matches. Discard stale evidence on any mismatch and repeat with a fresh
capture.

## Before re-queuing a verifier FAIL: repair, do not rerun

First consider the verifier-only routes in `autometta-escalations`.
`autometta phat-controller reassess <repo> <stage-id> <json>` preserves the
candidate, failed proof and budget and queues independent verification for
the next eligible tick. Use the requeue procedure when a fresh worker needs
to change the implementation. Triage from the verifier JSON.

1. **Count what passed.** If every criterion passed except a narrow defect
   (one behaviour, one surface), and the fix has a small blast radius (a
   handful of files, no layout, engine or schema change), the next attempt
   is a **repair**. Otherwise it is a normal re-brief.
2. **Repair re-brief.** Restore the preserved `wip_commit` deliverables,
   name the defect with the verifier's reproduction steps, and scope the
   fix to the files it needs. The worker reproduces the defect before and
   after the fix, runs the cheap criteria (types, lint, unit, build,
   contract) once, and runs only the regression specs near the changed
   path. Do not recapture visual evidence the previous verifier passed.
3. **Downgrade the pairing.** The repair worker is a mid tier at medium
   effort (Sonnet 5.6, or GPT-6.1 Sol), never the frontier tier the card
   needed for the build. The verifier is a mid tier at medium effort,
   scoped to the defect plus the cheap criteria: earlier PASS verdicts
   stand unless the diff against the `wip_commit` leaves the named files,
   in which case the full criterion runs. A same-family pairing is
   acceptable for a repair when the previous cross-family verifier already
   passed the judgement-heavy criteria; say so in the Pairing rationale.
4. **Apply the recorded recovery policy.** Shared-code repair within the agreed
   outcome is allowed while attempts and headroom remain, with verification
   widened to its blast radius. Ask for changed requirements, weaker acceptance,
   extra spend/attempts or provider changes. A previous cost overrun changes the
   estimate, never replenishes the allowance or lifts a gate.
5. **Update the pairing in the card and stage record.** The card's `Worker`
   and `Verifier` lines select the models the spawn scripts run. The tick
   uses the stage record's `worker` and `verifier` in `state/state.yaml` for
   quota and pace gating, commit attribution and the cost tier. Commit the
   re-brief and pairing edits on the dispatch base branch and confirm both
   are present in the committed card. Under `state/.tick.lock`, use `yq` to
   set both fields to the identities in that commit before running
   `requeue-stage.sh`. This is the one sanctioned hand edit of `state/state.yaml`.
   Follow the Procedure to requeue and check the queued identities against
   the committed card before releasing the dispatch hold.
6. **Bind rehearsal evidence to the completed repair.** Follow the Procedure
   for worker exit, the final envelope and the source hashes before and
   after any orchestration-owned measurement.

Card 28 (promo-flow, 2026-10-21) is the precedent: attempt 1 cost about 60M
(Fable 45M, Astra 15M) and failed only a same-route cmd-K navigation case;
the repair was Sonnet plus Opus at medium, about 10M.

## Related unhalt-only case

If nothing needs re-queuing and you have diagnosed a tick or failure halt
in one subscriber, use:

```sh
autometta tick --reset-halt <repo-path>
```

The path must resolve to exactly one enabled registration. A busy tick lock
causes the command to refuse the reset. It clears both tick counters and
consecutive failures, retains recorded spend and breach history, and keeps
the spend halt latched while the token cap is exhausted.

`autometta tick --reset-halt` resets all enabled subscribers. Only the fleet
form accepts the explicit `--reset-tokens` option to clear current window
token spend.

Before a scheduled window, `ai-schedules/bin/preflight_autometta.sh` (an
external scheduling repo, not shipped with Autometta) reports halted subscribers, stale run worktrees/branches, and
stale-envelope hazards so these are caught before the window opens rather
than 20 minutes into it.
