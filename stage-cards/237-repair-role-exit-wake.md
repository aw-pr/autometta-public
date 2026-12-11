# Stage card 237: Request a tick when a fixer or referee exits

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/237-repair-role-exit-wake
- **Proposal:** P-20261206-bb6a
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Stage 224's premium subscription seats. Sol implements the bounded harness change and Opus independently judges dispatch and preservation.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, pooled read on 6 December 2026. The independent verifier judges the cases named in Acceptance criteria.

## Surfacing concern

Cat Herdr card 27 waited from 10:44:04Z to 10:48:12Z for the timer to collect an already written ruling.

## Objective

Publish a coalesced scan request on exit of the current fixer or referee via the same subscriber request path as enqueue.

## Inputs

- `scripts/register-agent.sh`
- `scripts/lib/verifier_exit_wake.py`
- `scripts/spawn-worker.sh`
- `scripts/phat-controller.sh`
- `scripts/subscribers.sh`
- `scripts/verifier-tick-wake-smoke.sh`
- `docs/tick-loop.md`
- `scripts/repair-role-exit-wake-contract-smoke.sh`

## Deliverables

1. `scripts/register-agent.sh`: Extend the bounded exit observer to fixer and referee registrations while preserving the verifier and panel behaviour.
2. `scripts/lib/verifier_exit_wake.py`: Validate the registered role, stage, PID and current generation at exit. Reuse the existing safe subscriber request mechanism. Keep duplicate requests coalesced and allow scheduled reconciliation after observer or delivery failure.
3. `scripts/spawn-worker.sh`: Wire the repair-role launch to the observer if needed. Account for the production order where registration can precede the recorded PID and for immediate exits.
4. `scripts/phat-controller.sh`: If needed, finish observer setup after publishing the fixer or referee dispatch identity. Preserve dispatch and collection ownership.
5. `docs/tick-loop.md`: Document repair exit hints and fallback to scheduled collection.

## Constraints

Worker edits are limited to the deliverable paths. The frozen smoke belongs to the orchestrator. Keep independent verification and existing spend, quota, recovery and admission caps. Use synthetic fixture data, isolated repositories and inert processes. British English prose.

## Checks

- red: bash scripts/repair-role-exit-wake-contract-smoke.sh
- green: bash scripts/verifier-tick-wake-smoke.sh

## Acceptance criteria

1. Both seats run the frozen macOS smoke. It checks both roles, live and stale PID controls, disabled subscriber and duplicate coalescing with stage state preserved. The verifier inspects both real repair dispatch call paths for the registration/PID publication race, including a process already exited when the PID is committed, and runs the existing verifier wake smoke.
2. The independent verifier requires exit 0 for the Checks on the candidate, an unchanged frozen digest and a git diff confined to the listed deliverables. The supplemental cases above bound the verdict. Record other observations as follow-ups.

## Contract test

- **Test file:** `scripts/repair-role-exit-wake-contract-smoke.sh`
- **Assertions digest:** `sha256:a10068714f7aaf31de1cb0b3edd1ae05ef3bb62a162838e05d8232fc5e6b57f2`
- **Oracle proof:** Dev `0f65cfee7ac5144aaa9972bd66b1d15b971a2585`, local host, exit 1. On macOS the real fixer registration succeeds and its inert process exits. The existing observer leaves the request directory empty.

## Out of scope

Changes to role decisions, LaunchAgent scheduling, chat wake-ups or same-visit dispatch.

## Budget

- **Preparation allowance:** 430k cache-inclusive tokens including pooled cold read.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined. Ten total recovery-policy attempts include the initial attempt and remain subject to the existing caps.

## Dispatch envelope

Report the Check results, changed paths and digest. The independent verifier owns PASS.

## Family-specific notes

Both seats run local fixture commands from the worktree. Use the macOS host for the process-exit smoke. No live provider is needed.
