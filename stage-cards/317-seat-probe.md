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
- **Cold read:** Claude Opus 5.5, 14 December 2026, read-only, no execution (`read1.review`, 317). Author disposition after review. Host denial, launcher contract, timeout and cleanup controls added. Criteria 3 and 4 cover ownership and actual host restrictions.
- **Path claims:** scripts/seat-probe.sh

## Surfacing concern

A smoke can work on the host and fail inside the worker sandbox. A launcher refusal tells the author nothing about the operation itself.

## Objective

Give authors a standalone offline preflight before seat selection, independent of any card, queue or agent.

## Inputs (read these in your own context)

- `scripts/card-test.sh`, workspace invocation and child start evidence.
- `scripts/seat-probe-contract-smoke.sh`, disposable launcher, Git and ps doubles.
- `scripts/panel-run-tree-smoke.sh`, group leader check relevant to 316. No dependency on 316.

## Deliverables

1. `scripts/seat-probe.sh` with usage and interpretation in the script.

## Constraints

Run `bash scripts/seat-probe.sh` without arguments. Compare the same four independent operations in fresh disposable directories on the invoking host and via `codex sandbox -P :workspace -C DIR --` with the local payload. Honour AUTOMETTA_CODEX_BIN as one executable path, default codex. Host means the current shell's restrictions. Never attempt elevation or escape a surrounding sandbox.

Use one launcher call for the entire sandbox payload, with its working directory under the supplied TMPDIR. Inherit the caller environment including PATH and fixture variables (TRACE, EVENTS, MODE, DOUBLE, SIDE and REAL_GIT), overriding HOME and Git configuration for isolation. Preserve launcher PATH changes in the payload. Never branch on fixture variables. Put all scratch under TMPDIR and remove it on every exit. Allow at most five seconds per seat using Python subprocess deadlines or equivalent portable supervision. Bound termination and cleanup within the smoke’s 15-second outer limit.

For write, create, read back and remove a scratch file. For git, invoke git on PATH to initialise a throwaway repository and verify it locally. Isolate HOME, Git configuration and hooks. Bound each seat, clean up scratch, keep diagnostics off stdout and avoid user state. No grants, network, agent execution, model selection or automatic seat changes.

For each seat start one short-lived disposable child as a new session leader. While it is alive run exactly `ps -o pgid= -p PID` via PATH and Python `os.getpgid(PID)` independently on that same child. Compare each result with the known child PID. Trim whitespace and require one decimal group ID from a successful ps. A denial, malformed result or wrong group fails only the affected operation. Never infer either result from the other. If child setup fails both are unavailable. Always terminate and reap only the owned child, including on error. Never enumerate processes, inspect another PID or signal a group.

Emit one JSON object with host and codex maps, each containing write, git, ps and getpgid. Report ok only on witnessed success, failed for a completed unsuccessful operation and unavailable for missing tools, launch refusal, timeout or absent completion evidence. Keep witnessed results independent. Exit 0 for a complete report including negative observations. Exit nonzero on internal reporting errors. This advisory report cannot approve a seat or skip replay.

## Checks

- red: bash scripts/seat-probe-contract-smoke.sh
- green: bash scripts/seat-probe-contract-smoke.sh controls
- green: bash scripts/seat-probe-contract-smoke.sh regression

## Acceptance criteria

1. In the writable Git fixture with forwarding and successful ps doubles both seats pass all four operations. Host-only Git and ps denials fail just those host fields with report exit 0. A Git denial confined to the child fails only codex.git. PATH controls supply padded success, denial and a wrong numeric group. The last two fail only codex.ps while codex.getpgid remains ok. The controls Check validates the double against a real disposable session leader.
2. Missing launcher, timeout, refusal and silent zero exit yield unavailable for all four child capabilities while host results remain intact. The existing unavailable-check regression passes. Observe exactly one sandbox invocation when present and one targeted ps per running seat. Leave no scratch, HOME, controller or unrelated fixture artefacts. No guarded command may fire.
3. Before running the candidate the verifier reviews the full diff with `nl -ba scripts/seat-probe.sh`. Cite lines showing both queries target the same owned live child, independent comparisons, bounded cleanup and reaping, missing tools and per-operation completion evidence. Trace every subprocess and write destination, deadline enforcement, partial completion and host write failure handling. Inspect the real sandbox route by source only. Reject process enumeration, unrelated actions, production writes, arbitrary input, extra permissions, inferred success from launcher status, host fallback or dispatch and admission effects. PATH guards and disposable directory checks cover only some of these risks.
4. After review the verifier alone runs `bash scripts/seat-probe-contract-smoke.sh observe` on the host. Record the actual host ps and getpgid statuses, revision and exit. This uses system ps with the launcher deliberately missing. Require a valid report and zero exit. Real host restrictions are observations. Do not request grants or substitute the deterministic results.

## Contract test

- **Test file:** `scripts/seat-probe-contract-smoke.sh`
- **Assertions digest:** `sha256:faa4d2b873f324f22aea80f1caf0dddd9370559c8d9c34d2d7bdb059abe719ca`
- **Oracle proof:** Operator extension on `f16991fb` replaces `sha256:2924940a4e3d5a74e1a668841f6363cf5ba9b7a085c0a14de7d80990a4afde86`. Red exited 1 at “missing offline seat probe”. Controls exited 0 on host and in the local Codex workspace sandbox. All three ps cases left getpgid equal to the child PID. The isolated 287 regression missed sandbox-check-1 once and passed unchanged on retry. Earlier launcher controls reached Git with exits 0 and 1 for forwarding and denial. Refusal and empty returned 1 and 0 without reaching the payload.
- **Residual risk:** Doubles cannot establish installed permissions or prove PID ownership. Criteria 3 and 4 require independent inspection and host observation.
- **Preparation receipt:** Harness class. Searched history and consumers, traced the single new path and rehearsed all three Checks with disposable HOME. Independent root. Parent owns preparation usage and final integrated replay. The existing regression checks adjacent behaviour only. Candidate proof requires the contract Check and verifier evidence.

## Budget

- **Preparation allowance:** Account separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all three Checks from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The verifier checks the digest and reviews the full dispatch-base diff. Only `scripts/seat-probe.sh` may change. Missing evidence, skipped Checks or changes outside scope fail acceptance. Put unrelated findings in `additional_findings`.

## Family-specific notes

The regression wrapper runs `scripts/card-test-unavailable-contract-smoke.sh` under isolated HOME, controller homes and scratch. Use the listed wrappers. No live controller, real agent, provider call, network or permission grant.
