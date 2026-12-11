# Stage card 256: A wake-up registration lasts 48 hours

## Metadata

- **Authored:** 2026-12-10
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/256-wake-lease-48-hours
- **Proposal:** P-20261208-5ceb
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** low
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254: a Codex worker and a Claude verifier, cross-family. One constant and four sentences is a mechanical change, so low worker effort and no frontier tier.
- **Open decisions:** none
- **Cold read:** GPT-6.2 Sol (Codex, medium effort, read-only), pooled read of cards 255, 256 and 257 on 10 December 2026. No material finding on this card. One minor point (the fix-loop sentence must call 48 hours the standard lease, since an operator-set end can be longer) was folded in.

## Surfacing concern

A chat that attends a run registers for wake-ups, and the registration lapses after 12 hours unless a human prompt renews it. A run attended overnight and into the next day outlives that, and the chat goes deaf until the operator renews it by hand. On 8 December the operator said "keep the lease for 48 hours and we should make that the new default" (P-20261208-5ceb).

## Objective

The standard wake-up lease is 48 hours wherever it was 12: at registration, at a human prompt, at `wakeups.sh renew`, and as the bound on the Claude waiter. The 7-day maximum for an operator-set end is unchanged. The docs say 48 hours.

## Inputs (read these in your own context)

- `scripts/lib/wakeups.py`: `LEASE`, `LEASE_MAX` and each use of `LEASE`
- `docs/tick-loop.md`: the `--lease-until` paragraph, the limits table row "Registration and Claude waiter", and the `wakeups.sh renew` paragraph
- `docs/proposals/fix-loop.md` near line 441 (one sentence names the twelve-hour lease)
- `scripts/wake-lease-48-hours-contract-smoke.sh` (this card's frozen oracle)
- `scripts/wake-lease-until-contract-smoke.sh` (card 221's frozen smoke, re-pinned to 48 hours by the orchestrator; see the amendment of 10 December on `stage-cards/221-wake-lease-until.md`)

## Deliverables

1. `scripts/lib/wakeups.py`: `LEASE` is 48 hours. `LEASE_MAX` stays 7 days. Update any comment that states the old figure.
2. `docs/tick-loop.md`: the three sentences that give the standard lease say 48 hours.
3. `docs/proposals/fix-loop.md`: the sentence about the wake-up lease bounding one attendance names the standard 48-hour lease. Call it the standard lease: an operator-set end can run to 7 days, so 48 hours does not bound every attendance.

## Constraints

Path claims: `scripts/lib/wakeups.py`, `docs/tick-loop.md`, `docs/proposals/fix-loop.md`.

- Do not edit either smoke. Both are frozen.
- Change no other duration. The pace slot in `scripts/quota-window.py`, the drain maximum in `scripts/budget.sh` and the `43200` in `scripts/quota-pace-smoke.sh` are 12 hours for other reasons.
- British English, no em dashes, none of the repo's banned words.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). The orchestrator's rehearsal on dev `cef5b73` ran every smoke that mentions leases or wake-ups, 28 in all, with the constant and the doc sentences changed in a scratch edit. The only reds were three of the fourteen, with unchanged first failures: `escalations-and-yolo-guidance-contract-smoke.sh`, `sdk-pin-smoke.sh` and `superseded-status-smoke.sh`.

## Checks

- red: bash scripts/wake-lease-48-hours-contract-smoke.sh
- red: bash scripts/wake-lease-until-contract-smoke.sh
- green: bash scripts/wakeups-smoke.sh
- green: bash scripts/per-chat-wake-share-contract-smoke.sh
- green: bash scripts/action-wake-policy-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. This card's frozen oracle has two cases, and with card 221's re-pinned smoke they are the whole of the coverage.
   - `constant`: `LEASE` is 172,800 seconds and `LEASE_MAX` is 604,800.
   - `docs`: `docs/tick-loop.md` gives 48 hours in all three places; `docs/proposals/fix-loop.md` no longer names a twelve-hour wake-up lease.
   - Card 221's smoke: a human prompt, a renew and a registration each give 48 hours, the waiter follows the lease, and the three `lease-until` cases still pass.
2. The independent verifier confirms from the diff against the recorded dispatch base that no file outside the Path claims changed and that neither smoke was edited. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/wake-lease-48-hours-contract-smoke.sh`
- **Assertions digest:** `sha256:a7ae59ca6b17a555674366dba90b127d402541e44667d3da9a8fa5faca1bbeb3`
- **Oracle proof:** On dev `cef5b73`, each case run alone: `constant` exits 1 at "LEASE and LEASE_MAX are [43200 604800], want [172800 604800]"; `docs` exits 1 at "tick-loop.md does not say a prompt grants the standard 48 hours". This file pins the constant and the wording only. The behaviour is pinned by card 221's smoke, re-pinned to 48 hours with the operator's approval (digest `sha256:cb032c14bae417b4890041e19880e10ae18bf9b7e64549a6f4bddf3d3753e456`), which is red on the same base in six cases, first at "human-prompt-keeps-lease: a human prompt after the end did not give the standard 48 hours". With the constant and the four sentences changed in a scratch edit on that base, this smoke, card 221's smoke and `loop-policy-docs-contract-smoke.sh` all passed; the edit was then reverted.

## Out of scope

Making the lease configurable. Changing the 7-day maximum, the fleet cooldown, the wake caps or which events wake a chat. The cost tolerance setting's `unattended_hours` value (card 257), which is a different limit.

## Budget

- **Preparation allowance:** none set. The operator removed the preparation checkpoint on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records both frozen digests and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and use temporary directories. Card 221's smoke unsets `CLAUDECODE` and `CODEX_THREAD_ID` itself and starts no agent.
