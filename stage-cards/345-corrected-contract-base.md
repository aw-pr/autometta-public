# Stage card 345: Tell the verifier which test the referee corrected

## Metadata

- **Authored:** 2026-12-20
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/345-corrected-contract-base
- **Source:** Batch review, 20 December 2026.
- **Proposal:** P-20261218-fb67
- **Capabilities:** orchestration
- **Depends on:** 344-referee-handoff
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 changes the shared reassessment context. Opus 5.5 independently checks the correction binding and scope against the dispatch diff.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, 20 December 2026, read-only. Clarified older archives, why only corrections qualify and how a conflict is handled under existing authority.
- **Scope:** scripts/lib/reassessment.py, scripts/corrected-contract-base-contract-smoke.sh

## Surfacing concern

On market-emergence stage 03-derived-windows the referee corrected the frozen test. Comparing the whole contract directory with the original dispatch revision still showed that correction. The verifier needs to distinguish it from a further edit. An explicit requirement for an empty diff against a named revision can still conflict with the correction.

## Objective

Give the independent verifier a comparison point for exactly the authorised replacement test. Keep the full dispatch diff visible and every explicit criterion binding.

## Inputs (read these in your own context)

- `scripts/lib/reassessment.py` functions `check_referee_decision`, `validate_decision`, `checked_archive` and `verifier_context`.
- `scripts/lib/referee.py` and `scripts/verify-sdk.py` for the correction commit and the installed checker receipt.
- `scripts/corrected-contract-base-contract-smoke.sh` for the verifier-facing contract.

## Deliverables

1. In `verifier_context`, use the current, validated reassessment archive. Only an admitted oracle decision with referee kind `correct` qualifies. Bind the stage, dispatch base and candidate to the archived episode and decision, the candidate to worktree HEAD, and the exact relative Test file and new digest to the archived card and correction commit. The worktree test must still match that committed file, including content outside the frozen block. Suppress the notice on a mismatch. Keep existing handoff refusals fatal. An otherwise valid older archive without the new comparison inputs simply omits the notice. Use this shared context because both verifier routes consume it. The dispatch base and controller decision remain unchanged.
2. Include these two lines in the independent reassessment instructions for a matching correction. Substitute full commit IDs, the literal relative path and the complete `sha256:` digest.

```text
Corrected contract baseline: <candidate> for <path> only (<new digest>).
Review the full scope against <dispatch base>. Report the authorised correction separately. Explicit frozen criteria still apply. If a frozen criterion conflicts with the correction, report the conflict and withhold PASS.
```

## Constraints

- This comparison identifies further changes to the corrected test. It gives no authority to ignore a literal empty-diff requirement, change its revision or omit any path. Keep the original implementation diff, including the card, test, siblings and worker changes. Preserve the ruling, both digests, evidence and independent checks.
- Keep the dispatch SHA in state and the installed checker command. No change to admission, gate outcomes, other rulings, ordinary verification or existing tests. Only the Python file in Scope may change in implementation. The smoke is frozen.

## Checks

- red: bash scripts/corrected-contract-base-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh c-correct

## Acceptance criteria

A correction restores the intended test. A tightening adds a requirement and gets no such comparison baseline. A genuine contradiction in the card is a card defect. Cite the conflicting criterion under the existing failure policy and withhold PASS. This card creates no reassessment route or retry authority.

Both seats run `bash scripts/corrected-contract-base-contract-smoke.sh` from the checkout root. The verifier judges all three criteria independently.

1. **Bound correction.** After the real controller arms `correct`, the executed verifier receipt includes exactly one baseline line for the correction SHA, `check.sh` and its new digest, plus the scope and conflict instruction in Deliverables. The original diff includes both `output` and `check.sh`. Base red.
2. **No broader authority.** The same receipt for `tighten` keeps its ruling without a corrected baseline. A later edit outside the assertion block, a stale candidate, a later HEAD with identical files or a changed state dispatch SHA each withholds the notice. A changed archived decision still refuses the handoff. Base green.
3. **Full review.** Both valid reassessments retain the dispatch-to-candidate diff, original checker base, digests, ruling and evidence. State retains the dispatch SHA after the correction. An unmarked sibling smoke fails the combined check. Also run `bash scripts/referee-contract-smoke.sh c-correct` to verify the flagged correction still arms. Base green.

## Contract test

- **Test file:** `scripts/corrected-contract-base-contract-smoke.sh`
- **Assertions digest:** `sha256:01d1a87b5c014dddbacb6de5040368f31fb4c2a3fce68082af6c8393e28dadcb`
- **Oracle proof:** At `2d83f47e`, `bash scripts/corrected-contract-base-contract-smoke.sh` exits 1 at `correct: missing exact test baseline or frozen-criteria guidance`. The assertion is deferred until all controls run. Both real reassessments print the matching referee ruling, digest pair, evidence, full diff command and combined PASS. The dirty test still prints its matching actual digest. The stale row and later HEAD reach checker PASS and the changed dispatch row retains the supplied checker base. The sibling failure names `other-smoke.sh` and the altered decision gives `reassessment handoff has changed`. The separate referee Check passes its selected case. An in-memory stand-in adding the two lines only to the matching correction passed the full smoke, including all negative controls. No implementation is included.
- **Residual risk:** The smoke loads the local fixture from Git object `2d83f47e` and exercises the shared verifier context. It cannot measure a model's judgement. Review the Python diff for binding to the archived path and decision across arbitrary subscriber names and absence of any conflicting instructions.
- **Preparation receipt:** Harness card. Author checked claims, lessons, base red, negative cases and focused regression. See the batch evidence for reviews, replay and usage.

## Out of scope

Changing referee authority, reinterpreting acceptance commands, changing the checker or dispatching a provider. Unrelated suite checks and exclusions are recorded separately in `docs/reviews/2026-12-20-batch-341-347-baseline.md`.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair for archive binding and real controller replays. Initial attempt and up to nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, commands, exits and final lines for both Checks. The independent verifier reviews `git diff <dispatch SHA> HEAD` against Deliverables and Constraints and verifies the frozen digest. Missing evidence, skips, a changed oracle or scope breach fail acceptance.

## Family-specific notes

Both seats use disposable Git subscribers, local shell tools and a stub referee. No network or live credentials required.
