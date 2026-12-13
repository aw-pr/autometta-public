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
- **Cold read:** Pending independent Claude review before admission.
- **Path claims:** scripts/spawn-verifier.sh

## Surfacing concern

The single preview in stage 270 deliberately filters out the MCP file and starts with log and report directories already present. Both writes escape that check.

## Objective

Print the single verifier prompt without creating or changing subscriber state.

## Inputs (read these in your own context)

- `scripts/spawn-verifier.sh`, single route through prompt rendering and launch.
- `scripts/models.sh`, `claude_mcp_config_argv_for_repo`.
- `scripts/verifier-launch-hygiene-contract-smoke.sh`, single and panel previews.

## Deliverables

1. `scripts/spawn-verifier.sh` must defer directory creation and writable MCP setup until a real launch needs them.

## Constraints

Keep prompt checks and rendering on the preview path. Preserve real launch MCP isolation and panel delegation. The shared resolver writes its default file and the Claude launcher consumes its arguments. The single caller controls timing, so neither resolver nor panel needs editing.

## Checks

- red: bash scripts/verifier-dry-run-contract-smoke.sh
- green: bash scripts/verifier-launch-hygiene-contract-smoke.sh single_preview
- green: bash scripts/verifier-launch-hygiene-contract-smoke.sh panel_dry_run
- green: bash scripts/mcp-isolation-smoke.sh

## Acceptance criteria

1. A single non-GUI Claude dry run exits zero with the dispatch prompt and correct verifier artefact path. It launches nothing, leaves absent state absent and preserves an existing state tree including seeded MCP bytes.
2. The single preview still matches the stubbed CLI prompt. Panel preview and real launch MCP isolation pass the named regressions.

## Contract test

- **Test file:** `scripts/verifier-dry-run-contract-smoke.sh`
- **Assertions digest:** `sha256:e5d1504e0a07819119199aa7df90e3ed23be0dd21ddc30d43f2f08421a0ca522`
- **Oracle proof:** On `48620fce`, the red Check exited 1 after rendering the prompt because the default MCP file appeared. Running the seeded case alone also exited 1 on changed state. All three green Checks exited 0.
- **Residual risk:** Final snapshots miss transient writes. The verifier checks the diff for setup before the dry-run return.
- **Preparation receipt:** Harness class. Claims traced and focused regressions rehearsed on `48620fce` in the author host shell. Full frozen suite not replayed here. The operator owns the independent cold read, final replay and admission receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `scripts/spawn-verifier.sh` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use disposable local fixtures only. No live controller, provider calls, GUI or network required.
