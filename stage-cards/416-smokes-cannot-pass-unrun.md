# Stage card 416: A dashboard smoke that cannot run is not counted as a pass

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/416-smokes-cannot-pass-unrun
- **Source:** Weekly backlog, 23 December 2026. The approval of 22 December 2026 covered the fixture-ledger half only, which card 356 landed, and left the rest open. The rest is carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261222-9ad8
- **Capabilities:** orchestration
- **Path claims:** scripts/dashboard-clock-smoke.sh, scripts/dashboard-liveness-smoke.sh, scripts/smokes-cannot-pass-unrun-contract-smoke.sh
- **Worker effort:** low
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at low effort for one exit status in two files. Opus 5.6 independently checks that nothing else in either smoke moved.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `4fa6693f`. Findings folded in at the commit titled `card(416): fold in the cold read`.

## Surfacing concern

`scripts/dashboard-clock-smoke.sh` line 18 and `scripts/dashboard-liveness-smoke.sh` line 35 print `SKIP: node is not on PATH` and exit 0. `pc_run_offline_smokes` in `scripts/phat-controller.sh`, and every other caller, reads exit 0 as a pass, so a host without node reports two dashboard checks that never ran as green.

The proposal also named three tick guards that no smoke covered. All three already do the right thing at `7c1cc006`: a `state.yaml` that cannot be read and has no good backup halts the repo as `state-corrupt`, a malformed stage id halts it as `invalid-stage-id`, and a finished worker whose run worktree has gone halts it as `dispatch-configuration-fault` before any verifier starts. The third settles the proposal's question. `spawn_verifier_for_stage` still has a branch that verifies against the main checkout, but its one caller is behind `guard_run_worktree_state_before_dispatch`, which refuses first. The frozen test holds all three, so they need no work.

## Objective

Each dashboard smoke exits 77 when node is missing, so no caller can take the skip for a pass.

## Inputs (read these in your own context)

- `scripts/smokes-cannot-pass-unrun-contract-smoke.sh` (frozen). Read it first.
- `scripts/dashboard-clock-smoke.sh` and `scripts/dashboard-liveness-smoke.sh`.

## Deliverables

1. `scripts/dashboard-clock-smoke.sh`: when node is not on PATH, print the same `SKIP` line and exit 77.
2. `scripts/dashboard-liveness-smoke.sh`: the same, and the line in its header that lists its exit statuses gains 77 for a host without node.

## Constraints

- With node present both smokes behave exactly as before.
- The frozen block in `scripts/dashboard-clock-smoke.sh` belongs to card 133 and does not change. The exit statement lies outside it.
- A smoke that skips one part and still asserts the rest, such as the `plutil` part of `scripts/idle-tick-smoke.sh`, is not touched.
- No change to `scripts/tick.sh` or `scripts/phat-controller.sh`. The offline runner treats 77 as a failure and its log carries the `SKIP` line.

## Checks

- red: bash scripts/smokes-cannot-pass-unrun-contract-smoke.sh
- green: bash scripts/smokes-cannot-pass-unrun-contract-smoke.sh state_corrupt bad_stage_id missing_worktree
- green: bash scripts/dashboard-clock-smoke.sh
- green: bash scripts/dashboard-liveness-smoke.sh

## Acceptance criteria

The worker and the verifier run all four Checks from the checkout root, one at a time. Each exits 0 after the change. The seat needs node, and the Git, jq, yq and Python that every tick smoke uses.

1. **A skip is not a pass (P-20261222-9ad8, part 1).** Check 1. `no_node`: each smoke exits 77 and prints only the `SKIP` line, and the liveness smoke's header says so. `runner`: the offline runner reports a failure for each and logs the line. `with_node` and Checks 3 and 4: with node, both still assert and pass.
2. **The three tick guards are covered (P-20261222-9ad8, part 3).** Check 2, on real ticks with a stub launcher. `state_corrupt`: with no backup and with a bad one, the repo halts, the file is left as found and no agent starts. `bad_stage_id`: the same halt for a bad current stage and a bad pending one. `missing_worktree`: no verifier attempt is spent, while the control with a worktree starts one: the stub launcher is called.
3. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only claimed paths changed, and in the two smokes only the exit status and the header line that lists it. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/smokes-cannot-pass-unrun-contract-smoke.sh`
- **Assertions digest:** `sha256:af0a7c869e19f7e662570c5da4fa7b2099389ef4fcf03819ef0c01deda68f8e8`
- **Oracle proof:** At `7c1cc006` Check 1 exits 1: `no_node: dashboard-clock-smoke.sh exits 0 without node, want 77`. `runner` is red too: `the offline runner counts a skipped dashboard-clock-smoke.sh as a pass`. The other four cases are controls and pass on the base. All six pass on a disposable stand-in, on the host in 15 seconds and in the Codex sandbox. Twelve altered stand-ins each turned their named case red, among them each halt removed, the worktree guard removed and a verifier spawn that fails or returns without starting anything (`mut416.log`, `mut416b.log`). The logs and the stand-in are author scratch, not committed.
- **Residual risk:** `no_node` hides node by running with `/usr/bin:/bin` alone, and fails with its own message on a host that keeps node there. The tick cases run a copy of the tree without `scripts/preflight-network.sh`, which would look up a host.
- **Preparation receipt:** Harness card. Seats checked, callers of the two smokes searched for, base red and stand-in green recorded, mutants run. Usage recorded by the parent.

## Out of scope

A separate `skipped` outcome in the offline runner, which another build clone owns. Removing the unreachable main-checkout branch from `spawn_verifier_for_stage`. The fixture-ledger half, which card 356 landed.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1M cache-inclusive tokens per worker/verifier pair, for one exit status in two files. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen block or a change outside Path claims fails acceptance.

## Family-specific notes

Everything runs offline in temporary directories with stub agents. No Check needs the process table.
