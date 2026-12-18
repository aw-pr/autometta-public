# Stage card 296: Keep single verifier previews read-only

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/296-verifier-dry-run
- **Proposal:** P-20261211-a4e0
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements the shell change. Opus 5.5 independently verifies the offline fixtures and diff. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus, 13 December 2026, read-only at `77e029b2` (read1.review, 296). The reviewer could not execute Checks. Author reproduced both reds separately and added a launch regression. See criterion 3 for the independent checks.
- **Path claims:** scripts/spawn-verifier.sh

## Surfacing concern

The single preview in stage 270 deliberately filters out the MCP file and starts with log and report directories already present. Both writes escape that check. Treat the frozen 270 comment about writing the MCP file as historical. Its prompt comparison remains binding. Both 270 and the MCP isolation fixture pre-create the launch directories.

## Objective

Print the single verifier prompt without creating or changing subscriber state.

## Inputs (read these in your own context)

- `scripts/spawn-verifier.sh`, single route through prompt rendering and launch.
- `scripts/models.sh`, `claude_mcp_config_argv_for_repo` and `codex_state_argv_for_repo`.
- `scripts/verifier-launch-hygiene-contract-smoke.sh`, single and panel previews.

## Deliverables

1. `scripts/spawn-verifier.sh` must defer directory creation and writable MCP setup until a real launch needs them.

## Constraints

Defer writes on the shared single route for both families, including cards declaring Requires GUI. Preserve the existing GUI flag and Chrome policy on real launches. Keep prompt checks and rendering on the preview path. Preserve real launch MCP isolation and panel delegation. The shared resolver writes its default file and the Claude launcher consumes its arguments. The single caller controls timing, so neither resolver nor panel needs editing.

## Checks

- red: bash scripts/verifier-dry-run-contract-smoke.sh
- red: bash scripts/verifier-dry-run-contract-smoke.sh seeded
- green: bash scripts/verifier-dry-run-contract-smoke.sh launch
- green: bash scripts/verifier-launch-hygiene-contract-smoke.sh single_preview
- green: bash scripts/verifier-launch-hygiene-contract-smoke.sh panel_dry_run
- green: bash scripts/mcp-isolation-smoke.sh

## Acceptance criteria

1. A single non-GUI Claude dry run exits zero with the dispatch prompt and correct verifier artefact path. It launches nothing, leaves absent state absent and preserves an existing state tree including seeded MCP bytes.
2. The single preview still matches the stubbed CLI prompt. Panel preview and real launch MCP isolation pass the named regressions. With only the stage ledger in state, the stubbed Codex CLI launch creates the log file and verifier directory and receives `--add-dir` followed by the physical subscriber state path.
3. The independent verifier runs `nl -ba scripts/spawn-verifier.sh` and `nl -ba scripts/models.sh` alongside the dispatch-base diff. Record file and line evidence for each of these checks. Missing evidence or a failed check blocks PASS.
   - Trace the single route through prompt rendering and the preview return for Claude and Codex, with Requires GUI both true and absent. Reject even temporary state writes, including creation followed by cleanup. Confirm the real Claude call still passes the GUI declaration to the resolver and preserves the manifest gate for `--chrome`. No browser launch is required.
   - Trace a real CLI launch from absent state. Verify the state directory exists before the Codex grant is resolved for dispatch, and that both launch directories are ready before use. Reject a missing grant or redirection to a missing log directory. The resolver silently omits the grant if it cannot enter state.

## Contract test

- **Test file:** `scripts/verifier-dry-run-contract-smoke.sh`
- **Assertions digest:** `sha256:12a158c02344b57d884fa595d52854b732d452f6e243f5b05c0707baa5c23aa0`
- **Oracle proof:** On `cc399ced` with the revised oracle, the default case exited 1 after rendering the prompt because the MCP file appeared. The seeded case independently exited 1 on changed state. The launch case exited 0 with both directories initially absent. The other three green Checks exited 0 on `48620fce`. The launcher, resolvers and both older smoke files match the reviewed `77e029b2` tree.
- **Residual risk:** Snapshots miss transient writes. The launch fixture needs an existing ledger for the PID update, so it cannot prove resolution order with no state directory. Criterion 3 covers both gaps.
- **Preparation receipt:** Harness class. Author traced claims and rehearsed focused regressions in the host shell. Claims reviewed and focused regressions rehearsed. Shared baseline at `f9bd1de3` (160/181 green) and named exclusions in `docs/reviews/2026-12-13-batch-290-299-baseline.md`. The admission receipt records the final revision, host and sandbox replay and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `scripts/spawn-verifier.sh` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use disposable local fixtures only. No live controller, provider calls, GUI or network required.
