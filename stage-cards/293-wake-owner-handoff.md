# Stage card 293: Verify repo wake ownership before queueing and at handoff

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/293-wake-owner-handoff
- **Proposal:** P-20261211-3092
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** skills/autometta-run-design/SKILL.md
- **Pairing rationale:** Operator selected Sol 6.2 for the scoped change and Opus 5.5 for independent verification, both high effort on subscription via CLI.
- **Open decisions:** none
- **Cold read:** Claude Opus, read-only, 13 December 2026 (batch review `read3.review`, 293). The reviewer read source only. The author ran the checks below.

## Surfacing concern

A worker started while a different chat still owned repo wakes. Delivery to the intended chat was unverified. The evidence does not explain the retry.

## Objective

Give run designers a read-only ownership check on both sides of enqueue and an explicit way to report uncertain coverage.

## Inputs (read these in your own context)

- `memory/proposals.jsonl`, P-20261211-3092.
- `skills/autometta-run-design/SKILL.md`, section 6.
- `scripts/wakeups.sh` and `scripts/lib/wakeups.py`, status, registration and receipt fields.
- `skills/autometta-fleet-run/SKILL.md` and `docs/tick-loop.md`, existing transfer and delivery rules.
- `skills/yolo/SKILL.md`, unattended ownership limits.
- `scripts/register-agent.sh` and `scripts/lib/lifecycle_events.py`, worker start evidence.

## Deliverables

1. `skills/autometta-run-design/SKILL.md` add three paragraphs in section 6, Hand over, around the existing queue paragraph. Give the same read-only comparison before enqueue and at handoff.

## Constraints

Keep all existing text, including section 4 serial dispatch, the quota exception, queue order, ticker or Cat Herdr confirmation, tick and escalation handover and learning guidance. No runtime, hook, fleet skill or policy change. No new authority to register, transfer, acknowledge or change a lease.

Use the following paragraph openings and terms so the frozen check locates each step. Start each paragraph with the bold opening below, without a list prefix. Separate paragraphs with blank lines. Put the first two before the unchanged queue paragraph and the third immediately after it.

- **Before enqueue,** use `scripts/wakeups.sh status` and compare the intended chat with the repo entry under `owners`. Name family, exact session ID, lease, `closed`, `expires_at` and pending wakes.
- **On mismatch,** report the difference, preserve intentional delegation, and explain pending delivery and the operator's authorised handoff before replacement.
- **At handoff,** repeat the comparison with `scripts/wakeups.sh status` before the learning paragraph. Report registration, native wake receipt and worker pickup separately. Name `last_received`, `worker_started` and when evidence is unverified.

## Checks

- red: bash scripts/wake-owner-handoff-contract-smoke.sh
- green: bash scripts/wake-owner-handoff-contract-smoke.sh order
- green: bash scripts/quota-hold-next-card-contract-smoke.sh docs
- green: bash scripts/loop-policy-docs-contract-smoke.sh skill-run-design
- green: bash scripts/card-time-check-updates-contract-smoke.sh skills_rule_retired
- green: bash scripts/preparation-trial-contract-smoke.sh other_skills_follow

## Acceptance criteria

1. Both seats run the Checks. Section 6 must require both comparisons. Status returns raw records. Select the resolved subscriber path in `owners`, compare family and exact session with the intended chat or agreed delegate and check pending delivery. A live registration requires closed false and expires_at later than the observation time in epoch seconds.
2. The independent verifier runs `git diff <dispatch-base-sha> -- skills/autometta-run-design/SKILL.md` and reads section 6 against the named Inputs. Confirm additions only in section 6, with serial and queue instructions intact. For each of these four paper cases cite the guidance lines, relevant source or policy lines, evidence and instructed action. Missing or contradictory evidence fails acceptance. Do not operate live wakes.
   - Matching live session and a current `worker_started` lifecycle event. Match repo, run_id, stage and attempt using agent_id and created_at. That proves pickup. Queue insertion or a run start alone is insufficient. Report pickup as unverified if matching evidence is absent. For native receipt require a new `last_received` on the intended session with the relevant batch ID and time. An old receipt and empty pending field leave receipt unverified. Stop can clear delivery without updating that field, so neither success nor a missed wake follows.
   - Same family, wrong session with a pending wake at handoff. Report both, preserve the owner and leave reconciliation to the owner or operator. Only an explicit operator-authorised handoff permits replacement during design. Follow yolo when unattended, leaving a live owner in place. Design guidance grants no extra takeover rights.
   - Deliberate cross-family delegation. Cite the operator's run instruction or recorded handoff naming the delegate, repo, family and session. Retain the delegate and verify that exact session. Status alone cannot establish consent. Without that evidence report a mismatch.
   - Missing, closed or expired registration before enqueue. Surface the coverage gap without claiming attendance or taking ownership. A lease expiring exactly at observation time has expired.

## Contract test

- **Test file:** `scripts/wake-owner-handoff-contract-smoke.sh`
- **Assertions digest:** `sha256:9a6022b5f0957bb8f6be08dca07e70989ea2662ad524eff766fa9774ff4b6997`
- **Oracle proof:** With the revised probe on `220214cc` the default Check exited 1 at the missing Before enqueue paragraph. A disposable structural control passed. Seven single changes exited 1 each. They removed queue confirmation, removed the queue action, moved exact session or handoff authority to the wrong step, removed the status recheck, swapped steps or removed worker start evidence.
- **Residual risk:** Paragraph checks establish location and vocabulary. Criterion 2 independently checks meaning, evidence sources, authority and preservation of existing guidance.
- **Preparation receipt:** Harness class. Claims close at section 6. Both new green cases and the three retained regressions exited 0 offline on `220214cc`. Batch owner retains shared baseline, parity, usage and final replay. Claims reviewed and focused regressions rehearsed. Shared baseline at `f9bd1de3` (160/181 green) and named exclusions in `docs/reviews/2026-12-13-batch-290-299-baseline.md`. The admission receipt records the final revision, host and sandbox replay and separate preparation usage.

## Cold read disposition

The first oracle (`sha256:c78a2a344bad2f5c6e217c37a234c1a0b91b9ad2774f1b03d72ca5ede73c0cc8`) accepted stray words across steps. The revised oracle binds checks to ordered paragraphs and protects the existing queue action and confirmation in a separate green case. The quota documentation regression protects queue order and dependencies. The four verifier cases now identify registration, delegation, receipt and worker evidence and the limits of each.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is skills/autometta-run-design/SKILL.md. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.
