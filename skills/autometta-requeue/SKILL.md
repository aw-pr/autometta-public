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
   one over it, so it must be removed (the WIP inside is discarded, it was
   already FAILed or stalled) before re-dispatch.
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

Run the mechanical script; it enforces both rules:

```sh
autometta/scripts/requeue-stage.sh <repo-root> <stage-id>
```

It removes any run worktree/branch left by a prior attempt at this stage,
kills any live agent registered against it, purges every per-stage
artefact the tick could misread as progress, resets the stage record to
`pending` (zero attempts, null pids/timestamps/token counters), clears
`current_stage` if it pointed at the stage, and clears the repo's halt and
consecutive failures. While a spend cap (tokens or work ticks) is still
exhausted it resets the stage, leaves the halt latched and exits 3, naming
the caps. Wait for the next UTC window when token spend still reaches the
cap. For a diagnosed tick or failure halt, see [the unhalt-only
procedure](#related-unhalt-only-case). Never clear the halt by hand.
`--keep-budget` leaves halt and failure state alone.
The next tick then cuts a fresh worktree and dispatches a fresh worker.

**It refuses (exit 5, naming the files) when the worktree holds unpreserved
ignored work.** If no `wip_commit` is recorded for the attempt and the run
worktree has an ignored file (a deliverable outside `.gitignore`'s reach,
per card 110) with an mtime after the stage's `started_at`, the script stops
before touching anything and lists the paths, because removing the worktree would
discard that attempt's work for good. Preserve it first (`tick.sh`'s
`preserve_failed_work`, or `phat-controller.sh preserve <repo> <stage-id>`)
and re-run the plain command, or pass `--discard` to proceed and drop the
files on purpose:

```sh
autometta/scripts/requeue-stage.sh --discard <repo-root> <stage-id>
```

The check is skipped when `started_at` is missing or unparsable (nothing to
call "newer" than) and when a `wip_commit` is already recorded, because a preserved
attempt's ignored files are expected to still be sitting in the worktree and
are not a reason to refuse.

After running it:

- If the card was re-briefed, append the re-brief **under the existing card**
  (keep the canonical template headings intact) and reference the committed
  WIP SHA.
- Do not hand-edit `state/state.yaml` or `state/budget.json` for this. The
  script is the sanctioned path and preserves fields it does not manage. The
  one exception is a repair's pairing, below.

## Before re-queuing a verifier FAIL: repair, do not rerun

First consider the verifier-only routes in `autometta-escalations`.
`phat-controller reassess` keeps the candidate, failed proof and budget;
`requeue-stage.sh` prepares a fresh worker. Use this section when a worker
needs to change the implementation. Triage first,
from the verifier JSON:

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
   effort (Sonnet 5.5, or GPT-6.1 Sol), never the frontier tier the card
   needed for the build. The verifier is a mid tier at medium effort,
   scoped to the defect plus the cheap criteria: earlier PASS verdicts
   stand unless the diff against the `wip_commit` leaves the named files,
   in which case the full criterion runs. A same-family pairing is
   acceptable for a repair when the previous cross-family verifier already
   passed the judgement-heavy criteria; say so in the Pairing rationale.
4. **Update the pairing in the card and stage record.** The card's `Worker`
   and `Verifier` lines select the models the spawn scripts run. The tick
   uses the stage record's `worker` and `verifier` in `state/state.yaml` for
   quota and pace gating, commit attribution and the cost tier. Under
   `state/.tick.lock`, edit the card lines and set both record fields to the
   matching identities with `yq` before running `requeue-stage.sh` (the one
   sanctioned hand edit of that file). Editing the record alone leaves the
   old models running. Editing the card alone runs the new models with the
   old identities still used for gating, attribution and cost.
5. **Apply the recorded recovery policy.** Shared-code repair within the agreed
   outcome is allowed while attempts and headroom remain, with verification
   widened to its blast radius. Ask for changed requirements, weaker acceptance,
   extra spend/attempts or provider changes. A previous cost overrun changes the
   estimate, never replenishes the allowance or lifts a gate.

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
