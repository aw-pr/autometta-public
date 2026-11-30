# Stage card 199: A candidate that fails the contract check fails its attempt, not the repo

## Metadata

- **Authored:** 2026-11-30
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/199-contract-check-fails-attempt
- **Proposal:** P-20261126-ea6f
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 5
- **Recovery attempt:** 4
- **Depends on:** 198-verdict-failure-class
- **Dispatch:** serial
- **Pairing rationale:** `scripts/tick.sh` and `scripts/spawn-verifier.sh` are harness core, so the worker sits at the frontier-reasoning tier: Sonnet 5.5 workers landed one of seven harness cards in the 183 to 193 batch. Opus 5.5 at medium made both of 194's repairs correctly. GPT-6.2 Sol at high found real defects on the harness cards it verified in that batch (33 of 37 classified GPT-6.2 FAIL verdicts were implementation defects) and costs about a sixth of Astra for each verification. This departs from the default in `skills/autometta-weekly-review/SKILL.md` of a Claude verifier for harness cards, so the seat check under the Codex sandbox at card review decides it: if any acceptance command cannot run there, the pairing becomes a GPT-6.2 Sol worker under an Opus 5.5 verifier.
- **Open decisions:** none
- **Cold read:** Codex GPT-6.2 Sol, read-only, 30 November 2026, one read of cards 198, 199 and 199a together (179,307 tokens). Its material findings are folded in below. Seat check the same day: a Codex GPT-6.2 Sol session under workspace-write ran every acceptance command of the three cards (63,272 tokens); the results are recorded beside the criteria.

## Surfacing concern

On 26 November 2026 the worker for 191 attempt 2 added a smoke containing a literal contract BEGIN marker. `scripts/check-contract-test-gate.sh --verify-card` refused the run tree before the verifier started, `scripts/spawn-verifier.sh` exited 1, and the tick classed it as `dispatch-configuration-fault`: the stage stalled and the whole repo halted until the operator cleared it. The proposal that records it is P-20261126-ea6f ("Fail the attempt, not the repo, when the candidate fails the pre-dispatch contract check"); its evidence names `state/uat/191-one-card-check-at-lint-and-queue/attempt-2/contract-gate.txt`, the halt escalation `20261126T203857Z-autometta-run-halted` and `20261126T1722Z-autometta#25`.

The mechanism, as read from the code:

- `render_prompt` in `scripts/spawn-verifier.sh` (lines 83 to 123) ends with `python3 scripts/verify-sdk.py --contract-context <card>` (line 122), run from the run worktree. Its last command's status is the function's status.
- `contract_check_context` in `scripts/verify-sdk.py` (lines 410 to 451) runs `check-contract-test-gate.sh --verify-card <card>` and returns the checker's exit status. A checker that cannot be started, and a failed reassessment handoff, return 1 as well (lines 420 and 450). The `--contract-context` entry point (lines 711 to 714) exits with that status.
- When `render_prompt` fails, the spawn script prints the context and exits 1 before any agent starts (lines 627 to 631). `scripts/spawn-verifier-panel.sh` does the same at lines 426 to 430, and `scripts/spawn-verifier.sh` reaches it by `exec` at line 584 for a panel card.
- The tick reserves a verifier attempt (lines 4835 to 4841 of `scripts/tick.sh`), calls `spawn_verifier_for_stage` (line 4844, defined at 1465), and on any non-zero status calls `halt_dispatch_configuration_fault` (lines 4845 to 4851; defined at 748 to 786). That function returns the reserved attempt, sets the stage `stalled` with `stall_marker` `dispatch_configuration_fault:verifier`, and calls `budget_halt`. Nothing in the dispatch block reads which non-zero status it was.
- `templates/worker-prompt.md` (line 22) says the verifier "recomputes the block digest and fails the stage if the assertions moved", and `templates/verifier-prompt.md` (item 6) says missing or failing required evidence is an automatic `overall: FAIL`. Neither is what happens: no verifier starts, and the stage does not fail. It stalls and the repo halts.

13 of the fleet's 29 halts between 23 October and 30 November 2026 were `failure-cap` halts that an operator had to clear (`docs/proposals/fix-loop.md`, evidence section), and a halted repo stops independent cards too.

The fix loop in `docs/proposals/fix-loop.md` gives a fixer's candidate this treatment already: `reassess` refuses a repair that touches a frozen block before any verifier is armed, so it costs the round and nothing lands. This card gives a worker's first candidate the same treatment at the verifier's preflight. This card is the second of the batch in `stage-cards/PLAN.md` ("Fix loop batch 198-206"). It writes the `failure_class`, `defect_class` and `breaks` fields on a failed criterion that card 198 adds to `schemas/verifier.json`, which does not carry them today.

## Objective

When the required contract check refuses a candidate tree (a changed or duplicated frozen block, a digest that no longer matches the card, a contract marker in a changed file the card does not name), the stage records a FAIL verdict that names the check and its output, its work is preserved as for any FAIL, and the repo goes on running. A check that could not be run at all, or that the dispatch base tree fails too, is still a dispatch configuration fault.

## Inputs (read these in your own context)

- `scripts/check-contract-test-gate.sh` (all of it; do not change its rules)
- `scripts/verify-sdk.py` (`contract_check_context`, the `--contract-context` entry point, `build_variable_block`)
- `scripts/spawn-verifier.sh` (`render_prompt`, the refusal at the render call, the panel delegation)
- `scripts/spawn-verifier-panel.sh` (the contract context call)
- `scripts/tick.sh` (`halt_dispatch_configuration_fault`, the verifier dispatch block that follows `spawn_verifier_for_stage`, `_process_verifier_artefact`, `preserve_failed_work`, `consume_verifier_artefact`, `stamp_verifier_completion`, `guard_reassessment`, `pipeline_after_member_failure`)
- `scripts/phat-controller.sh` (line 805, the other caller of `--verify-card`)
- `schemas/verifier.json` and card 198's change to it
- `docs/tick-loop.md` (Dispatch configuration fault paragraph)
- `docs/dispatch-contract.md` (Contract tests, The gate)
- `docs/verifier-panel.md` (the foreground preflight paragraph)
- `templates/verifier-prompt.md` and `templates/worker-prompt.md`
- `docs/proposals/fix-loop.md` (Counting, and the fixer's limits)
- `scripts/usage-error-smoke.sh`, `scripts/gate-smoke.sh`, `scripts/gate-consistency-smoke.sh`, `scripts/contract-optout-smoke.sh`, `scripts/preserve-failed-work-smoke.sh`, `scripts/named-verifier-contract-smoke.sh`, `tests/contract-gate-smoke.sh`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/spawn-verifier.sh` and `scripts/spawn-verifier-panel.sh`: a distinct exit status for "the candidate tree failed the required contract check", separate from every other reason the spawn can fail. Each script keeps printing the context and its log line as today, and exits with the new status only when the check reports a candidate-only refusal. The new status is 65 (EX_DATAERR), a status no script in `scripts/` uses today: the spawn scripts otherwise exit 0 or 1, the gate exits 0, 1 or 2, and `scripts/verify-sdk.py` main returns 0, 1 or 3. A refusal is candidate-only when the same checker, run against a detached copy of the stage's recorded `dispatch_base_tip`, passes that tree. A refusal that the base tree shares, or a checker that cannot run in either tree, is a configuration fault and keeps today's exit 1. A reassessment handoff failure with the checker at 0 is never a candidate refusal. The panel script's status must also survive the `exec` in `scripts/spawn-verifier.sh`. The line is drawn one way only. The unchanged checker is run against the candidate tree exactly as today, and, when it refuses, once more with the same card path against a detached copy of the stage's recorded `dispatch_base_tip`. The new status is returned only when the candidate run refused and the base run passed (the checker's exit 0 or 2). Every other combination keeps exit 1 and today's halt: a base run that refuses, a checker that cannot start or cannot read its inputs in either tree, a stage with no recorded `dispatch_base_tip`, and a reassessment handoff failure, which wins over a refusal.
2. `scripts/tick.sh`: the tick names the status once, as a constant. On that status the tick writes a schema-valid verifier artefact for the stage at `state/verifiers/<stage-id>.json`. Its identity names the tick's contract gate. It carries one FAIL criterion, recorded as card 198 decides a failed required check is recorded (one extra criteria entry numbered after the card's last acceptance criterion), whose evidence holds the checker command, its exit status, the checked path, and the declared and actual digests (or the checker's own refusal text where the checker prints none). It sets `failure_class: implementation`, a `defect_class` and `breaks` naming the Contract test, using the fields card 198 adds. The tick then takes the ordinary FAIL path: work preserved and pinned on its `wip/` ref, status `verifier_failed`, `current_stage` cleared, the reserved verifier attempt returned, the pipeline pair resolved as for any FAIL, no stall marker and no halt. No verifier agent is started and no verifier tokens are recorded. A spawn that fails with any other status goes to `halt_dispatch_configuration_fault` exactly as today. The tick stamps verifier completion and records the recovery observation as it does for any FAIL verdict, and the evidence carries the checker's exit status. The stage is then an ordinary `verifier_failed` stage: `reassess` and requeue treat it as they treat any other. "No halt" means no `dispatch-configuration-fault` halt; the failure counts once towards the failure cap like any FAIL.
3. `scripts/verify-sdk.py`: the base-tree run lives in `--contract-context`, which both spawn scripts already call, behind an optional base-tip argument. With it, a refusal of the candidate tree is followed by the same checker in a detached copy of that commit, and the entry point exits 65 only when that copy passes. A caller that passes no base tip sees today's behaviour. `contract_check_context` and the text it prints are unchanged for every existing caller.
4. `docs/tick-loop.md` (Dispatch configuration fault paragraph) and `docs/dispatch-contract.md` (Contract tests, The gate and the verifier's bullet under Separation of powers) say what now happens. `docs/verifier-panel.md` (the foreground preflight paragraph) says the contract check is no longer a configuration fault when the candidate caused it. `templates/verifier-prompt.md` (item 6) and `templates/worker-prompt.md` (line 22) are reworded so that their statements about a changed frozen block are true: the stage fails its attempt before the verifier starts, with the checker's output as the verdict.
5. `scripts/contract-check-fails-attempt-contract-smoke.sh`: the frozen test, authored by the orchestrator before dispatch. It is already in the dispatch base. The worker makes it pass and does not edit its frozen block.

## Constraints

The rules of `scripts/check-contract-test-gate.sh` are not changed. A spawn that fails for any other reason behaves exactly as today, including the halt and the returned attempt: a missing `yq` or `op-fetch`, a failed auth-route resolver, a missing panel script, a failed render, an unreadable work tree, and a checker that cannot run in either tree. A card or base tree that fails the check before any worker changed anything is still a configuration fault. A stage that carries a `reassessment` record keeps today's halt when its candidate fails the check, because its candidate already passed this same check when `scripts/phat-controller.sh` reassessed it (line 805), so a refusal now is not the candidate's. (`guard_reassessment` in its consume phase would also stall such a stage, whose verifier attempts would no longer be above the recorded floor once the reserved attempt is returned.)

The failure counts as any FAIL counts today: `budget_record_failure` runs once and `consecutive_failures` moves by one, and this card does not change that. Pipeline-pair behaviour on a head or tail FAIL is as today. The new path reuses the FAIL handling in `_process_verifier_artefact` and the post-artefact steps in `consume_verifier_artefact` by factoring out the FAIL half of the latter; it does not copy them. It books no tokens and writes no cost-log line for a verifier that never ran. It must not read `state/logs/<stage-id>-verifier.log`: `budget_account_tokens_from_dispatch` falls back to that log, which on a second attempt still holds the first verifier's usage, so reusing `consume_verifier_artefact` whole would charge those tokens again.

Any temporary checkout the base-tree run needs is removed on every exit path, is never left registered as a worktree, and never touches the run worktree, its `state` link or the index. The run worktree's state link is never staged, committed or removed. No conflict is resolved headlessly. Paths in committed material are repo-relative. The SDK transports are unchanged beyond passing the status through: `build_variable_block` keeps raising on a failed check.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/contract-check-fails-attempt-contract-smoke.sh` and it exits 0. Baseline: red, exit 1 in 6 seconds, on 30 November 2026 at e9b0a7e: case (a) fails first because the stage stalls with `dispatch_configuration_fault:verifier` and the repo halts; (b) and (f) fail the same way; (c), (d), (e) and (g) pass when run alone. The frozen test asserts, each case driven through the real tick against a throwaway repo with stub agents:
   - (a) A candidate that changes a frozen assertion ends `verifier_failed` with a schema-valid artefact naming the check, a pinned `wip/` ref, no halt in the budget file, and the next pending stage dispatching on a later fire.
   - (b) A candidate that adds a second BEGIN marker, the 191 case, ends the same way.
   - (c) A check that cannot run still halts with `dispatch-configuration-fault` and returns the attempt. The concrete condition is a checker that cannot be started: the throwaway tree's copy of `scripts/check-contract-test-gate.sh` is not executable, which `contract_check_context` meets as an `OSError` and reports as exit 1 in both trees.
   - (d) A base tree that fails the check halts as today: the card's recorded digest does not match the test at the dispatch base, with no candidate change.
   - (e) A clean candidate reaches its verifier as today.
   - (f) No verifier agent starts and no verifier tokens are recorded in cases (a) and (b).
   - (g) A stage that carries a valid `reassessment` record, whose candidate fails the check while its dispatch base tree passes it, still halts with `dispatch-configuration-fault` and returns the attempt, as today.
2. Both seats run the eight regressions below and each exits 0. `scripts/gate-smoke.sh` and `scripts/escalations-smoke.sh` are red on the base for reasons that are not this card's (P-20261130-51de) and are not criteria: `gate-smoke.sh` keeps the real DNS preflight in its dispatch path, so a seat without a network cannot even show that it fails for the base's reason. The worker leaves both files untouched and the verifier confirms that with `git diff`. Baselines on 30 November 2026 at e9b0a7e, each run serially with a fresh `AUTOMETTA_HOME`; the eight also exit 0 in the Codex verifier's seat (seat check the same day):
   - `bash scripts/usage-error-smoke.sh`: exit 0, 1 second.
   - `bash scripts/gate-smoke.sh`: exit 1, 6 seconds, twice (once in the batch, once alone), and exit 1 on a clean clone of e9b0a7e: unchanged from the base and unrelated to this card. Its dependency-gate and queue-empty sections find no stage dispatched ("the next eligible stage is dispatched (expected 62-next-eligible-stage, got null)"); its contract-gate section passes.
   - `bash scripts/gate-consistency-smoke.sh`: exit 0, 1 second.
   - `bash scripts/contract-optout-smoke.sh`: exit 0, 2 seconds.
   - `bash scripts/preserve-failed-work-smoke.sh`: exit 0, 11 seconds.
   - `bash scripts/escalations-smoke.sh`: exit 1, 3 seconds, twice, and exit 1 on a clean clone of e9b0a7e: unchanged from the base and unrelated to this card ("159-escalations-reach-the-operator: the scan changed process_repo's return code (got 0, expected 1)"). It passes at 6454348 and fails from 0263218.
   - `bash scripts/pipeline-pair-smoke.sh`: exit 0, 32 seconds.
   - `bash scripts/reassessment-smoke.sh`: exit 0, 29 seconds.
   - `bash tests/contract-gate-smoke.sh`: exit 0, 2 seconds.
   - `bash scripts/named-verifier-contract-smoke.sh`, which this card adds to the list because it drives both spawn scripts and the SDK context through the same refusals: exit 0, 2 seconds.

   All of them exist. Run them with `AUTOMETTA_HOME="$(mktemp -d)"`, because not every one isolates the controller home itself (`scripts/escalations-smoke.sh` and `scripts/reassessment-smoke.sh` export their own; `scripts/usage-error-smoke.sh` sets `PHAT_CONTROLLER_HOME`; the others set neither; P-20261126-a2e5). The frozen test needs a Python with `jsonschema` and `yaml`, and `jq` and `yq` on `PATH`.
3. Verifier judgement, with fixtures of its own. Baseline: not applicable. Reading the changed dispatch block in `scripts/tick.sh`, the verifier confirms that no path other than the named status reaches the new verdict and that every other spawn failure still reaches `halt_dispatch_configuration_fault`. The frozen test does not reach the following, so the verifier drives each and fails the stage on any of them:
   - (a) The spawn scripts exit with exactly 65 for a candidate-only refusal, and the tick names that value once.
   - (b) With the base branch moved after the worker's dispatch, the classification still uses the stage's recorded `dispatch_base_tip`, not today's tip.
   - (c) A contract marker in a changed file the worker's tree has committed is treated as an untracked one is in case (b) of the frozen test.
   - (d) A checker that fails to run in the candidate tree only (for example an unreadable input) still halts, and so does a checker that passes where the reassessment handoff then fails.
   - (e) A stage with no recorded `dispatch_base_tip` still halts.
   - (f) The verdict's evidence carries the checker's real exit status and output, completion is stamped and the recovery observation recorded, and the stale verifier log is neither read nor altered.
   - (g) A pipeline head, and a pipeline tail, whose candidate fails the check resolve their pair as any FAIL does.
   - (h) The new path behaves the same with `errexit` active, as the tick runs in production; the frozen test fires the tick under `|| true`.
   It also confirms that the docs and templates named in Deliverable 4 agree with the code.

## Contract test

- **Test file:** `scripts/contract-check-fails-attempt-contract-smoke.sh`
- **Assertions digest:** `sha256:2655388f34543504c5ded41ddf4607feb8cd16ef09374d7feeb923eeb98a2bc3`
- **Oracle proof:** Red on the base (e9b0a7e, 30 November 2026). Case (a) fails first: "the stage ended 'stalled' (stall marker 'dispatch_configuration_fault:verifier', halt 'dispatch-configuration-fault'), want verifier_failed", because the tick halts on every spawn failure. Cases (b) (a panel card, so the refusal crosses the `exec` into `scripts/spawn-verifier-panel.sh`) and (f) fail on the same assertion. Cases (c), (d), (e) and (g), run alone (`bash scripts/contract-check-fails-attempt-contract-smoke.sh c d e g`), pass in 18 seconds for the intended reasons: the checker is refused with `Permission denied` in both trees, the named oracle's digest mismatches at the dispatch base, a clean candidate's stub verifier starts, and a valid reassessment handoff renders while the named oracle is refused. Each case first proves its premise with the checker itself: (a), (b) and (g) are refused in the run worktree and pass in a detached clone of `dispatch_base_tip`, and (d) is refused in both. No reference was built, because it would be most of the worker's job. Instead each assertion of (a), (b) and (f) was reviewed against the Deliverables, the ordinary verifier FAIL path was driven through the same fixture to show the repo-continues assertions can be met (`verifier_failed`, the `wip/` ref, `consecutive_failures` 1, two registered worktrees, an empty `TMPDIR`, the next stage dispatched on a later fire), and the schema check was shown to accept a legacy FAIL artefact and to reject the three card 198 fields under today's `schemas/verifier.json`. The schema assertion therefore passes only once card 198 has landed. A single case takes about 6 seconds; a full green run is expected to take under a minute.

## Out of scope

- Any routing or fix loop (cards 200 to 202).
- The meaning of the failure cap, and any change to `consecutive_failures`.
- The gate's own rules.
- The SDK transports beyond passing the status through, including the second contract check `build_variable_block` makes inside a running SDK verifier (`scripts/verify-sdk.py`, lines 465 to 470).
- Counting the new failure differently from any other FAIL.
- A pre-commit hook that refuses the preservation commit. Where an operator's hook runs the staged contract gate it can refuse the very change this card fails, and the work then stays in the standing worktree unpinned, as it does for any FAIL today. The verdict is still written. Pinning past such a hook is a separate change.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 90 minutes
- **Spend basis:** 12M cache-inclusive tokens for one worker and verifier attempt, against card 195's 7.0M and 9.6M repair attempts on the same file, and allowing for the eight fixtures criterion 3 asks the verifier to drive: the oracle's author took about half an hour to build seven such cases.

## Recovery log

Attempt 1 started at 12:16:16 UTC on 30 November 2026 from `752c97d`. The Opus 5.5 worker reported pass at 12:39. The independent GPT-6.2 Sol verifier failed criterion 3 at 12:45:53, with three further entries for the constraint and the two parts of Deliverable 2 that the same fixtures broke; criteria 1 and 2 passed in both seats. Every failed entry is classed `implementation`. The tick preserved `wip/199-contract-check-fails-attempt-attempt-1` at `d11e089843d80e27df986c246e3a2f4c3170d2b8`. The card, envelope, verdict and both logs are checksummed in `state/uat/199-contract-check-fails-attempt/attempt-1/`. The pair used 10,098,182 cache-inclusive tokens (worker 7,671,376, verifier 2,426,806) against the 12M basis. Diagnosis: four bounded defects, set out in the re-brief below. No requirement, threshold or frozen assertion changed. Next attempt: 2 of 3.

## Re-brief for attempt 2

Apply the preserved change as a patch onto the dispatch base: `git diff d11e0898^ d11e0898 -- . ':(exclude)*.pyc' | git apply`. Do not check out whole files, and leave the compiled Python files out: the preserved commit holds eight of them under `scripts/__pycache__` and `scripts/lib/__pycache__`, which the preservation step force-added because Deliverable 1 names the `scripts/` directory. Keep this card and the frozen test from the dispatch base. Everything else the verdict checked passed: confine changes and new regressions to the four defects below. Reproduce each one red before its fix and green after it, and cite both outputs in the envelope; an envelope without them is incomplete. Line numbers refer to attempt 1's patched tree.

Each defect is named by its class. The verifier will look for other members of the class, so fix the class and not the one fixture.

1. **A checker run that did not evaluate the candidate is not a refusal.** Two reproductions. (a) A file carrying a contract marker is readable at the dispatch base and mode 000 in the candidate tree only. The checker drops the read error and reports that the file does not exist, exit 1, every line prefixed `contract-gate: ` (`scripts/check-contract-test-gate.sh:320-323`). `_is_refusal` accepts it on the prefix alone (`scripts/verify-sdk.py:437-446`), the base tree passes, and the stage ends `verifier_failed` with no halt. Criterion 3(d) says an input the checker cannot read in the candidate tree only still halts. (b) A `git diff` that fails with status 65 inside the candidate run only: the entry point returns the checker's own status unchanged (`return receipt, code`, `scripts/verify-sdk.py:509-521`), the spawn scripts and the tick read 65 as the classified refusal, and no base run was made. Required: status 65 leaves `--contract-context` by one path only, the one that has seen the candidate run refuse and the base run pass. Any other checker status, from either tree, is a fault and exits 1. Before a refusal is treated as the candidate's, establish that the checker could read what it reads in the candidate tree (the card, the named test, and each changed or untracked file it inspects); an input that exists and cannot be read is a fault. The checker's rules and its text do not change. Sweep the class: an unreadable file, an unreadable directory, git failing inside the checker with any status, a checker ended by a signal, a refusal line followed by a crash, and the same faults in the base run.
2. **Work that is already committed is still work to pin.** A candidate whose change sits entirely in commits on the run branch, with a clean tree, fails the check; `preserve_failed_work` logs "clean worktree, nothing to preserve" and records no `wip_commit` (`scripts/tick.sh:2832-2836`); `requeue-stage.sh --keep-budget` then deletes the run branch, the only ref that held the candidate (`scripts/requeue-stage.sh:195-198`). Deliverable 2 says the work is "preserved and pinned on its wip/ ref", and criterion 3(c) treats a committed marker as an untracked one is treated. The orchestrator's reading, recorded here: a clean tree whose run-branch tip is on neither the base nor an existing `wip/` ref is pinned at that tip, with `wip_commit` and `wip_branch` recorded, on the shared preservation path, so an ordinary FAIL gains the same protection. A clean tree with nothing ahead of the base still pins nothing. `scripts/preserve-failed-work-smoke.sh` stays green and `scripts/retry-after-reap-smoke.sh` stays untouched.
3. **A verdict the tick wrote is a verdict `reassess` can work from.** After a first contract-check FAIL the reserved attempt is returned, so `verifier_attempts` is 0, as the frozen test requires. `recovery-plan` then reports three attempts left, and `reassess` refuses the same stage with "verifier attempt cap reached", because its guard needs a positive count (`scripts/lib/reassessment.py:271-284`, the `require` on `verifier_attempts`). Deliverable 2 says `reassess` treats the stage as any other. Required: a `verifier_failed` stage with a matching FAIL receipt and no consumed verifier attempt is admitted while attempts remain, the plan and the guard agree, and the arm, dispatch and consume phases of `guard_reassessment` work from a floor of 0. `scripts/lib/reassessment.py` is added to this card's deliverables for that change and no other. Drive it end to end in a fixture: contract-check FAIL, a repair child commit that removes the offence, `reassess` accepted, a verifier dispatched, PASS landed. A stage that already carries a `reassessment` record still halts when its candidate fails the check, as the Constraints say.
4. **The docs say what the code does.** `docs/tick-loop.md` (the Dispatch configuration fault paragraph, line 424 of the patched tree) overstates the protection against an unreadable input. Make it match the code once defect 1 is fixed.

Both seats run the frozen test and the eight regressions of criterion 2 again, each with a disposable `AUTOMETTA_HOME`, and `bash scripts/reassessment-smoke.sh` after the change to `scripts/lib/reassessment.py`. The independent verifier repeats all four reproductions with fresh disposable fixtures, tries at least two further members of the class in defect 1, drives the fixture in defect 3 end to end, spot-checks the fixtures of criterion 3 that passed on attempt 1, and confirms that no compiled Python file is in the candidate's diff.

## Dispatch envelope

Worker writes `state/envelopes/199-contract-check-fails-attempt.json`. Verifier writes `state/verifiers/199-contract-check-fails-attempt.json`. The worker cites the output of the frozen test, red before the change and green after it, and of each regression in criterion 2. An envelope without them is incomplete.

## Family-specific notes

The Codex verifier runs under workspace-write. The frozen test and the regressions write only under their own temporary directory and export a temporary `AUTOMETTA_HOME`, so they touch no live controller state. They need no network and no GUI. The frozen test starts no real agent: its stub agents record that they were or were not started. A base-tree run that needs a temporary checkout creates it under the test's own temporary directory.

## Recovery log

Attempt 2 started at 12:51:49 UTC on 30 November 2026 from `12f21bd`. The Opus 5.5 worker reported pass at 13:20:47. The independent GPT-6.2 Sol verifier failed criterion 3 at 13:27:43, with two further entries for the constraint and the part of Deliverable 1 its fixtures broke; criteria 1 and 2 passed in both seats. Defects 2 and 3 of the attempt 2 re-brief are fixed and the verifier drove both end to end: a committed-only candidate is pinned and survives a requeue, and `reassess` arms from a tick-written FAIL at a floor of 0, dispatches a verifier and lands its PASS. Defect 1 is not fixed. The tick preserved `wip/199-contract-check-fails-attempt-attempt-2` at `0fd589415a577855bd2a85540452cda981524c4f`. The card, envelope, verdict and both logs are checksummed in `state/uat/199-contract-check-fails-attempt/attempt-2/`. The pair used 13,231,566 cache-inclusive tokens (worker 9,973,372, verifier 3,258,194) against the 12M basis.

Diagnosis. Attempt 2 added a probe, `_unreadable_inputs` in `scripts/verify-sdk.py`, that re-derives which files the checker read, so that a fault the checker conceals is not taken for a refusal. The verifier broke it three ways. An unreadable marker-owner file that git ignores, named before BEGIN on its marker line, is one the probe does not look for, and the attempt failed where criterion 3(d) wants a halt. A `git rev-parse` that fails inside the candidate run is turned by the checker into its own exit-1 message, which no probe can see, with the same result. And a genuine digest refusal halted the repo because the probe opened an unrelated untracked file it could not read, which breaks Deliverable 1. The cause is in this card and not in the code. Criterion 3(d) and defect 1 of the attempt 2 re-brief ask the dispatcher to tell a refusal from a fault that the checker itself reports as a refusal, while the Constraints forbid changing the checker, which drops read errors (`scripts/check-contract-test-gate.sh`, the owner read) and recasts a failed git call as its own message. Nothing outside the checker can list what it read without re-implementing it, and two verdicts in a row each found a new member of that class.

Amendment, 30 November 2026, made by the orchestrator under the operator's instruction for this run to decide and flag a change of meaning. Where this entry and the body of the card differ, this entry governs. Listed for the operator's review at hand-back.

Old, criterion 3(d): "A checker that fails to run in the candidate tree only (for example an unreadable input) still halts, and so does a checker that passes where the reassessment handoff then fails." Old, Deliverable 1, among the combinations that keep exit 1: "a checker that cannot start or cannot read its inputs in either tree". Old, attempt 2 re-brief, defect 1: "Before a refusal is treated as the candidate's, establish that the checker could read what it reads in the candidate tree".

New, replacing all three. The line is the checker's own verdict. A refusal is the candidate's, and the spawn exits 65, exactly when the unchanged checker, run in the candidate tree, starts, exits 1 and writes nothing to standard error but its own `contract-gate:` lines, and the same checker, run in a detached copy of the stage's recorded `dispatch_base_tip`, starts, exits 0 or 2 and writes nothing to standard error but its own lines. Every other outcome, in either tree, is a configuration fault and keeps exit 1 and today's halt: a checker that cannot be started, an exit status other than 0, 1 or 2, a checker ended by a signal, any standard-error line that is not the checker's own (an unreadable named test is one, because the checker lets that error through), a base run that refuses, no detached base copy, and a reassessment handoff failure, which still wins over a refusal. The dispatcher does not probe the tree to second-guess the checker. A fault that the checker itself reports as a refusal is therefore the candidate's refusal when the base tree passes: the attempt fails with the checker's output as its verdict and the repo runs on.

What this narrows. Two cases that criterion 3(d) as written wanted halted now fail the attempt and leave the repo running: an input the checker cannot read and reports as absent, in the candidate tree only, and a git call that fails inside the candidate run only and that the checker reports as its own message. Why that is acceptable: the base tree passing shows the fault belongs to the candidate tree; a wrong call costs one FAIL whose evidence is the checker's own output, with the work pinned; and since this attempt `reassess` can work from such a verdict, so a chat can hand the same candidate to a verifier again once the fault has passed. The frozen test is unchanged at `sha256:2655388f34543504c5ded41ddf4607feb8cd16ef09374d7feeb923eeb98a2bc3`: its cases (c), (d) and (g) keep their halts under the new line. Nothing else in the card changes.

Repair, attempt 3 of 3. One child commit on the preserved revision, `0cb031e7f7dadd641145fead5b9f86259d818e89`, removes the probe and every use of it from `scripts/verify-sdk.py` and corrects the sentence in `docs/tick-loop.md` that overstated the protection. It touches no card, no frozen block and no file under `state`. Reproductions before and after, the controls that still halt, the frozen test and the nine regressions are indexed in `state/uat/199-contract-check-fails-attempt/repair-3-evidence.txt`. The candidate goes to a fresh independent verifier through `reassess`. That verifier judges criterion 3(d), Deliverable 1 and the Constraints by the amended line above, repeats the reproductions with fixtures of its own, and spot-checks the fixtures of criterion 3 that passed on attempts 1 and 2.

## Re-brief for attempt 3

The repair named in the last Recovery log entry could not go through `reassess`: its guard reads every changed file for frozen-block markers and stops on the preserved attempt 2 copy of `scripts/verify-sdk.py`, which holds the BEGIN marker as a regular-expression literal inside the probe that the repair removes. So this attempt is a worker dispatch that carries the same reviewed change. It is the third and last attempt.

Apply the whole candidate as one patch onto the dispatch base: `git diff 12f21bd0572d28b9d066a678072867d104cc5470 0cb031e7f7dadd641145fead5b9f86259d818e89 | git apply`. That is attempt 2's work plus the repair. Do not check out whole files, and change nothing beyond the patch: no further clean-up, no new probe, no edit to the checker, this card or the frozen test. If the patch does not apply cleanly, stop and say so in the envelope with status `fail`.

The rule the patched tree implements is the amended line in the last Recovery log entry, and it governs over criterion 3(d), Deliverable 1 and defect 1 of the attempt 2 re-brief wherever they differ. After the patch `scripts/verify-sdk.py` holds no `_unreadable_inputs` and no contract marker literal.

Run the frozen test and the eight regressions of criterion 2, and `bash scripts/reassessment-smoke.sh`, each with a disposable `AUTOMETTA_HOME`, and cite each output in the envelope. Then show three things with a throwaway fixture and cite them: a genuine digest refusal beside an unrelated unreadable untracked file returns 65; a checker that itself exits 65 returns 1; a named test that cannot be read in the candidate tree returns 1.

The independent verifier reads `state/uat/199-contract-check-fails-attempt/reassess-3-index.md` first: it says what the attempt 2 verdict found, what the amendment changed and what was reproduced. It judges the candidate by the amended line, repeats the reproductions with fixtures of its own, drives a checker ended by a signal and a base run that passes with stray standard-error output (both are faults under the amended line), spot-checks the fixtures of criterion 3 that passed on attempts 1 and 2, and fails the stage if the amendment removes something the Objective asks for.


## Recovery log

Attempt 3 started at 13:45:06 UTC on 30 November 2026 from `0e3b30f`. The Opus 5.5 worker applied the reviewed patch and reported pass at 13:56:32. The independent GPT-6.2 Sol verifier passed criteria 1 and 2 and failed criterion 3 at 14:02:34, with three further entries (4 to 6). The tick preserved `wip/199-contract-check-fails-attempt-attempt-3` at `aa81172f17a42b1652f31d071eb4160e33fcebe1`. The card, envelope, verdict and both logs are checksummed in `state/uat/199-contract-check-fails-attempt/attempt-3/`. The pair used 3,927,110 cache-inclusive tokens (worker 1,407,913, verifier 2,519,197).

Diagnosis: four implementation defects, each reproduced by the verifier, and none in the card. (A) A candidate checker that exits 0 beside a standard-error line that is not its own dispatched a verifier; the amended line makes that a configuration fault in either tree. (B) Whitespace-only standard-error lines were dropped, so a base run that wrote one was taken as clean. (C) Preservation: an unreadable untracked file made the broad `git add` fail and the refused work was never pinned, which Deliverable 2 forbids. (D) The tick-written FAIL evidence lacked the checked test path when the checker's own message did not name it.

Attempt ceiling, 30 November 2026: the operator, present in the orchestration chat, raised this run's attempts past three ("keep amending the card to get a fix past the max fails"); the orchestrator set five. Nothing else in the card changes.

Repair, attempt 4 of 5: one child commit on the preserved revision, `873f61dbdce9971eed9919ab7321c0358b7045cb`, pinned at `refs/autometta/repair/199-contract-check-fails-attempt-4`. It replaces the two predicates in `scripts/verify-sdk.py` with one classifier applied to both trees at every exit status, counts blank and whitespace-only lines as foreign, stages with `--ignore-errors` in `preserve_failed_work` and logs what it could not stage, writes `Checked path:` into the FAIL evidence, and corrects `docs/tick-loop.md` and `docs/dispatch-contract.md`. A caller that passes no base tip keeps today's behaviour, as Deliverable 3 says. Before and after for A to D, the controls, the frozen test and the eight regressions are in `state/uat/199-contract-check-fails-attempt/repair-4-evidence.txt`. `reassess` cannot carry it, because it holds the attempt limit at the value the card had at dispatch, so a worker applies it as a patch.

## Re-brief for attempt 4

Apply the whole candidate as one patch onto the dispatch base, leaving out the compiled files earlier preservation committed: `git diff 0e3b30fb5a1183728a6dee1cd11abf017f2720a5 873f61dbdce9971eed9919ab7321c0358b7045cb -- . ':(exclude)*.pyc' | git apply`. Change nothing else: no further clean-up, no new probe, no edit to the checker, this card or the frozen test. If the patch does not apply cleanly, stop and say so in the envelope with status `fail`. Do not commit any `__pycache__` file.

The rule is the amended line in the Recovery log entry before last; it governs over criterion 3(d), Deliverable 1 and defect 1 of the attempt 2 re-brief wherever they differ.

Run the frozen test and the eight regressions of criterion 2, each with a disposable `AUTOMETTA_HOME`, and cite each output in the envelope. Then run `bash state/uat/199-contract-check-fails-attempt/repair-4-fixture.sh` from the repo root, or the same four cases with a fixture of your own, and cite the results for A to D.

The independent verifier reads `state/uat/199-contract-check-fails-attempt/attempt-4-index.md` first. It repeats the attempt 3 verdict's reproductions with fixtures of its own, judges the candidate by the amended line, spot-checks the criterion 3 fixtures that passed on attempts 1 to 3, and fails the stage if any change removes something the Objective asks for.
