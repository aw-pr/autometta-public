# Stage card 264: Catch-up collapses replaced attempts and parked stages

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/264-catch-up-collapses-replaced-attempts
- **Proposal:** P-20261127-15bd, P-20261128-750e
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. The change is one classification function and its caller, with exact frozen cases, so medium worker effort and no frontier tier. The card touches `scripts/lib/`, so it runs serially.
- **Open decisions:** none
- **Cold read:** GPT-6.2 Sol (Codex, read-only) on 11 December 2026, pooled with cards 262 to 265; three material findings and one minor, all folded in: the precedence of replacement over the parked exception is rule 4 of Deliverable 1 with a new frozen case; the missing-state criterion now says unreplaced notices; the summary's attempts, verdict and evidence come from every retained notice of the stage (Deliverable 2 and the signal table agree) with the upgrade case tightened to prove it; the presence helper now requires a full JSON record.

## Surfacing concern

A chat opened in this repo on 27 November 2026 was fed 106 lifecycle notices, and one opened at about 21:05Z the same evening 110, about 75 KB, ten per hook across eleven hooks. Every one was a worker or verifier start or finish of the parked or superseded stages 183, 185, 187, 189, 191, 193 and 194, reaching back to 22 November. None needed action: the live state was four parked stages and no agent. The cost is paid again after every compaction, because compaction re-runs catch-up.

Stage 175 (P-20261116-86fa) taught catch-up to condense a notice only when its stage landed or its run finished. `completed_history` in `scripts/lib/lifecycle_events.py` is unchanged since then. A failed attempt that a later attempt replaced, and every notice of a stage left parked or superseded, therefore stays outstanding for the whole seven-day retention.

## Objective

At catch-up, a role notice counts as history once a later dispatch of the same stage has replaced its attempt, and a parked or superseded stage's history collapses to one summary line. Everything that still needs action is delivered in full: pending escalations, the running attempt of a live stage, an awaiting integration, a stage with an agent still running or its fix loop open, and the newest actionable notice of a parked stage. Nothing is deleted from the event store.

## Inputs (read these in your own context)

- `scripts/lib/lifecycle_events.py`: `completed_history`, `history_summary`, `actionable`, `read_wake_state`, `BLOCKED_STATUSES`, `CATCHUP_SECONDS`
- `scripts/hooks/escalation-context.py`: `deliver`, the catch-up branch and `history_version`
- `docs/tick-loop.md`: the paragraph that starts "On first delivery, startup, compaction or clear"
- `schemas/state.yaml.json`: the stage `status` enum and `fix_loop`
- `scripts/lib/wakeups.py` lines 19 to 20 (what the wake-up path imports from `lifecycle_events`; read only)
- `stage-cards/175-bounded-hook-history.md` and `scripts/bounded-hook-history-smoke.sh` (the closure rules this card extends, and the frozen fixture it must keep green)
- `scripts/catch-up-collapse-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/lib/lifecycle_events.py`, `completed_history`: keep every closure rule it has today, and add three. All of them apply only to lifecycle notices older than `CATCHUP_SECONDS`, never to a fleet quota broadcast, and key a stage by its project (the notice's `repo`) and stage id.
   1. **Replaced.** A notice is history when a `worker_started` notice for the same project and stage was created after it. Only a new worker dispatch replaces an attempt; a fixer, referee or verifier re-dispatch inside one attempt does not. The rule reads the event store alone, so it holds when the project's state cannot be read.
   2. **Live.** A stage is live when its row in the project's `state/state.yaml` has `fix_loop.state` of `open`, or when the store holds a `<role>_started` notice for it with an `agent_id` that no `<role>_finished` notice of the same role and `agent_id` matches. During a fix-loop round the stage's status is `verifier_failed` with `fix_loop.state` `open` (`scripts/tick.sh`, the fix-loop functions), which is why status alone cannot say a stage is parked. The only path found that drops a registration without a finish notice is `scripts/requeue-stage.sh` (the loop over `state/active-agents/`); the requeued stage is pending, so it is never parked, and its next dispatch replaces the orphaned start under rule 1. On 11 December the live event store (786 notices) held no unmatched start for any stage of a subscribed repo.
   3. **Parked or superseded.** A stage whose row in the project's `state/state.yaml` has status `superseded` is superseded: all its notices are history. A stage whose status is `failed`, `stalled` or `verifier_failed` and that is not live is parked: all its notices are history except its newest notice for which `actionable` is true, which is delivered in full. A stage with no readable row, or any other status, is neither.
   4. **Precedence.** Every rule that closes a notice wins over the parked exception. If a parked stage's newest actionable notice was replaced under rule 1 (a `worker_started` for the stage came after it), it is history like the rest, and the stage's only trace in catch-up is its summary line.
2. `scripts/lib/lifecycle_events.py`, `history_summary`: keep its first line. Add one line for each parked or superseded stage with notices condensed in this catch-up, in the form `Stage <stage-id> in <project>: <status>; <N> attempt(s) on record; last verdict <verdict>; evidence <path>`. `N`, `<verdict>` and `<path>` are all taken from every notice of that stage in the retained store (all records the hook read, seen or unseen), not only from those condensed in this delivery: `N` counts the stage's `worker_started` notices, `<verdict>` is the `result` of its newest `verifier_finished` notice, else of its newest `worker_finished` notice, else `none`, and `<path>` is that notice's `evidence`, else the project's `state/state.yaml`.
3. `scripts/hooks/escalation-context.py`: during catch-up only, read each project's stage rows once (`read_wake_state(repo, "stage_blocked")` already does this through `yq`) and pass them to `completed_history`. A missing, unreadable or malformed state file means no stage of that project is parked or superseded; the hook still exits 0 with nothing on stderr. Raise `history_version` from 1 to 2, so an already-open chat runs catch-up once under the new rules at its next hook.
4. `docs/tick-loop.md`: in the catch-up paragraph named in Inputs, say that a notice closes once a later dispatch of the same stage replaced its attempt, and that a superseded or parked stage folds to one line (say which status counts as parked, what live means, and that a parked stage keeps its newest actionable notice). The paragraph must contain the words `later dispatch`, `superseded` and `one line`.

### What the code can read at delivery time

| Signal | Source | Used for |
| --- | --- | --- |
| Notice order within a stage | `created_at` of each notice in the event store | Replaced (rule 1) |
| Unfinished agent | `<role>_started` and `<role>_finished` notices with `agent_id` | Live (rule 2) |
| Stage status, fix loop | `state/state.yaml`, read once per project at catch-up | Parked, superseded, live (rules 2 and 3) |
| Attempt numbers | Not on any notice; the recovery cap is on the card, not in state | Not used. `N` in the summary counts every `worker_started` notice of the stage still in the seven-day store, whether or not this chat has seen it (Deliverable 2) |

### Wake-ups

The wake-up path (`scripts/lib/wakeups.py`) does not call `completed_history` or `history_summary`; it imports `records`, `read_wake_state`, `live_wake_episode`, `fleet_broadcast`, `home` and constants, and has its own eligibility rules. This card does not change wake-ups.

## Constraints

Path claims: `scripts/lib/lifecycle_events.py`, `scripts/hooks/escalation-context.py`, `docs/tick-loop.md`.

- Classification only. Nothing under `$AUTOMETTA_HOME/lifecycle-events/` is deleted, rewritten or renamed by delivery; the seven-day retention in `emit` is unchanged. Condensed notices are marked seen in the delivery cache, as today.
- Do not change the behaviour of `emit`, `records`, `read_wake_state`, `live_wake_episode`, `fleet_broadcast`, `home`, `stage_changes`, `agent_event` or any constant. The wake-up path and the tick depend on them. Do not edit `scripts/lib/wakeups.py`, `scripts/lib/test-escalation-context.py` or `scripts/hooks/session-start-escalations.sh`.
- Every closure stage 175 made still holds: a landing closes earlier evidence for the same project, stage and run; a finished run folds its routine notices; a notice younger than 15 minutes is never condensed; fleet quota broadcasts are never condensed; ordering (escalations, then actionable, then routine) and the ten-item page are unchanged.
- The state read happens at catch-up only, at most once per project per hook, never per notice. An ordinary prompt or tool hook reads no state file.
- Frozen contracts that feed `completed_history` or count delivered notices must stay green with digests unchanged: `scripts/bounded-hook-history-smoke.sh` (card 175: day-old `stage_blocked` of a `verifier_failed` stage delivered in full; output under 4,500 characters; quiet after catch-up), `scripts/orchestration-lessons-contract-smoke.sh` (card 209, `hook-escalations-kept`: a fresh notice at startup), `scripts/prep-meter-passive-contract-smoke.sh` (card 255), `scripts/fleet-slot-explicit-contract-smoke.sh` (card 253), `scripts/session-ancestry-contract-smoke.sh` (card 240b) and `scripts/hermetic-smokes-contract-smoke.sh` (card 211, which runs `scripts/lib/test-escalation-context.py`). The unfrozen suite `scripts/lib/test-escalation-context.py` must also stay green; its most exposed cases are `test_notices_do_not_displace_escalations_and_overflow_is_delivered` (twelve fresh `worker_finished` for one stage, `+3 more` then three), `test_lifecycle_scopes_deduplicates_and_survives_without_escalations` (compaction re-delivers a fresh notice) and the quota-broadcast count of two. The 15-minute guard is what keeps those fresh notices detailed.
- Wake-up contracts read the same store and must stay green: `scripts/wakeups-smoke.sh`, `scripts/action-wake-policy-contract-smoke.sh` (card 190), `scripts/per-chat-wake-share-contract-smoke.sh` (card 230), `scripts/repair-role-exit-wake-contract-smoke.sh`, `scripts/verifier-tick-wake-smoke.sh`, `scripts/wake-lease-48-hours-contract-smoke.sh`, `scripts/wake-lease-until-contract-smoke.sh`.
- `scripts/session-start-escalations-smoke.sh` (card 160) times the snapshot hook against a one-second limit. Snapshot mode does not run `escalation-context.py`, so this card cannot move it, but it goes red on a loaded host (1.26 s and 1.40 s observed on 11 December with other lanes running; it passed alone on the base). It is not a Check; the verifier runs it alone if it wants the evidence. If any Check fails on timing alone, a serial rerun on an idle host decides; no seat is asked to reproduce a timing failure.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). None reads the claimed files directly. The tick-driven ones among them (`landing-dispatch-smoke.sh`, `commit-run-summary-contract-smoke.sh`, `budget-fail-closed-smoke.sh`, `retry-after-reap-smoke.sh`, `ready-siblings-contract-smoke.sh`) emit notices through `stage_changes`, which this card must not change.
- The docs smokes in Checks read `docs/tick-loop.md` elsewhere; Deliverable 4 touches only the catch-up paragraph. The last three Checks scan every smoke, this card's oracle included, for home isolation and offline discovery.
- Decided by the operator on 11 December 2026: a parked stage folds its routine notices to one summary line and still delivers its newest unreplaced actionable notice in full beside it (Deliverable 1, rules 3 and 4). This keeps card 175's frozen contract (`scripts/bounded-hook-history-smoke.sh`, `test_fleet_catchup` and `test_preexisting_cache`) green. Folding a parked stage to the line alone would first need card 175 re-frozen; that is not this card.
- British English, no em dashes, none of the repo's banned words.

## Checks

- red: bash scripts/catch-up-collapse-contract-smoke.sh
- green: bash scripts/bounded-hook-history-smoke.sh
- green: bash scripts/escalation-context-smoke.sh
- green: bash scripts/orchestration-lessons-contract-smoke.sh
- green: bash scripts/prep-meter-passive-contract-smoke.sh
- green: bash scripts/fleet-slot-explicit-contract-smoke.sh
- green: bash scripts/session-ancestry-contract-smoke.sh
- green: bash scripts/hermetic-smokes-contract-smoke.sh
- green: bash scripts/wakeups-smoke.sh
- green: bash scripts/action-wake-policy-contract-smoke.sh
- green: bash scripts/per-chat-wake-share-contract-smoke.sh
- green: bash scripts/repair-role-exit-wake-contract-smoke.sh
- green: bash scripts/verifier-tick-wake-smoke.sh
- green: bash scripts/wake-lease-48-hours-contract-smoke.sh
- green: bash scripts/wake-lease-until-contract-smoke.sh
- green: bash scripts/card-digest-at-queue-contract-smoke.sh
- green: bash scripts/fixer-role-contract-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh
- green: bash scripts/quota-follow-ups-contract-smoke.sh
- green: bash scripts/spend-authority-dropped-smoke.sh
- green: bash scripts/claude-usage-read-contract-smoke.sh
- green: bash scripts/cost-tolerance-resolver-contract-smoke.sh
- green: bash scripts/smokes-isolate-controller-home-contract-smoke.sh
- green: bash scripts/offline-smoke-discovery-contract-smoke.sh
- green: bash scripts/offline-smoke-homes-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's ten cases are the whole of its coverage. Its fixture is one project with a pending escalation and 37 notices, all a day old except one: a live stage with two replaced attempts and a running third, a parked stage with three failed attempts and a fresh referee notice, a superseded stage, an awaiting integration, a requeued stage not yet dispatched again, and a later dispatch of the same stage id in a second project.
   - `replaced_attempts`: for both hook families and at startup, compaction and clear, no notice of the two replaced attempts is delivered in full and the running attempt's `worker_started` is.
   - `parked_collapses`: none of the parked stage's routine notices is delivered in full; exactly one plain-text line names the stage, carrying `verifier_failed`, `3 attempt` and `last verdict FAIL`; its newest actionable notice is delivered in full.
   - `superseded_collapses`: no notice of the superseded stage is delivered in full, and exactly one plain-text line names it with `superseded`.
   - `live_kept`: the first catch-up delivery holds the pending escalation, the running attempt, the parked stage's newest actionable notice and its fresh notice, the awaiting integration, all three notices of the requeued stage and the second project's notice, with no `+N more` line.
   - `live_agent_not_collapsed`: a `verifier_failed` stage with its fix loop open, and a `stalled` stage with a `verifier_started` that has no matching finish, are delivered in full and get no summary line.
   - `store_untouched_and_quiet`: the event store's file names and bytes are identical after catch-up; a second chat's catch-up fits one delivery and the next prompt is quiet.
   - `open_chat_upgrade`: a chat whose delivery cache was written at `history_version` 1, with two of the parked stage's `worker_started` notices already seen, gets catch-up under the new rules at its next plain prompt, and the parked stage's line still says `3 attempt`.
   - `replacement_beats_parked_exception`: a `stalled` stage whose newest actionable notice came before its last `worker_started` delivers none of its notices in full and has one line carrying `stalled`, `2 attempt` and `last verdict FAIL`.
   - `state_unreadable`: with the state file missing, and again malformed, replaced attempts are still history, the parked and superseded stages' unreplaced notices are delivered in full with no summary line, and the hook exits 0 with nothing on stderr.
   - `docs`: the catch-up paragraph of `docs/tick-loop.md` contains `later dispatch`, `superseded` and `one line`.
2. The independent verifier confirms from the diff against the recorded dispatch base that only the three claimed files changed, that `scripts/lib/wakeups.py` still imports neither `completed_history` nor `history_summary`, that the functions named in the second Constraint behave as before, and that the state read happens only in the catch-up branch. It reads Deliverable 4 against the code and fails the stage on a statement the code contradicts. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/catch-up-collapse-contract-smoke.sh`
- **Assertions digest:** `sha256:8bf5deade6988acf1984cfe0e7458984a9c54aa9a5f4639125abf10cdb340524`
- **Oracle proof:** On dev `08131bb` with `AUTOMETTA_HOME` exported to a temporary directory, each case run alone fails for the card's reason: `replacement_beats_parked_exception` at "a parked stage whose newest actionable notice a later dispatch replaced: delivered in full"; `open_chat_upgrade` at "an already-open chat at its first prompt after the upgrade: delivered in full"; `replaced_attempts` at "attempts a later dispatch replaced: delivered in full" (R1 and R2 notices); `parked_collapses` at "a parked stage's routine notices: delivered in full"; `superseded_collapses` at "a superseded stage's notices: delivered in full"; `live_kept` at "first catch-up delivery: missing" the running attempt, the parked stage's newest actionable and fresh notices and the requeued stage's notices, crowded out by history on a ten-item page; `live_agent_not_collapsed` at its closing check that replaced, parked and superseded history is not delivered (its delivery checks pass on the base, as guards should); `store_untouched_and_quiet` at "a second chat was paged" (4 pages, want 1); `state_unreadable` at "replaced attempts with no readable state: delivered in full"; `docs` at "tick-loop catch-up text lacks [later dispatch]". Positive control: a stand-in of about seventy lines in a scratch copy outside the repo (`completed_history` and `history_summary` extended as Deliverables 1 and 2, the hook passing stage rows read through `read_wake_state` and `history_version` 2, one docs sentence) passes all ten cases, and every Check except the oracle's red stays green with it. Mutants of the stand-in: keeping no actionable notice for a parked stage fails `parked_collapses` and `live_kept`, and also fails card 175's `test_fleet_catchup` and `test_preexisting_cache` (why the operator's decision under Constraints keeps that notice); dropping the 15-minute guard fails `live_kept` on the fresh notice; ignoring liveness fails `live_agent_not_collapsed`; letting a dispatch in another project replace an attempt fails `live_kept` on the requeued stage; leaving `history_version` at 1 fails `open_chat_upgrade`; counting attempts only among the notices condensed in this delivery fails `open_chat_upgrade` ("1 attempt"); letting the parked exception keep a replaced notice fails `replacement_beats_parked_exception` on `T1-BL`. Every presence check requires the marker as a full JSON record (`"summary": "<marker>"`), not a mention.

## Out of scope

Wake-up eligibility and leases (`scripts/lib/wakeups.py`). Deleting or shortening the retention of lifecycle events. Pending escalation delivery. Changing what `emit`, `stage_changes` or `agent_event` record, including adding attempt numbers to notices. Re-freezing card 175's contract. The ten-item page size and the 15-second tool throttle.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and use temporary homes. The oracle drives the real hook (`scripts/hooks/escalation-context.py`) in a subprocess with a `ps` stub so the reader counts as interactive, writes its notices straight into a temporary event store with fixed ages, and points `PROPOSALS_LEDGER_PATH` at an empty file so ledger lessons never share the hook's output; its whole fixture and harness sit inside the frozen block. It needs `yq` on `PATH`, as `read_wake_state` does. One case runs alone with `bash scripts/catch-up-collapse-contract-smoke.sh Collapse.test_<case>`. The full file takes about 15 seconds on an idle host. `hermetic-smokes-contract-smoke.sh` and the wake-up smokes take several minutes each on a loaded host.

## Referee ruling

Round 1 (amend).
Criteria: 1
Reason: Criterion 1 fails on one Check only, `bash scripts/offline-smoke-homes-contract-smoke.sh`, and that failure does not depend on the candidate. The referee reproduced it: the Check's `tickers` case exits 1 with `FAIL: 240a-offline-smoke-homes: ticker-fit: FAIL: matching builds raised a drift warning` on the candidate and on the dispatch base alike. The cause sits in files the candidate does not touch and this card does not claim. `scripts/agent-ticker.sh` cuts the installed build id to seven characters and compares it with the output of `git rev-parse --short HEAD`, which Git now prints at eight characters in this repository (`core.abbrev` unset, 22,995 packed objects), so `scripts/ticker-fit-smoke.sh` sees drift between matching builds at every commit. With Git's abbreviation pinned to seven characters the whole Check exits 0 on the candidate, every case run. No fixer can repair this inside the three path claims, a second verification of the same card would meet the same exit 1, and the red file is card 240a's frozen test, which a correction under this card cannot replace. The verifier's class, environment, is right. The amended reading keeps the Check and all of its coverage: it must exit 0 as written or, where its only failure is that one line, exit 0 whole under the stated pin. Any other failure still fails the criterion. Nothing lands newly red, because the Check is already red on the base and stays so until the ticker comparison is repaired. That repair is owed outside this stage, and card 266 lists the same Check. The other 27 Checks, the ten oracle cases and criterion 2 are unchanged, and no test file is changed.
Previous digest: sha256:8bf5deade6988acf1984cfe0e7458984a9c54aa9a5f4639125abf10cdb340524
Current digest: sha256:8bf5deade6988acf1984cfe0e7458984a9c54aa9a5f4639125abf10cdb340524
Ruling: state/uat/264-catch-up-collapses-replaced-attempts/referee/1/ruling.json
Criterion: 1, opening sentence. The rest of criterion 1, from `The frozen oracle's ten cases are the whole of its coverage` to the `docs` case, is not amended.
Reads now: Both seats run every Check and require exit 0.
Reads after: Both seats run every Check and require exit 0, with one exception for the green Check `bash scripts/offline-smoke-homes-contract-smoke.sh`. That Check must exit 0 as written, or meet both of these conditions. First, its only failure as written is the line `FAIL: 240a-offline-smoke-homes: ticker-fit: FAIL: matching builds raised a drift warning`. Second, the same file run whole with Git's abbreviation pinned to seven characters, `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.abbrev GIT_CONFIG_VALUE_0=7 bash scripts/offline-smoke-homes-contract-smoke.sh`, exits 0 and prints `PASS: 240a-offline-smoke-homes`. Any other failing line, or a pinned run that does not exit 0, fails this criterion. The pin sets only the length at which Git abbreviates object ids. Every case of the file still runs under it: the six home-isolation cases, both ticker smokes, the mismatched-build and matching-build assertions of `scripts/ticker-fit-smoke.sh` among them, and the closing check that nothing was written into the caller's controller home. The exception exists because `scripts/agent-ticker.sh` compares a seven-character installed build id with a checkout id that Git prints at eight characters in this repository, on the dispatch base as on the candidate, and those files are outside this card's path claims. The line for this Check under Checks is read with the same exception. The other 27 Checks still require exit 0 as written.
The referee decided this reading and flagged it for the operator.
