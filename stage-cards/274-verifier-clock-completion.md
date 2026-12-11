# Stage card 274: Require verifier clock smoke to finish its assertions

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/274-verifier-clock-completion
- **Proposal:** P-20261211-f01f
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Repeat card 268's cross-family worker and verifier pairing. The verifier checks assertion coverage and shell exit behaviour independently.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Pinned the child shell for the macOS 3.2 reproduction. The verifier owns the orphan assertion diff review and the separate schema-backed run. A disposable rehearsal confirmed the schema invocation and PASS.

## Surfacing concern

On preparation base `765f92e0`, macOS Bash 3.2 prints `VERIFIER_ARTEFACTS_CONSUMED: unbound variable` at line 56 of `scripts/verifier-clock-smoke.sh`, exits 0 and never prints its PASS line. The orphan scan in `scripts/tick.sh` records consumed stage IDs in `CONSUMED_VERIFIER_STAGES`; the smoke still reads its old count. Seeding that old variable with 1 reached PASS for diagnosis, with the schema branch skipped because `jsonschema` was absent. That seed bypasses the orphan count assertion and is unsuitable as a fix.

## Objective

Make the normal smoke run finish every applicable assertion and emit its final PASS evidence. Return nonzero when a fixture assertion fails or the shell aborts before completion.

## Inputs (read these in your own context)

- `scripts/verifier-clock-smoke.sh` (full smoke, including the optional schema branch)
- `scripts/tick.sh` (`consume_orphaned_verifier_artefacts`, `consume_verifier_artefact`, `stamp_verifier_completion`)
- `scripts/proposals.sh` (receipt freshness and citation lookup)
- `schemas/state.yaml.json` (verifier completion receipt)
- `scripts/verifier-clock-contract-smoke.sh` (earlier frozen contract)
- `scripts/verifier-clock-completion-contract-smoke.sh` (frozen oracle)

## Deliverables

1. Repair `scripts/verifier-clock-smoke.sh` so the orphan assertion validates actual consumption of exactly the expected fixture stage using the production scan result and still checks the observed stamp. Fix any further smoke-only defects uncovered once the entire run is reachable.
2. Make incomplete runs fail closed at the smoke's public invocation. A valid fixture finishes with one final `PASS: verifier-clock-smoke` line and exit 0. Fixture assertion failures and premature shell aborts return nonzero and emit no PASS marker.

## Constraints

- Preserve the substance and negative cases of every existing assertion. Retain the schema check when `jsonschema` is installed. Do not turn the stale count into a constant, seed it from the environment, or substitute fixture values for the production scan result.
- Change only `scripts/verifier-clock-smoke.sh`. The frozen oracle and historical frozen blocks are fixed. Preserve the diagnostic fragment `same artefact path reused the older stamp`, overridable top-level `sleep` and in-shell `date -u +%Y-%m-%dT%H:%M:%SZ` seams and temporary directory cleanup. Under Bash 3.2 guard unset or empty array expansion under nounset. Keep runs offline and isolated from live state and the proposal ledger.

## Checks

- red: bash scripts/verifier-clock-completion-contract-smoke.sh
- green: bash scripts/verifier-clock-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check on the candidate and record status and output. Both also run `bash scripts/verifier-clock-smoke.sh` directly. Its base exit 0 is misleading without the PASS line, so the oracle judges both. On the candidate the target smoke exits 0 with exactly one final `PASS: verifier-clock-smoke` line and no assertion or nounset diagnostic. The frozen oracle also invokes the actual smoke with two broken fixtures. A fixed clock reaches the second-dispatch assertion and fails with no PASS. An injected fixture command abort returns nonzero with its diagnostic and no PASS.
2. The verifier reviews the diff against the dispatch base and confirms that the orphan check still detects missing, incorrect or extra consumption, and that dispatch stamping and replay, receipt and digest binding, proposal freshness and citation, and schema acceptance and stray-field rejection retain their assertions. On this host run `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH" /bin/bash -x scripts/verifier-clock-smoke.sh` and require exit 0, a trace of the Python invocation with the state schema and the final PASS. This Python was probed with `import jsonschema` at preparation. If unavailable, use another existing Python with that module and document the path in the local report. A skipped branch cannot supply that evidence. Report additional findings separately unless they break these criteria.

## Contract test

- **Test file:** `scripts/verifier-clock-completion-contract-smoke.sh`
- **Assertions digest:** `sha256:c5df4e22006867dba2261953b5be985ddf47299b55c2e97654b828cd2a778243`
- **Oracle proof:** On `765f92e0` with macOS Bash 3.2, the full oracle exits 1 at `fixture abort returned zero`. The `frozen-clock` control passes because the production smoke fails the second-dispatch assertion with nonzero status and no PASS. Run alone, `fixture-abort` exits 1 because the target prints the injected abort and returns zero. Run alone, `clean` exits 1 because the target returns zero, prints the obsolete-variable diagnostic and never reaches PASS. Candidate success remains to be demonstrated.

- **Preparation receipt:** See `docs/reviews/2026-12-11-run-fixes-and-wave-2.md` for the shared 143/163 baseline, all 20 exclusions and rehearsal method. Reviewed consumers and lessons, reproduced the stated red and checked a disposable positive control. The Checks select regressions for the listed deliverables.

## Out of scope

Production tick, proposal or schema changes. Changes to other smokes or dispatch policy.

## Budget

- **Preparation allowance:** Measured separately in the shared batch receipt. No runtime cap change.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 20 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker and verifier attempt combined. One initial attempt and at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record `/bin/bash --version` and each Check's command, revision and exit status with its terminal output. The verifier records the frozen digest, schema branch evidence and diff scope.

## Family-specific notes

The smoke creates its own temporary subscriber, state and ledger. Use Bash, jq, shasum and Python 3. The schema evidence also needs an available Python `jsonschema` installation.
