# Stage card 228: The fix-round ceiling counts the attempts already spent, and a reassessment can bind to an archived verdict

## Metadata

- **Authored:** 2026-12-03
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Original draft:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/228-fix-round-ceiling
- **Proposal:** P-20261202-a19f
- **Also closes:** P-20261202-8c20 (script half only; its skill half goes to the escalations and yolo guidance card)
- **Depends on:** 227-reaper-spares-fix-loop
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 3 December 2026 ("why dont we split model families like normal?"): cross-family pairing, Codex worker on the OpenAI subscription and Claude verifier, run from the autometta-batch clone. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work: this card changes the loop's admission arithmetic in `scripts/lib/reassessment.py`, the requeue reset and the reassessment binding together. Claude Opus 5.5 verifies because this card changes harness scripts, where the run-design default is a premium Claude verifier: a cheap tier that games a harness smoke games every later run.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, read-only shared review on 3 December 2026.

## Surfacing concern

**Ceiling (P-20261202-a19f, emergence-lab, stage 184-em-dash-sweep).** `fixer_round_limit` in `scripts/lib/reassessment.py` falls back to the whole `Recovery attempts` figure (default 10) and accepts `Fix rounds` only from 1 to 100, and `scripts/requeue-stage.sh` (about line 241) deletes `fixer_round`. A requeued stage on its last attempts can therefore open a loop of up to the whole allowance again. Stage 184 had used four of five attempts; the chat had to write `Fix rounds: 1`, which still allowed a sixth, because 0 is not a valid value. The ledger confirms the ceiling was the whole allowance: `state/uat/184-em-dash-sweep/attempts.jsonl` has `fix_loop_opened` with `rounds_limit: 5` on `Recovery attempts: 5`.

Operator decision, 3 December 2026 ("yes" to the recommendation): the default ceiling is the stage's `Recovery attempts` minus the worker attempts already spent, never below 0; 0 means no fix loop and a FAIL goes straight to escalation; an explicit `Fix rounds` line still sets the ceiling but is capped by the same remaining figure; the fixer round count survives a requeue.

**Archived verdict (P-20261202-8c20, script half, cat-herdr stage 18-main-row-actions, 2 December 2026).** The orchestrator committed a card amendment while fixer round 1 was running. The tick refused the round's reassessment (`stage 18 stalled: reassessment inputs or dispatch changed before dispatch`, the stall at `scripts/tick.sh` about line 1569) and closed the loop `fix-refused`. The episode had lost its live verifier report: `state/verifiers/18-main-row-actions.json` was gone and the episode's `report_sha256` was null. `autometta phat-controller reassess` then refused for a missing `verifier.json`, because `episode()` and the plan in `scripts/lib/reassessment.py` (lines 55 and 593) read `state/verifiers/<stage>.json` and fall back to an archive's `verifier.json` only when the archive for the current episode receipt already exists. The only recovery left was a full worker requeue, about 5M tokens, for a stage whose code already passed. The verdict still existed: `state/uat/18-main-row-actions/reassessments/<receipt>/verifier.json` and `verification-history/<sha>.json`.

**P-20261202-9f51 (stage 184, "fixer dispute closed as no-envelope"), read only, not carded.** By reading `scripts/lib/reassessment.py`, `schemas/fix-envelope.json` and the stage's ledger, the closure is not explained by these rules. Rounds 1 to 3 ran under a ceiling of 5, so neither the ceiling nor the requeue reset closed the loop (the closure at 05:28:49Z preceded the requeue at 08:03:26Z), and no verdict artefact was missing. The round 3 envelope in `emergence-lab:state/fixers/184-em-dash-sweep.json` has `status: dispute` and also carries a `criteria` array; `schemas/fix-envelope.json` makes `criteria` false for a dispute, so `inspect_fix_envelope` returned `status: missing`, `pc_fix_collect_locked` mapped that to outcome `none` (the ledger shows `result: stalled`, `outcome: none`), and `fix_loop_stop_reason` reported `no-envelope`. The dispute was lost by schema validation of a mixed fixed-and-dispute envelope. That stays with P-20261202-9f51 and is not in this card.

## Objective

A stage's fix loop can never spend more attempts than the card has left, and a reassessment whose live verdict artefact is gone binds to the verdict archived for that stage instead of refusing.

Definitions this card fixes, so no seat has to infer them:

- **Attempts spent.** The card's `Recovery attempt` figure (default 1 when absent, as `number` in `scripts/lib/reassessment.py` reads it): the current worker attempt counts as spent. **Attempts left** is `Recovery attempts` (default 10 when absent, as `fixer_round_limit` reads it today) minus `Recovery attempt`, and never below 0.
- **Ceiling.** With no `Fix rounds` line, the ceiling is attempts left. With a `Fix rounds` line (a whole number from 0 to 100), the ceiling is the smaller of that number and attempts left. A `Fix rounds` value outside 0 to 100, or not a whole number, is still invalid, with the message `invalid Fix rounds`. `fixer_round_limit` returns the ceiling, and `fix_loop_settings` stores it as `rounds_limit` as today.
- **Cumulative.** The ceiling applies to the stage's `fixer_round`, which counts every round across requeues, so the rounds already run reduce what a loop may still use (`rounds_limit` minus `fixer_round`, as `fix_loop_open` already computes). A worker attempt plus its fixer rounds therefore never exceeds `Recovery attempts` in total. `scripts/requeue-stage.sh` stops deleting `fixer_round`; it still deletes `fixer_pid`, `fixer_identity`, `fixer_started_at`, `fixer_tokens`, `fix_loop` and the rest of its list, and the fixer round directories and branches stay as they are.
- **Ceiling 0 means no loop.** When the ceiling is 0 the tick opens no loop for a FAIL, hands nothing to the referee and runs no fixer: the stage takes the ordinary `verifier_failed` path, counts one failure and escalates once. An explicit `Fix rounds: 0` and a card with no attempts left behave the same. `phat-controller fix` on such a stage refuses with the existing round-limit message.
- **Same ceiling everywhere.** Every place that checks a round against the limit uses the ceiling computed from the card: `fix_loop_settings`, the round validation in `validate_decision` (about line 313) and the plan's round check (about line 593). The card's `Recovery attempt` does not change while a loop runs (a fixer round leaves it alone), so the ceiling is the same at admission, at each round and at reassessment. If a card amendment lowers it mid-loop, the stored `rounds_limit` and the card disagree and the stricter of the two refuses a round.
- **Archived verdict.** When `state/verifiers/<stage>.json` does not exist and the stage row carries `reassessment.archive`, or the stage has a `state/uat/<stage>/reassessments/<receipt>/verifier.json` whose `decision.json` names the same `dispatch_base` and `preserved` commit as the episode being planned, `episode()` and the plan bind to that file: `report_sha256` is its digest, `verdict` in the plan is its repo-relative path, and the later digest checks (`verdict changed during diagnosis`, `archived FAIL has changed`) apply to it as they do to a live report. With two or more candidates the one from the most recent receipt directory (by the `decision.json` modification time) wins; with none the plan still reports a null digest and reassessment refuses; its diagnostic names the searched locations. A live report always takes precedence. Nothing is ever written to or removed from an archive by this fallback.
- **Reassess.** `autometta phat-controller reassess` and `recovery-plan` use the same binding, so the 18-main-row-actions shape (live report gone, archive present, card amended) plans and reassesses instead of refusing for a missing `verifier.json`. The tick's own refusal text for changed inputs (`reassessment inputs or dispatch changed before dispatch`) is unchanged.

## Inputs (read these in your own context)

- `scripts/lib/reassessment.py` (`field`, `number`, `loop_field`, `fixer_round_limit`, `fix_loop_settings`, `episode`, `receipt_path`, `validate_decision` near lines 268 to 335, `archive_episode`, `checked_archive`, the plan branch near lines 575 to 600)
- `scripts/requeue-stage.sh` (the state reset about line 225 to 260)
- `scripts/tick.sh` (`fix_loop_on_fail`, `fix_loop_open`, `fix_loop_stop_reason`, `fix_loop_referee_handoff`, `recovery_attempt_available`, the reassessment refusal about lines 1560 to 1570)
- `scripts/phat-controller.sh` (`pc_reassessment_locked` and the plan, reassess and `fix` verbs, `pc_fixer_dispatch_gate`)
- `scripts/lib/attempt_ledger.py` (the `Recovery attempts` read near line 241)
- `docs/tick-loop.md` (the `Fix rounds` paragraph near line 744), `docs/dispatch-contract.md` (lines 206 and 603)
- `scripts/fix-loop-contract-smoke.sh` (cases `(b)` and `(b-default)`), `scripts/loop-policy-docs-contract-smoke.sh`
- `scripts/fix-round-ceiling-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/lib/reassessment.py`: `fixer_round_limit` and its callers as defined (ceiling, 0 allowed, cumulative), and the archived-verdict binding in `episode()` and the plan.
2. `scripts/requeue-stage.sh`: `fixer_round` removed from the reset list.
3. `scripts/tick.sh`: `fix_loop_on_fail` treats a ceiling of 0 as no loop before it opens one or calls the referee hand-off (one failure counted, one escalation, nothing else); no other admission change.
4. `scripts/phat-controller.sh`: only what the archived-verdict binding needs in the plan and reassess verbs, and the `fix` refusal at ceiling 0.
5. `docs/tick-loop.md`: the `Fix rounds` paragraph states the new default, the 0 to 100 range, the cap and the cumulative count, and that a requeue keeps `fixer_round`; the reassessment paragraph states the archived-verdict fallback.
6. `docs/dispatch-contract.md`: lines 206 and 603 say the same default.
7. `scripts/fix-round-ceiling-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.
8. `scripts/fix-loop-contract-smoke.sh`: not edited by the worker. Its case `(b-default)` starts from `fixer_round: 9` on `Recovery attempts: 10`, which the old default allowed one more round and the new one does not; the orchestrator amends that case and the a-pass opening event ceiling of 9 in the same commit as the frozen test (operator yes, 3 December 2026), and the verifier treats the amended case as part of criterion 2.

9. `templates/stage-card.md`, `CLAUDE.md`, `skills/autometta-escalations/SKILL.md` and `skills/autometta-run-design/SKILL.md`: each place that states the `Fix rounds` default (today "default 10", or "10 when absent, falling back to Recovery attempts") states the new rule in the same place, and nothing else in those files changes. Card 225 edits `templates/stage-card.md` earlier in this serial batch; this card changes only the `Fix rounds` wording there, on top of 225's landed text. The wording must keep `scripts/loop-policy-docs-contract-smoke.sh` green unchanged: its template case needs `Fix rounds` and `10` in one sentence (for example, "a card with `Recovery attempts: 10` on its first attempt gets up to 9 rounds"), and its other cases need the terms they already find. That smoke is a regression in criterion 2.

## Constraints

No change to the fixer, the referee, the loop allowance, the stop reasons, `fix_loop.reason`'s closed set or the verifier attempt cap formula beyond the new `rounds_limit`. `Recovery attempts`, `Recovery attempt` and the fixer's log append rules are unchanged. A card with neither line behaves as `Recovery attempts: 10`, `Recovery attempt: 1`, a ceiling of 9. The archived-verdict fallback is read only. No new dependency. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative.

## Checks

- red: bash scripts/fix-round-ceiling-contract-smoke.sh
- red: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh && bash scripts/reassessment-smoke.sh

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/fix-round-ceiling-contract-smoke.sh` and it exits 0. Baseline: red on preparation revision `584e397`; see Oracle proof. The test runs the real `scripts/lib/reassessment.py`, `scripts/requeue-stage.sh`, `_process_repo_locked` and `autometta phat-controller` verbs against fixture subscribers and Git repositories in temporary directories, with stand-in worker, verifier and fixer spawns that start no agent. It asserts exactly these cases: (default) `fix-loop-settings` on cards with `Recovery attempts` and `Recovery attempt` of 10 and 1, 5 and 4, 5 and 5, 5 and 7, and neither line, returns ceilings 9, 1, 0, 0 and 9; (explicit) `Fix rounds: 3` on 10 and 1 gives 3, `Fix rounds: 8` on 5 and 4 gives 1, `Fix rounds: 0` on 10 and 1 gives 0, and `Fix rounds: 101`, `-1` and `two` are refused with `invalid Fix rounds`; (zero-no-loop) a FAIL with every failed criterion classed `implementation` on a stage whose ceiling is 0 opens no loop, starts no fixer and no referee, leaves the stage `verifier_failed` with one failure counted and one escalation, and the same FAIL at ceiling 1 opens the loop; (survives-requeue) `requeue-stage.sh` on a stage with `fixer_round: 3` leaves `fixer_round` at 3 and still clears `fixer_pid`, `fix_loop` and `reassessment`, and a loop opened afterwards at `Recovery attempts: 10`, `Recovery attempt: 2` stores `rounds_limit` 8 and allows exactly five more rounds; (round-checks-agree) the plan and `validate_decision` refuse round 9 at ceiling 8 and accept round 8; (archived-verdict) with `state/verifiers/<stage>.json` removed and an archive holding `verifier.json` for the same dispatch base and preserved commit, `recovery-plan` and `reassess` bind to the archive (`report_sha256` is its digest) and a changed archive is refused, while with no archive the refusal is unchanged; a live report takes precedence over an archive holding a different one. Anything further is recorded in `additional_findings` as a follow-up and does not fail this criterion.
2. Both seats run each listed regression offline and require exit 0: `bash scripts/fix-loop-contract-smoke.sh` (with the orchestrator's amended `(a-pass)` and `(b-default)`), `bash scripts/fix-loop-follow-ups-contract-smoke.sh`, `bash scripts/fixer-role-contract-smoke.sh`, `bash scripts/fixer-role-follow-ups-contract-smoke.sh`, `bash scripts/fix-collect-contract-smoke.sh`, `bash scripts/reassessment-smoke.sh`, `bash scripts/attempt-ledger-contract-smoke.sh`, `bash scripts/attempts-display-contract-smoke.sh`, `bash scripts/loop-policy-docs-contract-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/reap-fix-loop-contract-smoke.sh`. For each, use a fresh temporary user home and controller directory, set `PHAT_CONTROLLER_HOME` to that directory, unset `AUTOMETTA_HOME`, and set `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`. See the preparation regression receipt below.
3. Verifier judgement, from the Claude verifier seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) Reading the diff: every use of the round limit (`fix_loop_settings`, `validate_decision`, the plan check, `fix_loop_open`, `fix_loop_stop_reason`, the referee hand-off's round check) takes the one ceiling and none recomputes a default of its own. (b) The 0 path in `fix_loop_on_fail` runs before `fix_loop_open` and before any referee hand-off, and counts one failure through the ordinary path. (c) The archived-verdict fallback only reads, never copies over or deletes an archive, and a live report is checked first. (d) `docs/tick-loop.md` and `docs/dispatch-contract.md` say what the Definitions say, and `docs/tick-loop.md` still contains the phrases `loop-policy-docs-contract-smoke.sh` requires. (e) The Surfacing concern's answer about P-20261202-9f51 holds: the verifier reads `schemas/fix-envelope.json` and `inspect_fix_envelope` and records in `additional_findings` whether it agrees. (f) The diff edits no file outside the worker-owned Deliverables 1 to 6 and 9 and adds no em dash, banned word or absolute path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

**Preparation regression receipt.** Preparation baseline in the offline Codex workspace-write seat on `584e397`, with the approved preparatory test changes present: 8 green; red: `fix-loop-contract`, `attempts-display-contract`, `reap-fix-loop-contract`. The amended card 201 check rejects the old ceiling in a-pass and b-default. Card 207a rejects the old pane and web row. The stage 227 reaper oracle still sees an open loop reaped on the preparation base. Recheck 227 after it lands. Stage 231 owns the display change.

## Contract test

- **Test file:** `scripts/fix-round-ceiling-contract-smoke.sh`
- **Assertions digest:** `sha256:5fa1de6c6ba5879f9b6feff227b4cc5fc59b78c0b636715487d253047c3d4985`
- **Oracle proof:** Base `584e397` returned exit 1. The default settings returned 10 rounds on attempt 1 of 10, where the effective ceiling is 9.

**Supplement to the baseline.** The later authorised card 200 and 200a amendments are also red on the old implementation. a-own-limit admits a fixer at 10 of 10, k-readers loses the cumulative round, and c-cap accepts the exhausted round. All three pass against the isolated effective-ceiling and cumulative-requeue reference.

**Historical contract amendments.** The operator approved a-own-limit and k-readers in card 200 and c-cap in card 200a after an isolated arithmetic and requeue reference demonstrated the conflicts. These three cases, with a-pass and b-default in card 201, are amended by the orchestrator before dispatch. The worker edits none of them.

**Cold-read disposition.** Attempts spent is the approved card Recovery attempt, including a booked orchestrator repair. Verify its reconciliation under the existing recovery policy. The display ledger counts worker starts independently. Both recovery-plan and reassess must bind to the same archived FAIL; check its path and failed criteria in the returned plan. The no-archive control remains a refusal. Offline fixture definitions are pinned; zero-ceiling fix refusal is tested directly.

## Out of scope

- P-20261202-9f51: the mixed fixed-and-dispute envelope that the schema rejects, and the frozen diff-shape baseline on a fixer's start. Not carded here; the weekly review decides it.
- The skill half of P-20261202-8c20 (warn before amending a card while a fixer round is in flight): `skills/autometta-escalations/SKILL.md`, `skills/yolo/SKILL.md` and `scripts/phat-controller.sh` guidance go to the escalations and yolo guidance card.
- Any wording about `Fix rounds` beyond the default statement in the four files of Deliverable 9; `scripts/loop-policy-docs-contract-smoke.sh` is not edited.
- Card lint for a `Fix rounds` line above the attempts left.
- Refreshing the Homebrew install after landing; that is the operator's routine upgrade.

## Budget

- **Preparation allowance:** 10% of the combined one-attempt estimate, including the shared cold read.
- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 5M cache-inclusive tokens for one worker and verifier attempt: arithmetic and a validation range in one Python module, a one-line requeue change, a zero branch in `fix_loop_on_fail`, an archive fallback in the plan, two prose edits, and a verifier that runs the frozen test and eleven regressions.

## Dispatch envelope

Worker writes `state/envelopes/228-fix-round-ceiling.json`. Verifier writes `state/verifiers/228-fix-round-ceiling.json`. The worker cites the frozen test red before the change and green after it, and each regression in criterion 2. The verifier cites, for criterion 3 (a), each use of the round limit it read with its line.

## Family-specific notes

The Astra worker uses Codex workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`); the Claude verifier runs through `claude -p` outside the worker sandbox, and judges with the same offline commands. The frozen test runs offline without a GUI: temporary directories, fixture Git repositories and stand-in spawns only, and no assumption about a `claude -p` or `codex exec` ancestor.

## Referee ruling

Round 2 (amend).
Criteria: 2
Reason: Criterion 2 demands exit 0 from two regressions this card cannot turn green, and the referee reproduced both on the candidate and on the dispatch base. In `scripts/fixer-role-follow-ups-contract-smoke.sh` the cases `s-fresh` and `s-retry` build a card on `Recovery attempt` 3 of `Recovery attempts` 3 and need fixer round 1 collected there. This card's Definitions make that ceiling 0 and require `validate_decision` to refuse the round; `invalid fixer round` is the refusal the candidate gives, and the smoke exits 0 on the base. A copy of the smoke whose only change to a case is those two fixtures at attempt 2 of 3 passes all 16 cases on the candidate, so the ceiling is the sole cause and the collect, archive and resume path those cases cover works where an attempt is left. The operator approved the same reversal for card 200a's `c-cap`, which card 218 names beside `s-fresh`; the card 218 fixture was missed in preparation. `scripts/attempts-display-contract-smoke.sh` fails on `tui-stage` and `web-row` with the same lines on the base and on the candidate and passes its other nine cases on both; the candidate touches no display file, and this card's preparation receipt records the smoke red with stage 231 owning the display change. The amended reading keeps the other nine regressions at exit 0, tolerates only the two ceiling refusals in the card 218 smoke and then requires the attempt 2 of 3 copy to pass, and holds the display smoke to a case-by-case comparison with the base. No test file changes. Still owed outside this stage, for the operator: an orchestrator amendment of the card 218 fixture for `s-fresh` and `s-retry` (attempts left of at least 1, for example `fixture 2 3`) and of the card 218 Constraints sentence it rests on, because once this stage lands that frozen smoke is red on the base branch until then.
Previous digest: sha256:309bb67c9a7c45c78f080942848e7b8a74cc80bfb560919f1e91418a21891e71
Current digest: sha256:309bb67c9a7c45c78f080942848e7b8a74cc80bfb560919f1e91418a21891e71
Ruling: state/uat/228-fix-round-ceiling/referee/2/ruling.json
Criterion: 2
Reads now: Both seats run each listed regression offline and require exit 0: `bash scripts/fix-loop-contract-smoke.sh` (with the orchestrator's amended `(a-pass)` and `(b-default)`), `bash scripts/fix-loop-follow-ups-contract-smoke.sh`, `bash scripts/fixer-role-contract-smoke.sh`, `bash scripts/fixer-role-follow-ups-contract-smoke.sh`, `bash scripts/fix-collect-contract-smoke.sh`, `bash scripts/reassessment-smoke.sh`, `bash scripts/attempt-ledger-contract-smoke.sh`, `bash scripts/attempts-display-contract-smoke.sh`, `bash scripts/loop-policy-docs-contract-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/reap-fix-loop-contract-smoke.sh`. For each, use a fresh temporary user home and controller directory, set `PHAT_CONTROLLER_HOME` to that directory, unset `AUTOMETTA_HOME`, and set `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`. See the preparation regression receipt below.
Reads after: Both seats run each listed regression offline. These nine must exit 0: `bash scripts/fix-loop-contract-smoke.sh` (with the orchestrator's amended `(a-pass)` and `(b-default)`), `bash scripts/fix-loop-follow-ups-contract-smoke.sh`, `bash scripts/fixer-role-contract-smoke.sh`, `bash scripts/fix-collect-contract-smoke.sh`, `bash scripts/reassessment-smoke.sh`, `bash scripts/attempt-ledger-contract-smoke.sh`, `bash scripts/loop-policy-docs-contract-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/reap-fix-loop-contract-smoke.sh`. Two more are run the same way and judged as follows. `bash scripts/fixer-role-follow-ups-contract-smoke.sh` must exit 0, or exit 1 with one `FAIL:` line that names no case other than `s-fresh` and `s-retry`, in which `s-fresh` reports `invalid fixer round` and `s-retry` reports `could not collect fixture round`; both cases build a card on `Recovery attempt` 3 of `Recovery attempts` 3, where attempts left is 0 and the Definitions require round 1 to be refused. In that second outcome both seats also run a copy of that smoke against the candidate. The copy differs from the frozen file only in the two `fixture 3 3` calls of `case_s_fresh` and `case_s_retry`, which read `fixture 2 3` (attempts left 1), and, where the copy sits outside `scripts/`, in its `root=` assignment, which names the candidate worktree. The copy must exit 0 with its 16-case `PASS:` line. Any other failing case, any other reason for these two, or a failing copy fails this criterion. `bash scripts/attempts-display-contract-smoke.sh` must exit 0, or be judged case by case: each of its eleven cases (`tui-stage`, `tui-verifier-runs`, `tui-run`, `tui-narrow`, `tui-other`, `web-row`, `web-total`, `web-run`, `web-none`, `web-long`, `e2e`) is run alone, with the case name as the script's argument, on the dispatch base and on the candidate. A case may fail on the candidate only if it fails on the dispatch base with the same `FAIL:` line; a case that passes on the base and fails on the candidate, or fails with a different line, fails this criterion. Stage 231 owns the display change. For each run, use a fresh temporary user home and controller directory, set `PHAT_CONTROLLER_HOME` to that directory, unset `AUTOMETTA_HOME`, and set `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`. See the preparation regression receipt below.
The referee decided this reading and flagged it for the operator.

## Orchestrator amendment for stage 359

The fixture now starts from the attempt two commit and requires fixed collections for rounds 4 to 8 because refusals could previously exhaust the ceiling. The archive case supplies its own repair session so it runs without a chat identity.

- Previous digest `sha256:309bb67c9a7c45c78f080942848e7b8a74cc80bfb560919f1e91418a21891e71`
- Amended digest `sha256:d3d4be60a1c6bcaf8bd6ca89e0d03c15bd4a35c07afc793c89a1b7c22e6687c5`

### Amendment, 22 December 2026

Card 364 (P-20261222-b0ee, approved by the operator on 22 December 2026, "Approve non-policy, report after") refuses a requeue that would delete unpinned work. The `requeue_and_rounds` case now passes `--discard` alongside `--keep-budget` to requeue over unpinned work. It still proves that a requeue keeps `fixer_round` and clears the live fixer fields.

Digest before `sha256:d3d4be60a1c6bcaf8bd6ca89e0d03c15bd4a35c07afc793c89a1b7c22e6687c5`. Digest after `sha256:54a824c02e74acab1918a99305dd6328bf79eb6e69e2c0fc068ebd19ba3f503e`.

### Amendment, 23 December 2026

Card 436 (P-20261222-782d, approved on 23 December 2026 under the operator's words, "yes to the ten frozen blocks and 391 and approced all you list"). In `scripts/fix-round-ceiling-contract-smoke.sh`, the following assertions now print a distinct FAIL line and exit 1 when false. Bash 3.2 ignores the failure of bare tests under `set -e` in these positions.

- `[[ "$(field '.referee_pid // "none"')" == none && "$(count_event referee_started)" == 0 ]]`
- `[[ "$(field .fixer_round)" == 3 && "$(yq -o=json ' .stages[0]' "$yaml" | jq '[.fixer_pid,.fix_loop,.reassessment] | all(. == null)')" == true ]]`
- `[[ "$(yq -r '.stages[0].status' "$yaml")" == in_progress ]]`
- `[[ "$ran" == true ]]`

The conditions and expected values are unchanged.

Digest before `sha256:54a824c02e74acab1918a99305dd6328bf79eb6e69e2c0fc068ebd19ba3f503e`. Digest after `sha256:5fa1de6c6ba5879f9b6feff227b4cc5fc59b78c0b636715487d253047c3d4985`.
