# Stage card 394: A panel stops what it started, without a process listing

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/394-panel-cleanup-without-process-listing
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261214-9e1b
- **Capabilities:** orchestration
- **Path claims:** scripts/spawn-verifier-panel.sh, scripts/panel-run-tree-smoke.sh, docs/verifier-panel.md, scripts/panel-cleanup-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 changes process handling in one script and one smoke's cleanup against a closed frozen test. Opus 5.6 checks signal timing and process ids from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

`stop_panellist` in `scripts/spawn-verifier-panel.sh` finds a panellist's children with `pkill -P` and discards its errors. The Codex sandbox refuses the process table, so there the wrapper dies and the model process below it carries on. A panel that is itself stopped has no cleanup at all. The cleanup in `scripts/panel-run-tree-smoke.sh` has the same fault. All of it reproduces at `b79b826a`. The host leaks too, where the listing works: `pkill -P` reaches one level only, a panellist that finishes leaves its children, and a stopped panel leaves everything. This is wider than the proposal, which had seen no leaked child.

## Objective

However a panel ends, the processes in its panellists' groups end with it, on a seat with or without a process table, and anything it could not stop is named.

## Inputs (read these in your own context)

- `scripts/panel-cleanup-contract-smoke.sh` (frozen). Read it first.
- `scripts/spawn-verifier-panel.sh`.
- `scripts/panel-run-tree-smoke.sh`, the part above `AUTOMETTA-CONTRACT-BEGIN`.
- `scripts/tick.sh`, `terminate_process_tree`, to read only.
- `scripts/panel-failure-criteria-contract-smoke.sh`, to read only. It calls `run_panel` inside its own shell with `op-fetch` as a shell function.
- `docs/verifier-panel.md`.

## Deliverables

1. `scripts/spawn-verifier-panel.sh`: each panellist leads its own process group, and the panel stops those groups by the table below.
2. `scripts/panel-run-tree-smoke.sh`, above the frozen block only: `cleanup` stops the processes it recorded without `pkill`, waits for them, names any that remain, then removes its temporary directory.
3. `docs/verifier-panel.md`: a short passage saying when a panel stops its panellists, what the report line means and what the panel cannot see.

### When a panellist's group is stopped

| Event | What is stopped | Panel result |
| --- | --- | --- |
| The deadline passes | Every group still running | The synthesis, from the votes on disk, as now |
| A panellist exits | Whatever it left in its group, when the panel first sees the exit | As now |
| TERM, INT or HUP reaches the panel | Every group still running | No verdict. Exit 143, 130 or 129. A read-only panel removes its temporary directory |
| The stage record cannot be written | Every group still running | Exit 1 and no verdict, as now |

To stop a group is to send TERM, then KILL to whatever remains. The tick sends KILL to a panel two seconds after TERM, so on a signal the panel must have finished its own cleanup by then, whatever its poll interval.

When a panellist exits, probe its group first. An empty group is never signalled, then or later. A busy machine reuses process ids within minutes, so by the deadline that id may belong to someone else.

### The report

| Who | Line, once for each survivor | Where |
| --- | --- | --- |
| The panel | `panel: incomplete cleanup: <opus, sonnet or codex> process group <id> is still running` | Standard error, which is the verifier log under the tick |
| `panel-run-tree-smoke.sh` | `panel-run-tree-smoke: incomplete cleanup: process <id> is still running` | The smoke's own standard error, even when the signal lands inside a call whose output is redirected |

A survivor is a group or process that still answers after KILL, or, for the smoke, after its bounded wait. The panel does not wait for a survivor, and a survivor does not change the verdict. A complete cleanup prints no such line.

## Constraints

- No `ps`, `pgrep`, `pkill` or `killall`, by name or by path, in either script's cleanup. No wider sandbox permission.
- Signals and probes go through the shell's `kill`, which the frozen test replaces with an exported function to refuse a signal. Do not bypass it with `builtin kill`, `/bin/kill` or Python.
- On macOS, signalling a group that holds only a zombie fails with "Operation not permitted". A failed signal is therefore not evidence of a survivor. Decide by probing.
- Signal only groups the panel started. A read-only panel shares its caller's process group.
- The frozen block of card 170 in `scripts/panel-run-tree-smoke.sh` keeps its digest, `sha256:dfa1d6397b58e4cab25537020dbcba338e392b44b8c278cc494c0136fb62e4a5`. The background panel still leads its own group.
- Both temporary directories still come from a bare `mktemp -d`. The frozen test redirects exactly that call, because macOS ignores `TMPDIR` for it.
- `panel_process_group` in `scripts/panel-run-tree-smoke.sh` stays as it is. Card 316's test, Check 6, reads it from above the frozen block.
- `docs/verifier-panel.md` keeps the wording card 170's block looks for: `run worktree`, `background` and `AUTOMETTA_PANEL_POLL_INTERVAL`.
- Votes, quorum, routes, artefact paths and token totals stay as they are.

## Checks

- red: bash scripts/panel-cleanup-contract-smoke.sh
- green: bash scripts/panel-cleanup-contract-smoke.sh controls
- green: bash scripts/panel-run-tree-smoke.sh
- green: bash scripts/panel-failure-criteria-contract-smoke.sh
- green: bash scripts/small-dispatch-fixes-smoke.sh
- green: bash scripts/panel-process-group-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all six Checks from the checkout root and each exits 0 on the candidate. Named cases belong to Checks 1 and 2, which refuse the process table on every seat.

1. **Cleanup (P-20261214-9e1b).** `deadline`, `stubborn` and `finished` leave no process of any panellist, two levels down, including one that ignores TERM. `signal_TERM`, `signal_INT` and `signal_HUP` do the same with the exit status in the table and no verdict. `tick_stop` drives the tick's own `terminate_process_tree` at the default poll interval. `unrecorded` covers the failed stage record.
2. **Report.** `report_deadline`, `report_background` and `report_stop` refuse signals to one panellist and find its group named once. The other cases find no report.
3. **Nothing else is touched.** `bystanders` keeps an unrelated process alive in the caller's group and another outside it. `exited` finds no signal sent to a finished panellist. `ordinary` keeps a PASS a PASS.
4. **The smoke.** `smoke_interrupted` stops `scripts/panel-run-tree-smoke.sh` during its first panel and finds nothing running and no directory left. `smoke_report` finds each survivor named. `owner` pins card 170's digest.
5. **Source review.** The verifier cites the lines that show: no process listing or bypass of `kill` in either cleanup; each group recorded from the launch itself; what happens to a signal that arrives between the first launch and the first wait; that a group is dropped once found empty; and that the report is decided by a probe.
6. **Guidance.** The verifier compares the new passage of `docs/verifier-panel.md` with each row of both tables and with the limits under Residual risk.
7. **Scope.** The verifier compares the working tree, new files included, with the recorded dispatch base (`dispatch_base_tip` in the stage record) and with the run worktree's `HEAD`. Only claimed paths changed. If a rebase moved `HEAD` past that base, files from the landed head are not this stage's.

The listed cases are the whole of criteria 1 to 4. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/panel-cleanup-contract-smoke.sh`
- **Assertions digest:** `sha256:0256a41848aae2dd632ca68e6d970b136aeb9047b59c7ca75c21185d9bf608f2`
- **Oracle proof:** At `b79b826a` Check 1 exits 1 on the host and in the Codex sandbox with the same twelve cases red. First failure, `deadline: opus.leader (pid N) outlived the panel`. `report_deadline` and `report_background` fail because the panel waits for the panellist it could not stop, and `signal_INT` because the panel ignores the signal. The five controls pass. All 17 cases pass on a disposable stand-in confined to the two scripts, in both seats. Twenty-five altered stand-ins, each with one rule removed, turned their named cases red in 28 case runs. Author scratch, not committed: `final.log`, `mut394.py`, `mut394-final.log`.
- **Residual risk:** A process that moves itself out of its panellist's group, as an agent's own shell tools may, cannot be seen without a process table and is neither stopped nor reported. A panel killed outright with KILL cleans up nothing. Between a panellist's exit and the panel's next look, at most one poll interval, its id could in principle be reused. A probe that is itself refused reads as gone, so the report covers only what still answers after KILL. The tick's own stop and `scripts/heartbeat.sh` still depend on a process listing. They run on the host, where one is available.
- **Preparation receipt:** Harness card. Both seats checked, callers of the panel script and every smoke that runs it read, base red, stand-in green and mutants recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

`terminate_process_tree` in `scripts/tick.sh`, `scripts/heartbeat.sh`, `scripts/spawn-verifier.sh`, and panel receipts. `scripts/panel-receipts-contract-smoke.sh` is red on the base because panels write no receipts, and is not a Check.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair, for signal handling in one script, one smoke's cleanup and one documentation passage. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, seat, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash 3.2, Python 3, jq and yq. The frozen test takes about two minutes on the base and one minute once the change is in. `scripts/panel-run-tree-smoke.sh` takes about one minute. Run each in the foreground, one at a time. Panellists are stubs, and repositories and homes are disposable. No network or live credentials. Stop only processes you started, by exact id.
