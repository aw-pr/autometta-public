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
- **Cold read:** Pending independent Claude review by the operator before admission.
- **Path claims:** templates/verifier-prompt.md

## Surfacing concern

A regression timed out under load and cost a worker attempt. The same tree passed 24 repeats. A blanket rerun could hide an assertion failure.

## Objective

Let the verifier resolve a timeout-only regression with one recorded repeat while keeping every other failure binding.

## Inputs (read these in your own context)

- `templates/verifier-prompt.md`, Required method items 6, 9 and 11 and Output contract.
- `scripts/spawn-verifier.sh`, `scripts/spawn-verifier-panel.sh` and `scripts/verify-sdk.py`, consumers of the shared rubric.

## Deliverables

1. `templates/verifier-prompt.md` adds one four-space indented bullet under Required method item 6 for a regression test the verifier can run. Keep it in the common prefix. Explain when the first result is resolved for item 9 and how to record both outcomes without changing the verdict schema.

## Constraints

Use these short phrases in that bullet for the frozen wording check, with connecting prose as needed. Matching ignores case, emphasis and folded whitespace.

- “may retry a regression test once”, “only if the sole failure was a timeout”, “no assertion failure”
- “same command”, “unchanged candidate”, “same timeout”
- “report both runs”, “additional_findings”, “only a passing retry”, “otherwise record FAIL”

Require explicit timeout evidence. A timeout alongside any assertion mismatch or other failure is ineligible. Never infer a timeout from load, silence or an unexplained exit. Preserve the original command, limits and inputs. Report the command and both outcomes, including the initial timeout evidence, even after success. No second retry. Without a recorded passing repeat the failed required regression remains a FAIL under item 9. A successful repeat resolves only that timeout. Keep all other required checks, frozen evidence requirements, rule numbering and item 11's separate lock limit intact. No new dispatch, load gate, runtime change or extension of the verifier budget.

## Checks

- red: bash scripts/timeout-retry-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/verifier-browser-evidence-contract-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh schema-and-text

## Acceptance criteria

1. Both seats run the Checks. The common method contains the bounded permission, evidence and verdict instructions in the named bullet. Existing scope, verdict vocabulary, browser and concurrency guidance remains green.
2. The independent verifier reads `cat templates/verifier-prompt.md` and the candidate diff. Cite the rule and record the permitted action, evidence and verdict for each case below. Fail for a contradiction, ambiguous permission or missing result. No live retry is required.
   - Timeout alone then pass permits resolution of this check only, with both results reported.
   - Timeout then another timeout or assertion failure requires both results and FAIL. Stop there.
   - Timeout with an assertion mismatch, assertion failure alone, unexplained nonzero exit or failed freeze check permits no retry under this rule. Record FAIL.
   - A verifier unable to repeat a timed-out required regression records the original failure and FAIL.

## Contract test

- **Test file:** `scripts/timeout-retry-contract-smoke.sh`
- **Assertions digest:** `sha256:e09c197dbad5c8c826d04225aafc612d2fbd2063b383dc04445957a545256ad6`
- **Oracle proof:** On `eb8b76fc` the red Check exited 1 because item 6 lacks a regression retry instruction. An in-memory wording control passed. Removing “once”, “no assertion failure”, “report both runs” or “otherwise record FAIL” separately failed the corresponding assertion.
- **Residual risk:** Phrase presence cannot settle meaning. Criterion 2 checks the direction of the rule against items 9 and 11. Subscriber template refresh is outside scope.
- **Preparation receipt:** Harness class. Claims traced through CLI, panel and SDK template readers. On the unchanged product at `48620fce` the first two green Checks passed locally. The full verdict smoke passed all eight cases at `eb8b76fc`, including the named text case. Only the listed regressions cover the selected cases. Other contracts are outside this focused rehearsal. Full-suite status is unverified. The operator records the cold read and final admission replay separately.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair from the Wave 2 plan. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit status and result. Colours describe the base. All must exit zero on the candidate. The independent verifier records the digest and reviews `git status --short` and `git diff <dispatch-base-sha>` against the exact Path claims. Missing evidence, a skipped check, an altered oracle or an out-of-scope edit fails acceptance. The named cases are exhaustive. Put unrelated findings in `additional_findings` with a reproduction.

## Family-specific notes

Use Bash, Python 3 and local fixtures only. Neither seat needs network access, live controller state or a provider call for these checks.
