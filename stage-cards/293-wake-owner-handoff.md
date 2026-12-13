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
- **Cold read:** Pending independent Claude review by the batch owner before admission.

## Surfacing concern

A worker started while a different chat still owned repo wakes. Delivery to the intended chat was unverified. The evidence does not explain the retry.

## Objective

Give run designers a read-only ownership check on both sides of enqueue and an explicit way to report uncertain coverage.

## Inputs (read these in your own context)

- `memory/proposals.jsonl`, P-20261211-3092.
- `skills/autometta-run-design/SKILL.md`, section 6.
- `scripts/wakeups.sh` and `scripts/lib/wakeups.py`, status, registration and receipt fields.
- `skills/autometta-fleet-run/SKILL.md` and `docs/tick-loop.md`, existing transfer and delivery rules.

## Deliverables

1. `skills/autometta-run-design/SKILL.md` update section 6, Hand over. Before the first add-stage.sh reference require a repo owner comparison. After the queue order instruction repeat the comparison at handoff and report the evidence.

## Constraints

Keep the section heading, queue order, escalation and learning guidance. No runtime, hook, fleet skill or policy change. Use the literal command `scripts/wakeups.sh status` at both points. Before enqueue name the intended chat, repo owner, family, exact session ID, lease and pending wakes. Explain how to surface a mismatch, preserve intentional delegation and require an authorised handoff before replacing an owner. At handoff explicitly repeat the check and report registration, native wake receipt and worker pickup separately. Use those terms and name last_received so the frozen text check can locate each step.

## Checks

- red: bash scripts/wake-owner-handoff-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh skill-run-design
- green: bash scripts/card-time-check-updates-contract-smoke.sh skills_rule_retired
- green: bash scripts/preparation-trial-contract-smoke.sh other_skills_follow

## Acceptance criteria

1. Both seats run the Checks. The actual Hand over section requires both comparisons against the subscriber repo's owner, surfaces missing, expired or mismatched ownership, preserves deliberate delegation and requires authorisation before replacement. Outstanding wakes must be reconciled by their owner or operator before transfer.
2. The verifier reads the section against `scripts/lib/wakeups.py` with `git diff` and records the instructed action for each case below. Fail if the guidance treats pickup or registration as proof of receipt, silently replaces an owner or leaves a listed case undecidable.
   - Matching live session, worker started, no new native receipt. Report registration and pickup separately and delivery as unverified. A stale last_received is insufficient.
   - Same family, wrong session with a pending wake at handoff. Flag the mismatch and pending delivery, preserve the owner and require reconciliation and an authorised handoff before replacement.
   - Deliberate cross-family delegation. Retain and identify the agreed delegate and verify its session.
   - Missing or expired registration before enqueue. Surface the coverage gap without claiming attendance or taking ownership.

## Contract test

- **Test file:** `scripts/wake-owner-handoff-contract-smoke.sh`
- **Assertions digest:** `sha256:c78a2a344bad2f5c6e217c37a234c1a0b91b9ad2774f1b03d72ca5ede73c0cc8`
- **Oracle proof:** On `88695e08` the red Check exited 1 with no repo wake status check before enqueue. An in-memory section control passed. Removing exact session, the second status command or native wake receipt independently gave exit 1.
- **Residual risk:** Text matching cannot establish meaning or exclude contradictory advice. The independent verifier judges the four listed cases by reading the diff and the status implementation. Do not run wake commands or touch live state.
- **Preparation receipt:** Harness class. Claims close at section 6. The status reader and fleet skill already expose the required distinctions. All three named regression cases exited 0 on `88695e08` offline. Batch owner to attach the independent review, usage and final admission replay.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats require every Check to exit 0 on the candidate and record the revision, command, status and observed outcome. Check colours describe the base. The named cases are exhaustive. Record unrelated findings in `additional_findings`. The independent verifier also records the digest and reviews `git diff --name-status <dispatch-base-sha>` and the full diff. The exact scope is skills/autometta-run-design/SKILL.md. A missing witness, skipped required check, altered oracle or diff outside scope fails acceptance.

## Family-specific notes

Run from the checkout root with Bash and the fixture tools named by the Checks. Use isolated local fixtures only. Neither seat needs live controller state, external sessions or network access.
