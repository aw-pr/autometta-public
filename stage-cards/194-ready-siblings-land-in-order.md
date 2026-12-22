# Stage card 194: Pair ready siblings on a proven base and land every pipeline pair head first

## Metadata

- **Authored:** 2026-11-26
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Verifier:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Base branch:** dev
- **Run branch:** autometta/194-ready-siblings-land-in-order
- **Supersedes:** 187-ready-sibling-overlap
- **Proposal:** P-20261125-be8f
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 3
- **Dispatch:** serial
- **Pairing rationale:** The operator chose a Fable worker and an Astra verifier on 26 November 2026, for a clearer result after Sonnet failed all three 187 attempts. Fable implements landing state across several paths in `scripts/tick.sh` and `scripts/phat-controller.sh`. Astra checks every landing path against the stated rules, a judgement-heavy cross-family verification. For the attempt-2 repair the operator stepped the worker down to Opus at medium effort and kept Astra (27 November 2026).
- **Open decisions:** none
- **Cold read:** Codex GPT-6.2 Sol, read-only, 26 November 2026, 99,490 tokens. Its material findings are folded in: the third landing path, the link and comparison rules, stricter refusal and fixture checks, and rows F10 and L16 to L18.

## Surfacing concern

Stage 187 tried to let adjacent siblings with the same landed prerequisites use the worker and verifier pipeline. All three attempts passed its frozen smoke and failed independent verification. Each verifier found the next edge of a rule the card never stated: a second Dispatch line, a moved base, `merge-awaiting` landing a tail past its head, and finally a tail landing after a failed head, sibling edits to one file landing at hunk level, and a missing head tip skipping both tip checks. The frozen smoke stubbed the worktree cut and recorded no head tip, so it could not see any of them (P-20261126-94ff).

On 26 November 2026 the operator approved one replacement card. It keeps pairs only, releases a tail when its head fails, and applies head-first landing to every pipeline pair, claims-only pairs included (P-20261126-b8e4). It also applies P-20261126-57c0 (tail rebase staging under either form of the `state` ignore) and P-20261126-6fbb. Its rules are stated below as three tables, and the frozen oracle asserts every row in its own disposable subscriber, with real worktrees, the tick's own fire function (`_process_repo_locked`) and the real `merge-awaiting` and requeue verbs. Only the providers and the quota, budget, network and state-snapshot gates are stood in for. 187's frozen `scripts/ready-siblings-contract-smoke.sh` is left untouched and stays red by design: its positive case pairs without a recorded head tip, which row F2 now refuses. A tail heading the next pair (chaining) was offered and deferred.

## Objective

Ready siblings overlap on a proven common base. Every pipeline pair then lands its head first at every landing path, and a tail never lands with a file its head changed.

## Rules

The verifier judges against these rules. A finding outside the tables fails the card only when it breaks one of them.

**Order link.** When a pair forms, the tail carries an order link to its head. The link is dropped in three cases. The first is when the head's failure is consumed: a verifier FAIL, a stall, a dead agent or any other end that is not a PASS, on any of the tick's failure paths. The second is when the tail is rebased onto the head's landed commit, once that commit is on the base. The third is when the tail is dispatched again outside the pair. While the link exists, the tail is held whenever its head is pending, in progress, or completed with `integration.state` other than `merged`. Any other head status releases it. A record closed to `merged` because its commit is already on the base counts as landed. The rows assert the link's effects, not the field that carries it.

**Landing paths.** A base moves in three places:

- `finalize_run_worktree`: the tick's fast-forward, alone or after a disjoint rebase.
- `pc_merge_clean`: `phat-controller.sh merge-awaiting`, named or for every awaiting stage, by fast-forward, by a merge in a checked-out base, or by `commit-tree` and a ref update.
- The deprecated PASS commit in `repo_root` when a run worktree is missing. A linked tail never takes it; it stalls instead.

Manual integration by the operator is outside the tick. The tick's tail rebase runs before the tail's verifier. Every path honours the order link. A tail whose link is live never lands with a file its head's landed diff changed, at any hunk. The head's landed diff runs from the head's own dispatch base tip to the run tip it landed. `merge-awaiting` compares the run branch it is about to merge, under the repo lock. A comparison whose evidence is missing or cannot be computed, such as an unreadable commit or a failed diff, holds the tail and never lands it. A tail verified before its head landed may then land after the file-disjoint check without being verified again, as with any mechanical rebase.

**Table A: admission (`scripts/add-stage.sh`).** A Dispatch line is any line beginning `- **Dispatch`, anywhere in the card, including inside code fences, as today. Every refusal is the admission's own refusal (exit 1, a `refusing` message) and leaves the queue bytes unchanged.

| Row | Depends on | Path claims | Dispatch lines | Result |
| --- | --- | --- | --- | --- |
| A1 | yes | yes | one, `pipeline` | admitted; the row records `dispatch: pipeline`, its claims and its prerequisites |
| A2 | yes | no | one, `pipeline` | refused |
| A3 | yes | yes | none | refused |
| A4 | yes | yes | one, `serial` | refused |
| A5 | yes | no | one, `serial` | admitted with `dispatch: serial`, as today |
| A6 | yes | yes | one, `pipeline`, plus a Gate line of either form | refused |
| A7 | either | either | two or more, any values and order, including one inside a fence | refused |
| A8 | yes | yes | one whose value is not exactly `serial` or `pipeline` (for example `Pipeline`, or a trailing space) | refused |
| A9 | no | yes | none | admitted claims-only with no `dispatch` field, as today |
| A10 | no | yes | one, `serial` | admitted with `dispatch: serial` and its claims, as today |
| A11 | no | yes | one, `pipeline` | admitted as A9: claims-only cards already pair |
| A12 | no | no | one, `pipeline` | refused, as today |

**Table F: pair formation (the tick's pairing step).** A ready-sibling pair is the current head H, with its verifier running, and T, the stage immediately after H in queue order when it is pending. Both are admitted with `dispatch: pipeline` and the same non-empty prerequisite set, neither depends on the other, and every prerequisite has landed on the base. Every existing check still applies: disjoint claims, the restricted paths, alternating worker keys, two-p95 headroom and the quota, budget and network gates. F5 and F6 overlap by construction, because a child always carries an extra prerequisite; so do F7 and a missing claim, because a serial dependency card has no claims.

| Row | Situation | Result |
| --- | --- | --- |
| F1 | eligible siblings, base at H's recorded `dispatch_base_tip` | the pair forms only if, after the cut, T's worktree and the base both sit at that tip; T records it, T is spawned and H stays the current stage |
| F2 | H has no recorded `dispatch_base_tip` | no pair: T stays pending with no worktree, run branch or spawn |
| F3 | the base moved after H's dispatch | no pair, as F2 |
| F4 | the base moves after the last comparison, while T's worktree is cut | no pair: T's worktree and run branch are removed, nothing is spawned and T stays pending |
| F5 | different prerequisite sets | no pair |
| F6 | T depends on H | no pair |
| F7 | T is `dispatch: serial` | no pair |
| F8 | the claims intersect | no pair |
| F9 | claims-only pair (no `dispatch`, no prerequisites) after the base moved | pairs as today, with no tip check, and T is cut at the current base |
| F10 | the same two prerequisites, listed in a different order on each card | the pair forms |

**Table L: landing, for every pipeline pair formed after this card lands, siblings and claims-only alike.**

| Row | Situation | Result |
| --- | --- | --- |
| L1 | H passes and fast-forwards; T's diff is file-disjoint from H's | T is rebased before its verifier, which sees H's change; T lands, and H's commit reached the base before T's |
| L2 | as L1, but the base moved by an unrelated file, so H lands by a disjoint rebase | as L1 |
| L3 | H lands; T changed a file H changed, in another hunk | T escalates before its verifier (stalled), naming the file; the base has H and not T |
| L4 | H passes but ends `awaiting` because the base changed H's file | T's PASS records `integration.state: awaiting`, the base lacks T and the state validates |
| L5 | L4, then `merge-awaiting` for every stage while H still conflicts | the base does not move and both stay awaiting |
| L6 | L4, then `merge-awaiting` named for T | the base does not move |
| L7 | L4, H's conflict cleared, then `merge-awaiting` for every stage | H lands, then T; H's commit reached the base first and the state validates |
| L8 | L7, but T changed a file H changed, in another hunk | H lands; T stays awaiting, the base lacks T, and the output of `merge-awaiting` names the file |
| L9 | H fails verification | the link is dropped and T lands by a plain fast-forward; the base has T and not H |
| L10 | L9, and H is requeued to pending before T's verdict is consumed | T still lands |
| L11 | the subscriber's `.gitignore` names `state` literally, so the run worktree's state link is ignored; disjoint pair, H lands | T is rebased, verified with H's change and lands; no commit on any ref contains a `state` entry |
| L12 | an awaiting stage outside any pair whose diff shares a file, but not a hunk, with the base's movement | `merge-awaiting` merges it, as today |
| L13 | claims-only pair; H ends awaiting | T is held exactly as in L4 |
| L14 | L4, then T is requeued and dispatched again | T lands on its own PASS while H still awaits |
| L15 | L1, but the base moves by an unrelated file after T was rebased and before its verdict | T lands, by the tick or by `merge-awaiting`; its verifier saw H's change |
| L16 | L4, but T's run worktree is gone when its PASS is consumed, and `repo_root` has an uncommitted operator file | nothing is committed in `repo_root`, the base does not move and T is not recorded as merged |
| L17 | L8, with the base checked out in no worktree, so `merge-awaiting` advances it by `commit-tree` and a ref update | H lands; T stays awaiting and the base lacks T |
| L18 | H's verifier is stalled by the wall-clock instead of failing | the link is dropped and T lands |

## Inputs (read these in your own context)

- `scripts/tick.sh`
- `scripts/add-stage.sh`
- `scripts/phat-controller.sh`
- `scripts/dependency-graph.sh`
- `scripts/requeue-stage.sh`
- `schemas/state.yaml.json`
- `docs/dependency-graph.md`
- `docs/tick-loop.md`
- `docs/dispatch-contract.md`
- `templates/stage-card.md`
- `skills/autometta-run-design/SKILL.md`
- `stage-cards/187-ready-sibling-overlap.md`
- `state/uat/187-ready-sibling-overlap/`

## Deliverables

Start from 187's cumulative work: `git diff a87e0a39^ a87e0a39 | git apply` onto the dispatch base (it applies cleanly to `0e68709`). Do not check out whole files from that commit, and keep this card and the frozen oracle from the dispatch base. That work already passes 29 of the oracle's 37 fixtures; F2, L8, L10, L11, L13, L14, L16 and L17 remain.

1. `scripts/add-stage.sh` admits and refuses cards exactly as Table A says.
2. `scripts/tick.sh` forms pairs exactly as Table F says, keeps the order link and lands every pair exactly as Table L says at the tick's landing paths, including the deprecated `repo_root` commit (L16), and stages the tail rebase so that either form of the `state` ignore works without staging the state link (L11).
3. `scripts/phat-controller.sh` applies the order link and the file-overlap rule in `merge-awaiting`, named and for every awaiting stage, on every way it can advance a base, and names the shared file when it holds a tail (L5 to L8, L17).
4. `schemas/state.yaml.json` accepts every state the oracle produces, including `dispatch: pipeline`, the order link and the `head-awaiting` pair phase.
5. `docs/dependency-graph.md`, `docs/tick-loop.md`, `docs/dispatch-contract.md`, `templates/stage-card.md` and `skills/autometta-run-design/SKILL.md` describe these rules for an operator: the sibling opt-in, the proven base, head-first landing for every pair, a failed head releasing its tail, and same-file siblings staying serial. The run-design pipeline policy and the card template must agree with the Rules section.
6. `scripts/ready-siblings-ordering-smoke.sh`, which arrives with 187's work, stays an ordinary passing regression, updated where these rules change its expectations.

If the order link is cleared in `scripts/requeue-stage.sh` rather than at dispatch (L14), that file is in scope too.

## Constraints

Keep prior frozen contracts unchanged; 187's frozen smoke stays untouched and red by design. Preserve role boundaries, subscription routes, existing caps, the quota, budget and network gates, the restricted-path and alternation rules, and every behaviour the tables mark "as today". No conflict is ever resolved headlessly. The run worktree's state link is never staged or committed, and never removed from a live run worktree; removing a whole worktree removes it with the tree. Paths in committed material are repo-relative.

## Acceptance criteria

1. Both seats run the frozen oracle `bash scripts/ready-siblings-landing-contract-smoke.sh` and it exits 0. It needs a Python with `jsonschema` and `yaml`: the default `python3`, or the JupyterLab interpreter at `$(brew --prefix jupyterlab)/libexec/bin/python3`, which it finds itself. Both seats also run `bash scripts/pipeline-pair-smoke.sh`, `bash scripts/serial-claims-contract-smoke.sh`, `bash scripts/landing-rebase-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/ready-siblings-ordering-smoke.sh` (it arrives with 187's work) and `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH" bash scripts/dependency-graph-smoke.sh`; each exits 0. Run those six with `AUTOMETTA_HOME="$(mktemp -d)"`, because they do not isolate the controller home themselves (P-20261126-a2e5). Seat check: on 26 November 2026 a Codex workspace-write session ran the frozen oracle to exit 0 on the throwaway reference tree.
2. The independent verifier reproduces F2, F4, L5 to L8, L10, L13, L14, L16 and L17 with fresh disposable fixtures, through real worktrees, the tick's own fire function and the real `merge-awaiting` and requeue verbs. It checks the Rules at all three landing paths and at the tail rebase. It probes the order link with at least one case the oracle does not assert, such as a superseded head or a comparison that cannot be computed. It validates the full state after each new transition against the schema.
3. The verifier reads the card template and the run-design skill as an author would and confirms they agree with the Rules section. It also confirms historical rows keep their meaning: A5, A9 to A12, F9, L12 and the existing smokes in criterion 1.

The worker cites the oracle's output and the six smokes in its envelope. The verifier records commands and observations for every criterion.

## Contract test

- **Test file:** `scripts/ready-siblings-landing-contract-smoke.sh`
- **Assertions digest:** `sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e`
- **Oracle proof:** On `0e68709` the oracle fails 25 of its 37 fixtures. A1 and A7 fail at admission, and every other sibling row fails at setup because admission refuses the opted-in head. L11 fails because the tail rebase's staging exits 1 under a literal `state` ignore, and L13 because a claims-only tail lands ahead of its awaiting head. The other 12 pass on the base: the rows marked "as today", plus refusals the base already makes for other reasons. With 187's attempt-3 work applied, it fails exactly F2, L8, L10, L11, L13, L14, L16 and L17, each for the reason its row names. A throwaway reference, that work plus about 40 lines in `scripts/tick.sh` and `scripts/phat-controller.sh`, passed all 37 fixtures and the six smokes in criterion 1. It is kept out of the dispatch baseline. Outputs are under `state/uat/194-ready-siblings-land-in-order/preparation/`.

## Out of scope

Chaining (a rebased tail heading the next pair), deferred by the operator. The legacy Gate path that treats an awaiting prerequisite as completed. The live-state checks in `scripts/state-schema-smoke.sh`, red on the base (P-20261126-c4d1). The lifecycle-event leak in older tick smokes (P-20261126-a2e5). Dispatch values other than `serial` and `pipeline` on cards without prerequisites, such as `interactive`, keep today's handling. Stage 193's receipt files.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens for one worker and verifier attempt, against 187's three Sonnet and Sol attempts of 4.5M, 8.3M and 5.5M; up to 18M across the three allowed attempts. The oracle's full run takes about three minutes. Preparation is recorded separately.

## Recovery log

Attempt 1 started at 06:16:34 UTC on 27 November 2026 from `b3fa38d`. The Fable worker reported PASS at 06:56. The independent Astra verifier failed C2 at 07:02:28; C1 and C3 passed. All 37 oracle fixtures and the six smokes passed in both seats, and nine named reproductions passed 102 schema validations. The tick preserved `wip/194-ready-siblings-land-in-order-attempt-1` at `649f31b460d7fb4d13bbfec498004337e0ef9eb3`. The card, frozen oracle, logs, envelope and verdict are checksummed in `state/uat/194-ready-siblings-land-in-order/attempt-1/`. The pair used 15,791,796 cache-inclusive tokens (worker 13,630,258, verifier 2,161,538) against the 6M basis. The verdict's `HARNESS:` line is `P-20261127-6383`. Attempt 2 is a repair under the standing recovery policy, with acceptance and the frozen digest unchanged. On 27 November 2026 the operator approved the extra spend (about 4-7M, about 20-23M in total) and stepped the worker down to Opus at medium effort, keeping Astra.

## Re-brief for attempt 2

Apply the preserved change as a patch onto the dispatch base: `git diff 649f31b4^ 649f31b4 | git apply`. Do not check out whole files. Keep this card and the frozen oracle from the dispatch base. Everything else the verdict checked passed: confine changes and new regressions to these two defects, reproduce each one red before the fix and green after it, and cite both outputs in the envelope; an envelope without them is incomplete. Line numbers below refer to attempt 1's patched tree.

1. **A rename hides an overlap.** In an L8 fixture the head renamed `shared.txt` to `moved-shared.txt` and edited line 1, and the tail edited line 7 under the original name. Once the head's conflict cleared, `merge-awaiting` landed both. `git diff --name-only` with rename detection reports only `moved-shared.txt`, so the overlap checks saw no shared path (`scripts/tick.sh:1768,1833-1835`, `scripts/phat-controller.sh:1076-1084`). At the tick's pre-verifier rebase the same edits stalled the tail with only `pipeline-rebase-conflict`, without the file's name (`scripts/tick.sh:2055-2067,2100-2103`). Compute changed paths with rename detection off at every overlap check, so a rename counts as both its old and its new path. A tail that touches either path stays awaiting in `merge-awaiting`, or escalates in the tick naming the file.
2. **A missing head tip falls back.** A claims-only pair formed after the base moved, the head landed, and its `dispatch_base_tip` was then removed. The tick rebased the tail on the pair's different base, verified it and landed it (`scripts/tick.sh:2034-2051`, link removal at `2112`). The head's landed diff runs from the head's own dispatch base tip; when that evidence is missing, the tail rebase holds the tail and escalates, naming the missing evidence, and never falls back to another base.

Both seats run the frozen oracle and the six smokes again, the smokes with a disposable `AUTOMETTA_HOME`. The independent verifier repeats both reproductions with fresh disposable fixtures: a rename at the tick's tail rebase and in `merge-awaiting`, with the base checked out and not checked out, and the missing head tip. It spot-checks the earlier passing cases and validates the full state after each transition.

Attempt 2 started at 18:29:30 UTC on 27 November 2026 from `b7602d1`. The Opus worker reported PASS at 18:52 with red and green receipts. The independent Astra verifier failed C2 at 18:58:24; C1 and C3 passed. Both attempt-1 defects are fixed: renames are named on both landing paths, and a missing head tip stalls the tail. One new interleaving fails L3. With H awaiting, `merge-awaiting` landed H while T's worker was still running. The pair kept a stale `head-awaiting` phase with `rebase_required=false`, so T skipped the rebase and the file-overlap check. T was verified on a tree without H's change and only then held at landing. The base never moved. The tick preserved `wip/194-ready-siblings-land-in-order-attempt-2` at `7839385bcc3a4e8c43ce9f6645c3416e5799c564`. The archive is checksummed in `state/uat/194-ready-siblings-land-in-order/attempt-2/`, and the worker's receipts are in `attempt-2-worker/`. The pair used 7,041,315 cache-inclusive tokens (worker 4,556,789, verifier 2,484,526); the stage has used 22,833,111. The worker also changed `scripts/pipeline-pair-smoke.sh` fixture setup, outside the named deliverables, to record the head's dispatch tip.

Parked on 27 November 2026 at 18:59 UTC by the attending YOLO chat (log `20261127T1723Z-autometta`, entry 5), pending the operator's decision. A third attempt needs spend beyond the approved 20-23M, and the repo reached its failure cap with unrelated causes. Recommended: approve attempt 3 (Opus worker, Astra verifier, about 7M more), re-briefed on one rule. Before T's verifier, read H's live integration state rather than the pair phase, so H landing by `merge-awaiting` mid-flight still triggers T's rebase and the file-overlap stall. A plain requeue then clears the failure cap.

On 27 November 2026 at about 19:50 UTC the operator approved the final attempt 3: Opus worker and Astra verifier, about 7M more (about 30M for the stage), and a plain requeue to clear the failure cap.

## Re-brief for attempt 3

Apply the preserved change as a patch onto the dispatch base: `git diff 7839385b^ 7839385b | git apply`. Do not check out whole files. Keep this card and the frozen oracle from the dispatch base. Confine changes and new regressions to this defect, reproduce it red before the fix and green after it, and cite both outputs in the envelope; an envelope without them is incomplete. Attempt 2's fixture change in `scripts/pipeline-pair-smoke.sh`, outside its frozen block, is in scope. Line numbers refer to attempt 2's patched tree.

**A head landed mid-flight leaves a stale pair phase.** H passed but ended awaiting, so the pair moved to `head-awaiting` with `rebase_required=false` (`scripts/tick.sh:1903-1908`). The operator then ran `merge-awaiting` and H landed while T's worker was still running (`scripts/phat-controller.sh:1147-1152`). The pair still read `head-awaiting`, so the pre-verifier step returned on the stale flag (`scripts/tick.sh:2006-2008,4225-4231`). T was sent to its verifier on a tree without H's change (`scripts/tick.sh:4758`) and only then held at landing (`scripts/tick.sh:3476-3485`). In the verifier's fixture, H renamed `shared.txt` and edited line 2, and T edited line 8 under the original name.

The rule: before T's verifier is dispatched, the tick decides T's rebase from H's live integration state, never from the pair phase. If H has landed (`integration.state: merged`), whether through the tick or through `merge-awaiting` at any time before T's verifier starts, T goes through the same rebase and file-overlap check as L1 to L3. A disjoint T is rebased and its verifier sees H's change. A T that changed a file H changed stalls before its verifier, naming the file. If H is still unlanded, T goes to its verifier on its own base and is held at landing, as in L4. A H that lands after T's verifier has started changes nothing about that verification; T then lands only through the file-disjoint check in the Rules.

Both seats run the frozen oracle and the six smokes again, the smokes with a disposable `AUTOMETTA_HOME`. The independent verifier repeats the mid-flight landing with fresh disposable fixtures in three variants: a tail that touches H's renamed file, a tail that touches H's file under the same name, and a disjoint tail. The first two must stall before the verifier, naming the file; the disjoint tail must be rebased, verified with H's change and land. It spot-checks the attempt-1 and attempt-2 repairs and the earlier passing cases, and validates the full state after each transition.

## Dispatch envelope

Worker writes `state/envelopes/194-ready-siblings-land-in-order.json`. Verifier writes `state/verifiers/194-ready-siblings-land-in-order.json`.

## Family-specific notes

The Codex verifier runs under workspace-write. The oracle writes only under its own temporary directory and exports a temporary `AUTOMETTA_HOME`, so it touches no live controller state. It needs no network and no GUI.

## Final disposition

Attempt 3 started at 19:54 UTC on 27 November 2026 from `09bf4ae`. The Opus worker reported PASS at 20:35. Independent verification failed C2 at 21:01; C1 and C3 passed again. The stale-phase repair holds, but one race inside a single tick remains. The tail rebase step saw T's worker alive and returned 2 (`scripts/tick.sh:2035-2039`), the caller stops only on 1, and T's worker exited before the same fire's worker check, so T's verifier started without the rebase or the file-overlap stall. The tick preserved `wip/194-ready-siblings-land-in-order-attempt-3` at `a0fdc21f638e72716296f493f056387ff1fc7ee3`; all three attempts are archived under `state/uat/194-ready-siblings-land-in-order/`. The pair used 9,644,574 tokens, and the stage used 32,480,000 in total. The stage is parked at its three-attempt cap. Recommended next step: a small operator-approved card that starts from attempt 3's work and makes the tail's pre-verifier decision and its verifier dispatch use one liveness observation, so a tail never reaches its verifier in the fire in which its rebase was deferred.

## Retired

- **Retired:** 2026-11-28 by the operator ("yes to all four, queue it"), recorded by Claude Fable 5.2 <claude-fable-5-2@local>
- **Reason:** superseded by `195-tail-verifier-waits-for-its-rebase`, which lands this card's preserved attempt 3 (`a0fdc21`) with one repair for the in-tick race described under Final disposition, and a frozen test for it.
- **What stands:** the three failed verdicts above stay as recorded. The Rules of this card bind 195 in full, and the frozen oracle `scripts/ready-siblings-landing-contract-smoke.sh` stays untouched as one of 195's acceptance commands.

## Amendment, 22 December 2026

Card 364 (P-20261222-b0ee, approved by the operator on 22 December 2026, "Approve non-policy, report after") refuses a requeue that would delete unpinned work. The `requeue` helper now forwards arguments after the stage ID, and row L14 passes `--discard` to requeue the tail over unpinned work. L14 still proves that a tail dispatched again outside its pair lands without waiting for its old head.

Digest before `sha256:80898b9b7af1d00c2e5bb56affb4a9626af612f9fbb656a645fd44e54a19922b`. Digest after `sha256:946d0e9c50e79e63a4cb9ed84136f17dc566738b58ef45b47ce1d7f23b8c8a8e`.
