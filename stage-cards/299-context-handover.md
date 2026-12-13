# Stage card 299: Guide context handover without changing attendance limits

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/299-context-handover
- **Proposal:** P-20261117-d8d6
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol at high effort for the scoped change and Opus CLI at high effort for independent evidence review. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Independent Claude Opus, 13 December 2026, read-only batch review read3, no commands run by reviewer. Separated ordinary recovery from attendance, denied new wake authority, tightened the optional advice check and added five focused policy regressions.
- **Path claims:** skills/yolo/SKILL.md, skills/autometta-escalations/SKILL.md

## Surfacing concern

A long orchestration chat can lose track of a pending verdict. The reported link to context pressure is unproven. The approved scope is guidance only.

## Objective

Help a Claude or Codex orchestrator recognise lost context and pass a verifiable account to a fresh chat without granting new authority.

## Inputs (read these in your own context)

- `skills/yolo/SKILL.md`, Hard stops, Hand over a long attendance and the live owner rules.
- `skills/autometta-escalations/SKILL.md`, Standard recovery policy, Recovery log and Procedure.
- `scripts/escalations-and-yolo-guidance-contract-smoke.sh`, cases 5 and policy_control. Case 1 already fails on the recovery log wording on the base and is outside this change.

## Deliverables

1. `skills/yolo/SKILL.md` adds a short Context handover subsection linking the optional advice to the existing mandatory multi-day rule.
2. `skills/autometta-escalations/SKILL.md` adds a standalone Context handover subsection for ordinary recovery and explicitly defers to yolo hard stops during unattended attendance.

## Constraints

Add guidance only. In each subsection, describe a context warning such as losing track after compaction. Tie the optional fresh chat to a stage boundary in one sentence. Preserve an in-flight verifier and account for its verdict before acting. Pass the stage, evidence paths, attempts used, pauses and next action. Use the Recovery log for ordinary escalations. Only yolo needs the run log, caps and original UTC stop time. Optional advice grants no new wake or lease authority. Leave a live owner in place. A fresh reader cannot take over attendance, re-register or assume coverage on that advice. Report any coverage gap. Preserve existing closed or lapsed owner procedures and the mandatory multi-day rule. Recheck live state against the record. No new rotation threshold, telemetry, causal claim, automatic transfer, requeue or change to authority. Existing hard stops and mandatory handover timing take precedence.

## Checks

- red: bash scripts/context-handover-contract-smoke.sh
- green: bash scripts/escalations-and-yolo-guidance-contract-smoke.sh 5
- green: bash scripts/escalations-and-yolo-guidance-contract-smoke.sh policy_control
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/yolo-park-card-defect-contract-smoke.sh
- green: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh
- green: bash scripts/yolo-stale-quota-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh skill-yolo
- green: bash scripts/loop-policy-docs-contract-smoke.sh skill-escalations
- green: bash scripts/wake-lease-until-contract-smoke.sh docs-and-skill
- green: bash scripts/limit-refusal-reset-contract-smoke.sh docs
- green: bash scripts/repo-hold-contract-smoke.sh docs-and-skill

## Acceptance criteria

1. Both seats run the Checks. Each skill gives the context warning, optional stage-boundary handover, in-flight and successor instructions above. Keep the earlier of second compaction and eight hours for multi-day attendance, the original stop time, stricter attempt limits and live wake owner protection.
2. The independent verifier runs `git diff <dispatch-base-sha> -- skills/yolo/SKILL.md skills/autometta-escalations/SKILL.md`, reads both complete skills and cites the governing lines for the next action for exactly three cases. At a completed stage with lost context a fresh chat is optional. Show ordinary Recovery log fields and, for that same boundary under yolo with a live owner, show why the original owner retains attendance and the reader cannot register wakes. During a paused verification reconcile the actual verdict and pause before any recovery, without restarting or acknowledging work on the strength of the handover. At the existing multi-day threshold follow the original handover and lease rules even if a stage is open. Fail on contradictory advice, reset limits, any new forced rotation or any implied authority to displace a live owner.

## Contract test

- **Test file:** `scripts/context-handover-contract-smoke.sh`
- **Assertions digest:** `sha256:6142c33e30ef614fe8af3587ae252c543b144540e12496f2f321d055aa6e5c08`
- **Oracle proof:** On 48620fce the red Check exited 1 at yolo missing Context handover guidance. Disposable sections in both skills passed. Separate mutations replacing the Recovery log with a run log, changing eight hours to nine or requiring a fresh chat each failed its named check.
- **Residual risk:** Text checks cannot decide whether a later sentence contradicts the original mandate. The verifier must reconcile the three cases against both complete skills. Exclude 233 case 1 from this card’s green gate only. Preserve that known red in the shared comparison and fail on any new regression.
- **Preparation receipt:** Harness class. Claims checked against the consumers in Inputs. Labelled green regressions passed on `48620fce`. Claims reviewed and focused regressions rehearsed. Shared baseline at `f9bd1de3` (160/181 green) and named exclusions in `docs/reviews/2026-12-13-batch-290-299-baseline.md`. The admission receipt records the final revision, host and sandbox replay and separate preparation usage.

## Budget

- **Preparation allowance:** Measure separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair, the conservative wave 2 estimate from `docs/reviews/2026-12-11-run-fixes-and-wave-2.md`. Initial attempt plus at most nine diagnosed repairs within existing gates. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and require exit 0 on the candidate. Record revision, command, status and observed result. Colours describe the base. The independent verifier checks the digest, runs `git diff --name-status <dispatch-base-sha>` and reads the full diff against that SHA. Fail on skipped checks, missing evidence, changed oracle or edits outside Path claims. The listed cases are exhaustive. Record unrelated findings in `additional_findings`.

## Family-specific notes

Use local Bash and Python 3 with isolated fixtures. Neither seat needs GUI, network, live dispatch or controller changes.
