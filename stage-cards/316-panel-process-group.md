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
- **Cold read:** Claude Opus 5.5, 14 December 2026, read3.review, read-only without execution. Resolved the extraction history and seat split, added failure controls and assigned full replay, fallback and cleanup evidence to the verifier.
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

The orchestrator extracted the ps pipeline on cards/dec14-combined at `5f9572a9`. The frozen equality now calls panel_process_group. Stage 170 moved from `sha256:46f570fbc0549c5571ed98fc265460fdf9d42edc842fcf8e10b0a0625b61d1d7` to `sha256:dfa1d6397b58e4cab25537020dbcba338e392b44b8c278cc494c0136fb62e4a5`. The latter stays fixed across helper edits. The parent checks this prerequisite on the actual integrated admission HEAD and records the dispatch base separately. Stop if the helper or new owner digest is absent. The worker never edits a frozen block, marker, owner card or digest.

Preserve the helper signature and location. Invoke python3 through PATH. Fail non-zero without a group on non-numeric input, lookup or interpreter failure. No ps fallback, guessed PID, fake process, relaxed equality, wider permissions or changes to launch, liveness, registration or cleanup.

## Checks

- red: bash scripts/panel-process-group-contract-smoke.sh
- green: bash scripts/panel-process-group-contract-smoke.sh errors

## Acceptance criteria

1. Both seats run both Checks. Without ps, a real leader returns its PID and a live inheriting child returns its parent's group and fails the owner equality. Missing python3, non-numeric input and a reaped PID must return non-zero without a group and fail the equality. Repeat the fixture on demonstrated PID reuse and record both observations.
2. Mandatory post-dispatch evidence on the same candidate. The worker runs `bash scripts/panel-run-tree-smoke.sh` in the normal workspace. The independent verifier runs that command on the host and separately runs `codex sandbox -P :workspace -C "$PWD" -- bash scripts/panel-run-tree-smoke.sh`. For each run use isolated HOME, controller homes, Git config and a distinct disposable TMPDIR. Record candidate revision and diff identity, seat, command, exit 0 and final PASS line. The host base passes and sandbox base denies ps, so these runs are outside the single-colour preflight Checks. A GAP, skipped run or scratch result cannot satisfy this criterion.
3. The verifier runs `nl -ba scripts/panel-run-tree-smoke.sh` and `scripts/check-contract-test-gate.sh print scripts/panel-run-tree-smoke.sh`. Compare the digest with 170 and the dispatch base. Cite the supplied PID, os.getpgid call, error propagation, unchanged equality and helper-only diff. Reject any fallback including an absolute ps call. Trace the four recorded supervisor exit checks, the cleanup trap and related pkill and pgrep paths in the panel launcher and tick. After each verifier replay inspect `ps -axo pid,ppid,command` on the host for surviving fixture processes tied to its unique scratch path. Record the filtered outcome and any tool denial. Reject surviving panels, timeouts or missing evidence. Never terminate unrelated processes.

## Contract test

- **Test file:** `scripts/panel-process-group-contract-smoke.sh`
- **Assertions digest:** `sha256:7e1577895301fa5e9bbb345e21ed80398e00690f6801e4c2c98c657d00f88275`
- **Oracle proof:** With the exact panel smoke from `5f9572a9` in isolation, both host and Codex workspace exited 1 at the real leader (helper exit 127 without ps). Both errors controls exited 0. Before extraction the parent confirmed host PASS and sandbox ps denial. On the equivalent scratch extraction the original focused Check and full regression passed with a scratch Python helper on both seats. This predates the extra failure controls. Both draft cards replayed successfully per the parent. Final admission replay remains pending.
- **Residual risk:** The focused Check extracts the final helper before the marker. Criterion 2 exercises the complete caller and criterion 3 checks the implementation and ownership boundary.
- **Preparation receipt:** Harness class. Claims checked and focused regressions rehearsed. Shared baseline at `71d7ea3b` (181/200 green) with named exclusions in `docs/reviews/2026-12-14-batch-309-318-baseline.md`. Admission records the exact replay commit, both seats and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, status and observations. The independent verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `scripts/panel-run-tree-smoke.sh` may change. Missing evidence, skipped criteria, altered frozen blocks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use the existing offline panel stubs and disposable controller homes. No provider calls. Run directly inside the worker seat without nesting a sandbox. The host verifier must also inspect the worker's full sandbox evidence.
