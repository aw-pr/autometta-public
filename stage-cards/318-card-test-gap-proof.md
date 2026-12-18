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
- **Cold read:** Claude Opus 5.5, 14 December 2026, read3.review, read-only without execution. Resolved the matcher ambiguities in the grammar table, expanded real diagnostic and rejection fixtures, scoped guidance updates and assigned exceptional paths to independent review.
- **Path claims:** scripts/card-test.sh, templates/stage-card.md, skills/autometta-card-review/SKILL.md

## Surfacing concern

After a sandbox command starts, replay currently marks any colour mismatch GAP if that row has a declaration. A broken vote assertion can therefore pass admission review under an unrelated process inspection limitation.

## Objective

Keep a declared limitation visible as GAP only when this Check supplies matching evidence. Surface unrelated failures in the receipt and exit status.

## Inputs (read these in your own context)

- `scripts/card-test.sh`, run, check_command, replay, run_checks and receipt exit.
- `scripts/card-lint.sh`, numbered seat gap plan.
- `scripts/declared-seat-gaps-contract-smoke.sh`, direct seat predicates and fixture.
- `scripts/card-test-unavailable-contract-smoke.sh`, top-level absence probe.
- `scripts/models.sh` and `scripts/local-worktree-write-smoke.sh`, local Ollama diagnostic and caller.
- `templates/stage-card.md` and `skills/autometta-card-review/SKILL.md`, seat gap guidance.

## Deliverables

1. In `scripts/card-test.sh` narrow the sandbox mismatch decision. Bind the declared cause and evidence to the same numbered Check. Preserve diagnostic text and the original cause on GAP.
2. Update only the seat gap guidance in `templates/stage-card.md` and `skills/autometta-card-review/SKILL.md`. Explain numbered declarations, matching proof, unrelated FAIL and the independent executable absence rule. Preserve the requirement to review each GAP before queueing.

## Constraints

Apply this closed grammar to ordinary sandbox mismatches after the existing launcher and executable checks. A declaration alone never proves the cause. Match literal text case-sensitively. Use only the current row's declaration, command, host status and observed sandbox result. Never execute a cause, interpret it as a pattern, add probes, rerun a command or widen access.

| Element | Required match |
|---|---|
| Eligibility | Declared green Check, host PASS, sandbox command started and exited 1. All other ordinary mismatches FAIL, including expected red returning zero. Matched colours remain PASS. |
| Evidence boundary | Require the complete combined output, including the launch marker, within the existing 1000-byte tail. Detect overflow before decoding or stripping. Remove only the exact launcher's own first marker line. A second or lookalike marker, missing prefix through truncation, invalid bytes or any extra output disqualifies the witness. Allow a final newline. No search within unrelated output. |
| ps cause | Cause contains `/bin/ps: Operation not permitted` (291 and 298), or `/bin/ps` and `denies` (265), or `ps -o pgid=` and `was denied` (270). Backticks in prose are optional. A cause identifying both tool families is ambiguous and fails. |
| ps output | One exact line `/bin/ps: Operation not permitted`, optionally prefixed by a shell script path ending in `.sh` with no colon or newline, followed by `: line N: `. N is a positive decimal. Allow only the optional immediately following panel line below. |
| Panel line | `FAIL: 170-the-panel-verifies-the-run-tree: ID: the panel process PID does not lead its own process group`. ID is one of `70-panel-pass`, `70-panel-fail`, `70-panel-noquorum`, `70-panel-tie`. PID is a positive decimal. No other assertion qualifies. |
| Ollama | Cause contains `ollama is not serving locally` (270). Require the complete literal line below, optionally followed immediately by exactly `FAIL: local worker did not start`. |
| Direct predicate | The whole trimmed command is exactly `test -z "$SEAT"`, with no output after marker removal and the same eligibility rules. Require the exact cause `no tmux socket in the Codex sandbox` or `no PyPI access` for this legacy presence probe. Compare the command literally outside the top-level executable parser. No expansions by the matcher, compounds, alternate commands or fixture identifiers. |
| Receipt | Keep the expected colour and exit wording, bounded diagnostic text and original cause on GAP. Keep the colour, exit and available diagnostic on FAIL. Preserve receipt shape, metadata grammar, exit policy and advisory admission. |

Exact Ollama line from the local preflight

```text
codex-local: ollama is not serving locally (ollama list failed); start it with 'ollama serve' before dispatching, not from an autometta spawn script
```

Preserve stage 287's independently proven absent top-level executable on either seat. Ordinary host failures stay FAIL. Keep launcher refusal, timeout, signals and 126/127 handling intact.

## Checks

- red: bash scripts/card-test-gap-proof-contract-smoke.sh
- green: bash scripts/card-test-gap-proof-contract-smoke.sh valid
- green: bash scripts/declared-seat-gaps-contract-smoke.sh two_gaps
- green: bash scripts/card-test-unavailable-contract-smoke.sh

## Acceptance criteria

1. Both seats run the first two Checks. The valid receipt exits zero with seven GAP rows retaining causes and diagnostics and one PASS. The mixed receipt retains these and exits non-zero with fourteen sandbox FAIL rows. Reject unrelated and additional assertions, wrong tool, mismatched cause, pattern text, silent compound, absent declaration, near match, generic denial, shortened Ollama line, extra marker, overflow hiding a failure and unexpected success. All host rows pass.
2. Both seats run the last two Checks. Preserve stage 248's multiple probes and stage 287's distinction between genuine executable absence and a child returning 127.
3. The verifier runs `nl -ba scripts/card-test.sh` and traces the dispatch-base diff against every grammar row. Cite lines for host binding, the 1000 versus 1001 byte boundary before trimming, exact marker removal, ambiguous declarations, rejection of a direct predicate under a ps cause, invalid panel IDs and PIDs, and literal comparisons. Trace host failure, matched colours, absent launcher, timeout, signals and 126/127 to receipt and exit. Reject missing witnesses, arbitrary patterns from card text, widened access or extra execution.
4. The verifier runs `git diff <dispatch-base-sha> -- templates/stage-card.md skills/autometta-card-review/SKILL.md` with the recorded SHA. Cite both guidance changes against deliverable 2. Reject unconditional mismatch forgiveness, lost review requirements or unrelated edits.

## Contract test

- **Test file:** `scripts/card-test-gap-proof-contract-smoke.sh`
- **Assertions digest:** `sha256:183740e5f0d67252832b8ca58ab87f746e141efc2ef8f883bf77fad8f5beec21`
- **Oracle proof:** At `fdade116` with the revised smoke, mixed exited 1 on host and in the Codex workspace at sandbox-check-9. Wrong vote became GAP under a ps denial. All three green Checks passed on both seats. The first host 287 run reported Operation not permitted on check-1 and passed unchanged on retry. A scratch host control withholding only negative declarations passed the mixed receipt assertions. The parent reported a successful draft replay.
- **Residual risk:** No reference implementation was built. The control tests receipt assertions only. The fixture uses 248's offline launcher. Require all four Checks together on the candidate and criteria 3 and 4 for uncovered paths and guidance.
- **Preparation receipt:** Harness class. Claims checked and focused regressions rehearsed. Shared baseline at `71d7ea3b` (181/200 green) with named exclusions in `docs/reviews/2026-12-14-batch-309-318-baseline.md`. Admission records the exact replay commit, both seats and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, status and observations. The independent verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Only the three Path claims may change. Missing evidence, skipped criteria, altered frozen blocks or changes outside scope fail acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use disposable HOME and controller directories. The tests create disposable Git subscribers and simulate seat diagnostics. No live service, network or provider access is needed.
