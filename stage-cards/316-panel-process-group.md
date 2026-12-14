# Stage card 316: Check the panel process group without ps

## Metadata

- **Authored:** 2026-12-14
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/316-panel-process-group
- **Source:** Operator request, 14 December 2026.
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 implements the bounded shell script change. Opus 5.5 independently verifies the evidence and diff. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Pending combined Claude review by the parent orchestrator before admission.
- **Path claims:** scripts/panel-run-tree-smoke.sh

## Surfacing concern

The Codex workspace denies /bin/ps. A live panel leader fails the ownership assertion before the panel outcomes can be checked. Stages 170, 291 and 298 needed host evidence.

## Objective

Read the actual process group of the recorded verifier PID on both seats. Keep the requirement that the live panel leads its own group.

## Inputs (read these in your own context)

- `scripts/panel-run-tree-smoke.sh`, helper and live panel assertions.
- `stage-cards/170-the-panel-verifies-the-run-tree.md`, criterion 1 and owner digest.
- `scripts/spawn-verifier-panel.sh`, supervisor launch.

## Deliverables

1. In `scripts/panel-run-tree-smoke.sh` replace only the body of the existing panel_process_group function before the frozen block. Use Python 3 os.getpgid on the supplied numeric PID and print the decimal group ID.

## Constraints

Admission prerequisite for the orchestrator only. Before queueing, complete the authorised 170 oracle correction and proof. Extract the ps pipeline into panel_process_group immediately before the opening marker, leaving the frozen comparison against vpid intact with the helper call. Record the new digest on 170 and verify it. Stop if this base is missing or differs. The worker never edits a frozen block, marker, owner card or digest.

Preserve the helper signature and location. Fail non-zero without a group on lookup or interpreter failure. No ps fallback, guessed PID, fake process, relaxed equality, wider permissions or changes to launch, liveness, registration or cleanup.

## Checks

- red: bash scripts/panel-process-group-contract-smoke.sh

## Acceptance criteria

1. Both seats run the Check. With ps unavailable a real session leader returns its PID. A live inheriting child returns its parent's group and fails the frozen equality. A reaped PID returns non-zero without a group and fails the equality.
2. Both seats also run `bash scripts/panel-run-tree-smoke.sh` with isolated HOME and Git config. Require exit 0 and the final PASS line independently in the worker's normal Codex workspace and on the verifier host. Record both results. This mandatory regression has different base colours by seat, green on host and red in the sandbox. No GAP or substitute result counts.
3. The verifier runs `nl -ba scripts/panel-run-tree-smoke.sh` and `scripts/check-contract-test-gate.sh print scripts/panel-run-tree-smoke.sh`. Compare the digest with 170 and the dispatch base. Cite the supplied PID, os.getpgid call, error propagation, unchanged equality and helper-only diff. Reject a missing witness.

## Contract test

- **Test file:** `scripts/panel-process-group-contract-smoke.sh`
- **Assertions digest:** `sha256:877876e5e88eba0dd539176711b51b298ee3cc8997bb9549838b362415666bb5`
- **Oracle proof:** On an isolated copy of 71d7ea3b with the planned 170 extraction, the Check exited 1 on both seats at the real leader, helper exit 127 without ps. Full regression passed on host and failed at 70-panel-pass with /bin/ps denied in the Codex workspace. A scratch Python helper passed the Check and full regression on both seats. Both helper versions gave owner digest sha256:dfa1d6397b58e4cab25537020dbcba338e392b44b8c278cc494c0136fb62e4a5. No live re-freeze claimed.
- **Residual risk:** The focused Check extracts the final helper before the marker. Criterion 2 exercises the complete caller and criterion 3 checks the implementation and ownership boundary.
- **Preparation receipt:** Harness class. Claims and focused regressions reviewed in isolated HOME. Combined baseline, final HEAD replay, review disposition and separate preparation usage pending with the parent.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, status and observations. The independent verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `scripts/panel-run-tree-smoke.sh` may change. Missing evidence, skipped criteria, altered frozen blocks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use the existing offline panel stubs and disposable controller homes. No provider calls. Run directly inside the worker seat without nesting a sandbox. The host verifier must also inspect the worker's full sandbox evidence.
