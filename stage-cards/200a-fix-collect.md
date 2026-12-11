# Stage card 200a: A fixer's work is collected as one candidate that reassess accepts

## Metadata

- **Authored:** 2026-11-30
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/200a-fix-collect
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Depends on:** 200-fixer-role
- **Dispatch:** serial
- **Pairing rationale:** The commit path out of a sandboxed role, the reassessment validator and the card bookkeeping are harness core on the way to the base branch. GPT-6.2 Astra workers under an Opus 5.5 verifier passed cards 175, 176 and 178 first time in this repo's cost log, which answers the frontier-tier lint note. Opus 5.5 at high because the verifier has to satisfy itself that nothing a fixer writes reaches the base without a fresh verdict.
- **Open decisions:** none
- **Cold read:** Codex GPT-6.1 Sol, read-only, 30 November 2026, cards 200 and 200a with both tests together. Folded in: the gate-refusal wording (Constraints), `refresh-repo.sh`'s existing live-agent exit 3 (criterion 3), the envelope size claim (Deliverable 2), the regressions' write locations (Family-specific notes), 200a's schema field for `reassessment.fixer_round` (its Deliverable 8), its one card commit on the base branch (its Constraints), and its two open verifier cases closed. Not taken: the literal `Fixer effort` in the test, because Deliverable 9 extends the existing effort finding, whose message names the role; repeated `fix-collect` calls and a `fixed` envelope with no diff, left as follow-ups.

## Surfacing concern

Card 200 lets an orchestration chat start a fixer with `fix`: in the stage's standing run worktree on the preserved commit, under the worker's sandbox, which cannot write git metadata. Its work is then uncommitted edits in that worktree and an envelope at `state/fixers/<stage-id>.json`. This card turns that into something `reassess` can take: one child commit of the preserved commit with the fixer as author, a `repair` decision, and the card bookkeeping `validate_decision` in `scripts/lib/reassessment.py` requires. The design is `docs/proposals/fix-loop.md` (The design, One round); the chat-driven verbs come before the tick-driven loop of card 201.

Attempt counting is the part the code forces a decision on. Today `validate_decision` reads the attempt limit from the card as it was at dispatch, refuses any change to it ("attempt limit changed"; and because `card_comparison` strips only the `Recovery attempt` line, a raised `Recovery attempts` line is refused even earlier as "card changed outside recovery metadata"), and refuses a repair past it ("implementation attempt cap reached"). P-20261130-5698 is the evidence that this guard costs work: on card 199 the operator raised the ceiling from three to five, and the proven repair 873f61d could not go straight to a verifier; it went through a requeue and a worker applying it as a patch. A fixer round counted as an implementation attempt would meet the same guard on any stage whose card was dispatched under the old default of three, which is every stage queued before 30 November 2026. So fixer rounds are counted on their own, bounded by their own limit, and do not touch the `Recovery attempt` line or trip that guard. The rule is in Constraints. P-20261130-5698 itself (accepting a raised limit for a chat's own repair) is not this card's and lands separately.

P-20261126-d113 and P-20261117-0d2e ask that a fixer show its reproduction, its sweep and its green run; card 200's prompt requires them, and this card refuses a `fixed` envelope that omits a failed criterion and carries the rest into `evidence.md`.

Decisions settled (recorded 30 November 2026):

1. Operator decision 2 in `docs/proposals/fix-loop.md`, two more dispatched roles: the operator answered on 30 November 2026, "Yes, add the fixer". The prose amendments (`CLAUDE.md` and the negative list) stay with card 203.
2. A fixer round never consumes a `Recovery attempt` and is never refused by the implementation attempt limit. Rounds are counted by the stage's `fixer_round` against the current card's `Recovery attempts` (10 when absent). This departs from the draft, which counted an accepted fixer repair as one implementation attempt.
3. `fix-collect` requires the repair claim to be current, in phase `fixing` and the caller's, as `fix` does.
4. The Recovery log validator stays as it is: each round appends its own `## Recovery log` section with one bullet and no heading inside it.
5. `fix-collect` exits 3 on `dispute` and `blocked` and journals `held`; with no valid envelope it exits 1 and journals `failed`.
6. A fixer's change that is refused, disputed or blocked is committed on a ref under the fixes namespace as evidence, and the run worktree is returned to the preserved commit with `git reset --hard`, never `git clean`.
7. Adding a role bumps the contract version in `docs/dispatch-contract.md` to 4, because the document says a change to what the roles owe each other does.

## Objective

`fix-collect` collects a fixer's work under the repair claim. A `fixed` envelope that covers every failed criterion becomes exactly one child commit of the preserved commit, authored by the fixer, with a `repair` decision and an appended Recovery log that `reassess` accepts, so a fresh verifier judges it. A candidate that touches the card, the test file or a frozen block, a dispute, a blocked result and a missing envelope leave the run branch, the worktree and the card as `fix` found them. The fixer's spend is accounted whatever the outcome. Nothing a fixer writes reaches the base branch without a fresh verifier verdict.

## Inputs (read these in your own context)

- `stage-cards/200-fixer-role.md` (what `fix` leaves on the stage)
- `docs/proposals/fix-loop.md` (The design)
- `scripts/phat-controller.sh` (`pc_reassessment`, `pc_card_append`, `pc_prefix_preserved`, `pc_rebrief`, the journal functions, `usage` and `main`)
- `scripts/lib/reassessment.py`
- `scripts/lib/repair_activity.py`
- `scripts/tick.sh` (`preserve_failed_work`, `force_add_card_deliverables`, `costlog_emit_worker`)
- `scripts/budget.sh` (`budget_account_tokens_from_dispatch`)
- `scripts/cost-log.sh` (`costlog_append`)
- The fix envelope schema card 200 adds, schemas/fix-envelope.json
- `docs/dispatch-contract.md`, `docs/observability.md`, `docs/cost-log.md`, `docs/tick-loop.md`, `MANUAL.md`, `bin/autometta`, `skills/autometta-escalations/SKILL.md`
- `scripts/reassessment-smoke.sh` and `scripts/preserve-failed-work-smoke.sh`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root. Deliverable 7 already exists in the dispatch base and its frozen block stays exactly as written.

1. `scripts/phat-controller.sh`, verb `fix-collect REPO STAGE`, in `main` and `usage`. Under the repo lock, with the repair claim current, in phase `fixing` and the caller's (the `require-owner` mode of card 200), it refuses with exit 3 and changes nothing while `fixer_pid` is alive. Otherwise it first accounts the fixer's spend, whatever the outcome: `budget_account_tokens_from_dispatch` on `state/logs/<stage-id>-fixer.log`, a `fixer` row through `costlog_append` (result `pass` for `fixed`, `partial` for `dispute`, `fail` for `blocked`, `stalled` when there is no valid envelope), `fixer_tokens` on the stage, and a copy of the log to `state/uat/<stage-id>/fix/<round>/fixer.log` so a later round cannot overwrite it. It then validates `state/fixers/<stage-id>.json` against `schemas/fix-envelope.json` and checks that its `stage_id`, `round` and `started_from` match the stage's id, `fixer_round` and preserved commit, that it was written after `fixer_started_at`, and, for `fixed`, that it has an entry for every criterion the verdict failed (compared as strings). A `fixed` envelope that fails these checks is refused like a candidate below. Outcomes:
   - `fixed`. Refuse if the worktree HEAD is no longer the preserved commit. Commit the non-state diff of the run worktree as exactly one child commit of the preserved commit, authored by the stage's `fixer_identity`, with the operator's hooks path pinned, through the commit core of Deliverable 3. That core never stages the state link, and never moves `wip_commit` or `wip_branch`, because `validate_decision` requires the candidate to differ from the preserved commit. Write `state/uat/<stage-id>/fix/<round>/evidence.md` from the envelope (each criterion's red, class, sweep and green) and `state/uat/<stage-id>/fix/<round>/decision.json` beside it: the form `recovery-plan` prints, with `route` set to `repair`, `candidate` set to the new commit, `fixer_round` set to the round, a `diagnosis` taken from the envelope and `evidence` naming the `evidence.md` path. Append to the primary card one `## Recovery log` section holding one bullet and no heading of any level inside it, giving the round, the dispatch time and base, the outcome, the preserved commit, its wip reference, the evidence path, the diagnosis and the repair commit. No line of the card changes: not `Recovery attempt` and not `Recovery attempts`. Then run `python3 scripts/lib/reassessment.py check` on the decision. When it refuses, restore the card bytes, pin the candidate on `refs/autometta/fixes/<stage-id>/refused-<round>`, return the worktree to the preserved commit with `git reset --hard`, never `git clean`, clear `fixer_pid` and exit 3 with the reason. When it accepts, commit the card in the primary checkout as one commit that changes only the card, clear `fixer_pid`, journal `acted`, and print the decision path and the `reassess` command to run. `fix-collect` never calls `reassess` and never changes `status`.
   - `dispute` and `blocked`. Commit nothing to the run branch and leave the card alone. Pin any change the fixer left on `refs/autometta/fixes/<stage-id>/held-<round>` (a child of the preserved commit) and return the worktree to the preserved commit as above. Print the envelope's claims and evidence or its reason, journal `held`, clear `fixer_pid` and exit 3.
   - No valid envelope after the fixer exited. Treat as `blocked`, name the log path, journal `failed`, clear `fixer_pid` and exit 1.
2. `scripts/lib/reassessment.py`: `validate_decision` recognises a fixer decision, one carrying `fixer_round`. For it: `fixer_round` must be an integer equal to the stage's `fixer_round` and no greater than the `Recovery attempts` line of the current card (10 when absent); the card's `Recovery attempt` line must read as in the previous card; the attempt-limit checks are not applied, and a change to the `Recovery attempts` line alone is not a change to the card; the record's `implementation_attempt` is the previous value and the record also carries `fixer_round`. Every other check applies as to a `repair` route: the candidate is one commit on the preserved commit, touches no state path, not the card and not the test file, changes no frozen block, the card changes only by an appended Recovery log, and the evidence is a stage UAT file. A decision without `fixer_round` validates exactly as today.
3. `scripts/tick.sh`: extract the stage-and-commit core of `preserve_failed_work` (the index backup, a reset of the state path in the index, the exclusion of the state path, `force_add_card_deliverables`, the commit with a given author, and the rollback) into a function that both `preserve_failed_work` and `fix-collect` call. `preserve_failed_work` keeps its behaviour, and `scripts/preserve-failed-work-smoke.sh` is its regression. This is the only edit to `scripts/tick.sh`.
4. `scripts/phat-controller.sh`: split `pc_card_append` into a lock-free write with its prefix check and a commit step, so `fix-collect`, which holds the lock, can use both. `rebrief` and `propose-amendment` keep their behaviour.
5. Docs. `docs/dispatch-contract.md`: the fixer role, its boundary (worker's family, sandbox and auth route; no git metadata; never the card or a frozen block), the repair claim, the round count and limit of Constraints, the attribution of a landed fixer commit (the fixer is the commit's author), and contract version 4 with its table row. `docs/observability.md`: the registry role `fixer`, the log path `state/logs/<stage-id>-fixer.log`, the envelope path `state/fixers/<stage-id>.json` and the lifecycle kinds `fixer_started` and `fixer_finished`. `docs/cost-log.md`: the `fixer` role value and the result mapping of Deliverable 1. `docs/tick-loop.md`: the two kinds in the lifecycle notices list. `MANUAL.md` and the verb list in `bin/autometta`: `fix` and `fix-collect`. `skills/autometta-escalations/SKILL.md`: one new row in the route table saying a bounded implementation repair may be handed to a fixer with `fix`, collected with `fix-collect` and verified through `reassess`; no other change to the skill, which card 203 rewrites.
6. `scripts/reassessment-smoke.sh`: no edit unless Deliverable 2 turns it red, and then only outside any frozen block, with the reason in the envelope.
7. `scripts/fix-collect-contract-smoke.sh`, the frozen test, authored by the orchestrator before dispatch. The worker makes it pass and does not edit its frozen block.
8. `schemas/state.yaml.json`: the stage's `reassessment` object gains `fixer_round` (integer, at least 1), which a fixer decision's record carries (Deliverable 2). No other schema change.

## Constraints

A fixer round is counted on the stage's `fixer_round` and nowhere else. It never changes the card's `Recovery attempt` or `Recovery attempts` line, never consumes an implementation attempt, and is never refused by "attempt limit changed", "implementation attempt cap reached" or a changed `Recovery attempts` line. Its limit is the current card's `Recovery attempts` (10 when absent), checked by `fix` (card 200) and again in `validate_decision` (Deliverable 2). A stage whose `Recovery attempt` equals `Recovery attempts`, or whose card was dispatched under a lower `Recovery attempts` line that has since been raised, may still have its fixer rounds collected and reassessed. A chat's own repair, a decision with no `fixer_round`, is checked exactly as today, cap included. The verifier attempt cap binds every round through `reassess`.

A fixer's work reaches the base branch only through a fresh verifier verdict: `fix-collect` leaves the stage `verifier_failed`, only `reassess` re-arms it, and `merge-awaiting` merges nothing that is not `completed` (card 199a).

A candidate that touches the card, the test file or a frozen block is refused by the repair-route checks of `validate_decision` and nothing lands. Because that refusal comes after a commit exists, `fix-collect` runs the check itself and rolls the worktree and the card back before it reports anything.

The card text `fix-collect` appends obeys `scripts/lib/reassessment.py`: the appended text starts with the `## Recovery log` heading and no `#` heading follows it inside the appendix. A second round appends a second such section.

The run worktree's state link is never staged, committed or removed. No verb runs `git clean`. `fix-collect` never moves `wip_commit` or `wip_branch`, moves the base branch only by the one card commit of Deliverable 1 (the Recovery log entry in the primary checkout), and never calls `reassess`. The tick's behaviour is unchanged: `preserve_failed_work` commits exactly what it commits today. Paths in committed material are repo-relative.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/fix-collect-contract-smoke.sh` and it exits 0. Baseline: red on 30 November 2026 at cd1190e (exit 1 in 14 seconds), with 14 of 15 cases failing as recorded under Contract test; rerun at 0f61f04 on 30 November 2026: exit 1 in 16 seconds, the same 14 of 15 failing, first `c-fixed`. The frozen test builds each subscriber as `fix` leaves it, with the fixer already exited, and drives the real verbs; only `f-two-rounds` starts fixers, through `fix` and a stub `op-fetch`. One case per assertion, runnable alone with `bash scripts/fix-collect-contract-smoke.sh <case>`:
   - `c-fixed`: a `fixed` envelope yields exactly one child commit of the preserved commit, authored by the fixer, holding only the deliverable and not the state link; `wip_commit` and `wip_branch` unmoved; a `repair` decision with `fixer_round` 1 and an `evidence.md` carrying the envelope; the card's lines unchanged and one Recovery log section with one bullet appended, committed in the primary checkout as one commit; `fixer_pid` cleared and the stage still `verifier_failed`; the decision path and the `reassess` command printed; and `reassess` with the decision arms the candidate.
   - `c-cap`: the same on a card at `Recovery attempt` 10 of 10, which stays at 10.
   - `c-raised`: the same on a card dispatched at `Recovery attempt` 3 of 3 whose `Recovery attempts` line was then raised to 10 (P-20261130-5698).
   - `c-plain`: a chat's own repair past the cap is still refused by `reassess` with "implementation attempt cap reached".
   - `d-frozen`, `d-card`: a candidate that edits the frozen block or the card is refused with exit 3, pinned on `refs/autometta/fixes/<stage-id>/refused-1`, and the worktree, the primary branch, the card and the status are as `fix` found them.
   - `e-dispute`, `e-blocked`: exit 3, the claim or reason printed, `held` journalled, the leftover change pinned under the fixes namespace, and nothing else moved.
   - `e-none`: an empty envelope file, so no valid envelope, exits 1, names the log, journals `failed` and moves nothing.
   - `g-account`: a `fixer` cost-log row with the outcome's result, a charge to `state/budget.json`, `fixer_tokens` and the log copied to the round directory.
   - `l-missing`, `l-round`: a `fixed` envelope missing a failed criterion, and one for another round, are refused and move nothing.
   - `r-live`, `r-claim`: a live fixer and another session's claim are refused with exit 3 and nothing committed.
   - `f-two-rounds`: two rounds on one stage, with a verifier FAIL through the tick between them, are each started, collected and reassessed; `fixer_round` ends at 2, the card holds two Recovery log sections and its `Recovery attempt` line is unchanged.
2. Both seats run the regressions and each exits 0, with `AUTOMETTA_HOME="$(mktemp -d)"` set (P-20261126-a2e5) and with `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH"` where the default `python3` lacks `jsonschema`. Baseline at 0f61f04 on 30 November 2026, each run alone: exit 0 for all but the one named below and two frozen tests of cards ahead in the chain, `bash scripts/fixer-role-contract-smoke.sh` (card 200) and `bash scripts/stacked-start-contract-smoke.sh` (card 206), red until those land. One is red on the base for a reason unrelated to this card and is not a criterion: `bash scripts/escalations-smoke.sh` (exit 1, first line `FAIL: 159-escalations-reach-the-operator: the scan changed process_repo's return code (got 0, expected 1)`, P-20261130-51de). The worker leaves it untouched and the verifier confirms it fails with the same first line as on the dispatch base. Cards ahead in the chain may change a regression's state; where one is red, the verifier compares it with the dispatch base, not with this record. The list: `bash scripts/fixer-role-contract-smoke.sh`, `bash scripts/reassessment-smoke.sh`, `bash scripts/preserve-failed-work-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/recovery-policy-smoke.sh`, `bash scripts/cost-log-smoke.sh`, `bash scripts/escalations-smoke.sh`, `bash scripts/requeue-reset-smoke.sh`, `bash scripts/failed-stage-not-awaiting-contract-smoke.sh`, `bash scripts/stacked-start-contract-smoke.sh` and `bash scripts/landing-rebase-smoke.sh`.
3. Verifier judgement, with fixtures of its own. Baseline: not applicable. The verifier checks each of these cases, which the frozen test does not reach, and fails the stage on any of them:
   - a `fixed` round whose fixer also left an untracked file outside the Deliverables and an ignored file: the untracked file is in the commit only if `preserve_failed_work` would commit it, and the ignored file survives a refusal (no `git clean`);
   - `preserve_failed_work`, driven through the tick on a FAIL, commits the same paths with the same author as on the dispatch base, shown on one fixture run on both trees;
   - `rebrief` on one fixture stage, run on both trees with the same brief, produces a card byte-identical to the dispatch base's and one commit with the same author and paths; and on a card whose prefix no longer matches it refuses with the same exit code as on the dispatch base;
   - the docs of Deliverable 5 state, for `fix-collect`, exit 0 on `fixed`, exit 3 on `dispute`, `blocked`, a live fixer and a stale claim, and exit 1 with no valid envelope, matching the code; and `docs/dispatch-contract.md` reads version 4 with a table row. Judged by reading the diff;
   - every path the run tree changes against the dispatch base lies within the files named in Deliverables.

   These cases are the whole of this criterion: the claim that nothing a fixer writes reaches the base without a fresh verdict is judged by the diff and these cases. Anything further the verifier finds is recorded in `additional_findings` as a proposed follow-up with its reproduction and does not fail the stage, unless it breaks one of these cases or criteria 1 and 2.

## Contract test

- **Test file:** `scripts/fix-collect-contract-smoke.sh`
- **Assertions digest:** `sha256:73ccfd41a3bf904b5c048468cc83ad958afe39570ce09630e7c51bd89e7184f4`
- **Oracle proof:** Stage 228 amendment approved by the operator on 3 December 2026. c-cap now refuses collection at attempt 10 of 10 without arming reassessment. Previous digest `sha256:c04a2fcf487170e41c642139025e4e962276ce7b541d24ffa6e84a402498786b`. Proved red at cd1190e and again at 0f61f04 (14 of 15 failing, first `c-fixed`, 16 seconds); 206 and 200 land ahead of this card and are expected to leave it red. Fifteen cases, each runnable alone or by its letter. The first failing assertion is `c-fixed`: `fix-collect exited 2 on a fixed envelope`, because `main` has no `fix-collect` verb and prints its usage. Every `c-`, `d-`, `e-`, `l-` and `r-` case fails the same way (exit 2, not 0, 1 or 3); `g-account` finds no `fixer` cost-log row; `f-two-rounds` fails at `fix refused round 1`, because card 200's `fix` is not in the base either. Green on the base, proving its fixture: `c-plain`, where `reassess` refuses a chat's own repair past the cap with "implementation attempt cap reached", which shows the fixture's episode, preservation ref, card and evidence reach the attempt check. A one-off probe on the same fixture, not kept, committed a fixer-authored child commit by hand, bumped `Recovery attempt` as today's repair route needs, appended a Recovery log section, wrote `evidence.md` and `decision.json` (with an extra `fixer_round` key) under `state/uat/<stage-id>/fix/1/`, and `reassess` armed it on the base: the decision shape, the nested evidence path and the appendix form `accepted` checks are ones the validator takes. No throwaway reference was built, under the operator's limit on preparation (`memory/feedback-card-preparation-cost.md`); two cases are unproven beyond red: `f-two-rounds`, which depends on card 200's `fix` and the tick's FAIL path after card 199a, and `g-account`, which expects the token count to be read from the stub log's Codex `tokens used` lines; either may need a harness correction on the first attempt.

## Out of scope

The `fix` verb, the spawn mode, the prompt, the envelope schema, the stage properties and the readers (card 200). P-20261130-5698's change for a chat's own repair. The tick-driven loop, its round ceiling and its allowance (card 201). The referee and any amendment of a frozen test (card 202). Rewriting the recovery skills, the negative list and `CLAUDE.md` (card 203). Changing the Recovery log validator. Starting a fixer from `stalled`. A real provider dispatch in either seat.

## Budget

- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 8M cache-inclusive tokens for one worker and verifier attempt. In this repo's cost log a GPT-6.2 Astra worker and Opus 5.5 verifier pair recorded 1.8M (card 178), 2.8M (175), 3.1M (176) and 3.5M (177); the fleet median for that pairing is 7.1M per landed stage. This card touches about twelve files, with its weight in one verb and the validator.

## Dispatch envelope

Worker writes `state/envelopes/200a-fix-collect.json`. Verifier writes `state/verifiers/200a-fix-collect.json`. The worker's envelope cites the output of the frozen test and of each regression in criterion 2, names the extracted commit function and the split of `pc_card_append`, and says whether `scripts/reassessment-smoke.sh` needed an edit and why.

## Family-specific notes

The Codex worker runs under workspace-write, which cannot write git metadata: it never commits, and the frozen test builds its commits, worktrees and refs in throwaway repos from the test's own process. The frozen test and the regressions write only under their own temporary directory, export a temporary `AUTOMETTA_HOME`, stub every agent and `op-fetch`, and need no network and no GUI. The Claude verifier runs outside the worker's sandbox and must not start a real fixer, worker or verifier.
