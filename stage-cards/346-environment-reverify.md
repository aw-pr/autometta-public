# Stage card 346: Wait for attendance after an environment-only reverify ruling

## Metadata

- **Authored:** 2026-12-20
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/346-environment-reverify
- **Source:** Batch 341 to 347, 20 December 2026.
- **Proposal:** P-20261219-4435
- **Also closes:** P-20261216-f1e2
- **Capabilities:** orchestration
- **Depends on:** 345-corrected-contract-base
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 traces the fresh and resumed tick paths across collection, loop closure and escalation. Opus 5.5 independently checks that the new stop preserves the evidence binding and existing recovery gates.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, 20 December 2026, read-only. Confirmed the conflict with 217. Specified how the full verdict, prior stops and later attempts affect the guidance.
- **Scope:** scripts/tick.sh, scripts/escalations.sh, schemas/state.yaml.json, schemas/attempt-ledger.json, docs/tick-loop.md, skills/autometta-escalations/SKILL.md

## Surfacing concern

On 20 December 2026 the operator approved the full-verdict rule and the
corresponding amendment to card 217. A ruling that cites only an
environmental finding cannot hide another failed criterion. The test
author owns the amendment. Both frozen blocks are read-only at dispatch.

On emergence-lab 210 the referee asked for quieter conditions. The attempt ledger shows the next verifier starting nine seconds after collection of the ruling. Under heavy load it repeated the failure at a reported cost of 6.07M tokens. On contract-crawler 53 the missing interpreter still had to be provisioned. A valid evidence decision alone says nothing about whether conditions have changed.

## Objective

Keep the referee's reverify ruling. When only the environment failed, close the loop and tell the attending chat what to confirm before it explicitly requests independent reassessment.

## Inputs (read these in your own context)

- `scripts/tick.sh` (fix_loop_referee_handoff, fix_loop_stop, fix_loop_close) and `scripts/escalations.sh` (escalations_scan).
- `scripts/phat-controller.sh`, `scripts/lib/referee.py` and `scripts/lib/reassessment.py` for the existing collection and decision checks.
- `scripts/environment-reverify-contract-smoke.sh` and `scripts/referee-contract-smoke.sh` (c-reverify).

## Deliverables

1. `scripts/tick.sh` applies the rule below after collection and existing allowance checks, before taking a repair claim or arming reassessment. Cover both a fresh result and a resumed `fix_loop.referee_next`. Clear the pending next action on this stop. Close once through normal failure accounting with reason `environment-reverify` in state and the closure event.
2. `schemas/state.yaml.json` and `schemas/attempt-ledger.json` add that reason to the respective closed sets.
3. `scripts/escalations.sh` adds guidance to the existing pending verifier_failed notice for this stop. Include `environment-reverify`, instructions to confirm the prerequisite before reassess, and the three exact repo-relative paths under `state/uat/<stage>/referee/<round>/` for `ruling.json`, `evidence.md` and `decision.json`. Point to the reason and evidence there. Limit the guidance to the verifier episode that produced this stop. Later ordinary failures must not inherit it. Keep free text from the ruling out of the notice.
4. `docs/tick-loop.md` qualifies the automatic and same-visit reassessment rules and lists the new stop at the reverify hand-off after the existing allowance check. `skills/autometta-escalations/SKILL.md` describes attendance for `environment-reverify`. Check the ruling and evidence, record proof that the prerequisite now holds (for example a working interpreter or quieter conditions), then use the existing ownership procedure and `autometta phat-controller reassess REPO STAGE DECISION.json` with the preserved decision. Leave unresolved cases parked.

### Decision rule

| Input at the tick hand-off | Result |
| --- | --- |
| Valid reverify with next reassess, bound verifier FAIL report with at least one FAIL criterion and every FAIL classed environment | Close for attendance using the new stop reason. Inspect the whole verdict, ignoring passing rows. Preserve the reverify ruling. |
| Mixed FAIL classes, including an implementation failure omitted from the ruling's criteria, or no environment failure | Keep existing handling. |
| Other ruling kinds, missing or invalid rulings, a NOT JUDGED or OPERATOR row, or prior stop gates | Keep existing handling and precedence. |

## Constraints

Preserve the candidate, failed report, ruling, reason, evidence and decision. The referee_ruling event still says reverify and reassess. Do not turn the ruling into park. Leave any earlier reassessment history intact. No additional manual fixer veto. The pending-amendment guard from 344 stays confined to amendments. No automatic retry for the environment-only case. No provisioning, new command, quota change or bypass of existing ownership, integrity and attempt checks.

## Checks

- red: bash scripts/environment-reverify-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh c-reverify
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh t-opening-reverify

## Acceptance criteria

1. Worker and independent verifier run Check 1. With environment FAIL and a PASS row the stage stays verifier_failed after two further fires, with one closure, failure and escalation, no new verifier attempt, fixer or armed action. The notice locates all three artefacts. The original decision explicitly arms the same candidate.
2. Both seats run all three Checks. Check 3 preserves card 217’s automatic reassessment of the same candidate on a mixed verdict, with exactly one new verifier even when only the environment failure appears in the ruling. Mixed environment and implementation, and oracle alone, each still reach PASS automatically via one further verifier. Standalone referee collection and explicit reassessment stay green.
3. Verifier runs `git diff <dispatch-base-sha> HEAD` using the recorded dispatch base. Check only the six paths in Scope, fresh and resumed ordering, allowance precedence, unchanged other rulings and manual guards, both reason enums, the notice's stage and round binding and the two guidance edits against Deliverables. These and the frozen cases are the complete review. Put unrelated findings in additional_findings.

## Contract test

- **Test file:** `scripts/environment-reverify-contract-smoke.sh`
- **Assertions digest:** `sha256:894754f1743d202061ff5e1cd3308c7ec6def40f080c4bac7ea2b9831ef60bd2`
- **Oracle proof:** Author host, isolated subscribers at `2d83f47e`. Check 1 exits 1 solely at "automatic verifier after environment-only reverify (2 calls including opening FAIL)". All three cases recorded referee_ruling reverify with next reassess, completed, closed passed and counted two verifier calls. Check 2 exits 0 (one selected case). Check 3 uses the amended 217 fixture and must exit 0 before and after implementation. A disposable stand-in for the tick stop and notice passed all three cases, including the guarded manual reassessment. The environment case closed environment-reverify with one verifier call. No implementation is included.
- **Residual risk:** A stop that also invalidates the decision strands the candidate. The smoke exercises the real guarded verb after parking. It loads card 217's fixture by git show at the full planning SHA and stubs roles. Resume ordering, prior history, schema and guidance are diff checks.
- **Preparation receipt:** Harness card. Author reviewed consumers, prior walls and the two Checks. Lesson P-20261219-700d applies. Neither Check needs sibling checkouts. The independent read identified the old 217 expectation. The approved amendment retains its candidate check and adds a count of verifier calls. See the batch review for both seat replays.

## Out of scope

Workers must leave both frozen tests and card 217 unchanged. Exclude all other checks enumerated in `docs/reviews/2026-12-20-batch-341-347-baseline.md` from this gate. The batch review covers wider regressions separately.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair for tick, escalation and recovery checks. Initial attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance.

## Dispatch envelope

Record revision, commands, exits and case outcomes. The verifier checks the digest and diff independently. Missing evidence, altered frozen assertions or out-of-scope changes fail acceptance.

## Family-specific notes

Both seats run from the checkout root with Git history, bash, jq, yq and python3. The fixtures use disposable homes and stub providers. No live dispatch, network or GUI required.
