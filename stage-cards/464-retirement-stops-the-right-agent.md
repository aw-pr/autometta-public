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
- **Seat gap:** check 1: the worker's `workspace-write` seat cannot read the process table, so six of its cases fail there.
- **Open decisions:** none
- **Cold read:** pending, parent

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

1. `docs/dispatch-contract.md`, step 2: replace the `pkill` line with one `sh` block, run from the repository root, that names `state/active-agents/<pid>.json` and `<stage-id>` and is self-contained.
   - It reads the pid, card and start time from the record.
   - It signals nothing, exits non-zero and prints `not stopped` with the reason when the record cannot be read, when its card is not this stage's, when the pid is not running or the process table cannot be read, or when the process did not start within the 300 seconds before `started_at`.
   - Otherwise it sends `SIGTERM` to the process group where the registered pid leads one, and to that pid alone where it does not.
   - The `requeue-stage.sh --worktree-only` line moves to its own block, after a sentence that says not to go on if the command says `not stopped`.
2. `scripts/requeue-stage.sh`, the exit 3 message.
   - The reset it suggests is `autometta tick --reset-halt` followed by this repository's path, quoted for the shell.
   - Only when a token cap is among the caps still exhausted, it also says that the scoped form keeps that halt, and gives `autometta tick --reset-halt --reset-tokens` on a line that says it covers every enabled subscriber.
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

1. **The registered agent is stopped.** Seat: verifier. Cases `stops_the_agent` (a wrapper leading its own group, with a child: both end) and `signals_only_that_process` (a registered pid that leads no group: it ends and its neighbours live). Baseline: red.
2. **Anything else is refused, loudly.** Seat: verifier. Cases `refuses_a_reused_pid`, `refuses_an_older_process`, `refuses_another_stage` and `refuses_an_unreadable_record`: nothing is signalled, the exit is non-zero, the output says `not stopped`, and the same block does not remove the worktree. Baseline: red.
3. **No document hands a JSON record to `pkill` or `pgrep` as a pid file.** Seat: worker and verifier. Case `no_pidfile_on_json`. Baseline: red.
4. **The refused requeue names this repository.** Seat: worker and verifier. Cases `refusal_ticks` (the suggested command, run, clears this repo's halt and leaves another subscriber alone) and `refusal_tokens` (the fleet form is said to cover every enabled subscriber). Baseline: red. `latched` passes before and after.
5. **Nothing beside them is lost.** Seat: verifier. Check 1 and every green Check exit 0, and the last Check exits 0 on a base that holds card 447.
6. **The words are true.** Seat: verifier. The verifier quotes the new document text and message lines beside the lines of `scripts/register-agent.sh`, `scripts/spawn-worker.sh`, `scripts/budget.sh` and `scripts/tick.sh` they rest on, and confirms every item under Deliverables is present.
7. **Scope.** Seat: verifier. The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only `docs/dispatch-contract.md` and `scripts/requeue-stage.sh` appear; the frozen smoke is committed with the card and unchanged. It reads `git diff <dispatch-base-sha> -- docs scripts` and confirms that only the passages under Deliverables differ.

## Contract test

- **Test file:** `scripts/retirement-stops-the-right-agent-contract-smoke.sh`
- **Assertions digest:** `sha256:6be04823b211769813b96ff472559522265bc91808cdb9a67da4ec3556dcf80a`
- **Oracle proof:** Red was proved on the base without prerequisite 447, at `f0ee1f6e`; the parent proves it again at admission. Check 1 exits 1. First failure: `stops_the_agent: the registered agent is still running (exit 0)`. Eight more cases are red; `latched` is a control and passes. All ten pass on a disposable stand-in on the host. In the Codex `workspace-write` sandbox on the same stand-in, the six process cases fail with `this seat cannot read the process table` and the other four pass. Sixteen altered stand-ins were each caught: fifteen turned the case they were aimed at red, and one aimed at `stops_the_agent` turned `signals_only_that_process` red, which is where its removed branch is read. Author scratch, not committed: `standin464.py`, `mut464.py`, `mut464.log`, `base464.log`.
- **Regression list:** REGRESSION
- **Residual risk:** The test runs the command on macOS process listings only. The 300-second window is a judgement: registration follows the spawn directly, and an agent registered later than that would be refused, not stopped. `requeue-stage.sh`'s own kill of a live agent signals the registered pid alone and is unchanged here.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, mutants, regression rehearsal, strict lint and card-test ran. This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- `requeue-stage.sh`'s kill of a live agent, which leaves a Claude wrapper's model process running (`docs/reviews/2026-11-15-dispatch-path.md`).
- A verb that stops one agent.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker and verifier pair, above the 1.5M measured for card 374 (same pairing) because a script and process cases are read. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run the Checks with `scripts/run-checks.sh --out FILE stage-cards/464-retirement-stops-the-right-agent.md`, FILE outside the deliverables, and repeat the same call while it exits 3. Colours describe the base. Require exit 0 on the candidate, except that the worker reports Check 1's six process cases as its seat gap. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside Scope fails acceptance.

## Family-specific notes

Everything runs offline. Check 1 starts scratch `sleep` processes, reads them with `ps` and signals them. A Codex `workspace-write` seat cannot run `ps`. A Claude verifier can. A Codex verifier would need `Requires host access: verifier` with a reason.
