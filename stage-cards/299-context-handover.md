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
- **Cold read:** Pending independent Claude review by the batch owner.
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
2. `skills/autometta-escalations/SKILL.md` adds a standalone Context handover subsection for ordinary recovery and points back to yolo when attending unattended.

## Constraints

Add guidance only. In each subsection, describe a context warning such as losing track after compaction. Suggest an optional fresh chat at a stage boundary. Preserve an in-flight verifier and account for its verdict before acting. Pass the run log, stage, evidence paths, attempts used, caps, stop time, pauses and next action. Recheck live state against the record. No new rotation threshold, telemetry, causal claim, automatic transfer, requeue or change to authority. Existing hard stops and mandatory handover timing take precedence.

## Checks

- red: bash scripts/context-handover-contract-smoke.sh
- green: bash scripts/escalations-and-yolo-guidance-contract-smoke.sh 5
- green: bash scripts/escalations-and-yolo-guidance-contract-smoke.sh policy_control
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/yolo-park-card-defect-contract-smoke.sh
- green: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh
- green: bash scripts/yolo-stale-quota-contract-smoke.sh

## Acceptance criteria

1. Both seats run the Checks. Each skill gives the context warning, optional stage-boundary handover, in-flight and successor instructions above. Keep the earlier of second compaction and eight hours for multi-day attendance, the original stop time, stricter attempt limits and live wake owner protection.
2. The independent verifier reads both skills in the diff and records the next action for exactly three cases. At a normal completed stage with lost context a fresh chat is optional. During a paused verification reconcile the actual verdict and pause before any recovery, without restarting or acknowledging work on the strength of the handover. At the existing multi-day threshold follow the original handover and lease rules even if a stage is open. Fail on contradictory advice, reset limits, any new forced rotation or any implied authority to displace a live owner.

## Contract test

- **Test file:** `scripts/context-handover-contract-smoke.sh`
- **Assertions digest:** `sha256:7105becca4989ec5a299491bc0836b67e94cbaa85ca2eb43308d6ce683c107ac`
- **Oracle proof:** On 48620fce the red Check exited 1 at yolo missing Context handover guidance. Disposable sections in both skills passed. Changing only eight hours to nine in that control failed the existing limit check.
- **Residual risk:** Text checks cannot decide whether a later sentence contradicts the original mandate. The verifier must reconcile the three cases against both complete skills.
- **Preparation receipt:** Harness class. Claims checked against the consumers in Inputs. Labelled green regressions passed on `48620fce`. Shared offline frozen suite rehearsal on that base is separate from these focused checks. Record exclusions, Claude cold read and exact admission replay in the batch receipt before queueing.

## Budget

- **Preparation allowance:** Measure separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair, the conservative wave 2 estimate from `docs/reviews/2026-12-11-run-fixes-and-wave-2.md`. Initial attempt plus at most nine diagnosed repairs within existing gates. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and require exit 0 on the candidate. Record revision, command, status and observed result. Colours describe the base. The independent verifier checks the digest, runs `git diff --name-status <dispatch-base-sha>` and reads the full diff against that SHA. Fail on skipped checks, missing evidence, changed oracle or edits outside Path claims. The listed cases are exhaustive. Record unrelated findings in `additional_findings`.

## Family-specific notes

Use local Bash and Python 3 with isolated fixtures. Neither seat needs GUI, network, live dispatch or controller changes.
