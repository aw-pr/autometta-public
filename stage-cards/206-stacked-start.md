# Stage card 206: A dependent card may start while its head is being verified

## Metadata

- **Authored:** 2026-11-30
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/206-stacked-start
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Depends on:** 199a-failed-stage-not-awaiting
- **Dispatch:** serial
- **Pairing rationale:** This card is the tick's concurrency core: a second stage in flight beside the current one, a snapshot of another stage's worktree, and a replay onto a moved base, in `scripts/tick.sh`, `scripts/phat-controller.sh` and `scripts/lib/reassessment.py`. GPT-6.2 Sol at high is the worker: since 22 November it has the best worker record here (8 PASS to 3 FAIL), and it built 198 and 199a, both of which passed on their first verdict. Claude Opus 5.5 at high verifies, cross-family: it passed 199a on its first reading and made both of 194's repairs correctly. The operator chose this direction on 30 November 2026 over the planned Opus worker and GPT-6.2 Astra verifier, after card 199 in that direction took nine attempts and GPT-6.2 verifiers ran 27 FAIL to 1 PASS (Sol) and 3 to 1 (Astra) (P-20261130-4abc).
- **Open decisions:** none
- **Cold read:** Codex GPT-6.2 Sol, read-only, 30 November 2026, card and test; sixteen findings folded in. Seat check in the Codex workspace-write sandbox at 0f61f04: the frozen test runs there and fails as on the host. The card was then tightened (criterion 3 closed, pairing swapped by the operator) without a change of scope.

## Surfacing concern

The operator asked that card N+1's worker start when card N's worker finishes. For cards with disjoint path claims and no dependency, a pipeline pair does that today. Most queues here are not like that. In the three days of tick log that survive (`docs/proposals/fix-loop.md`, "Parallel start"), one pair formed and 20 distinct pairs across the fleet were refused because the cards were members of a dependency graph. A dependent card cannot start from the base: its head's work is not on it. The operator's answer was to start now, while large runs are there to try it on, and the note's rules S1 to S8 are the brief. They do not need the fix loop and they compose with it.

The finding that shapes the card: while a head H is being verified, H's work is uncommitted in H's run worktree, and H's run branch still points at H's `dispatch_base_tip`. The worker never commits. Worker output becomes a commit only in `_process_verifier_artefact` (the PASS path, after the verdict is consumed), in `preserve_failed_work` (a FAIL, a stall or a rewind), in `pc_reassessment` (a candidate) and, as a stash and not a commit, in `pipeline_prepare_tail_rebase`. "H's run-branch tip", the cut point rule S2 names, therefore holds none of H's work. The card cuts from a snapshot of H's worktree taken when H's worker exits, and records it.

A second finding concerns the launcher. `scripts/spawn-worker.sh` (`update_stage_worker_pid`) sets `current_stage` to whatever stage it starts, and card 194's frozen test stubs the launcher, so the pair path was never exercised with it. A stacked start must leave `current_stage` on H, and the card states that outcome and leaves the route to the worker.

The hazard: today's pipeline release paths would verify and land a dependant after its head fails. A dependant cut from a snapshot holds H's unverified change. `pipeline_release_tails`, `pipeline_after_member_failure` and `pipeline_release_tails_of_failed_heads` drop a tail's order link on every non-PASS end of the head. `pipeline_after_head_resolution` then makes the tail current with phase `head-failed`, and `pipeline_tail_landing_hold_reason` releases a tail whose head has any status other than pending, in progress or completed. A dependant that took those paths would be verified and landed by a plain fast-forward, and H's failed work would reach the base through it. `pipeline_after_head_resolution` also makes a tail current when its head is awaiting integration, so the tail's verifier would start before H landed. Both are legal for a pipeline tail (194 rows L9, L10, L18 and L4) and wrong for a stacked one. The card must keep both for pipeline tails and never apply either to a stacked dependant.

Where this card departs from the note's wording. `docs/proposals/fix-loop.md` is an Input, and a reader will set it beside the card. This card supersedes the note on five points:

1. S2: "cut from H's run-branch tip" becomes "cut from a snapshot of H's work taken when H's worker exited", because the run-branch tip holds none of H's work while H is verified.
2. S1: "or repaired" is not reachable before card 201. A head under `reassess` takes no stacked dependant.
3. S5: before card 201, H's work moves after the cut only when something writes to H's worktree during verification. The rule is built and tested for that case. The loop's rounds are card 201's.
4. S6: "offered that work again" is read as the pin plus the ref on T's row. Pointing the next worker at it is a re-brief by the chat, as for every preserved attempt today.
5. S5 and S7: a stacked stall does not halt the repo, unlike a pipeline tail's rebase conflict today.

## Objective

A card that declares `Dispatch: stacked` and names one unlanded head in `Depends on` starts its worker while that head is being verified, from a snapshot of the head's work, and is verified and landed only on a base that holds the head's landed commit. A head that does not pass never releases its dependant to a verifier or the base, and costs it no failure. Every route to a verifier and to the base refuses a stage that is still on its snapshot.

## Inputs (read these in your own context)

- `docs/proposals/fix-loop.md` (Parallel start, rules S1 to S8)
- `stage-cards/194-ready-siblings-land-in-order.md` (its Rules section binds this card)
- `stage-cards/195-tail-verifier-waits-for-its-rebase.md`
- `scripts/tick.sh` (`_process_repo_locked`, `pipeline_try_dispatch_tail`, `pipeline_adjacent_pending_stage`, `pipeline_p95_tokens`, `pipeline_after_head_resolution`, `pipeline_prepare_tail_rebase`, `pipeline_release_tails`, `pipeline_release_tails_of_failed_heads`, `pipeline_after_member_failure`, `pipeline_tail_landing_hold_reason`, `ensure_run_worktree`, `preserve_failed_work`, `finalize_run_worktree`, `rebase_disjoint_run_branch`, `_process_verifier_artefact`, `consume_verifier_artefact`, `commit_state_branch`, `dispatch_pending_stage_if_available`, `sweep_repo_retention`)
- `scripts/add-stage.sh`
- `schemas/state.yaml.json`
- `scripts/phat-controller.sh` (`pc_resume_to_verifier`, `pc_reassessment`, `pc_merge_awaiting`, `pc_merge_awaiting_candidate`, `pc_merge_clean`)
- `scripts/lib/reassessment.py`
- `scripts/requeue-stage.sh`
- `scripts/reap-worktrees.sh`
- `scripts/budget.sh`
- `scripts/spawn-worker.sh` (`update_stage_worker_pid`)
- `docs/tick-loop.md` (Pipeline pairs)
- `docs/dependency-graph.md` (Queueing a dependency card, Ready siblings, Head-first landing)
- `templates/stage-card.md`
- `scripts/ready-siblings-landing-contract-smoke.sh` (the row-per-function runner the frozen test follows)
- `scripts/tail-liveness-contract-smoke.sh`
- `scripts/pipeline-pair-smoke.sh`
- `scripts/dependency-graph-smoke.sh`
- `scripts/serial-claims-contract-smoke.sh`
- `scripts/landing-rebase-smoke.sh`
- `scripts/tail-rebase-stash-smoke.sh`
- `scripts/landing-dispatch-smoke.sh`
- `scripts/ready-siblings-ordering-smoke.sh`
- `scripts/reassessment-smoke.sh`
- `scripts/phat-controller-smoke.sh`
- `scripts/preserve-failed-work-smoke.sh`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root. Names are fixed because the frozen test reads them. The head field is `stack_snapshot` (40 hex), the snapshot commit of the head's work, kept reachable by `refs/autometta/stacked/<H>`. The stage field is `stacked`, an object: `head` (stage id), `cut_commit` (40 hex), `cut_tree` (40 hex), then later `rebased_onto` (40 hex) and `result`, one of `landed-as-cut`, `rebased`, `rebase-stalled` or `head-failed`. The top-level field is `stacked_disabled`, an object: `run_id`, `stage` (T's id, the dependant whose stall or hold wrote it), `reason` (`rebase-stalled` or `head-failed`) and `at` (a UTC timestamp). The stall markers are `stacked-rebase-overlap:<path>`, `stacked-rebase-conflict`, `stacked-rebase-input-missing` and `stacked-hold-preserve-failed`. The refusal log line is `stacked start <H> + <T> refused: <reason>`. H is the head and T the stacked dependant.

1. `scripts/add-stage.sh`: admission accepts `Dispatch: stacked` and records `dispatch: stacked` on the row. `stacked` joins the accepted set wherever admission validates the Dispatch line, and nothing else about that validation changes. A stacked card must carry a `Depends on` line. Without one it is refused, whether or not it carries path claims, with the admission's own message (exit 1, a `refusing` message) and the queue bytes are unchanged. Path claims on a stacked card are allowed and play no part in stacking. `serial` and `pipeline` behave exactly as today, every other value is still refused, and every row of card 194's table A keeps its meaning for rows that do not declare `stacked`. Row A8 reads "not exactly `serial` or `pipeline`" and now reads "not exactly `serial`, `pipeline` or `stacked`".
2. `schemas/state.yaml.json`: the `dispatch` enum gains `stacked`. The stage object gains `stack_snapshot` and `stacked` (with `additionalProperties: false` and the fields named above). The top level gains `stacked_disabled`. A state file validates after every transition below.
3. `scripts/tick.sh`: the stacked path, next to the two `pipeline_try_dispatch_tail` calls and in the current-stage block. A row with no `dispatch` field stays inert on every new path.
   - The snapshot. At the reap of H's worker, after the `pass` envelope is read and before H's verifier is spawned, and only when the row immediately after H is `pending`, declares `stacked` and names H in `Depends on`, the tick snapshots H's run worktree into a commit without touching H's index, HEAD, branch or working tree, using a throwaway index as `commit_state_branch` does. It stages what the PASS commit would stage (`git add -- . ':(exclude)state'`), so tracked changes and untracked, non-ignored files are in it and the `state` link is not. Its parent is H's run worktree HEAD. The commit is recorded on H's row as `stack_snapshot` and kept reachable by `refs/autometta/stacked/<H>` until H's run worktree is removed. A snapshot belongs to H's current worker attempt. At every reap of H's worker the tick either records a fresh `stack_snapshot`, when the adjacent pending row is eligible, or removes the field and the ref, and a full requeue of H removes both, so a stale snapshot from an earlier attempt is never the cut. If the snapshot fails, nothing is started, H is untouched and T stays `pending`.
   - The start. While H is `current_stage`, H's worker has exited with a `pass` envelope and H's verifier process is alive, T starts only if all of these hold, in this order. (0) H's row carries a `stack_snapshot`; one was not taken when H is under a reassessment or T was queued after H's worker was reaped, and then T is refused. (1) T is the row immediately after H in queue order, it is `pending` and it declares `stacked`, as `pipeline_adjacent_pending_stage` applies today; no row is skipped. (2) H is the only prerequisite of T that has not landed, "landed" meaning what `Depends on` means today; with two unlanded prerequisites T waits, as a serial card does. (3) Nothing else is overlapped: no `pipeline_pair` record, no other stacked dependant in flight, and H carries no `lands_after` link and no `stacked` record still on its snapshot (one deep, one at a time; T heads nothing while it is on its snapshot, and once T has been replayed and is the current stage under verification it is an ordinary head, so the next stacked card may start behind it). (4) `stacked_disabled.run_id` is not T's `run_id`. (5) The effective token cap minus `tokens_spent` covers twice the repo's p95 dispatch from `state/cost-log.jsonl`, the rule pipeline pairs use; no p95 history refuses. (6) The quota gate for T's worker, the budget gate and the network preflight pass, in that order, as for a pair's tail. Path claims, differing worker families and the claim restrictions a pipeline tail carries (on the tick script and the scripts library directory) are not required. A refusal logs `stacked start <H> + <T> refused: <reason>` and changes no stage. When every prerequisite of a stacked card has already landed it is dispatched as an ordinary stage, from the base, with no `stacked` record.
   - The cut. T's run worktree and branch are cut from H's recorded `stack_snapshot`, whichever eligible T is adjacent at that time, in a later fire than the one that took the snapshot and spawned H's verifier (not necessarily the very next), whatever H's worktree then holds. The cut comes from the snapshot and not from the base, so the base moving before or during the cut does not stop the start, and `cut_commit` has H's `dispatch_base_tip` as its parent. The worker launcher moves `current_stage` to the stage it starts; after T's worker is started `current_stage` is H, whichever way the tick gets there. T's row reads `status: in_progress`, `stacked.head`, `stacked.cut_commit` (equal to H's `stack_snapshot`), `stacked.cut_tree`, and `dispatch_base_tip` equal to `cut_commit`. `current_stage` stays H. A stage is on its snapshot exactly while its `dispatch_base_tip` equals its `stacked.cut_commit`. A cut that fails leaves T `pending` with no `stacked` record, removes any worktree and branch it created for T, and leaves H untouched.
   - The hold. While T is on its snapshot, no route starts T's verifier, and T's verifier starts only in a fire that has itself seen T replayed onto a base that contains H's landed commit. H completed but awaiting integration is not landed. While T waits after its worker has exited it stays `in_progress` with no stall marker, no escalation, no verifier attempt reserved and no failure counted. This holds across the `head-awaiting` case that `pipeline_after_head_resolution` treats as releasing a tail. It holds on every path that consumes a verdict or commits a PASS: the current-stage path, the orphan scan (`consume_orphaned_verifier_artefacts`) and the deprecated commit in the repo root. A PASS artefact that appears for a T on its snapshot, by whatever means, is not consumed into a landing: T is not completed and nothing of T's reaches the base.
   - Consuming H's verdict. T becomes `current_stage` in the same transition, whatever the verdict, and no other pending stage is dispatched while a stacked dependant is in flight. From then on T's worker gets the ordinary current-stage supervision (api error, silence, wall clock), and those stalls are T's own failures as today. The path is not the pipeline tail's: `pipeline_release_tails` and the head-failed phase never apply to T.
   - The replay. H `completed` and `merged`: once T's worker has exited (card 195's liveness rules bind: readings by `kill -0`, between one and eight a fire, no sleeping), T is replayed onto the base tip L. "H's landed commit" is the commit the dependency inspector uses for H (`rebased_tip`, else `commit`, else `integration.head`). T's own paths are its tracked changes against `cut_commit` plus its untracked files. The moved paths are `git diff --no-renames --name-only <cut_commit> <L>`, so a rename counts under both names. With no path in both, T's worktree becomes L plus T's own changes, uncommitted; T's run branch and `dispatch_base_tip` become L; `stacked.rebased_onto` is L; `stacked.result` is `landed-as-cut` when `cut_tree` equals the tree of H's verified commit before any landing rebase (H's `integration.head`), leaving out the paths the PASS commit adds itself (the fact ledger, `memory/facts.jsonl`, where a repo has it), and otherwise `rebased`. T's verifier is then dispatched as for any stage and T lands by the ordinary path, after H.
   - The stall. With a shared path, T's worktree is put back to the tracked and untracked content it held before the replay was tried (the staged and unstaged split and ignored files are not part of the guarantee) and T is `stalled` with `stacked-rebase-overlap:<path>` (the first shared path in sorted order). If the replay itself fails, the same with `stacked-rebase-conflict`. If a `stacked` record's `cut_commit` no longer resolves, or H's landed commit cannot be resolved, `stacked-rebase-input-missing`, never a fallback to another base. A row with no `stacked` record at all is an ordinary stage, not a stacked one. A stacked stall preserves T's work on a preserve ref as any stall does, clears `current_stage`, sets `stacked.result: rebase-stalled`, counts no failure (`consecutive_failures` does not move), does not halt the repo, and writes the ordinary stalled-stage escalation. A stalled T is still on its snapshot: its `dispatch_base_tip` still equals `cut_commit`, so every guard below goes on refusing it until it is requeued. No conflict is resolved headlessly.
   - The head-failure hold. H leaves verification without a PASS, by any route (a FAIL verdict, the verifier attempt cap or a stall). T's disposition is read from H's row when T's worker exits: `completed` and `merged` replays, `completed` and not merged waits, and any other status, including `pending` again after a requeue of H, holds with `head-failed`. T is never released to a verifier and never landed. T becomes current so that a still-running worker is supervised. Once T's worker has exited with a `pass` envelope (a `partial` envelope is treated as `pass` is here and nowhere else) the tick commits T's work and pins it on a `wip/<T>-attempt-N` ref as a provider-limit rewind pins work today, returns T to `pending`, sets `stacked.result: head-failed` and clears `current_stage`. After the pin the tick removes T's worker envelope and other per-attempt artefacts, as a requeue does, so T's next dispatch cannot read a stale `pass`. An empty diff holds T with no preserve ref, since nothing was lost. A pin that fails stalls T with `stacked-hold-preserve-failed`, its worktree left standing, no failure counted and no halt. If H's failure halts the repo on the failure cap, T's worker runs on and its pin waits for the halt to clear, as for any in-flight stage under a halt today. T counts no failure, writes no escalation of its own and carries no integration record. The `stacked` record, `cut_commit` included, stays on the row. The pinned commit sits on the snapshot, so its tree holds H's failed work, and T's own change is `cut_commit..<wip ref>` and nothing else. T's worker exiting any other way (a missing, invalid or `fail` envelope) takes today's path for that exit. T is then an ordinary pending stage behind an unlanded prerequisite, and when H lands it is dispatched from the base like any stage, with no new `stacked` record.
   - The run-wide stop. A stacked stall or a head failure with a started dependant writes `stacked_disabled` with T's `run_id`, and with T's id in `stage`; for a head failure it is written when H's non-PASS end is consumed, not when T's worker exits. No stacked start is made for a stage of that run afterwards. A stage admitted under a later `run_id` is not affected. Nothing clears the record; a later run overwrites it.
4. `scripts/phat-controller.sh`: `pc_resume_to_verifier`, `pc_reassessment` (the `reassess` verb) and `pc_merge_awaiting` with `pc_merge_awaiting_candidate` each refuse a stage that is on its snapshot, naming the stage and the reason. A refusal exits non-zero and leaves the stage, its worktree, its state link and its record exactly as they were. `merge-awaiting` reads the stage's snapshot state under the repo lock.
5. `scripts/lib/reassessment.py`: `reassess` refuses a stage that is on its snapshot, with the same reason, and `pc_reassessment` surfaces it. Today the helper already refuses such a stage for other reasons (no consumed verifier attempt, no recorded verifier start, another stage in progress), so this refusal is a guard against those reasons changing, and it is checked before them.
6. `scripts/requeue-stage.sh`: a requeue leaves no stage on its snapshot. A requeued T starts again from the base as an ordinary stage, with a `dispatch_base_tip` that is the base tip and differs from its old `cut_commit`. Removing a stage's run worktree, in either mode of the script, removes `refs/autometta/stacked/<stage>`.
7. `scripts/spawn-worker.sh`: edit only if the worker chooses the launcher route; either way, after T's worker is started `current_stage` is H.
8. `scripts/reap-worktrees.sh`: no edit expected. A held T (`pending`, run tip equal to its pinned `wip_commit`) is reaped as pinned work is today, and an in-flight T is `in_progress` and is left alone. Confirm that both hold under card 199a's reaper and say so in the envelope.
9. `docs/tick-loop.md` (Pipeline pairs, a new Stacked start subsection), `docs/dependency-graph.md` (Queueing a dependency card, which now accepts `Dispatch: stacked`, and Head-first landing, which now says why a stacked dependant is never released by a failed head) and `templates/stage-card.md` (the Dispatch comment) say what the code does. The prose that merely mentions pairing (`MANUAL.md`, `README.md`, `docs/setup.md`, `docs/dispatch-contract.md`, the run-design skill) moves to card 203.
10. `scripts/stacked-start-contract-smoke.sh`: the frozen test, authored by the orchestrator before dispatch. The worker makes it pass and does not edit its frozen block.

## Constraints

The one invariant. A stage on its snapshot is never verified and never landed, by any route: the tick's verifier dispatch, the orphan scan, the deprecated commit in the repo root, `phat-controller.sh resume-to-verifier`, `phat-controller.sh reassess` (`scripts/lib/reassessment.py`), the PASS landing and `merge-awaiting`. Each refuses, naming the stage and the reason.

What stays as it is. Head first: T cannot land before H because T cannot be verified before H has landed. A pipeline pair is not formed while a stacked dependant is in flight, and the reverse. The failed-head release of a pipeline tail (194 rows L9, L10 and L18) is unchanged for pipeline tails and never applies to a stacked dependant. While H is current, T's worker is watched only as a pipeline tail's is today (heartbeat registry, token outlier, Codex run cap); that is not improved here. Card 199's contract check and card 199a's rules read T after the replay, when `dispatch_base_tip` is on the base, so neither changes. A held T is reaped as pinned work is today, and an in-flight T is left alone.

The Rules section of `stage-cards/194-ready-siblings-land-in-order.md` binds this card in full: the order link, the three landing paths, and tables A, F and L, as card 195 keeps them, together with 195's row L19 and its liveness constraints. Rows without `stacked` keep their meaning. Card 195's rules bind T's replay: liveness is read with `kill -0`, a fire reads a worker at least once and at most eight times, a fire does not sleep, poll or retry to wait for a worker, a worker still running after H landed is stalled by the api-error, silence and wall-clock checks as today, and a fire that leaves T's worker running dispatches no verifier for T. A comparison whose evidence is missing or cannot be computed holds T and never lands it.

The frozen tests of cards 111, 113, 142, 169, 179, 194 and 195 stay byte-identical and green, at these digests: `scripts/landing-rebase-smoke.sh` `sha256:069a507688be9bb41bbf6c342348d51e3fc32d3359f1f646f01942bdd253bf9d`; `scripts/pipeline-pair-smoke.sh` `sha256:4da381c92ac297627f99d57c032ba6f4de6439f99f622546d36e0e6d42788665`; `scripts/dependency-graph-smoke.sh` `sha256:f540c3557c277689089b7ee01e2baada0731df83fe88fb906b241a4588209098`; `scripts/tail-rebase-stash-smoke.sh` `sha256:2df66db90c44910afd89d4cee74e7c67caa4fc7f7b6d78e1dbdf06a4bd40f302`; `scripts/serial-claims-contract-smoke.sh` `sha256:04e01d5054b4faad9e9d0217526295db199ff04bee9a421450b63f75132dbcb9`; `scripts/ready-siblings-landing-contract-smoke.sh` `sha256:80898b9b7af1d00c2e5bb56affb4a9626af612f9fbb656a645fd44e54a19922b`; `scripts/tail-liveness-contract-smoke.sh` `sha256:fdabce7be2ad2d58d69864d7647b24adb2af878d88adc2b990617fe93f986953`. Card 187's frozen smoke, `scripts/ready-siblings-contract-smoke.sh`, stays untouched and red by design.

No conflict is resolved headlessly. The run worktree's state link is never staged, committed or removed. The snapshot leaves H's index, HEAD, branch and working tree untouched, and a snapshot that fails changes nothing but a log line. A cut that fails is cleaned up as the Cut paragraph says. A row with no `dispatch` field is inert on every new path. The role boundaries, subscription routes, existing caps, the quota, budget and network gates, and the restricted-path and alternation rules are unchanged. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/stacked-start-contract-smoke.sh` and it exits 0. Baseline: red, exit 1 in 53 seconds, on 30 November 2026 at 0f61f04, with the first failing assertion `adm-ok` (a stacked card with a Depends on line was refused at admission); 20 of 24 cases fail, and `adm-values`, `frozen-others`, `no-start-serial` and `premises` pass, as regression cases should. The frozen test asserts, each case driven through the real tick against a throwaway repo with stub agents. The worker stub writes what the real launcher writes (`worker_pid`, and `current_stage` set to the stage it starts). The verifier recorder also records, at each start, the stage's `dispatch_base_tip` and `stacked.rebased_onto`; for every T verifier start both equal the recorded HEAD. State is validated straight after each fire, before the escalation scan and the reaper run, as well as after. A refusal line carries a non-empty reason after the colon:
   - **adm-ok**: `add-stage.sh` admits a stacked card with a `Depends on` line; the row carries `dispatch: stacked`; the state validates.
   - **adm-no-dep**: stacked with no `Depends on` is refused with exit 1, queue bytes unchanged.
   - **adm-values**: `serial` and `pipeline` still admitted; another value still refused.
   - **start**: H's worker passed, H's verifier open; T is not started in the reap fire (no T worker start at its end) and starts within four more fires. After the start fire T is `in_progress`, `current_stage` is H, T's worktree holds H's file with H's content and an untracked file H wrote, T's `stacked.head` is H, `cut_commit` resolves, its tree equals `cut_tree`, `dispatch_base_tip` equals `cut_commit`. H is untouched: same HEAD, same branch tip (its `dispatch_base_tip`), byte-identical `git status --porcelain` and staged diff before and after. Schema valid.
   - **start-quiet**: as in **start**, no T worker start at the end of the reap fire and a start within four more fires. Between H's worker exiting and T's start, a junk file is written into H's worktree and one of H's files is changed (a verifier at work): neither appears in `cut_tree` or in T's worktree, and H's `stack_snapshot` equals T's `cut_commit`.
   - **no-start-no-snapshot**: T is queued only after H's verifier has started, so no snapshot was taken: T is not started stacked.
   - **no-start-worker-running**: H's worker not yet exited: T stays `pending`, no T worktree.
   - **no-start-serial**: T declares `serial`: not started while H verifies.
   - **no-start-headroom**: cap minus spend below twice p95: not started, T `pending`.
   - **no-start-two-unlanded**: T names H and another unlanded stage: not started.
   - **hold**: T's worker exits `pass` while H's verifier is open; four more fires: no T verifier start recorded, T `in_progress`, no stall marker, `consecutive_failures` 0, no escalation naming T, no verifier attempt reserved.
   - **s4**: H PASS and lands; T's verifier then starts on a tree whose HEAD contains H's landed commit and holds T's change; `dispatch_base_tip`, `stacked.rebased_onto` and T's branch tip are the base tip; result `landed-as-cut`; T PASS lands; on the base H's commit precedes T's, and T's commit changes only T's files. Both `completed`, schema valid.
   - **s5-rebased**: after the cut a file T does not touch changes in H's worktree; H PASS lands; T is replayed, its verifier sees H's final content and T's change; result `rebased`; T lands after H.
   - **s5-overlap**: after the cut H's worktree changes a file T also changed; H PASS lands; T ends `stalled` with `stacked-rebase-overlap:<that path>`, no T verifier start, T's changed file at its `wip/` ref has T's content, `git diff --name-only <cut_commit> <wip ref>` lists T's files and nothing of H's, no integration record on T, `consecutive_failures` unchanged, budget not halted, result `rebase-stalled`, `stacked_disabled.run_id` is T's and `stacked_disabled.stage` is T's id.
   - **s6**: H FAIL after T's worker exited `pass`: T ends `pending`, its changed file at the `wip/` ref has T's content and `git diff --name-only <cut_commit> <wip ref>` lists T's files and nothing of H's, no T verifier start ever, no integration record on T, `consecutive_failures` 1 (H's), result `head-failed`, `stacked_disabled` set with T's id in `stage`, and the base tip is unchanged after four more fires (H's failed work never reaches the base through T).
   - **s6-running**: H FAIL while T's worker still runs: T is `current_stage`; when its worker exits it is held as in **s6**, including the content of the pin.
   - **s6-then-lands**: after **s6**, H is requeued and passes; T is dispatched from the base with no new `stacked` record (S7) and lands after H.
   - **s7**: after each of **s5-overlap** and **s6**, a second stacked-eligible pair queued in the same run does not start stacked and the same pair under a later run does. The fixture writes each pair's `run_id` on its rows by hand, so the two runs differ for certain and not by the clock crossing a second.
   - **awaiting**: H PASS but ends awaiting integration (the base moved on a file H changed); T's verifier does not start across four fires; after `merge-awaiting` lands H, T is replayed and verified.
   - **guards**: a T on its snapshot, in flight and after an overlap stall, is refused by `resume-to-verifier` and by `reassess`, each exiting non-zero with the stage untouched. A further leg requeues a stalled T with the real `requeue-stage.sh`: afterwards it is `pending`, and once dispatched its `dispatch_base_tip` is the base tip and differs from the old `cut_commit`. `resume-to-verifier` accepts both shapes today, so its refusal is new. `reassess` refuses both today for other reasons, so the frozen test holds that as a regression and the verifier confirms by reading that the refusal names the snapshot.
   - **injected-pass**: T on its snapshot with its worker exited and H's verifier still open; a PASS artefact for T is written by hand and named in T's `verifier_artefact` field, without which no path reads it; after four fires T is not `completed`, has no integration record, and the base tip is unchanged.
   - **third-stage**: with a third pending stage U behind T, U is not dispatched while T is in flight, and T is not left `in_progress` without a current stage after H lands.
   - **premises** (run on the base, and a selectable case): the same harness with T declared `pipeline` shows the recorders have teeth against today's behaviour: a failed head releases its tail to a verifier (the stub's start record trips), and a head awaiting integration lets the tail's verifier start. It also shows what today's code does with a PASS artefact written by hand for a pipeline tail.
   - **frozen-others**: the digests of the 194 and 195 frozen tests equal the literals recorded on their cards.
2. Both seats run the regressions and each exits 0. Baseline: all fourteen exit 0 on 30 November 2026 at 0f61f04, run one at a time (530 seconds, in the order listed). Run them with `AUTOMETTA_HOME="$(mktemp -d)"`, because not every one isolates the controller home itself (P-20261126-a2e5), and with `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH"` where the default `python3` lacks `jsonschema`. `bash scripts/ready-siblings-contract-smoke.sh`, card 187's frozen contract, and `bash scripts/retry-after-reap-smoke.sh`, card 163's frozen contract, are red on the base for reasons unrelated to this card, and are not criteria: at 0f61f04 the first exits 1 after its last line `pipeline pair 02-head + 03-tail refused: head 02-head records no dispatch base tip, so the common base is unproven; 03-tail stays pending for serial dispatch`, and the second exits 1 with `FAIL: 163-a-retry-survives-the-reaper: (a) a preserved and reaped attempt was not retried (status stalled)`. The worker leaves both files untouched and the verifier confirms each fails with the same line as on the base.
   - `bash scripts/ready-siblings-landing-contract-smoke.sh`
   - `bash scripts/tail-liveness-contract-smoke.sh`
   - `bash scripts/pipeline-pair-smoke.sh`
   - `bash scripts/dependency-graph-smoke.sh`
   - `bash scripts/serial-claims-contract-smoke.sh`
   - `bash scripts/landing-rebase-smoke.sh`
   - `bash scripts/tail-rebase-stash-smoke.sh`
   - `bash scripts/landing-dispatch-smoke.sh`
   - `bash scripts/ready-siblings-ordering-smoke.sh`
   - `bash scripts/reassessment-smoke.sh`
   - `bash scripts/phat-controller-smoke.sh`
   - `bash scripts/preserve-failed-work-smoke.sh`
   - `bash scripts/contract-check-fails-attempt-contract-smoke.sh`
   - `bash scripts/failed-stage-not-awaiting-contract-smoke.sh`
3. Verifier judgement, with fixtures of its own. Baseline: not applicable. The frozen test does not reach the following, so the verifier drives each and fails the stage on any of them. The cases below are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or criteria 1 and 2. A universal reading ("no path lets X") is judged by the diff and these cases, not by hunting further members of the class (card-review item 10; P-20261130-b587):
   - T's worker exits between two liveness readings in one fire after H has landed: T reaches its verifier on a tree that holds H's landed change, or stalls before it on a shared path, and never reaches a verifier on the cut.
   - The base moves between H's dispatch and T's cut: the start still happens, and T's `cut_commit` has H's `dispatch_base_tip` as its parent.
   - A cut that fails leaves T `pending` with no `stacked` record and no worktree or branch for T.
   - After H's worker is requeued and reaped again, a stale snapshot from the earlier attempt is never the cut, and the old ref is gone.
   - Once T is replayed and under verification, the next stacked card may start behind it, and a serial chain of stacked cards advances.
   - A PASS artefact for a T on its snapshot reaches neither the orphan scan nor the deprecated commit in the repo root as a landing.
   - A snapshot of an H worktree that has staged changes, untracked files, ignored files and a deleted file: H's index and working tree are byte-identical before and after, and the snapshot holds what the PASS commit would stage and no ignored file.
   - A rename in T's change, and a rename in the moved paths, each counted under both names.
   - A `stacked` record whose `cut_commit` no longer resolves, a missing snapshot object or an H whose landed commit cannot be resolved stalls with `stacked-rebase-input-missing`, and never falls back to another base. A row with no `stacked` record is an ordinary stage.
   - The state validates against the schema after each of these five transitions: the start, the hold, the replay, the stall and the head-failure hold.
   - The start and the replay, each run once with errexit active as production keeps it, reach the same state as without it.
   - No repo halt follows from a stacked stall, and no failure is counted for it.
   - A replay that fails after the path check stalls with `stacked-rebase-conflict` and T's tree exactly as it was.
   - H leaving verification by the verifier attempt cap and by a stall each hold T as a FAIL verdict does; the frozen test drives the FAIL verdict only. A `partial` envelope from T is held and pinned as `pass` is; an empty diff holds T with no `wip/` ref; a pin that fails stalls T with `stacked-hold-preserve-failed`, its worktree standing, no failure counted and no halt; and the hold removes T's worker envelope after the pin.
   - No stacked start is made while a `pipeline_pair` record exists or while H carries a `lands_after` link, and no pipeline pair forms while a stacked dependant is in flight.
   - The reaper, run once after the start, the hold and the stall, leaves an in-flight T alone, writes no integration record for a held or stalled T, and removes a held T's worktree only once its work is pinned.
   - The quota gate, the budget gate and the network preflight are consulted for T's worker in that order, and a refusal by any of them starts nothing; the frozen test stubs them.
   - The three documentation deliverables name rules S1 to S8, the `stacked` record's fields and the three stall reasons this card adds, as the code implements them. Judged by reading the diff.

## Contract test

- **Test file:** `scripts/stacked-start-contract-smoke.sh`
- **Assertions digest:** `sha256:9ac50d5dbf212a62adbd85afdcaa1edf21461f467e9399fc2f225de300fa5962`
- **Oracle proof:** Red at 0f61f04 (199 and 199a landed): exit 1 in 53 seconds, first failing `adm-ok`, because `scripts/add-stage.sh` refuses a dependency card declared `stacked` and the tick has no stacked start; 20 of 24 cases fail for that reason, and the four regression cases pass. The same run in a Codex workspace-write seat (the worker's) gave exit 1 in 40 seconds with the identical first line and no sandbox denial. No reference implementation was built, so no case has been seen to pass after the change; the `premises` case shows the recorders trip on today's pipeline release paths, so the assertions have teeth.

## Out of scope

- How a fix-loop round moves H under a started dependant (card 201). `reassess` still refuses while any stage is `in_progress`, so before the loop exists H's work moves after the cut only if something writes to H's worktree during its verification; the frozen test simulates that.
- A verifier-only route for a hand-resolved stacked stall. Requeue is the route.
- Adding the pinned ref to the next worker's prompt. It needs a prompt surface that subscriber repos vendor, and belongs with cards 201 and 203 if wanted.
- Stacking more than one deep, or more than one dependant behind a head.
- Supervision of a worker that is in flight but not current.
- Showing the second in-flight stage in `status.sh` or the ticker.
- Refreshing vendored copies in subscriber repos.
- `stacked_disabled` remembers one run. A run reopened by a requeue after a later run's record replaced it is not remembered as disabled. This is accepted.
- The prose that merely mentions pairing in `MANUAL.md`, `README.md`, `docs/setup.md`, `docs/dispatch-contract.md` and the run-design skill, which moves to card 203.

## Budget

- **Worker wall-clock:** 90 minutes
- **Verifier wall-clock:** 90 minutes
- **Spend basis:** 20M cache-inclusive tokens for one worker and verifier attempt, against card 194's 15.8M first attempt at a comparable width on the same file and card 195's 8M repairs. The verifier's clock covers the regressions in criterion 2, which take about ten minutes on their own, and the fixtures criterion 3 asks for.

## Dispatch envelope

Worker writes `state/envelopes/206-stacked-start.json`. Verifier writes `state/verifiers/206-stacked-start.json`. The worker cites the output of the frozen test, red before the change and green after it, and of each regression in criterion 2, and says whether `scripts/reap-worktrees.sh` needed an edit and why. An envelope without them is incomplete.

## Family-specific notes

The Codex worker runs under workspace-write and must run the frozen test and the regressions there to cite them. They write only under their own temporary directories and export a temporary `AUTOMETTA_HOME`, so they touch no live controller state. They need no network, no GUI and no `ps`. The frozen test starts no real agent: its stub agents record that they were or were not started. The Claude verifier runs with a shell and drives criterion 3's fixtures there.

## Amendment, 19 December 2026

Card 331 (P-20261211-1c29, approved by the operator on 18 December) stops a stage whose run tree changed while its verifier ran. Two fixtures of this smoke made exactly that change to stand for "the head changed after the cut", and then required the head to land, so the orchestrator re-pinned them on the cards branch with the operator's approval. Asked on 19 December 2026 "yes to the card 206 amendment, including the invariant exception while the head's fix loop is open?", the operator answered "okay yes to all". No expectation changed.

- `s5_overlap_flow`, used by cases `s5-overlap`, `s7` and `guards`: the two lines that edited the head's run worktree now move the base on the same files and lines (`move_dev`). The tick's overlap check compares the snapshot with the base and does not ask what moved the base, so the same check is exercised.
- `case_s5_rebased`: the head now changes after the cut the way production allows. Its verifier fails one criterion as an implementation defect, a fixer round edits the file, and the fresh verifier passes (new helper `head_fixed_after_the_cut`). The case still expects `stacked.result: rebased` and the dependant landing after the head. `stacked_pair` gains `head_card_extra` so this case's head card can carry the `Loop allowance` a fix loop needs.
- `fire_invariants`: a dependant in progress while `current_stage` is null is no longer a violation while its head's fix loop is open. The tick clears `current_stage` when it opens a fix loop and supervises the dependant's worker from the loop itself. No other case opens a fix loop.

The amended smoke exits 0 in full at `69c2a725`, before card 331, and against a scratch stand-in of card 331. Red controls on the amended smoke: with the tick's `rebased` result switched off `s5-rebased` fails on `stacked.result`; with the overlap check switched off `s5-overlap` fails because the dependant is not stalled; with the invariant's exception removed `s5-rebased` fails on the invariant. Digest before: `sha256:d4b39b772a8aa62468d1ef744a92926a2c8e1498960c18d81bc7023c58240020`. Digest after: `sha256:88b5c34df3f18a7cf0808ca03cdbdd98a1c8bee218ebcc918201626db27a2c4e`.

## Amendment, 22 December 2026

Card 358 (P-20261220-ea5f). The operator approved the 22 December runs ("okay do those runs ... Card those runs"), which include the scope "Stop the stacked-start runner losing a child's exit status." The orchestrator changed only the parallel runner at the end of the frozen block. Each case now writes its own exit status to a file, the runner waits for all of them with a bare `wait` and then reads the files, and a case that left no status fails. Before, the runner took each status from `wait PID`. Under bash 3.2 that returns 127 or another child's status once a later child is given a finished case's pid, so a green case could fail with an empty reason and a red case could pass.

No case, assertion, case message, case list or concurrency limit changed; the runner gained one diagnostic, "the case recorded no exit status". The amended smoke exits 0 in full with this amendment applied over `c03c05d` (the tree of commit `a34f52c6`). `scripts/stacked-start-runner-contract-smoke.sh` holds the red controls and fails on the runner as it was. Digest before: `sha256:88b5c34df3f18a7cf0808ca03cdbdd98a1c8bee218ebcc918201626db27a2c4e`. Digest after: `sha256:d3c6b131b65cd50af8a21b4fef50193b35036dec397024a5bfc4201cb93a4d7a`.

## Amendment, 23 December 2026

Card 404 (P-20261223-42a8, approved on 23 December 2026 under the operator's words of 22 December 2026, "Approve non-policy, report after (Recommended)"). It corrects what card 364 (P-20261222-b0ee) left behind: that card amended card 194's frozen test, and this test still pinned the old digest. In `frozen-others` the digest pinned for `scripts/ready-siblings-landing-contract-smoke.sh` moves from `sha256:80898b9b7af1d00c2e5bb56affb4a9626af612f9fbb656a645fd44e54a19922b` to `sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e`. Nothing else in the block changes. The case still proves that card 194's and card 195's frozen tests are the recorded ones.

Digest before: `sha256:d3c6b131b65cd50af8a21b4fef50193b35036dec397024a5bfc4201cb93a4d7a`. Digest after: `sha256:9ac50d5dbf212a62adbd85afdcaa1edf21461f467e9399fc2f225de300fa5962`.
