# Stage card 344: Keep a referee amendment recoverable when reassessment refuses

## Metadata

- **Authored:** 2026-12-20
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/344-referee-handoff
- **Source:** Weekly review, 20 December 2026.
- **Proposal:** P-20261218-b986
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 343-verify-collected-fix
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 traces the tick and chat paths. Opus 5.5 independently checks the episode binding and recovery guards.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, 20 December 2026, read-only. Defined the amendment binding, diagnostic transfer and manual veto. Added state schema and guidance to scope and required the collection regressions.
- **Scope:** scripts/tick.sh, scripts/phat-controller.sh, scripts/lib/reassessment.py, scripts/lib/attempt_ledger.py, schemas/attempt-ledger.json, schemas/state.yaml.json, docs/tick-loop.md, scripts/referee-handoff-contract-smoke.sh

## Surfacing concern

Aegis stage 03, run `run-20261218-185540`, events 6 to 9 in `state/uat/03-hitl-gate-scaffold/attempts.jsonl`. The referee amended criterion 14 on a pipeline tail with mixed card and implementation failures. The dispatch base preceded the integrated sibling. The ruling said `reassess`, the loop closed on `class` at zero rounds, a chat fixer disputed the reading, then evidence reassessment armed the original candidate. The ruling changed no test digest. The ledger does not identify the original refusal.

## Objective

Carry the amendment through the existing guarded reassessment. If that refuses, leave an actionable record and keep a chat fixer from overtaking the decision.

## Inputs (read these in your own context)

- `scripts/tick.sh` from `fix_loop_on_fail` through `fix_loop_drive`, especially `fix_loop_referee_handoff` and `fix_loop_stop`.
- `scripts/phat-controller.sh` locked reassessment, fix and fix-collect paths. Read episode binding, fixable and archive checks in `scripts/lib/reassessment.py` and ruling publication in `scripts/lib/referee.py`.
- `scripts/referee-handoff-contract-smoke.sh`, `schemas/attempt-ledger.json` and `scripts/lib/attempt_ledger.py`. No subscriber access needed.

## Deliverables

1. Keep the existing single automatic reassessment on an authorised `amend` with `next=reassess`. When that call returns a terminal refusal, preserve the ruling, flag, evidence, decision and candidate. Keep the existing close reason and add `reassessment_refused` to that `fix_loop_closed` event, an object with `decision` (repo-relative decision path) and `reason` (specific guard diagnostic, single line, redact local paths, use a non-empty exit diagnostic if silent). Keep the schema compatible with old records. Keep retryable 75 on its current path. This new diagnostic applies only to an applied `amend`. Transfer the diagnostic across the hand-off subshell without mixing it into its one-word reply. If transient loop state is needed, type it narrowly in `schemas/state.yaml.json`, remove it after transfer and keep old state valid.
2. Before manual fixer dispatch, check for a pending referee amendment even on an already closed loop without the new ledger detail. Use the existing episode and round evidence. A decision is bound when a validated reassessment archive for this verifier episode already contains the same decision. The attempt ledger event is best effort. Do not use its presence or absence as the veto. Limit the new veto to manual dispatch, leaving tick repair untouched. If the guard cannot be resolved, leave the stage for operator review. The following rules apply under the repo lock.

| Evidence | Chat fix |
| --- | --- |
| Current referee round has an applied amendment decision for this failure episode, still unbound | Refuse with exit 3 before starting or reserving a round. Name the decision path and direct the owner to reassess after resolving the guard. |
| Earlier verifier dispatch even with the same candidate and FAIL bytes, or decision already bound to reassessment | No new veto. Existing gates still decide. |
| Parked proposal without an applied decision | Keep park semantics. No automatic reassessment or new refusal record. |

3. For a chat `fix-collect` dispute or blocked result that pins partial work, include the actual full `refs/autometta/fixes/<stage>/held-<round>` in the printed note alongside the existing explanation. Retain exit 3 and the preserved checkout. Only report a ref actually written. Keep missing-envelope handling unchanged.
4. Document the refusal field, chat guard and held references in the fix-loop section of `docs/tick-loop.md`.

## Constraints

Keep existing authority, claim, budget, cap, active-work, ancestry, integration, evidence and integrity guards. Never combine fixer and referee decisions. Preserve stage 343's collected-fix behaviour. Only files listed in Scope may change. All frozen tests, including this one, are immutable.

## Checks

- red: bash scripts/referee-handoff-contract-smoke.sh
- green: bash scripts/fixer-dispute-evidence-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh e

## Acceptance criteria

The verifier checks each criterion. The worker and verifier run all three Checks from the checkout root. The first command supplies cases 1 to 4.

1. **Eligible and parked.** `allowed` arms the same candidate once, archives the exact evidence decision and keeps the loop open. `park` records the proposal without flag, decision, refusal detail or reassessment. Both green on base.
2. **Refusal and recovery.** `refused` leaves a failed tail closed once on `class` with the decision path and the diagnostic containing `predecessor has not landed`. `retry` restores merged predecessor status and successfully reassesses that same decision. Base red on missing detail.
3. **Chat guard.** After the predecessor lands, `chat` refuses a claimed fix as specified above, preserving decision bytes, checkout and round. `stale` starts one fixer for a later verifier episode. Base red on chat dispatch.
4. **Partial work.** `dispute` and `blocked` preserve and print the held ref as specified above. Both red on base. Check 2 protects envelope parsing. Check 3 must pass the dispute, blocked and missing-envelope collection regressions.
5. **Scope and safety.** Verifier runs `git diff --name-only <dispatch-base-sha> HEAD` and `git diff <dispatch-base-sha> HEAD -- scripts schemas docs/tick-loop.md`. Check Scope, all constraints and the four deliverables including the no-ref branch, retryable return and existing guards. Fail a violation with the relevant diff and reproducing command. Report unrelated findings separately.

## Contract test

- **Test file:** `scripts/referee-handoff-contract-smoke.sh`
- **Assertions digest:** `sha256:3ebe1bf2f17656e367526b4c7aed288b14252045b0472f8a4dff42120a58356e`
- **Oracle proof:** At `2d83f47e`, `bash scripts/referee-handoff-contract-smoke.sh` exits 1. First failure, `refused: class close lacks reassessment refusal and decision path`. The tick emitted `reassessment refused: predecessor has not landed` but closed on `class` alone after a flagged amend. With integration restored, `chat` returned 0 and started fixer round 1. Both held cases verified the real pin before failing on the printed note (claim or blocked reason alone). `allowed` and `retry` archived the original decision, `park` proposed the change and `stale` started a fixer. Scratch output controls passed all four red assertions with the missing ledger detail, a simulated exit 3 naming reassess and the decision, and the two held refs. The green Check exited 0.
- **Residual risk:** The contract sources disposable subscriber builders via `git show` at `2d83f47e`. It runs the real tick loop functions with stub agent transport and a synthetic predecessor changing integration state between dispatch and collection. This reproduces the lost diagnostic without claiming that exact guard fired on Aegis. Full scheduling, retryable transport errors and no-change collection are outside the fixture.
- **Preparation receipt:** Harness card. Scope checked against both controller paths and ledger schema. Author ran the focused regression, base red and scratch controls. Lesson P-20261219-700d applied by keeping all fixture inputs in this repo. See the batch evidence for metering, replay and baseline. Unrelated tests in `docs/reviews/2026-12-20-batch-341-347-baseline.md` are excluded from these Checks.

## Out of scope

Changing comparison endpoints or corrected oracle baselines (345), environment-only reverify policy (346), new authority or limits, general scheduling and live incident repair.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair. First attempt plus up to nine diagnosed repairs within existing limits.

## Dispatch envelope

Record dispatch base, candidate, each command, exit and case results. All three Checks must exit 0 without skips. The independent verifier checks the digest and the full diff. Missing evidence fails acceptance.

## Family-specific notes

Use Bash, Git with the pinned history, jq, yq and Python 3 with jsonschema. Both seats use temporary subscribers and stub op-fetch. No network or credentials needed.
