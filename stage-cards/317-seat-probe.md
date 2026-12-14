# Stage card 317: Compare host and Codex smoke capabilities before assigning seats

## Metadata

- **Authored:** 2026-12-14
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/317-seat-probe
- **Source:** Operator request, 14 December 2026
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements the standalone tool. Opus 5.5 independently verifies the offline fixtures and diff. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Pending combined Claude review by the parent before admission.
- **Path claims:** scripts/seat-probe.sh

## Surfacing concern

A smoke can work on the host and fail inside the worker sandbox. A launcher refusal tells the author nothing about the operation itself.

## Objective

Give authors a standalone offline preflight before seat selection, independent of any card, queue or agent.

## Inputs (read these in your own context)

- `scripts/card-test.sh`, workspace invocation and child start evidence.
- `scripts/seat-probe-contract-smoke.sh`, disposable launcher and Git doubles.

## Deliverables

1. `scripts/seat-probe.sh` with usage and interpretation in the script.

## Constraints

Run `bash scripts/seat-probe.sh` without arguments. Compare the same two independent operations in fresh disposable directories on the invoking host and via `codex sandbox -P :workspace -C DIR --` with the local payload. Honour AUTOMETTA_CODEX_BIN as one executable path, default codex. Host means the current shell's restrictions. Never attempt elevation or escape a surrounding sandbox.

For write, create, read back and remove a scratch file. For git, invoke git on PATH to initialise a throwaway repository and verify it locally. Isolate HOME, Git configuration and hooks. Bound each seat, clean up scratch, keep diagnostics off stdout and avoid user state. No grants, network, agent execution, model selection or automatic seat changes.

Emit one JSON object with host and codex maps, each containing write and git. Report ok only on witnessed success, failed for a completed unsuccessful operation and unavailable for missing tools, launch refusal, timeout or absent completion evidence. Keep witnessed results independent. Exit 0 for a complete report including negative observations. Exit nonzero on internal reporting errors. This advisory report cannot approve a seat or skip replay.

## Checks

- red: bash scripts/seat-probe-contract-smoke.sh
- green: bash scripts/seat-probe-contract-smoke.sh regression

## Acceptance criteria

1. With the forwarding double both seats pass both operations. A Git denial confined to the child fails only codex.git. The double observes the workspace invocation and the attempted Git operation.
2. Missing launcher, refusal and silent zero exit yield unavailable for both child capabilities while host results remain intact. The existing unavailable-check regression passes.
3. The verifier runs `nl -ba scripts/seat-probe.sh` and cites lines for identical operations, bounded execution, cleanup, missing tools and per-operation completion evidence. Reject inferred success from launcher status, host fallback, arbitrary command input, extra permissions or any dispatch or admission side effect. Inspect the default route without starting a real agent.

## Contract test

- **Test file:** `scripts/seat-probe-contract-smoke.sh`
- **Assertions digest:** `sha256:2924940a4e3d5a74e1a668841f6363cf5ba9b7a085c0a14de7d80990a4afde86`
- **Oracle proof:** On `71d7ea3b` the first Check exited 1 at “missing offline seat probe” after creating the doubles. Separate payload controls reached Git with exits 0 and 1 for forwarding and denial. Refusal and empty returned 1 and 0 without reaching the payload. The isolated regression exited 0.
- **Residual risk:** Doubles test classification, not the installed sandbox's permissions. Criterion 3 checks the route and limits. A real machine's capabilities are observations, never fixed pass expectations.
- **Preparation receipt:** Harness class. Searched history and consumers, traced the single new path and rehearsed both Checks with disposable HOME. Independent root. Combined cold read, preparation usage and final integrated replay belong to the parent admission receipt.

## Budget

- **Preparation allowance:** Account separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run both Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the digest and reviews the full dispatch-base diff. Only `scripts/seat-probe.sh` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. Put unrelated findings in `additional_findings`.

## Family-specific notes

The regression wrapper runs `scripts/card-test-unavailable-contract-smoke.sh` under isolated HOME, controller homes and scratch. Use the listed wrappers. No live controller, real agent, provider call, network or permission grant.
