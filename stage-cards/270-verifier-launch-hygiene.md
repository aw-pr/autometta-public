# Stage card 270: A launcher hands back its PID at once, and a panel dry run launches nothing

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/270-verifier-launch-hygiene
- **Proposal:** P-20261129-fd4f, P-20261126-fccc
- **Capabilities:** orchestration
- **Depends on:** 265-verifier-writes-card-named-evidence
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. Five one-line redirections and one early exit in two launch scripts, but in the code every dispatch goes through, so medium worker effort. The cases are exact, so no frontier tier.
- **Open decisions:** 1. What the panel preview prints. Recommended: one line per member, `panel-0: `, `panel-1: ` and `panel-2: ` each followed by the identity a real launch registers for that member and its route, then, verbatim, the Codex member's prompt as a real launch hands it (the `render_panel_prompt` output with the absolute artefact path `<repo-root>/state/verifiers/<stage-id>.panel/codex.json`, followed by the matched lessons, built the way `run_panel` builds it), then exit 0. The single route's preview is the prompt alone because it launches one agent; three agents need their names said. 2. Whether the panel preview needs a working route. "Route" here means everything the panel preflight checks: the configured auth mode of each family (the Claude members need `api`), the credential references, `op-fetch` on `PATH`, the SDK script and the sibling `CODEX_HOME`. Recommended: none of it is needed. The preview comes after the required contract check and the lesson match and before that preflight, exactly where the single route's preview sits, so a dry run works on a host with no API route set up. 3. Who honours the dry run. Recommended: `scripts/spawn-verifier-panel.sh` itself, so a direct call and `autometta panel` (its `--read-only` mode) are covered as well as the delegation from `spawn-verifier.sh`, and a dry run wins over `--read-only`. A "no" to any of the three changes the frozen `panel_dry_run` or `panel_dry_run_no_route` case and needs a new digest.
- **Seat gap:** check 14: `panel-run-tree-smoke.sh` reads the panel's process group with `ps -o pgid=`, which a Codex workspace-write seat was denied on card 198; the verifier seat runs it
- **Cold read:** GPT-6.2 Sol (Codex, read-only) on 11 December 2026, pooled with cards 262 to 271; four material findings. Decisions: still the operator's (Open decisions unchanged in substance), "route" defined in decision 2, and the oracle tightened so member labels must be non-empty, name the registered identity and carry the exact Codex prompt with its lessons. Hidden state writes: real gap, the delegating path's `mkdir` added to Deliverable 1 and frozen with a fresh-tree case. Worker evidence: registration now asserted in every launch case, and `panel-run-tree-smoke.sh` declared as a worker-seat gap. Dispatch prerequisite: already met by the `Depends on: 265-verifier-writes-card-named-evidence` line, and that oracle is a `red/green after 265` Check, so it is judged green only once 265 has landed.

## Surfacing concern

Two defects in the launch path, both found by verifiers on other cards.

Stage 197's verifier (P-20261129-fd4f) found that a caller reading a launcher's stdout to get the returned PID blocks until the launched agent exits. It reproduced a 12-second wait against a 15-second stub. The cause is a wrapped launch: a `( cd "$work_dir" && ... ) &` subshell whose own stdout is the caller's. The commands inside redirect, but under the `/bin/bash` 3.2 every launcher runs on, the subshell does not exec its last command, so it keeps the caller's pipe open for as long as the agent runs. The fixer is started exactly this way (`pid="$(... spawn-worker.sh --role fixer ...)"` in `scripts/phat-controller.sh`), so a Claude fixer blocks the tick turn that starts it.

Probed on `08131bb` with a 30-second stub agent and `pid="$(launcher ...)"`, every wrapped launch blocks and every unwrapped one returns at once:

| Launch | Where | Caller returned |
|---|---|---|
| Claude CLI verifier | `scripts/spawn-verifier.sh`, the `claude -p` branch | after 33 s, agent gone |
| Claude SDK verifier | `scripts/spawn-verifier.sh`, `claude_transport == sdk` | after 33 s, agent gone |
| Claude agent SDK verifier | `scripts/spawn-verifier.sh`, `claude_transport == agent-sdk` | after 33 s, agent gone |
| Codex SDK verifier | `scripts/spawn-verifier.sh`, `codex_transport == sdk` | after 33 s, agent gone |
| Claude worker, fixer or referee | `scripts/spawn-worker.sh`, the `claude)` branch (one line for all three roles) | after 33 s, agent gone |
| Codex CLI verifier and worker, cloud and api | no wrapping subshell | at once |
| Verifier panel | `scripts/spawn-verifier-panel.sh` redirects its background subshell itself | at once |

The proposal and the first reading named only the Claude CLI line. The three SDK lines look redirected because the redirection sits on the last command inside the parentheses, but they block the same way. The referee is started with its stdout sent to a file, not a pipe, so it does not block today; it shares the worker's launch line and is fixed with it.

Stage 189's verifier (P-20261126-fccc) found that a verifier dry run on a panel card is not read-only. `scripts/spawn-verifier.sh` `exec`s `scripts/spawn-verifier-panel.sh` as soon as it sees a panel card, before its `AUTOMETTA_DRY_RUN` guard, and the panel script has no dry-run handling. A dry run therefore launches the three members in the background, removes the previous synthesis, truncates the synthesis log and writes `verifier_pid` into `state.yaml`. Card 192 stopped the dry run writing lesson receipts and left the rest to this proposal.

Who uses the dry run. Only `scripts/spawn-verifier.sh` and `scripts/lesson-receipts.sh` read `AUTOMETTA_DRY_RUN`. The tick, `autometta card-test`, `--print-transport` and `--check-route` never set it. Its callers are smokes: `no-operator-dotfiles-contract-smoke.sh` (card 213) and card 265's oracle read the single preview as the prompt; `contract-gate-reliable-contract-smoke.sh` (card 212) uses it with the panel on to reach the required contract check and expects exit 1 from a refusal; `panel-receipts-contract-smoke.sh` (card 193) expects a panel dry run to exit 0; `lesson-receipts-panel-smoke.sh` ignores its status.

## Objective

A caller that reads a launcher's stdout gets the PID as soon as the agent has started, and that PID is the live process the tick records and watches. A verifier dry run on a panel card launches nothing, writes nothing under `state/`, and prints the panel it would have launched.

## Inputs (read these in your own context)

- `scripts/spawn-verifier.sh`: `main`, from the panel delegation (`is_panel_mode`) through the `AUTOMETTA_DRY_RUN` guard to the launch `case "$family"` and the `pid="$!"` and `disown` that follow it
- `scripts/spawn-worker.sh`: the launch `case "$family"` in `main` and the `pid="$!"` and `disown` after it
- `scripts/spawn-verifier-panel.sh`: `main` (the contract context, the lesson match, the preflight and the background launch) and `render_panel_prompt`
- `scripts/phat-controller.sh`: the fixer and referee calls to `spawn-worker.sh`
- `docs/lessons.md`: gotchas 1, 6, 9 and 12 (stdin from `/dev/null`, the stream-json pipe into `claude-token-log.sh`, `disown` straight after `$!`, argument arrays)
- `scripts/contract-gate-reliable-contract-smoke.sh` case `base-tip-in-command` and `scripts/panel-receipts-contract-smoke.sh` around its dry run: the two frozen callers of the panel dry run
- `scripts/verifier-launch-hygiene-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/spawn-verifier.sh`: each of the four wrapped launches in the table (Claude CLI, Claude SDK, Claude agent SDK, Codex SDK) gives the wrapping subshell its own stdin, stdout and stderr, sending stdout and stderr to the verifier log. The PID printed, recorded as `verifier_pid` and registered is still the wrapping subshell's. Also move the `mkdir -p` of `state/logs` and `state/verifiers` in `main` below the panel delegation, so a panel dry run on a fresh tree creates no directory either; the single route keeps creating them as today.
2. `scripts/spawn-worker.sh`: the same for the `claude)` launch, which serves the worker, the fixer and the referee.
3. `scripts/spawn-verifier-panel.sh`: when `AUTOMETTA_DRY_RUN=1`, after the required contract check and the lesson match and before the route and credential preflight, print the preview of Open decision 1 and exit 0. Nothing is launched and no file or directory under `state/` is created, changed or removed. This holds with or without `--read-only`, and whether the script was called directly or through `spawn-verifier.sh`.

## Constraints

Path claims: `scripts/spawn-verifier.sh`, `scripts/spawn-worker.sh`, `scripts/spawn-verifier-panel.sh`.

- Gotcha 1: the agent's own stdin stays `/dev/null` (frozen: the stub agent checks its stdin while the launcher is given an open stdin of its own).
- Gotcha 6: a Claude CLI launch still pipes `--output-format stream-json --verbose` output through `scripts/claude-token-log.sh` into the log, with stderr unfiltered, so the log keeps one `Total tokens:` line (frozen).
- Gotcha 9: `disown "$pid"` stays straight after `pid="$!"`, and the PID stays the wrapping subshell, a live process that leads its own group in `spawn-worker.sh` (`set -m`) and lives as long as the agent. No double fork, `setsid` or `nohup` that hands back a PID which exits early (frozen: the printed PID is alive while the agent runs and exits after it; the `disown` line is read from the diff).
- Gotcha 12: argument lists stay arrays expanded quoted; `--effort` and its level reach the CLI as two arguments (frozen).
- The single route's preview is unchanged: it prints the prompt a real launch hands the CLI and nothing else (frozen by comparison with the prompt a stub receives, never by literal text, so it holds on either side of card 265). It still writes `state/mcp-config-empty.json` before the preview, as on the base; that file is not judged.
- The panel's required contract check still runs before the dry-run exit. `contract-gate-reliable-contract-smoke.sh` relies on a dry run with the panel on reaching a refusal and exiting 1, and `panel-receipts-contract-smoke.sh` on a clean panel dry run exiting 0.
- Keep `render_panel_prompt` and `sed_replacement_escape` as top-level functions under those names in `scripts/spawn-verifier-panel.sh`, each opened by a `name() {` line and closed by a `}` line at column 0. Card 265's oracle lifts both out of the file with an `awk` range on exactly that shape.
- `--print-transport`, `--check-route`, `--classify`, the panel's `--read-only` run without a dry run and the panel's background launch behave as today.
- Card 265 edits how both verifier scripts render the prompt; this card edits launch and dry-run control flow in the same files. Locate edits by function and branch, not by line number.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). Three read this card's claimed files: `panel-receipts-contract-smoke.sh` (193, a live ledger lesson id), `dependency-graph-smoke.sh` (no `jsonschema` module) and `budget-fail-closed-smoke.sh` (167, h2). `landing-dispatch-smoke.sh` ("missing log line: worker 02-next") drives the worker launcher too. The verifier confirms each first failure is unchanged; a known-red is judged unchanged from base unless its first failure is of a different kind, and the verifier is never asked to reproduce an exact timing. A Check that fails once under load is decided by a serial rerun (`claude-chrome-smoke.sh` was seen to flake under parallel load in card 265's rehearsal).

## Checks

- red: bash scripts/verifier-launch-hygiene-contract-smoke.sh
- green: bash scripts/verifier-tick-wake-smoke.sh
- green: bash scripts/effort-flags-smoke.sh
- green: bash scripts/log-streams-smoke.sh
- green: bash scripts/local-route-smoke.sh
- green: bash scripts/mcp-isolation-smoke.sh
- green: bash scripts/sandbox-grants-smoke.sh
- green: bash scripts/state-writable-smoke.sh
- green: bash scripts/claude-chrome-smoke.sh
- green: bash scripts/small-dispatch-fixes-smoke.sh
- green: bash scripts/verifier-route-matrix-smoke.sh
- green: bash scripts/verifier-route-recovery-contract-smoke.sh
- green: bash scripts/verifier-bake-off-route-smoke.sh
- green: bash scripts/panel-run-tree-smoke.sh
- green: bash scripts/lesson-receipts-panel-smoke.sh
- green: bash scripts/lesson-receipts-smoke.sh
- green: bash scripts/lesson-receipts-core-contract-smoke.sh
- green: bash scripts/lesson-outcomes-contract-smoke.sh
- green: bash scripts/no-operator-dotfiles-contract-smoke.sh
- green: bash scripts/contract-gate-reliable-contract-smoke.sh
- green: bash scripts/contract-check-fails-attempt-contract-smoke.sh
- green: bash scripts/named-verifier-contract-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/verify-sdk-schema-path-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/advisor-order-smoke.sh
- green: bash scripts/fixer-role-contract-smoke.sh
- green: bash scripts/fixer-role-follow-ups-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/referee-worktree-investigation-contract-smoke.sh
- green: bash scripts/card-digest-at-queue-contract-smoke.sh
- green: bash scripts/codex-card-quota-smoke.sh
- green: bash scripts/envelope-migration-smoke.sh
- green: bash scripts/landing-correctness-contract-smoke.sh
- green: bash scripts/landing-hygiene-contract-smoke.sh
- green: bash scripts/network-fault-smoke.sh
- green: bash scripts/reserve-default-smoke.sh
- green: bash scripts/local-worktree-write-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/collect-missing-failure-class-contract-smoke.sh
- green: bash scripts/effective-role-preflight-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh
- green: bash scripts/fix-round-ceiling-contract-smoke.sh
- green: bash scripts/reap-fix-loop-contract-smoke.sh
- green: bash scripts/repair-role-exit-wake-contract-smoke.sh
- green: bash scripts/reassess-same-visit-contract-smoke.sh
- green: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/live-lesson-lookup-contract-smoke.sh
- green: bash scripts/proposals-smoke.sh
- green: bash scripts/gate-smoke.sh
- red/green after 265-verifier-writes-card-named-evidence: bash scripts/verifier-evidence-writes-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's seven cases are the whole of its coverage. Each launch case reads the PID the way the tick and the fixer path do, from the launcher's stdout through a pipe, with a stub agent that lives until the case releases it.
   - `verifier_cli`: a Claude CLI verifier. The caller has the PID while the agent is still running; the PID is the recorded `verifier_pid`, is registered, is alive while the agent runs and exits after it. The agent's stdin is `/dev/null`, `--effort` and `high` are two arguments, and the log holds the agent's stderr, the result text and exactly one `Total tokens: 1234` line.
   - `verifier_sdk_routes`: the Claude SDK, Claude agent SDK and Codex SDK verifiers each return their PID while the agent runs, with the same PID and registration checks and a `/dev/null` stdin.
   - `worker_cli`: a Claude worker from `spawn-worker.sh` meets `verifier_cli`'s checks against `worker_pid` and the worker log. The fixer and referee share this launch line, so this case covers them.
   - `codex_cli_guard`: a Codex CLI verifier still returns at once, recorded and registered (a guard; green on the base).
   - `single_preview`: a single-route dry run launches nothing, leaves `state/` as it was (the MCP config file aside), and prints exactly the prompt a real launch of the same card hands the CLI (a guard; green on the base).
   - `panel_dry_run`: on a panel card with an earlier synthesis, member votes, logs and a recorded `verifier_pid`, a dry run through `spawn-verifier.sh` exits 0, launches nothing, leaves every path under `state/` byte-identical, and prints the preview of Open decision 1. A real launch of the same card (with a ledger lesson that matches it) then starts three members; each `panel-N: ` line names the identity registered for member N, and the preview contains the Codex member's prompt exactly as that launch handed it, lessons included.
   - `panel_dry_run_no_route`: with no API route for the Claude members, the same dry run still exits 0 with the preview; a direct `spawn-verifier-panel.sh` dry run, with and without `--read-only`, does the same; none launches or writes anything. On a fresh tree with no `state/logs` or `state/verifiers`, a dry run through `spawn-verifier.sh` creates neither.
2. The independent verifier confirms from the diff against the recorded dispatch base that only the three claimed files changed, that `disown "$pid"` still follows `pid="$!"` in both launchers, that no wrapped launch in either launcher keeps the caller's stdout, and that the panel's dry-run exit comes after the required contract check and before the route preflight. It runs `bash scripts/panel-receipts-contract-smoke.sh`, `bash scripts/dependency-graph-smoke.sh`, `bash scripts/budget-fail-closed-smoke.sh` and `bash scripts/landing-dispatch-smoke.sh` and confirms each first failure is unchanged from base. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/verifier-launch-hygiene-contract-smoke.sh`
- **Assertions digest:** `sha256:8a9af0151412570cd1f986a968037d82bc8b9b36c3c93a10ef59a6823c2beb4e`
- **Oracle proof:** On dev `08131bb` with `AUTOMETTA_HOME` exported to a temporary directory, each case run alone:
  - `verifier_cli` exits 1 after 78 seconds at "the caller got the PID only after the agent exited (the launcher held the caller's stdout open)".
  - `verifier_sdk_routes` exits 1 at the same message for its first route, "(claude sdk)". The agent SDK and Codex SDK routes were probed separately on the base with a 30-second stub and blocked the caller for 33 seconds each.
  - `worker_cli` exits 1 at the same message.
  - `panel_dry_run` exits 1 at "the panel dry run changed state/", listing new `active-agents` entries for the launched members and the rewritten member logs.
  - `panel_dry_run_no_route` exits 1 at "a panel dry run with no api route exited non-zero", with the panel's "requires the claude verifier route in api mode" preflight refusal.

  Re-proved after the cold read on the new digest with the same first failures for every case.
  - `codex_cli_guard` and `single_preview` pass, as guards should.

  Witnesses: in every launch case the stub agent started (the check after "the stub agent never started" was reached) and the launcher printed a numeric PID, so each red is the held pipe and not the fixture. In `panel_dry_run` the new registry entries show the base reached the panel's background launch. Positive control: a stand-in in a scratch worktree outside the repo moved stdout and stderr onto the wrapping subshell of the five launches and added the dry-run exit to `spawn-verifier-panel.sh` after `derive_artefact_glob`, building the Codex prompt as `run_panel` does, and moved the delegating path's `mkdir` below the panel delegation. All seven cases and the full run passed twice, in about 35 seconds. Eleven mutants of the stand-in stayed red: the three SDK lines reverted (`verifier_sdk_routes`), the worker line reverted (`worker_cli`), a double fork whose printed PID exits at once (`verifier_cli`, "printed PID ... is not alive while the agent runs"), both stdin redirections dropped (`verifier_cli`, "the agent's stdin is not /dev/null"), the `claude-token-log.sh` pipe dropped (`verifier_cli`, "found 0" `Total tokens` lines), the guard placed in `spawn-verifier.sh` only (`panel_dry_run_no_route`, the direct call has no preview), the guard placed after the route preflight (`panel_dry_run_no_route`), the guard placed after the foreground synthesis and log writes but before the launch (`panel_dry_run`, "the panel dry run changed state/"), the `mkdir` left above the delegation (`panel_dry_run_no_route`, "a panel dry run on a fresh tree created: ./logs ./verifiers"), the preview's prompt rendered with the relative artefact path (`panel_dry_run`, "does not carry the Codex prompt a real launch hands that member"), and an empty `panel-0: ` label (`panel_dry_run`). Either base: with lane 265's stand-in applied alone, `panel_dry_run` and `panel_dry_run_no_route` fail with the same first messages and both guards pass (the three launch cases were not rerun there, because card 265 does not touch the launch lines); with both stand-ins applied, this oracle and card 265's `verifier-evidence-writes-contract-smoke.sh` both pass.
- **Regression rehearsal:** On `08131bb` and on the stand-in, each run with a fresh `AUTOMETTA_HOME`, four at a time, every green Check above except the card 265 oracle exited 0 on both trees (52 smokes: the 38 that name a launcher, then 14 that reach one through the tick, the fix loop or `phat-controller.sh` behind a stub `op-fetch`). That oracle passed with both stand-ins applied together. `panel-receipts-contract-smoke.sh`, `dependency-graph-smoke.sh`, `budget-fail-closed-smoke.sh` and `landing-dispatch-smoke.sh` exited 1 on both trees with the baseline first failures; `panel-receipts` passes its dry-run step on both and fails later at "before consumption, want exposures for members 1 (Sonnet) and 2 (Codex) only". `sdk-cache-smoke.sh` needs a live API key and was not run. After the cold-read fold-in moved the delegating `mkdir` in the stand-in, the twelve Checks that drive `spawn-verifier.sh` directly were rerun on it: the eleven greens exited 0 and `panel-receipts` kept its baseline first failure.

## Out of scope

- The verifier classify launch (`--classify`), which waits for its child on purpose.
- Codex CLI launches and the panel's background launch, which already return at once.
- Card 265's prompt wording and evidence directory.
- The single route writing `state/mcp-config-empty.json` before its preview.
- Running launchers under a newer bash, where a subshell may exec its last command; the fix must hold on `/bin/bash` 3.2 and does not depend on that.

## Budget

- **Preparation allowance:** none set. The preparation checkpoint was removed on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and use temporary directories. The oracle puts a stub `op-fetch` first on `PATH` (and stub `claude` and `codex` that fail if called directly), so no provider is called and no credential is read. It needs `yq`, `jq`, `python3`, `pkill` and `agent-whoami` on `PATH`. Green, the whole file takes about 35 seconds. Red on the base, each launch case waits for its stub's 60-second cap before failing, so a base run of one launch case takes about 70 seconds. The checks are structural, not timed: the cap only decides how long a red takes. `verifier-tick-wake-smoke.sh` and `small-dispatch-fixes-smoke.sh` start short-lived stub agents and are unaffected by the change in timing.
