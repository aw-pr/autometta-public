# Stage card 215: Landing lands only what was verified, and only refuses for a real reason

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Earlier draft:** Claude Opus 5.5 and the weekly review drafting team.
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/215-landing-correctness
- **Proposal:** P-20261130-e3e5
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. No material findings.

## Surfacing concern

Three landing defects, all approved by the operator at the weekly review on 1 December 2026 ("Yes approve those and the policy ones", card A4 landing correctness).

**merge-awaiting lands an unverified tip (P-20261130-e3e5, primary).** `pc_merge_awaiting_candidate` in `scripts/phat-controller.sh` builds its merge from the live `refs/heads/<run_branch>` and never compares it with the `integration.head` the awaiting record names. A completed stage whose run branch gains a commit after its awaiting record lands that commit, unverified. Found by reading during card 199a's verification (`state/verifiers/199a-failed-stage-not-awaiting.json`, HARNESS line); this card's frozen test reproduces it at d1a8545 through all three ways `pc_merge_clean` advances the base (fast-forward, merge in the checked-out base, `commit-tree` when no worktree has the base). Drafting the fix found a second writer it depends on: when the tick rebases a file-disjoint run branch onto a moved base and then cannot fast-forward (for example because the operator's checkout holds an uncommitted edit to a file the branch changes), its awaiting record still names the pre-rebase tip while the run branch stands at the rebased one. A plain comparison would then refuse a branch the tick itself moved, so the record has to say where the tick left it.

**Identical bytes read as an overlap (P-20261201-565f).** A test-changing referee ruling (card 202, Deliverable 6) commits the same card bytes on the run branch and on the base. The tick's landing (`rebase_disjoint_run_branch`) compares only the lists of changed paths, finds `stage-cards/<stage>.md` on both, and leaves the stage `completed` with `integration.state: awaiting` while the base still carries the old test. Evidence: `state/verifiers/202-referee.json` (attempt 2 PASS, FOLLOW-UP and HARNESS lines, tick log `dev moved with overlapping path stage-cards/99-fixer.md`), commit 499c81d. Every test-changing ruling would need a hand integration.

**A pipeline tail takes `current_stage` from its head (P-20261130-b7ac).** `update_stage_worker_pid` in `scripts/spawn-worker.sh` sets `current_stage` to whichever stage it starts, and `pipeline_try_dispatch_tail` does not restore it. Reproduced in a fixture on 1e37a3e (20261130T1204Z-autometta#12) and again by this card's frozen test at d1a8545: when the pair forms, `current_stage` moves from the head, which is in verification, to the tail. In the original fixture the head's verdict was then consumed only by the orphan scan, and the tail's verifier started while the head was still being verified. `docs/tick-loop.md` already says "`current_stage` remains the ordered landing head", and the stacked start (card 206) restores it after its spawn (`scripts/tick.sh`, the `.current_stage = $head` line after `spawn_worker_for_stage` in the stacked start). The frozen tests of cards 194 and 195 stub the launcher and write only `worker_pid`, so they never saw it; this card's test runs the real launcher with a stand-in `op-fetch`.

None of the three has been observed costing a live landing yet; the first would put unverified code on the base silently, the other two cost a hand integration or an out-of-order verification each time they fire.

## Objective

The landing never puts an unverified commit on the base and never parks one for a false reason: `merge-awaiting` lands only the tip its awaiting record vouches for, the tick's awaiting records vouch for the tip the run branch actually stands at, a path changed identically on both sides is not an overlap, and starting a pipeline tail leaves `current_stage` on the head until the head resolves.

Definitions this card fixes, so no seat has to infer them:

- **Vouched tip.** Of an `integration` record whose `state` is `awaiting`: its `rebased_tip` when that is set, otherwise its `head`. `head` keeps its present meaning, the verified tip from before any mechanical rebase.
- **Moved run branch.** A run branch whose tip is not the vouched tip of its stage's awaiting record, including a record with no `head`.
- **Surfaced.** `merge-awaiting`'s existing refusal idiom: exit 3; the base branch, the run branch, the run worktree and the integration record exactly as before the call; a journal outcome `refused`; and one output line that names the stage, the vouched tip and the run branch's tip (each by at least its first seven characters). For a missing recorded head, identify the stage and live tip and report the missing value.
- **Landing overlap.** In `rebase_disjoint_run_branch`, a path changed both by `dispatch_base_tip..base` and by `dispatch_base_tip..run_tip` is an overlap only when its tree entry (content or file mode) at the base tip differs from its entry at the run tip, or it exists at only one of them. The overlap log line keeps naming the first overlapping path.
- **Head in verification.** A pipeline head whose status is `in_progress`, whose verifier has started and whose verdict has not been consumed.

## Inputs (read these in your own context)

- `scripts/phat-controller.sh` (`pc_merge_awaiting_candidate`, `pc_merge_clean`, `pc_merge_awaiting`)
- `scripts/tick.sh` (`rebase_disjoint_run_branch`, `file_path_overlap` and its other callers, read only; the integration block of `_process_verifier_artefact` from "Integrate the run branch" to the awaiting record; `integration_record`; `pipeline_try_dispatch_tail`; the stacked start's restore after `spawn_worker_for_stage`, as the precedent)
- `scripts/spawn-worker.sh` (`update_stage_worker_pid`, read only)
- `schemas/state.yaml.json` (the `integration` properties `head`, `rebased` and `rebased_tip`)
- `docs/tick-loop.md` ("Landing has three outcomes" and the two paragraphs after it in section (j), and the `merge-awaiting` sentence under the integration record example)
- `scripts/landing-correctness-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/phat-controller.sh`: `pc_merge_awaiting_candidate` compares the run branch's tip with the vouched tip under the repo lock, after the order-link hold and before the merge tree is computed, and surfaces a moved run branch as defined above, whether the stage was named or found by the scan. A run branch at its vouched tip lands exactly as today. The existing close-out of a run branch that no longer resolves, whose recorded head is already in the base, is unchanged.
2. `scripts/tick.sh`: (a) in the integration block of `_process_verifier_artefact`, when a disjoint rebase succeeded but the fast-forward after it did not, the awaiting record carries `rebased: true` and `rebased_tip` set to the rebased tip, with `head` still the pre-rebase verified tip; every other awaiting record is written as today. (b) `rebase_disjoint_run_branch` applies the landing overlap definition above; `file_path_overlap` and its other callers (the pipeline order link, the stacked replay and the pipeline actual-diff check) keep their present path-list rule. (c) `pipeline_try_dispatch_tail` leaves `current_stage` naming the head after it starts the tail, in the same way the stacked start does, so the tail is never verified while its head is in verification; a failed tail spawn keeps its present handling.
3. `schemas/state.yaml.json`: the descriptions of `integration.head`, `integration.rebased` and `integration.rebased_tip` say that an awaiting record may carry the rebased tip when the fast-forward after a disjoint rebase failed, and that `merge-awaiting` lands only the vouched tip. No property, type or enum changes.
4. `docs/tick-loop.md`: "Landing has three outcomes" says that a path both sides changed to the same content is not an overlap, and that a rebased branch which could not fast-forward is recorded awaiting with its `rebased_tip`; the `merge-awaiting` sentence says it lands only the vouched tip and surfaces a run branch that moved after its record.
5. `scripts/landing-correctness-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

`merge-awaiting` never resolves a conflict and never lands anything but the vouched tip; prohibition 5 stands. A lone worker start, with no other stage in progress, still leaves `current_stage` on the stage it starts (card 200's frozen `w-worker` case), so `scripts/spawn-worker.sh` is not edited. The pipeline order link, the head-first landing rules, the stacked start, the reaper's records and the merged record `merge-awaiting` writes do not change. No new state field, schema property or verb. The frozen tests of cards 194, 195, 199a, 200, 202 and 206 stay green and unedited. Use the repository’s British English prose rules. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/landing-correctness-contract-smoke.sh` and it exits 0. Baseline: red on 1 December 2026 at 9e5166a, with the first failure `ma-moved-ff: merge-awaiting exited 0 for a run branch that moved after its awaiting record (expected 3)`. Case results are recorded below. Each case builds its own subscriber in a temporary directory and drives the real queue insertion, the tick's own fire, the real worker launcher (with a stand-in `op-fetch` on `PATH`) and the real `merge-awaiting` verb; the verifier process, push check, quota, spend and network gates and state-branch snapshot are fixture substitutes. It asserts: (ma-moved-ff), (ma-moved-merge) and (ma-moved-detached) a commit added to the run branch after its awaiting record is surfaced, through the fast-forward, the merge in the checked-out base (by the scan, with no stage named) and the `commit-tree` route; (ma-missing-head) a record without a head refuses with exit 3 and a refused journal outcome, leaving both refs and the worktree intact; (ma-unmoved) a run branch still at its recorded head lands and closes to `merged`; (ma-after-tick-rebase) after the tick rebases a disjoint branch and cannot fast-forward, the awaiting record keeps the verified `head`, carries `rebased: true` and the rebased tip, and `merge-awaiting` lands that tip once the blocking edit is cleared; (overlap-identical) a run branch that changed the stage card and `other.txt` to the same bytes as the moved base lands through the tick, with the card change present once; (overlap-different) a card that differs between the two sides still parks the stage awaiting and the log names the card; (overlap-mode, overlap-delete) different modes on matching blobs and a delete/modify conflict both park the stage and identify the path; (pair-current-stage) after a pipeline pair forms with the real launcher, `current_stage` still names the head, the tail's verifier does not start while the head's verifier runs, and once the head's PASS lands the tail is verified on a tree holding the head's change and lands after it. A lone start leaves `current_stage` on its stage. The pipeline fixture needs two different worker families to exercise the pair. Its two launchers use the same inert substitute.
2. Both seats run the regressions and each exits 0, in isolated temporary homes (export `HOME`, `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME`, with both controller variables pointing to the same empty directory): `bash scripts/failed-stage-not-awaiting-contract-smoke.sh`, `bash scripts/landing-rebase-smoke.sh`, `bash scripts/landing-dispatch-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/ready-siblings-landing-contract-smoke.sh`, `bash scripts/ready-siblings-ordering-smoke.sh`, `bash scripts/tail-liveness-contract-smoke.sh`, `bash scripts/stacked-start-contract-smoke.sh`, `bash scripts/pipeline-pair-smoke.sh`, `bash scripts/fixer-role-contract-smoke.sh`, `bash scripts/referee-contract-smoke.sh`. Baseline: all eleven exit 0 on 1 December 2026 at d1a8545; the prior drafter’s per-command exit records were checked during preparation. The implementation and these tests are unchanged at 9e5166a. Fresh isolated runs of landing-rebase and landing-dispatch also exited 0 there. Together they take about 20 minutes run one after another. `bash scripts/ready-siblings-contract-smoke.sh` (card 187) exits 1 on the base without a failure line and is not a criterion.
3. Verifier judgement, from the Codex seat. Baseline: not applicable. The verifier checks the following requirements in the candidate diff. A violation fails the stage. (a) Reading the diff: the moved-branch comparison happens under the repo lock and before any of the three ways `pc_merge_clean` can advance the base, and nothing between the comparison and the merge reads the run branch again in a way that could land a different tip. (b) `file_path_overlap` and its other callers are unchanged, and the identical-content rule cannot make a path that differs read as identical (a deleted path, a mode change, a path present on one side only). (c) Starting a tail leaves `current_stage` on the head on every path through `pipeline_try_dispatch_tail` that starts a worker, and a failed tail spawn is handled as before. (d) The schema and doc text say what Deliverables 3 and 4 ask, and the diff edits no file outside Deliverables 1 to 5 and introduces no state field, schema property, verb, em dash, banned word or absolute machine path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/landing-correctness-contract-smoke.sh`
- **Assertions digest:** `sha256:871a0cabd88a03f95d0500a5909e37826827f3f599590ac6e1db44b218a077e0`
- **Oracle proof:** Eleven independent temporary subscribers on 9e5166a. Seven cases were red and four green (suite exit 1, 96 seconds). The three moved-tip routes and the missing-head case land when they should refuse. The disjoint rebase loses its rebased tip, the identical change parks, and the pipeline tail takes current_stage. The four controls exercise the unmoved tip and the differing-content, differing-mode and delete/modify overlaps. The earlier draft reports a green eight-case reference on d1a8545. Its retained reference regression ledger records only six completed passes. That reference did not exercise the new assertions. No new reference was built. Both seats must run the final frozen test and every regression on the candidate.

## Out of scope

- The merged record `merge-awaiting` writes (its `head` is still the tip it merged), and the reaper's awaiting records.
- Teaching the referee to commit the card on one branch only; the landing rule makes that unnecessary.
- The stand-in launchers in the frozen tests of cards 194 and 195; they stay as they are, and this card's test runs the real launcher.
- `file_path_overlap`'s rule for the pipeline order link, the stacked replay and the pipeline actual-diff check.
- Refreshing the Homebrew install after landing; that is the operator's routine upgrade.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Preparation checkpoint:** 600,000 cache-inclusive tokens, including independent review.
- **Spend basis:** 6M cache-inclusive tokens for one worker and verifier attempt: about thirty lines across two scripts, three schema descriptions and two doc sentences, read against large files; both seats run the frozen test and eleven regressions that take about 20 minutes together.

## Dispatch envelope

Worker writes `state/envelopes/215-landing-correctness.json`. Verifier writes `state/verifiers/215-landing-correctness.json`. The worker cites the frozen test red before the change and green after it, and each regression in criterion 2. The verifier cites the diff lines it read for criterion 3 (a) to (d).

## Family-specific notes

The Astra worker and Sol verifier use Codex workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`). The frozen test and the regressions use only temporary directories and fixture Git repositories, start no agent (the launcher's `op-fetch` is a stand-in that sleeps until stopped) and need no network or GUI. The test exports its own `HOME`, `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME` inside its temporary directory and makes no assumption about `claude -p` or `codex exec` ancestry. It uses `git`, `jq` and `yq`, and starts and stops background `sleep` processes, which it cleans up on exit.
