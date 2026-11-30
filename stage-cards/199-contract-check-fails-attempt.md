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
- **Recovery attempts:** 3
- **Recovery attempt:** 1
- **Depends on:** 198-verdict-failure-class
- **Dispatch:** serial
- **Pairing rationale:** `scripts/tick.sh` and `scripts/spawn-verifier.sh` are harness core, so the worker sits at the frontier-reasoning tier: Sonnet 5.5 workers landed one of seven harness cards in the 183 to 193 batch. Opus 5.5 at medium made both of 194's repairs correctly. GPT-6.2 Sol at high found real defects on the harness cards it verified in that batch (33 of 37 classified GPT-6.2 FAIL verdicts were implementation defects) and costs about a sixth of Astra for each verification. This departs from the default in `skills/autometta-weekly-review/SKILL.md` of a Claude verifier for harness cards, so the seat check under the Codex sandbox at card review decides it: if any acceptance command cannot run there, the pairing becomes a GPT-6.2 Sol worker under an Opus 5.5 verifier.
- **Open decisions:**
  1. The frozen test is not yet authored or digested (autometta-oracle, before queueing).
  2. Baselines, the seat check and the cold read by the other family are pending (autometta-card-review).
  3. How the tick tells a candidate at fault from a check that could not run. The gate's exit statuses do not draw the line: `scripts/check-contract-test-gate.sh --verify-card` exits 1 for every refusal and for every failure to run it (a missing or malformed card, a crashed checker, a bad argument), and `contract_check_context` in `scripts/verify-sdk.py` turns a checker that cannot be started (its `OSError` branch) and a failed reassessment handoff into the same 1. Recommended: when the check refuses the candidate tree, the same checker is run against a detached copy of the stage's recorded `dispatch_base_tip`. A refusal that the base tree shares, or a checker that cannot run in either tree, is a configuration fault and halts as today. A refusal only the candidate tree produces gets the new status. The run lives in `scripts/verify-sdk.py --contract-context`, which both spawn scripts already call, behind an optional base-tip argument, so a caller that passes none sees today's behaviour. A reassessment handoff failure with the checker at 0 is never a candidate refusal.
  4. The value of the new exit status. Recommended: 65 (EX_DATAERR), a status no script in `scripts/` uses today. `scripts/spawn-verifier.sh` and `scripts/spawn-verifier-panel.sh` otherwise exit 0 or 1, the gate exits 0, 1 or 2, and `scripts/verify-sdk.py` main returns 0, 1 or 3. The tick names it once, as a constant.
  5. What the new path books. Recommended: no token accounting and no cost-log line. `budget_account_tokens_from_dispatch` falls back to reading `state/logs/<stage-id>-verifier.log`, which on a second attempt still holds the first verifier's usage, so reusing `consume_verifier_artefact` whole would charge those tokens again. The path reuses the FAIL half of that function by factoring it, and does not copy it.
  6. A stage that carries a `reassessment` record. `guard_reassessment` in its consume phase stalls a stage whose verifier attempts are not above the recorded floor, and this card returns the reserved attempt. Recommended: a stage with a reassessment record keeps today's halt, because its candidate already passed this same check when `scripts/phat-controller.sh` reassessed it (line 805), so a refusal now is not the candidate's.

## Surfacing concern

On 26 November 2026 the worker for 191 attempt 2 added a smoke containing a literal contract BEGIN marker. `scripts/check-contract-test-gate.sh --verify-card` refused the run tree before the verifier started, `scripts/spawn-verifier.sh` exited 1, and the tick classed it as `dispatch-configuration-fault`: the stage stalled and the whole repo halted until the operator cleared it. The proposal that records it is P-20261126-ea6f ("Fail the attempt, not the repo, when the candidate fails the pre-dispatch contract check"); its evidence names `state/uat/191-one-card-check-at-lint-and-queue/attempt-2/contract-gate.txt`, the halt escalation `20261126T203857Z-autometta-run-halted` and `20261126T1722Z-autometta#25`.

The mechanism, as read from the code:

- `render_prompt` in `scripts/spawn-verifier.sh` (lines 83 to 123) ends with `python3 scripts/verify-sdk.py --contract-context <card>` (line 122), run from the run worktree. Its last command's status is the function's status.
- `contract_check_context` in `scripts/verify-sdk.py` (lines 410 to 451) runs `check-contract-test-gate.sh --verify-card <card>` and returns the checker's exit status. A checker that cannot be started, and a failed reassessment handoff, return 1 as well (lines 420 and 450). The `--contract-context` entry point (lines 711 to 714) exits with that status.
- When `render_prompt` fails, the spawn script prints the context and exits 1 before any agent starts (lines 627 to 631). `scripts/spawn-verifier-panel.sh` does the same at lines 426 to 430, and `scripts/spawn-verifier.sh` reaches it by `exec` at line 584 for a panel card.
- The tick reserves a verifier attempt (lines 4835 to 4841 of `scripts/tick.sh`), calls `spawn_verifier_for_stage` (line 4844, defined at 1465), and on any non-zero status calls `halt_dispatch_configuration_fault` (lines 4845 to 4851; defined at 748 to 786). That function returns the reserved attempt, sets the stage `stalled` with `stall_marker` `dispatch_configuration_fault:verifier`, and calls `budget_halt`. Nothing in the dispatch block reads which non-zero status it was.
- `templates/worker-prompt.md` (line 22) says the verifier "recomputes the block digest and fails the stage if the assertions moved", and `templates/verifier-prompt.md` (item 6) says missing or failing required evidence is an automatic `overall: FAIL`. Neither is what happens: no verifier starts, and the stage does not fail. It stalls and the repo halts.

13 of the fleet's 29 halts between 23 October and 30 November 2026 were `failure-cap` halts that an operator had to clear (`docs/proposals/fix-loop.md`, evidence section), and a halted repo stops independent cards too.

The fix loop in `docs/proposals/fix-loop.md` depends on this. Its fixer may not touch a frozen block, and "the existing repair-route check refuses such a candidate; with card 199 that costs the round, not the repo". This card is the second of the batch in `stage-cards/PLAN.md` ("Fix loop batch 198-206"). It writes the `failure_class`, `defect_class` and `breaks` fields on a failed criterion that card 198 adds to `schemas/verifier.json`, which does not carry them today.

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

1. `scripts/spawn-verifier.sh` and `scripts/spawn-verifier-panel.sh`: a distinct exit status for "the candidate tree failed the required contract check", separate from every other reason the spawn can fail. Each script keeps printing the context and its log line as today, and exits with the new status only when the check reports a candidate-only refusal (open decision 3). The panel script's status must also survive the `exec` in `scripts/spawn-verifier.sh`.
2. `scripts/tick.sh`: on that status the tick writes a schema-valid verifier artefact for the stage at `state/verifiers/<stage-id>.json`. Its identity names the tick's contract gate. It carries one FAIL criterion, recorded as card 198 decides a failed required check is recorded (one extra criteria entry numbered after the card's last acceptance criterion), whose evidence holds the checker command, its exit status, the checked path, and the declared and actual digests (or the checker's own refusal text where the checker prints none). It sets `failure_class: implementation`, a `defect_class` and `breaks` naming the Contract test, using the fields card 198 adds. The tick then takes the ordinary FAIL path: work preserved and pinned on its `wip/` ref, status `verifier_failed`, `current_stage` cleared, the reserved verifier attempt returned, the pipeline pair resolved as for any FAIL, no stall marker and no halt. No verifier agent is started and no verifier tokens are recorded. A spawn that fails with any other status goes to `halt_dispatch_configuration_fault` exactly as today.
3. `scripts/verify-sdk.py`: only if the distinction has to be made where the check is run (open decision 3 recommends it). `contract_check_context` and the text it prints are unchanged for every existing caller.
4. `docs/tick-loop.md` (Dispatch configuration fault paragraph) and `docs/dispatch-contract.md` (Contract tests, The gate and the verifier's bullet under Separation of powers) say what now happens. `docs/verifier-panel.md` (the foreground preflight paragraph) says the contract check is no longer a configuration fault when the candidate caused it. `templates/verifier-prompt.md` (item 6) and `templates/worker-prompt.md` (line 22) are reworded so that their statements about a changed frozen block are true: the stage fails its attempt before the verifier starts, with the checker's output as the verdict.
5. `scripts/contract-check-fails-attempt-contract-smoke.sh`: the frozen test, authored by the orchestrator before dispatch. It is already in the dispatch base. The worker makes it pass and does not edit its frozen block.

## Constraints

The rules of `scripts/check-contract-test-gate.sh` are not changed. A spawn that fails for any other reason behaves exactly as today, including the halt and the returned attempt: a missing `yq` or `op-fetch`, a failed auth-route resolver, a missing panel script, a failed render, an unreadable work tree, and a checker that cannot run in either tree. A card or base tree that fails the check before any worker changed anything is still a configuration fault. A stage that carries a `reassessment` record keeps today's behaviour unless the orchestrator's answer to open decision 6 says otherwise.

The failure counts as any FAIL counts today: `budget_record_failure` runs once and `consecutive_failures` moves by one, and this card does not change that. Pipeline-pair behaviour on a head or tail FAIL is as today. The new path reuses the FAIL handling in `_process_verifier_artefact` and the post-artefact steps in `consume_verifier_artefact`; it does not copy them. It must not read `state/logs/<stage-id>-verifier.log`, which can hold an earlier attempt's usage, and it writes no cost-log line for a verifier that never ran (open decision 5).

Any temporary checkout the base-tree run needs is removed on every exit path, is never left registered as a worktree, and never touches the run worktree, its `state` link or the index. The run worktree's state link is never staged, committed or removed. No conflict is resolved headlessly. Paths in committed material are repo-relative. The SDK transports are unchanged beyond passing the status through: `build_variable_block` keeps raising on a failed check.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/contract-check-fails-attempt-contract-smoke.sh` and it exits 0. Baseline: pending. The frozen test asserts, each case driven through the real tick against a throwaway repo with stub agents:
   - (a) A candidate that changes a frozen assertion ends `verifier_failed` with a schema-valid artefact naming the check, a pinned `wip/` ref, no halt in the budget file, and the next pending stage dispatching on a later fire.
   - (b) A candidate that adds a second BEGIN marker, the 191 case, ends the same way.
   - (c) A check that cannot run still halts with `dispatch-configuration-fault` and returns the attempt. The concrete condition is a checker that cannot be started: the throwaway tree's copy of `scripts/check-contract-test-gate.sh` is not executable, which `contract_check_context` meets as an `OSError` and reports as exit 1 in both trees.
   - (d) A base tree that fails the check halts as today: the card's recorded digest does not match the test at the dispatch base, with no candidate change.
   - (e) A clean candidate reaches its verifier as today.
   - (f) No verifier agent starts and no verifier tokens are recorded in cases (a) and (b).
2. Both seats run the regressions and each exits 0. Baseline: pending for each.
   - `bash scripts/usage-error-smoke.sh`
   - `bash scripts/gate-smoke.sh`
   - `bash scripts/gate-consistency-smoke.sh`
   - `bash scripts/contract-optout-smoke.sh`
   - `bash scripts/preserve-failed-work-smoke.sh`
   - `bash scripts/escalations-smoke.sh`
   - `bash scripts/pipeline-pair-smoke.sh`
   - `bash scripts/reassessment-smoke.sh`
   - `bash tests/contract-gate-smoke.sh`
   - `bash scripts/named-verifier-contract-smoke.sh`, which this card adds to the list because it drives both spawn scripts and the SDK context through the same refusals.

   All ten exist. Run them with `AUTOMETTA_HOME="$(mktemp -d)"`, because not every one isolates the controller home itself (`scripts/escalations-smoke.sh` and `scripts/reassessment-smoke.sh` export their own; `scripts/usage-error-smoke.sh` sets `PHAT_CONTROLLER_HOME`; the others set neither; P-20261126-a2e5). The frozen test needs a Python with `jsonschema` and `yaml`, and `jq` and `yq` on `PATH`.
3. Verifier judgement. Baseline: not applicable. Reading the changed dispatch block in `scripts/tick.sh`, the verifier confirms that no path other than the named status reaches the new verdict, and that every other spawn failure still reaches `halt_dispatch_configuration_fault`. It also confirms that the status cannot be produced by the spawn scripts for a reason other than a candidate-only refusal, and that the docs and templates named in Deliverable 4 agree with the code.

## Contract test

- **Test file:** `scripts/contract-check-fails-attempt-contract-smoke.sh`
- **Assertions digest:** `pending (autometta-oracle, before queueing)`
- **Oracle proof:** `pending`

## Out of scope

- Any routing or fix loop (cards 200 to 202).
- The meaning of the failure cap, and any change to `consecutive_failures`.
- The gate's own rules.
- The SDK transports beyond passing the status through, including the second contract check `build_variable_block` makes inside a running SDK verifier (`scripts/verify-sdk.py`, lines 465 to 470).
- Counting the new failure differently from any other FAIL.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 8M cache-inclusive tokens for one worker and verifier attempt, against card 195's 7.0M and 9.6M repair attempts on the same file.

## Dispatch envelope

Worker writes `state/envelopes/199-contract-check-fails-attempt.json`. Verifier writes `state/verifiers/199-contract-check-fails-attempt.json`. The worker cites the output of the frozen test, red before the change and green after it, and of each regression in criterion 2. An envelope without them is incomplete.

## Family-specific notes

The Codex verifier runs under workspace-write. The frozen test and the regressions write only under their own temporary directory and export a temporary `AUTOMETTA_HOME`, so they touch no live controller state. They need no network and no GUI. The frozen test starts no real agent: its stub agents record that they were or were not started. A base-tree run that needs a temporary checkout creates it under the test's own temporary directory.
