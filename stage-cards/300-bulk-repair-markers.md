# Stage card 300: Respect terminal stall markers in bulk repair

## Metadata

- **Authored:** 2026-12-13
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/300-bulk-repair-markers
- **Proposal:** P-20261213-e300
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Opus 5.5 implements the recovery change. Sol 6.1 independently checks the offline fixtures and diff. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, read-only reviewB.review, no execution. Added near misses, guard-order probes, separate skip reports, automatic retry regression and status documentation. Serial before 303. Author confirmed the proposal in the live ledger.
- **Path claims:** scripts/tick.sh, docs/dispatch-contract.md

## Surfacing concern

Stage 290 protects automatic retry. Bulk repair still selects stalled and failed rows regardless of marker. A content refusal or configuration fault could therefore spend another repair attempt. The finding reports no actual retry.

## Objective

Make `tick --repair` leave terminal rows alone, explain each skip and continue repairing eligible stages.

## Inputs (read these in your own context)

- `scripts/tick.sh`, repair_mode and auto_retry_dead_workers.
- `scripts/requeue-stage.sh`, reset boundary.
- `scripts/provider-error-classification-contract-smoke.sh`, existing automatic retry protection.
- `docs/dispatch-contract.md`, stage status table and repair paragraph.

## Deliverables

1. `scripts/tick.sh` must apply the automatic retry terminal marker rule to the locked bulk snapshot and correct the comment that treats every failed or stalled stage as recoverable.
2. `docs/dispatch-contract.md` corrects the blanket bulk repair claim following the status table. Describe terminal exclusions, skip reports and eligible transient repairs. Leave the recovery metadata row to 303.

## Constraints

| Stage in an enabled, unlocked, under-budget repo | Bulk result |
| --- | --- |
| stalled or failed with exact verifier_content_refusal, run_worktree_failed, dispatch_base_tip_unresolved or card_missing | Skip and log stage ID, marker and an explicit skip or hold on one line |
| stalled or failed with dispatch_configuration_fault: followed by any suffix | Same skip and report |
| stalled or failed with another marker or no marker | Existing repair guards and accounting |
| Any other status | Outside bulk selection |

Use the stored value without trimming or substring matching. Decide before the per-stage cap, worktree checks, card lookup, requeue or counter writes. Preserve automatic retry behaviour, explicit requeue, repair cap, claims, locks, spend guards, exit codes and existing summary counts. No new marker classes. No separate summary counter required. An additive terminal count is optional. Give each skipped stage its own line.

## Checks

- red: bash scripts/bulk-repair-markers-contract-smoke.sh
- green: bash scripts/bulk-repair-markers-contract-smoke.sh controls
- green: bash scripts/bulk-repair-markers-contract-smoke.sh automatic

## Acceptance criteria

1. Both seats run the mixed Check. All terminal rows retain their full values and never reach the requeue recorder. Each gets the specified diagnostic, including the configuration faults for both roles and a card_missing row whose card now exists. Even capped, claimed and cardless terminal rows bypass both worktree and card probes.
2. Both seats run mixed and controls. Only the transient stall, unmarked failure and three near misses (trailing space on verifier_content_refusal, card_missing_x and dispatch_configuration_fault without a colon) reach requeue once each and gain one repair attempt. The capped, verifier_failed and newly cardless controls retain existing handling. The summary reports five requeues, one cap, one new missing card and no blocks.
3. Both seats run automatic. Only the transient, bulk-capped, trailing-space and bare fault stalls reach the automatic worktree gate. The verifier runs `nl -ba docs/dispatch-contract.md` to confirm the status guidance matches the selection table and runs `nl -ba scripts/tick.sh` and reviews the dispatch-base diff. Cite the locked snapshot, terminal decision before worktree access, shared or equivalent automatic exclusion, spend and claim checks, and lock release. Fail on a bypass, an altered automatic or explicit retry policy or missing evidence.

## Contract test

- **Test file:** `scripts/bulk-repair-markers-contract-smoke.sh`
- **Assertions digest:** `sha256:a5032c483896ca62a05bf27b3084377765c49beb80810d4f69762f86ffacd78d`
- **Oracle proof:** Host Bash on 7e2ac418 exited 1 at 50-terminal reached requeue for verifier_content_refusal. Controls exited 0 with five eligible requeues. Automatic exited 0 with exactly four gate visits.
- **Residual risk:** The requeue recorder proves selection and accounting. It does not reset a real worktree. Criterion 3 checks ordering and unchanged guards.

- **Preparation receipt:** Harness class. Claims traced, focused base Checks rehearsed and independent read-only review addressed. Shared baseline on `7e2ac418` with 163/190 green. See `docs/reviews/2026-12-13-batch-300-308-baseline.md` for the full comparison and exclusions. Admission records the exact replay revision, seat results and separate preparation usage.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair, estimated from the stage 297 planning allowance. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit and observations. Colours describe the base. Require zero on the candidate. The independent verifier checks the digest and reviews the full diff against the recorded dispatch base. Fail on missing evidence, skipped checks, changed oracle or edits outside Path claims. The named cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

The wrapper sources tick against a disposable subscriber and replaces requeue with a recorder. Automatic uses the stage 290 gate probe pattern without building Git history. Never run bulk repair against the fleet.
