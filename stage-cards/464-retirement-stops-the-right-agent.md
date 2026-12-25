# Stage card 464: Retiring a card stops the right agent, and a refused requeue names this repo

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/464-retirement-stops-the-right-agent
- **Source:** Backlog after the 24 December cutover. Operator, 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens." Both faults were found while card 447 was written.
- **Dispatch:** serial
- **Depends on:** 447-owed-prose-truth-ups
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Scope:** docs/dispatch-contract.md, scripts/requeue-stage.sh, scripts/retirement-stops-the-right-agent-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 writes one short command and one message against a frozen test. Opus 5.6 verifies from the other family and, unsandboxed, can run the cases the worker cannot. Both use subscription routes.
- **Seat gap:** check 1: the worker's `workspace-write` seat cannot read the process table, so the ten agent cases fail there.
- **Open decisions:** none
- **Cold read:** `gpt-6.1-sol` on 24 December 2026, at `0aef0e19`. Read only. Settled: success means the agent has ended, the printed suggestion is run as printed, the refusals and the window edges are frozen, and the regression receipt is named.

## Surfacing concern

Checked at `f0ee1f6e`.

| Place | What it says | What happens |
|---|---|---|
| `docs/dispatch-contract.md`, "Retiring a card", step 2 | `pkill -F state/active-agents/<pid>.json 2>/dev/null \|\| true` | `-F` reads a plain pid file. Given JSON, `pkill` exits 3 with `Invalid pid in file` and signals nothing, and `2>/dev/null \|\| true` hides that. The agent keeps running while its worktree is removed. |
| `scripts/requeue-stage.sh`, the refusal to clear a halt | `autometta tick --reset-halt [--reset-tokens]` | That form resets every enabled subscriber. |

No verb in the repository stops one registered agent: `requeue-stage.sh` does it only as part of a full requeue, which resets the stage and purges its evidence, and `--worktree-only` signals nothing. The command therefore stays in the document.

`spawn-worker.sh` starts an agent in its own process group (`set -m`), and for Claude the registered pid is a wrapper with the model process under it. Signalling the pid alone can leave the model running (`docs/reviews/2026-11-15-dispatch-path.md`), so the command signals the group where the registered pid leads one.

## Objective

An operator who follows either instruction stops the agent they meant to stop and resets the repository they meant to reset, or is told that nothing was done.

## Inputs (read these in your own context)

- `scripts/retirement-stops-the-right-agent-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- `docs/dispatch-contract.md`, "Retiring a card in a running subscriber".
- `scripts/register-agent.sh`: the fields of a record, and when `started_at` is taken.
- `scripts/spawn-worker.sh`: from `set -m` to the `register-agent.sh` call. `scripts/heartbeat.sh`: `terminate`.
- `scripts/requeue-stage.sh`: the block that begins "Clear this repo's halt". `scripts/budget.sh`: `budget_spend_caps_blown` and `budget_reset_halt`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `docs/dispatch-contract.md`, step 2: replace the `sh` block with one, run from the repository root, that names `state/active-agents/<pid>.json` and `<stage-id>` and is self-contained.
   - It reads the pid, card and start time from the record, and the process table through the `ps` found on `PATH`.
   - It signals nothing, exits non-zero and prints `not stopped` with the reason when the record is missing or cannot be read (`cannot read`), when its card is not this stage's, when the pid is not running (`not running`), when the process table cannot be read (`process table`), or when the process did not start from 0 to 300 seconds, both included, before `started_at`.
   - Otherwise it sends `SIGTERM` to the process group where the registered pid leads one, and to that pid alone where it does not.
   - It then waits up to 30 seconds for that group, or that pid, to have no live process. A zombie does not count. If one is left it exits non-zero and prints `not stopped` and `still running`. It never sends `SIGKILL`.
   - `scripts/requeue-stage.sh --worktree-only . <stage-id>` is in the same block and runs only when the stop exits 0.
   - The prose after the block says what to do on `not stopped`: the worktree stays; find out why; end a surviving process yourself by its exact pid; confirm with `ps` that nothing of the agent is left; only then remove the worktree. It says that the same removal command is run on its own when no agent was live.
2. `scripts/requeue-stage.sh`, the exit 3 message. Each suggested command is on its own `requeue:` line.
   - The reset it suggests is `autometta tick --reset-halt` followed by this repository's path, quoted so that the line runs as printed, with nothing after it.
   - Only when a token cap is among the caps still exhausted, it also says that the scoped form `keeps the halt`, in those words, and gives `autometta tick --reset-halt --reset-tokens` on a line that says it covers `every enabled subscriber`.
   - The other ways out, the exit status and everything the script changes stay as they are.

## Constraints

- No new script, verb or option. `scripts/requeue-stage.sh` changes in the message only.
- Steps 1, 3 and 4 of the procedure stay as card 447 leaves them.
- Signal nothing outside the scratch processes while testing. Do not use `pkill` or kill by name.
- Name no key, token, reference or place where one is kept.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/retirement-stops-the-right-agent-contract-smoke.sh
- green: bash scripts/retirement-stops-the-right-agent-contract-smoke.sh latched
- green: bash scripts/requeue-reset-smoke.sh
- green: bash scripts/requeue-keeps-unpinned-work-contract-smoke.sh
- green: bash scripts/idle-tick-smoke.sh
- green: bash scripts/repo-halt-reset-contract-smoke.sh
- green: bash scripts/contract-version-seven-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/operator-guidance-contract-smoke.sh
- red/green after 447-owed-prose-truth-ups: bash scripts/owed-prose-truth-ups-contract-smoke.sh

## Acceptance criteria

Criteria 1 and 2 need the process table, which the worker's seat cannot read: the verifier judges them. The worker runs the cases of criteria 3 and 4, and checks its command by reading it.

1. **The registered agent is gone when the command returns, and only then is the worktree removed.** Seat: verifier. Baseline: red.
   - `stops_the_agent`: a wrapper leading its own group, taking two seconds to end, with a child. Both are gone on return, exit 0, worktree step reached.
   - `signals_only_that_process`: a registered pid that leads no group, taking two seconds to end. It is gone on return and its neighbours live.
   - `outlives_the_signal`: a tree that ignores `SIGTERM`, and a leader that ends over a child that ignores it. Non-zero, `still running`, the survivor alive, worktree step not reached.
2. **Anything else is refused, loudly.** Seat: verifier. Each refusal exits non-zero, says `not stopped`, ends nothing and does not reach the worktree step. Baseline: red.
   - `window_edges`: `started_at` 0 and 300 seconds after the start are stopped; 1 second before it and 301 after are refused.
   - `refuses_a_reused_pid` and `refuses_an_older_process`: `started_at` an hour before and an hour after.
   - `refuses_another_stage`: a record whose card is another stage's.
   - `refuses_a_dead_pid`: a record for a process that has ended. Says `not running`.
   - `refuses_an_unreadable_record`: truncated JSON, a record with no pid, and no record file (says `cannot read`).
   - `refuses_without_a_process_table`: a `ps` on `PATH` that exits 1 with `Operation not permitted`. Says `process table`.
3. **No document hands a JSON record to `pkill` or `pgrep` as a pid file.** Seat: worker and verifier. Case `no_pidfile_on_json`. Baseline: red.
4. **The refused requeue names this repository.** Seat: worker and verifier. The fixture's path holds a space, and each scoped suggestion is run in a shell as printed. Baseline: red. `latched` passes before and after.
   - `refusal_ticks`: the command names this repo, clears its halt, leaves another subscriber alone, and no token reset is mentioned.
   - `refusal_tokens`: the scoped command is suggested and leaves the token halt, the message says it `keeps the halt`, and the other form says it covers every enabled subscriber.
5. **Nothing beside them is lost.** Seat: verifier. Check 1 and every green Check exit 0, and the last Check exits 0 on a base that holds card 447.
6. **The words are true.** Seat: verifier. The verifier quotes the new document text and message lines beside the lines of `scripts/register-agent.sh`, `scripts/spawn-worker.sh`, `scripts/budget.sh` and `scripts/tick.sh` they rest on, and confirms every item under Deliverables is present.
7. **Scope.** Seat: verifier. The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only `docs/dispatch-contract.md` and `scripts/requeue-stage.sh` appear; the frozen smoke is committed with the card and unchanged. It reads `git diff <dispatch-base-sha> -- docs scripts` and confirms that only the passages under Deliverables differ.

## Contract test

- **Test file:** `scripts/retirement-stops-the-right-agent-contract-smoke.sh`
- **Assertions digest:** `sha256:de9a57e667b159c3d2ceb13900b83ab713d6e5fbab5670c2cc32aaa4fe227f3d`
- **Oracle proof:** Red was proved on the base without prerequisite 447, at `f0ee1f6e`; the proof on a base holding 447 is owed at admission. Check 1 exits 1. First failure: `stops_the_agent: still running when the command returned (exit 0)`. Twelve more cases are red; `latched` is a control and passes. All fourteen pass on a disposable stand-in on the host. Twenty-five altered stand-ins each turned the case they were aimed at red. Author scratch, not committed: `standin464.py`, `mut464.py`, `mut464.log`, `base464.log`.
- **Regression list:** On the first stand-in, 44 existing smokes that name `requeue-stage` or `docs/dispatch-contract.md`, with `idle-tick-smoke.sh`, were run one at a time (`reg464.tsv`, `reg464b.tsv`, author scratch, not committed); 42 exit 0. `superseded-status-smoke.sh` and `budget-fail-closed-smoke.sh` exit 1, the second also on the lane without this change; neither is a Check. Not run: `phat-controller-smoke.sh`, `pipeline-pair-smoke.sh`, `tick-profile-smoke.sh`.
- **Residual risk:** The test was run against macOS process listings only. The 300-second window and the 30-second wait are judgements: a later registration is refused, and a slower exit is reported for the operator to finish. A child that leaves the agent's process group is not waited for. `requeue-stage.sh`'s own kill of a live agent signals the registered pid alone and is unchanged here.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, mutants, regression rehearsal, strict lint, card-test and one cold read ran. This card amends no frozen test. The parent records usage.

## Out of scope

- `requeue-stage.sh`'s kill of a live agent, which leaves a Claude wrapper's model process running (`docs/reviews/2026-11-15-dispatch-path.md`).
- A verb that stops one agent.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker and verifier pair, above the 1.5M measured for card 374 (same pairing) because a script and process cases are read. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run the Checks with `scripts/run-checks.sh --out FILE stage-cards/464-retirement-stops-the-right-agent.md`, FILE outside the deliverables, and repeat the same call while it exits 3. Colours describe the base. Require exit 0 on the candidate, except that the worker reports Check 1's ten agent cases as its seat gap. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside Scope fails acceptance.

## Family-specific notes

Everything runs offline. Check 1 starts scratch processes, reads them with `ps` and signals them, and takes about two minutes because two cases wait out the 30-second bound. A Codex `workspace-write` seat cannot run `ps`. A Claude verifier can. A Codex verifier would need `Requires host access: verifier` with a reason.

## Recovery log

- Fixer round 1, dispatched 2026-12-25T13:47:59Z on base fcdbf86d498836e40dbeccdcd873ddef47395b21. Fixed from 4ea3404fe77c8de97c008babdf6d3dd9e65217c0 (wip/464-retirement-stops-the-right-agent-attempt-1) in 43c1eea0802fab067ddf0c97b9bb4dd6f1108b8f. The documented stop and survivor outcome did not match the executed block because of the lstart parse error and deadline-limited ps timeout., The padded process start time failed before the inclusive registration-window comparison., Trailing whitespace in ps lstart broke registration validation. A deadline-limited ps timeout masked the still-running refusal.. Evidence in state/uat/464-retirement-stops-the-right-agent/fix/1/evidence.md.
