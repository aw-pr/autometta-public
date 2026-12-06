# Stage card 236a: Recover a verifier launch refusal without replaying its worker

## Metadata

- **Authored:** 2026-12-06
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/236a-verifier-route-recovery
- **Proposal:** P-20261204-6c83
- **Depends on:** 236-effective-role-preflight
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

Stage 224's synchronous verifier refusal returned the reservation but left its actionable cause in shared stderr. Manual recovery had to restore the same handoff and clear a separate halt.

## Objective

Record a safe stage-local cause and recover a preserved passing worker only against the matching verifier configuration halt.

## Inputs

- `scripts/tick.sh`
- `scripts/phat-controller.sh`
- `scripts/budget.sh`
- `scripts/spawn-verifier.sh`
- `scripts/auth-route.sh`
- `scripts/verifier-tick-wake-smoke.sh`
- `docs/tick-loop.md`
- `scripts/verifier-route-recovery-contract-smoke.sh`

## Deliverables

1. `scripts/tick.sh`: On synchronous verifier route refusal, retain the returned attempt and record a redacted role, source and reason against the stage. Bind the episode to the halt timestamp, run, worktree/candidate and passing envelope digest. Avoid raw resolver stderr in persistent or shared logs.
2. `scripts/phat-controller.sh`: Extend `resume-to-verifier REPO STAGE --dispatch-fault HALTED_AT`. Under the repo lock re-read the episode, current stage, halt, worktree, verifier role and passing envelope. Refuse stale, mismatched, busy or still-invalid requests, including a distinct hold or halt. On success clear the matching latch and arm the original verifier, then request a tick. Preserve the original command's behaviour for ordinary resumes.
3. `scripts/budget.sh`: If needed, share the existing atomic budget writer for an episode-bound clear. Keep caps, spend, counters and unrelated reasons intact.
4. `scripts/spawn-verifier.sh`: Carry a bounded route refusal from the effective resolver to the tick without mixing it with the existing contract-check verdict.
5. `docs/tick-loop.md`: Document the stage-local cause and the guarded recovery command.

## Constraints

Worker edits are limited to the deliverable paths. The frozen smoke belongs to the orchestrator. Keep independent verification and existing spend, quota, recovery and admission caps. Use synthetic fixture data, isolated repositories and inert processes. British English prose.

## Checks

- red: bash scripts/verifier-route-recovery-contract-smoke.sh

## Acceptance criteria

1. Both seats run the frozen smoke. Its synchronous refusal uses the real spawn path and a synthetic invalid override. The recovery cases cover unchanged and changed envelopes, the busy lock, invalid route, stale or replaced halt, and duplicate request. The verifier inspects the diff for a recoverable partial-write path across state and budget and confirms that a successful recovery reaches the normal verifier gates.
2. The independent verifier requires exit 0 for the Checks on the candidate, an unchanged frozen digest and a git diff confined to the listed deliverables. The supplemental cases above bound the verdict. Record other observations as follow-ups.

## Contract test

- **Test file:** `scripts/verifier-route-recovery-contract-smoke.sh`
- **Assertions digest:** `sha256:d2b11cab74a98b1e72a71613be8b3409d53f2227dba6e065b6e575ddfda7e57e`
- **Oracle proof:** Dev `0f65cfee7ac5144aaa9972bd66b1d15b971a2585`, local host, exit 1. The real tick latches the verifier configuration fault, returns the attempt and preserves the passing envelope. The stalled row has no effective role source.

## Out of scope

Recovery from partial envelopes, a live verifier, failed verdicts or arbitrary repository halts.

## Budget

- **Preparation allowance:** 430k cache-inclusive tokens including pooled cold read.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined. Ten total recovery-policy attempts include the initial attempt and remain subject to the existing caps.

## Dispatch envelope

Report the Check results, changed paths and digest. The independent verifier owns PASS.

## Family-specific notes

Both seats run local fixture commands from the worktree. Use the macOS host for the process-exit smoke. No live provider is needed.
