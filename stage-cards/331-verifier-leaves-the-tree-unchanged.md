# Stage card 331: Refuse to land when the verifier changed the run tree

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/331-verifier-leaves-the-tree-unchanged
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261211-1c29
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements a bounded change to the tick's verifier dispatch and landing path. Opus 5.5, in the other family, judges the frozen smoke, the rehearsal set and the diff against the stated rules. Both use subscription routes.
- **Open decisions:** 1. How should card 206's frozen `scripts/stacked-start-contract-smoke.sh` change? Two of its fixture edits change the head's run worktree after the stacked cut, while the head's verifier runs, and then require the head to land. The first is in `s5_overlap_flow` (lines 611 to 612), used by cases `s5-overlap`, `s7` and `guards`. The second is in `case_s5_rebased` (line 886). Under this card those four cases go red at `setup: the head verdict was not consumed`. A proved partial fix: replace each `edit_line "$(work_of 02-head)/FILE" N 'TEXT'` with `move_dev FILE N 'TEXT'`, so the base moves on the same files and lines. That changes three lines and no expectation, and moves the digest from `sha256:d4b39b772a8aa62468d1ef744a92926a2c8e1498960c18d81bc7023c58240020` to `sha256:ea3969accbdcb111e1f4d45edb2d70f1c50ff6e630d0f6d849223cc941d58fe0`. With that change `s5-overlap`, `s7` and `guards` pass on the base and on the stand-in. `s5-rebased` cannot pass by this route. It fails at `stacked.result is 'landed-as-cut', want rebased` on both, because `stacked_replay` sets `rebased` only when the head's verified commit differs from the cut tree, and moving the base does not change that commit. Under this card an ordinary head's verified tree always equals its cut, so `rebased` is reachable only for a head verified without a record. The operator decides how `s5-rebased` is kept: an expectation change, a fixture that reaches `rebased` some other way, or dropping the case.
- **Cold read:** GPT-6.1 Sol, 19 December 2026, pool-e.review, read-only without execution. Resolved the HEAD-only detail, the unavailable-comparison rule, the failure-count integration with card 329, the index fingerprint and the rows left to the verifier; the card 206 amendment stays open.
- **Path claims:** scripts/tick.sh, docs/tick-loop.md, docs/dispatch-contract.md, scripts/verifier-leaves-the-tree-unchanged-contract-smoke.sh

## Surfacing concern

Proposal P-20261211-1c29, narrow half only. The operator approved: "compare the run worktree outside state/ before and after the verifier and refuse to land on a difference. Per-dispatch evidence directories and SDK evidence extraction are not approved here."

On a verifier PASS, `_process_verifier_artefact` in `scripts/tick.sh` stages everything in the run worktree outside `state/` (`git add -- . ':(exclude)state'`) and commits it with the worker as author. The verifier runs in that same worktree, outside the worker sandbox. Anything it edits, deletes, creates or commits outside `state/` therefore lands under the worker's name without any verifier judging it. Nothing checks for this today. At base `69c2a725` the frozen smoke shows it: a verifier that appends to a tracked file and then reports PASS gets that change landed on `dev` (`changed-modified: the stage is 'completed', not stalled`).

A reassessed verifier, including the fresh verifier after a fix-loop round (the loop arms it through `pc_reassessment_locked reassess`), is already covered. `guard_reassessment ... consume` requires the run worktree to sit at the candidate with no change outside `state/` (`reassessment_tree_matches`), and otherwise stops the stage as `reassessment-held-before-consume`. That gap is closed. The open one is the ordinary verifier, single or panel.

## Objective

Before an ordinary verifier starts, the tick records what a landing would commit outside `state/`. When the verdict is consumed, and before any later verifier dispatch for the same attempt, it compares that record with the run worktree. On any difference, whether the verdict is PASS or FAIL, nothing lands and nothing is committed or reverted. The stage stops as `stalled` with stall marker `verifier_changed_tree`, and an escalation names each differing path, giving names only. The run worktree, the worker's work and the verifier's changes are left exactly as found for the operator.

## Inputs (read these in your own context)

- `scripts/tick.sh`. Read these parts:
  - The verifier dispatch site in `_process_repo_locked`, the chain from `guard_run_worktree_state_before_dispatch` to `spawn_verifier_for_stage`.
  - `_process_verifier_artefact`, its FAIL branch and the PASS commit.
  - `consume_verifier_artefact`, `guard_reassessment`, `reassessment_tree_matches`, `stacked_worktree_tree` and `verifier_route_candidate`. The last computes the same tree without writing objects.
  - `is_terminal_stall_marker`, `repair_mode` and `auto_retry_dead_workers`.
- `scripts/escalations.sh`, `escalation_write` and `escalations_scan`. Read them only, because another card in this batch owns the file.
- `scripts/budget.sh`, `budget_record_failure`, and the stall paths in `scripts/tick.sh` that count a failure (for example the verifier attempt-cap stall), to see what they call at the dispatch base.
- `scripts/verifier-leaves-the-tree-unchanged-contract-smoke.sh` (frozen).
- `scripts/landing-hygiene-contract-smoke.sh`, for the fixture style the frozen smoke reuses.
- `docs/tick-loop.md` section (g), and `docs/dispatch-contract.md`, the paragraph on terminal stall markers.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/tick.sh`, record. At the verifier dispatch site, after the existing dispatch gates and before `spawn_verifier_for_stage` is called, record the run tree for the stage. Do this only when the run worktree exists and the stage row carries no `reassessment` record. The record holds the run worktree's `HEAD` and the full listing (mode, object id, path) of the tree that `stacked_worktree_tree` would build. It covers modified, deleted, untracked and mode-changed files and leaves out `state` and gitignored output, so it is exactly what the PASS landing would stage. Compute that tree the way `verifier_route_candidate` does, with a scratch `GIT_OBJECT_DIRECTORY` and the repo's objects as alternates, so nothing is written to the subscriber's object store and the run worktree's own index is never touched. Keep the record outside the worktree's files: put it in the run worktree's private git directory (`git rev-parse --git-path`), not in the stage row, so no reset path or schema changes. Head the record with a key line built from the stage's `started_at`, `dispatch_base_tip`, `pair_rebased_onto` and `stacked.rebased_onto`, the fields the tick changes when it moves the run tree itself. At a verifier dispatch where a record with the same key already exists, as when an earlier verifier of this attempt exited without a verdict, compare first. On a difference, take the stop in Deliverable 2 instead of dispatching. Also call `pipeline_after_member_failure`, as the verifier-cap stall at this site does, and reserve no attempt. On no difference, keep the record. Write a new record only when none exists or the key differs. If the record cannot be written, do not dispatch: log one line and leave the verifier pending for a later fire, as the other deferrals do. Do not reserve an attempt in that case.
2. `scripts/tick.sh`, compare. At the start of `_process_verifier_artefact`, after `stacked_refuse_snapshot` and before the FAIL/PASS split (and so before `preserve_failed_work`, the fix loop, `facts_record_landing` and any commit), compare a fresh listing of the run worktree, computed the same way, with the record whose key matches the stage. Do this only when the run worktree exists and the stage has no `reassessment` record. A different `HEAD` or a different listing is a difference. When they differ, do all of the following and nothing else. Set the stage `stalled` with `stall_marker: verifier_changed_tree` and clear `current_stage` if it names the stage. Count one failure for the stage exactly as the other stall paths in `scripts/tick.sh` count one at the dispatch base: make the same call they make there, once. Write one escalation through `escalation_write` with kind `verifier-changed-tree`, whose detail lists each differing path, one per line, with no file content or diff. When `HEAD` moved, the detail's first entry is the literal line `HEAD`, never a commit id, followed by any differing paths; a moved `HEAD` with an identical tree gives the single entry `HEAD`. Log one line. Return so the verdict is settled without landing: `settle_verifier_verdict` still records the attempt-ledger verdict, the recovery observation and the pipeline or stacked resolution, as it does for any stage that did not complete. If the fresh listing cannot be computed while a record exists (for example a file git cannot read), refuse in the same way, with the literal text `comparison unavailable` in the detail. If there is no record with a matching key (a stage dispatched before this change, or by a path that bypassed the tick's dispatch site), skip the comparison and log one line saying so. The stage then lands or fails as it does today.
3. `scripts/tick.sh`, terminal marker. Add `verifier_changed_tree` to `is_terminal_stall_marker`, so neither bulk repair nor automatic retry requeues the stage and removes its worktree.
4. `docs/tick-loop.md`, section (g). Add a short paragraph, "Verifier changed the run tree". It covers which dispatches are checked and why reassessed ones are not, what counts as a difference, what the stop does and does not do, that it counts once toward `consecutive_failures`, that the record writes no objects, and that missing records are skipped. In the paragraph that begins `**Automatic retry.**`, add `verifier_changed_tree`, in backticks, beside the other terminal markers it names, whether or not card 334 has already rewritten that paragraph. Change nothing else in that paragraph.
5. `docs/dispatch-contract.md`. Add `verifier_changed_tree` to the list of terminal stall markers in the bulk-repair paragraph.

## Constraints

- Covered dispatches: the ordinary single verifier and the panel (`scripts/spawn-verifier.sh` delegating to `scripts/spawn-verifier-panel.sh`). Both pass through the one tick dispatch site, so the record is taken in the tick, in the caller of `spawn_verifier_for_stage`, and never inside the spawn scripts. Existing frozen smokes stub `spawn_verifier_for_stage`, and the record must still be taken when they do. Reassessed verifiers, including the fresh verifier after a fix-loop round, are left to the existing `guard_reassessment` consume check, unchanged. The deprecated no-worktree fallback, which verifies against the repo root, is left out because there is no run worktree to compare.
- A FAIL verdict with a changed tree takes the same stop as a PASS. No `wip/` preservation commit is made, no fix loop opens and no fixer starts. The verifier's edits are therefore never folded into a preserved attempt under the worker's name, and a fixer never builds on them. A FAIL with an unchanged tree follows today's FAIL path exactly.
- Failure count: one refusal adds exactly one to `consecutive_failures`. Later fires add nothing. The refusal counts its failure the way the other stall paths in `scripts/tick.sh` count one at the dispatch base, through whatever they call there. On a base without card 329 that is `budget_record_failure`. Once card 329 has landed it is card 329's per-stage counting helper, which also marks the stage. Never add a call that bypasses a helper the other paths use. This card does not depend on card 329, which changes how repeated failures of one stage count. Under that card a tree-changed refusal is a failure of its stage like any other stall.
- Never restore, revert, stash, check out, reset or stage anything in the run worktree because of a difference. The frozen cases compare `HEAD`, status, index entries with their flags, and file bytes and modes. A change to raw index bytes alone, such as the stat cache, is outside what they can see and is judged from the diff. The worktree's index, `HEAD`, files and modes after the refusal are what the verifier left.
- The run worktree's `state` entry is a deliberate symlink to the subscriber's `state/`. Never remove, replace, follow for writing or stage it. Every git command in this change excludes `state` as `stacked_worktree_tree` does.
- Cost: no fire writes an object file to the subscriber's object store because of this change. That covers the fire that dispatches the verifier, the fires while it runs and the fire that refuses. Fires while the verifier is running do no comparison work at all. Card 269's idle-fire guarantee stays as it is.
- An escalation names paths only. It never carries file content, a diff or a blob id.
- Do not edit `scripts/escalations.sh`, `scripts/phat-controller.sh`, `scripts/requeue-stage.sh`, the spawn scripts, any template or any schema. Other cards in this batch own several of them. The scan in `escalations_scan` also writes its usual "entered stalled" escalation for the same stage. That second file is expected, and this card does not suppress it.
- Do not edit any existing frozen smoke. Do not archive verifier evidence per dispatch or extract SDK evidence, because the operator did not approve that half.

## Checks

- red: bash scripts/verifier-leaves-the-tree-unchanged-contract-smoke.sh
- green: bash scripts/landing-hygiene-contract-smoke.sh
- green: bash scripts/landing-correctness-contract-smoke.sh
- green: bash scripts/verifier-evidence-writes-contract-smoke.sh
- green: bash scripts/tick-stops-leaving-loose-objects-contract-smoke.sh
- green: bash scripts/bulk-repair-markers-contract-smoke.sh
- green: bash scripts/landing-rebase-smoke.sh
- green: bash scripts/panel-run-tree-smoke.sh

## Acceptance criteria

The verifier checks each criterion except those declared in `Operator criteria`. Failure of any criterion assigned to the verifier is a failure of the stage.

1. Frozen contract. Seat: verifier, on the host. Command: `bash scripts/verifier-leaves-the-tree-unchanged-contract-smoke.sh` exits 0, prints the complete PASS line with 16 cases, and the frozen block's digest matches the one recorded below. These cases are the frozen coverage:
   - Modified, deleted, untracked, mode-changed and committed changes under PASS.
   - An empty commit that moves only `HEAD`, named as `HEAD` with no path and no commit id.
   - A file git cannot read, refused with `comparison unavailable`.
   - A changed tree under FAIL.
   - A verifier that changes the tree and dies before a re-dispatch.
   - A stage with no record landing as today.
   - The two landing controls: state and ignored-only writes, and an unchanged tree.
   - The object-store cost case.
   - The kept reassessment guard.
   - The fingerprint control.
   - The paragraph of `docs/tick-loop.md` that begins `**Automatic retry.**` names `verifier_changed_tree` in backticks.

   On the base it fails: nine changed-tree cases report the stage `completed` or `verifier_failed`, not `stalled`, and the docs case reports that the retry paragraph does not name the marker.
2. Regression. Seat: verifier, on the host. Every `green` Check above exits 0 on the candidate, run one at a time. Also run `bash scripts/stacked-start-contract-smoke.sh`, as amended under Open decision 1, and `bash scripts/fix-loop-contract-smoke.sh`. Each takes four to seven minutes, which is why neither is a Check, and each must exit 0. `scripts/landing-dispatch-smoke.sh` already fails on the base (`missing log line: worker 02-next`). It is not a criterion, and an unchanged failure there is not a candidate defect.
3. Diff review against Deliverables and Constraints. Seat: verifier. Command: `git diff <dispatch base> HEAD` over the Path claims. Confirm each of the following:
   - The record is taken in the tick at the dispatch site, before `spawn_verifier_for_stage`, and skipped for a stage with a `reassessment` record.
   - A re-dispatch with a matching key compares before dispatching, and only a changed key writes a new record.
   - The listing uses a scratch object directory and never the run worktree's real index.
   - The comparison runs before the FAIL/PASS split.
   - The refusal makes no commit, ref or worktree change, counts one failure through the same call the other stall paths make at the dispatch base, exactly once, writes path names only, and marks the stage terminal.
   - A missing record skips the comparison with a log line, and a failed fresh listing refuses.
   - The docs paragraph says the same as the code, and the `**Automatic retry.**` paragraph gains only `verifier_changed_tree`.
   - No file outside Path claims changed.

   Exercise two rows by hand in a scratch copy, since no frozen case covers them:
   - A record that cannot be written at dispatch (for example a read-only private git directory) defers the verifier dispatch with one log line. It reserves no attempt and counts no failure.
   - A record whose key no longer matches (for example `dispatch_base_tip` changed) is replaced at the next dispatch, not compared.

   The Deliverables and Constraints bind beyond the frozen cases. A row the candidate violates fails the stage when you show it with a reproducing command. Anything else you find goes in `additional_findings` as a proposed follow-up with its reproduction.

## Contract test

- **Test file:** `scripts/verifier-leaves-the-tree-unchanged-contract-smoke.sh`
- **Assertions digest:** `sha256:a3d68ee3169d9fa5c0dcc2f0432ddce062c1b8f0ae99f44033ab31ee9d557cea`
- **Oracle proof:** At `69c2a725` (code unchanged at lane tip `fa0090d0`) the smoke exits 1. Eight changed-tree cases fail at the first assertion of `expect_refused`: the seven PASS-verdict cases, `changed-head-only` and `changed-redispatch` among them, report `the stage is 'completed', not stalled, after the verifier changed the tree`, and `changed-fail-verdict` reports `'verifier_failed'`. `changed-unlistable` fails at its first assertion, `a tree that could not be listed is 'completed/'`. `docs-retry-paragraph` fails at `the Automatic retry paragraph of docs/tick-loop.md does not name verifier_changed_tree in backticks`, checked at lane tip `2cf220ac`. The other six cases pass on the base. Reachability: every case drives the real `_process_repo_locked` and has a setup `die` for each step, which never fired. On the base every changed case reached landing (status `completed`) or the FAIL path (`verifier_failed`). In `changed-redispatch` the base re-dispatched the verifier and then landed its edit.
- **Positive proof:** A scratch stand-in of Deliverables 1 to 3 ran all 16 cases green, with the marker added to the retry paragraph. Seventeen mutants of the stand-in, each skipping one rule, each turned the case aimed at it red:
  - Ignored output compared: `controls-land`.
  - Always refuse: `controls-unchanged`.
  - Reassessment guard bypassed: `reassessed-guard-kept`.
  - Index add on running fires: `cost-no-objects`.
  - Real object store used for the listing: `cost-no-objects` and `changed-modified`.
  - Content in detail: `changed-untracked`.
  - No failure count: `changed-modified`.
  - Preservation on refusal: `changed-deleted`.
  - No path list: `changed-mode`.
  - PASS-only check: `changed-fail-verdict`.
  - Record replaced at every dispatch: `changed-redispatch`.
  - Fail closed on a missing record: `compat-no-record`.
  - HEAD left out of the listing: `changed-head-only` (lands).
  - Commit id printed instead of `HEAD`: `changed-head-only` (no `HEAD` entry).
  - Commit id printed beside `HEAD`: `changed-head-only` (commit id in escalation).
  - Fail open when the fresh listing fails: `changed-unlistable`.
  - Fingerprint without index entries: `fingerprint-control` (missed an index flag change).

  The stand-in is not committed and is not handed to the worker.
- **Residual risk:** The panel is covered through the shared dispatch site, not by a panel-specific frozen case. A contract checker or verifier tool that writes non-ignored files into the run worktree will now stop the stage. That is intended, but it may surface latent tool byproducts. The escalation scan writes its own "entered stalled" file beside the named `verifier-changed-tree` one. A changed tree on a stage with no record lands as today. That is by design for stages in flight at upgrade, and the diff review checks it.
- **Preparation receipt:** Harness card. These ran in the author lane: seat check, claims closure, base red, negative-case cross-check against stand-in mutants and regression rehearsal against the stand-in. Strict lint fails only on Open decision 1. Card-test at `95a21c74` passed every Check on host and sandbox and failed only that lint row; it was not rerun for the cold-read revision. Rehearsal results on the stand-in:
  - Every green Check exited 0.
  - `landing-rebase-smoke.sh` exited 0.
  - `fix-loop-contract-smoke.sh` exited 0.
  - `landing-dispatch-smoke.sh` exited 1, unchanged from the base.
  - `stacked-start-contract-smoke.sh` exited 1 in `s5-rebased`, `s5-overlap`, `s7` and `guards` (Open decision 1). With the `move_dev` fixture, `s5-overlap`, `s7` and `guards` pass on the base and the stand-in, and `s5-rebased` fails on both at `stacked.result`.

  The parent records the cold read.

## Out of scope

- Per-dispatch verifier evidence directories and SDK evidence extraction (the other half of P-20261211-1c29).
- Any change to the reassessment guard, the fix loop, `scripts/escalations.sh`, the spawn scripts or verifier prompt wording.
- Restoring or reverting a verifier's edits, or a recovery verb for this stop. The operator decides with the existing requeue and reassess tools.
- Suppressing the scan's generic stalled escalation.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair. The tick change is about 90 lines in one file plus two short doc edits. On this machine under load, the verifier runs the frozen smoke in about 4 minutes and the rehearsal set in about 25. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Return the standard envelope. List each Deliverable with the function names added or changed. Give the literal command, exit status and last line for the frozen smoke and each green Check. State where the record is kept. Missing evidence fails.

## Family-specific notes

None. Both seats run the smokes offline with disposable homes. No network and no provider calls.
