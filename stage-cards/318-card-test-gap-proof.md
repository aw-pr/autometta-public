# Stage card 318: Require evidence for a declared sandbox gap

## Metadata

- **Authored:** 2026-12-14
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/318-card-test-gap-proof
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
- **Path claims:** scripts/card-test.sh

## Surfacing concern

After a sandbox command starts, replay currently marks any colour mismatch GAP if that row has a declaration. A broken vote assertion can therefore pass admission review under an unrelated process inspection limitation.

## Objective

Keep a declared limitation visible as GAP only when this Check supplies matching evidence. Surface unrelated failures in the receipt and exit status.

## Inputs (read these in your own context)

- `scripts/card-test.sh`, run, check_command, replay, run_checks and receipt exit.
- `scripts/card-lint.sh`, numbered seat gap plan.
- `scripts/declared-seat-gaps-contract-smoke.sh`, direct seat predicates and fixture.
- `scripts/card-test-unavailable-contract-smoke.sh`, top-level absence probe.
- `scripts/models.sh`, local Ollama diagnostic.

## Deliverables

1. In `scripts/card-test.sh` narrow the sandbox mismatch decision. Bind the declared cause and evidence to the same numbered Check. Preserve diagnostic text and the original cause on GAP.

## Constraints

For ordinary sandbox mismatches require a green expectation, a failing started command and positive evidence for the same declared limitation. Use fixed, reviewed literal signatures. Recognise a declared ps denial with the exact /bin/ps: Operation not permitted diagnostic (a shell file and line prefix is allowed), and a declared local Ollama outage with the codex-local: ollama is not serving locally diagnostic including its normal list-failure explanation. Recognise the existing descriptions naming /bin/ps and its denial or the quoted Ollama message. Ignore the launch marker as evidence. Reject an ambiguous or truncated witness, a different tool, generic permission text, an unrelated assertion alongside the denial or an unexpected success. Do not infer a cause from the exit code or host success alone.

Keep a direct seat predicate such as `test -z "$SEAT"` as explicit evidence when the declared probe itself passes on host and returns false in the sandbox. Preserve stage 248's tmux and PyPI probes. A compound command or silent failure alone proves nothing. No special cases by fixture path, row number or stage. Never execute a declaration, interpret card text as a pattern, add probes, rerun a command or widen access.

Preserve stage 287's independently proven absent top-level executable on either seat. Keep matched colours PASS, undeclared mismatches FAIL, ordinary host failures FAIL and existing handling of launcher refusal, timeout, signals and 126/127. Keep metadata grammar, receipt shape, bounded diagnostics, exit policy and advisory admission unchanged.

## Checks

- red: bash scripts/card-test-gap-proof-contract-smoke.sh
- green: bash scripts/card-test-gap-proof-contract-smoke.sh valid
- green: bash scripts/declared-seat-gaps-contract-smoke.sh two_gaps
- green: bash scripts/card-test-unavailable-contract-smoke.sh

## Acceptance criteria

1. Both seats run the first two Checks. The valid receipt exits zero with three evidenced GAP rows retaining their causes and one PASS. The mixed receipt retains these rows and fails with eight sandbox FAIL rows for wrong vote, wrong executable, mismatched cause, pattern text, silent exit, missing declaration, near match and denial plus wrong vote. All host rows pass. Preserve the expected colour and exit in each mismatch.
2. Both seats run the last two Checks. Preserve multiple declared probes and the existing distinction between genuine executable absence and a child returning 127.
3. The verifier runs `nl -ba scripts/card-test.sh` and traces the dispatch-base diff. Cite lines for evidence binding, bounded output including truncation, direct predicate handling and literal matching. Trace unexpected green, host failure, matched colours, absent launcher, timeout, signals and 126/127 through to receipt and exit. Reject an unproved exception, executable cause, card-supplied regex, new access, extra command execution or missing witness.

## Contract test

- **Test file:** `scripts/card-test-gap-proof-contract-smoke.sh`
- **Assertions digest:** `sha256:ad31d91a2f60c00f21e19c0fda625ccf843644b733d5a074d44ab93ea2188498`
- **Oracle proof:** On 71d7ea3b the mixed Check exited 1 on host and in the Codex workspace at sandbox-check-5. FAIL: wrong vote became GAP under the declared ps denial. All three green Checks exited 0 on host. The valid Check also passed in the Codex workspace. A separate scratch fixture withholding the declarations on negative rows passed the complete mixed status and exit assertions. This is a control for the receipt assertions only.
- **Residual risk:** The subscriber reuses stage 248's offline launcher. Criterion 3 covers evidence provenance and exceptional paths beyond those fixtures.
- **Preparation receipt:** Harness class. Claims and focused regressions reviewed in isolated HOME. Combined baseline, final HEAD replay, review disposition and separate preparation usage pending with the parent.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, status and observations. The independent verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only `scripts/card-test.sh` may change. Missing evidence, skipped criteria, altered frozen blocks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use disposable HOME and controller directories. The tests create disposable Git subscribers and simulate seat diagnostics. No live service, network or provider access is needed.
