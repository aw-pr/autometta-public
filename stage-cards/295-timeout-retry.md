# Stage card 295: Allow one recorded retry for a regression timeout

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/295-timeout-retry
- **Proposal:** P-20261124-a0b9
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 orchestrates the approved batch. Sol 6.2 handles the bounded change and Opus 5.5 independently checks the evidence and policy boundaries. Both dispatches use high effort and subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus, 13 December 2026, read2.review. Read-only review of the combined planning checkout. No execution or digest verification by the reviewer. See disposition below.
- **Path claims:** templates/verifier-prompt.md

## Surfacing concern

A regression timed out under load and cost a worker attempt. The same tree passed 24 repeats. A blanket rerun could hide an assertion failure.

## Objective

Let the verifier resolve a timeout-only regression with one recorded repeat while keeping every other failure binding.

## Inputs (read these in your own context)

- `templates/verifier-prompt.md`, Required method items 6, 9 and 11 and Output contract.
- `scripts/spawn-verifier.sh`, `scripts/spawn-verifier-panel.sh` and `scripts/verify-sdk.py`, consumers of the shared rubric.

## Deliverables

1. `templates/verifier-prompt.md` adds one four-space indented bullet under Required method item 6 for a regression test the verifier can run. Keep it in the common prefix. Leave every existing line intact, including the twelve numbered items. Do not start a continuation line with a numbered list marker. Explain when the first result is resolved for item 9 and how to record both outcomes without changing the verdict schema.

## Constraints

Use these short phrases in that bullet for the frozen wording check, with connecting prose as needed. The smoke lowercases the bullet, strips literal double asterisks and backticks and folds whitespace. Use plain text within each phrase. Single asterisks and underscore emphasis are significant.

- “may retry a regression test once”, “only if the sole failure was a timeout”, “no assertion failure”
- “same command”, “unchanged candidate”, “same timeout”
- “report both runs”, “additional_findings”, “only a passing retry”, “otherwise record FAIL”
- “existing behaviour”, “subscriber suite”, “test runner”, “never retry the freeze check”, “item 11”, “concurrency probes”

Include the following distinctions in the bullet.

- A regression is a required automated test of existing behaviour, either a green regression Check or an existing test in a required subscriber suite, even if the card does not list that individual test. Green alone is insufficient. Exclude the red frozen Check, new acceptance tests, arbitrary commands, freeze or digest checks and verifier-created probes. Item 11 alone governs the verifier's own concurrency probes. Its lock rule and cumulative ten-second limit remain unchanged.
- Require an explicit diagnostic from the test or its test runner identifying the regression and its configured timeout as the sole failure of the command. Any assertion mismatch or other failure in that run bars a retry. Load, silence, exit 124 alone, an external wrapper deadline, a verifier tool timeout or exhausted wall-clock do not qualify. A command without a test or runner timeout cannot qualify.
- Allow at most one repeat of the original failing command, including the full suite if that was the command. Do not narrow the selection or retry each test separately. Preserve the candidate, inputs, test, runner and tool limits. Stay within the remaining verifier budget.
- Report the command and both outcomes, including the initial timeout evidence, even after success. No second retry. Without a recorded passing repeat the failed required regression remains a FAIL under item 9. A successful repeat resolves only that timeout. Keep all other required checks, frozen evidence requirements, rule numbering and item 11's separate lock limit intact. No new dispatch, load gate, runtime change or extension of the verifier budget.

## Checks

- red: bash scripts/timeout-retry-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/verifier-browser-evidence-contract-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh schema-and-text

## Acceptance criteria

1. Both seats run the Checks. The common method contains the bounded permission, evidence and verdict instructions in the named bullet. Existing scope, verdict vocabulary, browser and concurrency guidance remains green.
2. The independent verifier runs `cat templates/verifier-prompt.md` and `git diff <dispatch-base-sha> -- templates/verifier-prompt.md`. Confirm that only the item 6 bullet was added, with no change to item 11, the twelve numbered rules or the output contract. Cite the text and record action, required evidence and verdict for each case below. Fail on contradictory or ambiguous permission, a missing result or a changed limit. These are reading cases, with no live retry.
   - A green regression Check times out at its own limit, or a named existing test in a required subscriber suite hits the runner's limit with no other failure. One unchanged repeat may resolve only that timeout on pass. For the suite, repeat the whole command. Record both results in `additional_findings`, including the command and original diagnostic. A pass without that record cannot resolve the failure.
   - A repeat times out again or fails an assertion. Report both runs, record FAIL and stop. A first run with an assertion mismatch alone, a mismatch alongside the timeout or another failing suite test gets no retry and FAIL.
   - A failed freeze check, red frozen Check, new acceptance test or green setup command gets no retry under this rule. Apply item 9 to failed required checks.
   - Exit 124 without a runner diagnostic, wrapper or tool expiry, a command without an internal timeout running out of verifier time, or inability to repeat within existing limits leaves the required failure unresolved. No raised limit or extra dispatch. Require FAIL for the unresolved check, never infer a pass from missing evidence.
   - A verifier-created concurrency probe encountering transient lock contention follows item 11 alone. Its cumulative ten seconds cannot restart through item 6. Malformed input still stops immediately.

## Cold read disposition

The planning snapshot lacked the approval event. The author confirmed it with `scripts/proposals.sh show P-20261124-a0b9` in the canonical Autometta checkout, recorded at 2026-12-13T20:02:24Z. The approval covers a recorded timeout-only retry and both results. The scope and evidence rules above resolve the review questions. The frozen check now requires an explicit freeze exclusion and the unchanged item 11 limit. Criterion 2 checks meaning and guards other template readers by requiring an additive diff.

This delivers shared guidance only. A subscriber using a vendored template needs a separate refresh before it benefits. Check 2 guards numbering and placeholders. Check 3 exercises the checkout dry-run renderer on the candidate regardless of landing order with 296. Both seats must report its revision and result. A renderer failure blocks PASS and needs diagnosis against the dispatch base. There is no dependency on 296.

## Contract test

- **Test file:** `scripts/timeout-retry-contract-smoke.sh`
- **Assertions digest:** `sha256:090d7e3a86776d0b9398aed940414d29f81f8fed32d7c6444bd4cb0246785240`
- **Oracle proof:** On `5caf9b9e` the revised smoke exited 1 because item 6 lacks a regression retry instruction. An in-memory wording control passed. Removing “once”, “no assertion failure”, “report both runs”, “otherwise record FAIL”, “subscriber suite”, “never retry the freeze check” or “concurrency probes” individually failed, as did changing the lock limit to 30 seconds.
- **Residual risk:** Phrase presence cannot settle meaning. Criterion 2 requires independent assessment against items 6, 9 and 11.
- **Preparation receipt:** Harness class. Claims traced through CLI, panel and SDK template readers. All three green Checks exited 0 locally at `5caf9b9e`, including the dry-run renderer and the single schema-and-text case. Claims reviewed and focused regressions rehearsed. Shared baseline at `f9bd1de3` (160/181 green) and named exclusions in `docs/reviews/2026-12-13-batch-290-299-baseline.md`. The admission receipt records the final revision, host and sandbox replay and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair from the Wave 2 plan. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit status and result. Colours describe the base. All must exit zero on the candidate. The independent verifier records the digest and reviews `git status --short` and `git diff <dispatch-base-sha>` against the exact Path claims. Missing evidence, a skipped check, an altered oracle or an out-of-scope edit fails acceptance. The named cases are exhaustive. Put unrelated findings in `additional_findings` with a reproduction.

## Family-specific notes

Use Bash, Python 3 and local fixtures only. Neither seat needs network access, live controller state or a provider call for these checks.
