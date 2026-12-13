# Stage card 303: Use one default recovery ceiling across retry and reassessment

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/303-shared-recovery-default
- **Proposal:** P-20261211-3507
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 300-bulk-repair-markers
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Opus 5.5 implements the recovery change. Sol 6.1 independently checks the offline fixtures and diff. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only reviewB.review, no execution. Added the metadata documentation, legacy timing, lookup interface and failure probes, explicit Git fixture diagnostics and serial order.

## Path claims

Serial dependency cards omit claims metadata. The verifier enforces this allowlist against the recorded dispatch SHA.

- `scripts/tick.sh`
- `scripts/lib/reassessment.py`
- `docs/dispatch-contract.md`

## Surfacing concern

A card without a recovery ceiling gets ten total attempts for fix-round arithmetic but only three in mechanical retry and reassessment. A plan-only correction could still leave a valid fourth attempt blocked.

## Objective

Use one authoritative default of ten total implementation attempts, counting the initial attempt, whenever the ceiling is absent.

## Inputs (read these in your own context)

- `scripts/tick.sh`, recovery_attempt_available and auto_retry_dead_workers.
- `scripts/lib/reassessment.py`, number, fixer_round_limit, plan and validate_decision.
- `docs/dispatch-contract.md`, recovery policy.
- `scripts/recovery-policy-smoke.sh`, explicit limits.

## Deliverables

1. `scripts/lib/reassessment.py` supplies the shared default to fix-round calculation, plan output and both previous and current card validation. Expose it through `python3 scripts/lib/reassessment.py recovery-default` with just 10 on stdout and exit zero.
2. `scripts/tick.sh` calls that command via `$script_dir/lib/reassessment.py` for an omitted ceiling on an existing card. Keep existing explicit metadata checks. A failed lookup or malformed output must hold retry even if a failing command prints a number.
3. `docs/dispatch-contract.md` replaces the split defaults in the Recovery attempts metadata row with ten and one for all three paths. Preserve the bulk repair guidance from 300.

## Constraints

| Existing input | Required behaviour |
| --- | --- |
| Recovery attempts omitted | Ceiling 10 |
| Recovery attempt omitted | Current attempt 1 |
| Explicit valid limit or attempt | Honour it, including a stricter limit |
| Duplicate, malformed, fenced or whitespace variants | Keep each reader's existing grammar and rejection behaviour |

Apply the default at the next evaluation of any ceiling-less card, including older or already active stages. Do not restart work, reopen a closed loop, raise an existing open-loop limit or rewrite state. An absent file still passes this helper without a lookup, leaving the separate missing-card safeguards intact.

No parser change. Both readers scan the whole card for line-start bold bullets, including inside fences, without section scoping. Shell matches a literal space after the closing bold marker and Python accepts horizontal whitespace and strips surrounding backticks. Preserve existing empty-value handling and duplicate checks. Keep the missing-file branch, fix-round overrides, open-loop clamp, verifier limits, bulk repair cap, one automatic retry guard and budget policy. This changes no existing card or attempt history.

## Checks

- red: bash scripts/shared-recovery-default-contract-smoke.sh retry
- red: bash scripts/shared-recovery-default-contract-smoke.sh lookup
- red: bash scripts/shared-recovery-default-contract-smoke.sh plan
- red: bash scripts/shared-recovery-default-contract-smoke.sh decision
- green: bash scripts/shared-recovery-default-contract-smoke.sh controls
- green: bash scripts/recovery-policy-smoke.sh

## Acceptance criteria

1. Both seats run retry, lookup and the recovery policy regression. With no ceiling, attempts three and nine are eligible and ten is held. Keep explicit limits and invalid-input refusals. The actual command returns ten. At attempt four, injected ceilings five and four respectively allow and hold. Hold on a failed or invalid lookup, while an explicit two at attempt one and a missing file remain eligible even with the broken helper.
2. Both seats run plan and controls. With neither field, plan reports one of ten and nine fix rounds remain. At attempt three with no limit, seven remain. An explicit three at attempt two gives one round. The separate verifier cap stays three with two left.
3. Both seats run decision and controls. With no ceiling, repair from three to four and nine to ten succeeds. Ten to eleven and explicit three to four fail at the implementation cap.
4. The verifier runs `nl -ba scripts/lib/reassessment.py`, `nl -ba scripts/tick.sh` and `nl -ba docs/dispatch-contract.md` against the dispatch-base diff. Cite one default source feeding all four consumers, including both decision reads. Verify the metadata table agrees, the 300 guidance survives and the change only affects subsequent evaluations. Fail on independent copies of ten, a lookup error allowing retry, changed parser or counter semantics, or a change to the unrelated limits in Constraints.

## Contract test

- **Test file:** `scripts/shared-recovery-default-contract-smoke.sh`
- **Assertions digest:** `sha256:d26abd923f5acff30a1bc6d43b4e6700cf58aeb70aa20d21a84c887ba19b8e15`
- **Oracle proof:** Host Bash on 7e2ac418 exited 1 for each red. Direct and Bash no-argument runs defaulted to retry and held attempt nine. Lookup incorrectly allowed retry after failure, plan showed one of three and validation rejected the fourth implementation attempt at the cap. Controls and recovery policy each exited 0, including an accepted explicit repair and both exhausted limits.
- **Residual risk:** Behaviour alone cannot distinguish duplicated constants from one shared source. Criterion 4 requires a source trace.

- **Preparation receipt:** Harness class. Claims traced, focused base Checks rehearsed and independent read-only review addressed. Shared baseline on `7e2ac418` with 163/190 green. See `docs/reviews/2026-12-13-batch-300-308-baseline.md` for the full comparison and exclusions. Admission records the exact replay revision, seat results and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair, estimated from the stage 297 planning allowance. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The independent verifier checks the digest and reviews the full diff against the recorded dispatch base. Fail on missing evidence, skipped checks, changed oracle or edits outside Path claims. The named cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Use the offline wrappers only. Decision fixtures substitute Git history and contract discovery, retaining the real recovery decision and evidence checks. An unsupported Git fixture request is an evidence gap requiring review, never a pass. No live requeue or Git commit is needed.
