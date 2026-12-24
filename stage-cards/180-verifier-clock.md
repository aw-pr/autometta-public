# Stage card 180: Record observed verifier completion per dispatch

## Metadata

- **Authored:** 2026-11-22
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/180-verifier-clock
- **Proposal:** P-20261117-ed15
- **Worker effort:** medium
- **Verifier effort:** medium
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 3
- **Dispatch:** serial
- **Gate:** stage-completed: 179-serial-claims
- **Pairing rationale:** Sonnet implements the cross-run state handling. Codex independently checks timestamp provenance, replay and old records.
- **Open decisions:** none
- **Cold read:** Claude Sonnet reviewed the three cards and their frozen tests on 22 November. Commit the cards and tests on dev before admission. The separate verifier observations below are required.

## Surfacing concern

Jev 08 and contract-crawler 32 had independently accepted evidence, but their reports were already present minutes before their model-authored completion times.

## Objective

Timestamp verdict consumption at the first harness observation of a finished verifier. Use this time for finding freshness and report chronology.

## Inputs

- `scripts/tick.sh`
- `scripts/proposals.sh`
- `schemas/state.yaml.json`
- `scripts/proposals-smoke.sh`

## Deliverables

Timestamp verdict consumption at the first harness observation of a finished verifier. Use this time for finding freshness and report chronology. Update the relevant production entry points and their schema or documentation where the public record changes.

## Acceptance criteria

1. At the normal consume_verifier_artefact boundary persist a UTC ISO timestamp in stage state as verifier_completed_at for a finished verifier, for PASS and FAIL, including an orphan handled through this boundary. Preserve the original report fields. Document the distinct meanings of reported and observed times and expose the observed field in the state schema.
2. The first observation for a dispatch survives replay. A fresh verifier attempt gets its own stamp even when the same stage and artefact path are reused. Never bind an older receipt to a newer report. Cover requeue/reset and any stale-authority boundary.
3. Use the matching harness observation for proposals unlifted freshness. A legacy report without a matching receipt uses its historical ran_at. Preserve both re-verification discovery and suppression of already cited findings. Verify an actual second attempt and orphan consumption with durable evidence beyond the frozen core.

Both seats run `bash scripts/verifier-clock-contract-smoke.sh` and `bash scripts/proposals-smoke.sh` from the run worktree. The verifier independently exercises the normal entry points, records commands and observed results for every criterion, and fails any criterion missing its required evidence. Use isolated temporary fixtures.

## Constraints

Preserve existing frozen tests, accepted digests, unrelated work and existing subscription routing. Exercise model and provider boundaries offline with fixtures. The worker records its dispatch envelope. The verifier supplies independent observations.

## Contract test

- **Test file:** `scripts/verifier-clock-contract-smoke.sh`
- **Assertions digest:** `sha256:4e22de885cbd48567ff235456b8154c4ae7a862b3bab961f1227fe2e8e75331e`
- **Oracle proof:** On base e4227b2, no harness clock in stage state at the real intake boundary. A disposable reference passed the full frozen fixture. The first attempt owes a full positive run through the production entry point as well as the separate regression and independent evidence specified above.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** Estimate 2.5M cache-inclusive tokens per pair and 7.5M for the first three pairs. Previous comparable medians were 1.17M worker and 1.30M verifier. Track preparation separately at a 250k checkpoint per card. The operator authorised today's scoped token lift. Record diagnosed retries and measured spend separately.

## Dispatch envelope

Write the worker envelope under `state/envelopes/180-verifier-clock.json`. Record the independent verdict under `state/verifiers/180-verifier-clock.json`.

## Recovery log

1. Attempt 1 started 2026-11-22 09:01:46 UTC on 16121a2. Worker PASS, independent verifier FAIL on criteria 2 and 3. The verifier reproduced two false suppressions. Attempt cost 2,651,275 cache-inclusive tokens. WIP a5ea76ddfaca5454144e705f07a57097eed0a9d6 and archived evidence in `state/uat/180-verifier-clock/attempt-1/`. Attempt 2 is a narrow implementation repair with the same cross-family pair at medium effort.
2. Attempt 2 started 2026-11-22 09:14:56 UTC on bbd8a99. Worker PASS, verifier FAIL on criteria 2 and 3. The reader rejected both earlier stale-receipt cases. Repeated consumption overwrote the first receipt with a changed report from the same dispatch. The attempt cost 754,046 cache-inclusive tokens. WIP c6d3863f9195df1a705f97eb271df313460e2a26 and independent commands and output are preserved under `state/uat/180-verifier-clock/attempt-2/`. Attempt 3 is the final worker attempt.

## Re-brief for attempt 2

Adopt the nine preserved deliverables before editing. From the run worktree execute `git restore --source=a5ea76ddfaca5454144e705f07a57097eed0a9d6 --worktree -- docs/learning-log.md docs/tick-loop.md schemas/state.yaml.json scripts/phat-controller.sh scripts/proposals.sh scripts/requeue-reset-smoke.sh scripts/requeue-stage.sh scripts/tick.sh scripts/verifier-clock-smoke.sh`. Keep the current card and frozen oracle from dev.

At first observation bind the receipt to the bytes of the report, e.g. a SHA-256 digest, and to the stage's current verifier dispatch (attempt and start). Validate both when choosing the observation in the freshness reader. Compute the digest and parse findings from the same bytes in the reader. Preserve the first observation on a genuine replay. A missing, incomplete or mismatched receipt uses the historical fallback. Treat a replacement after observation as a different report; replay of the same dispatch must never legitimise the replacement using the old stamp. Update the receipt schema, documentation and the non-frozen regression fixture to match.

Both seats run the two original acceptance commands. The verifier independently repeats these controls through real consume and unlifted entry points in a temporary repo. After observing a future-ran_at report and dismissing its finding, show that an unchanged replay stays suppressed. Replace the file with different verdict/finding bytes at the same path and ran_at, and show the new finding is listed. Separately start from an unchanged report with its matched receipt, change only current attempt/start, and show the obsolete receipt is rejected. Exercise a receipt without a digest, a valid fresh dispatch and orphan consumption. Save reproducible commands and observed output under the stage UAT directory for attempt 2. Re-run reset and clock regressions for any shared-code changes. Apply all three original criteria.

## Re-brief for attempt 3

Use the attempt-2 implementation as the starting point. This supersedes the earlier restore instruction. Run `git restore --source=c6d3863f9195df1a705f97eb271df313460e2a26 --worktree -- docs/learning-log.md docs/tick-loop.md schemas/state.yaml.json scripts/phat-controller.sh scripts/proposals.sh scripts/requeue-reset-smoke.sh scripts/requeue-stage.sh scripts/tick.sh scripts/verifier-clock-smoke.sh` in the new worktree. Preserve the current card and frozen oracle.

In stamp_verifier_completion use the current dispatch identity to decide whether its first observation already exists. Once the first receipt for that dispatch exists, leave the entire receipt and timestamp untouched on every subsequent consume, including after replacement bytes arrive at the same path. A genuinely new attempt/start records its own first receipt. Keep the strict reader checks on both the current dispatch and exact report bytes. Align the documentation with that distinction. Preserve all previous successful checks.

Extend the non-frozen clock smoke to consume an observed and cited report, replace its bytes at identical path and ran_at, and consume the replacement again in the same dispatch. Assert exact equality of the entire first receipt and timestamp across both subsequent consumes. Confirm the replacement finding stays listed before and after reconsumption until handled under the matching/fallback rules. Assert the digest still belongs to the original bytes. Then start a new dispatch and confirm the new receipt legitimately names its own report. Use recorded values and explicit citation times so a fast or slow machine cannot mask the failure.

Both seats reproduce the failing case on the restored files and run the original acceptance and nearby regressions after repair. Use independent observations through the production entry points for replay, replacement, mismatch, missing digest, fresh attempt and orphan PASS/FAIL. The verifier may embed the reproducible commands and observed outputs directly in its verdict. The orchestration chat archives that original artefact and its evidence in the attempt UAT directory. This assigns the file copy to the permitted seat and preserves independent evidence.

## Amendment, 23 December 2026

Card 436 (P-20261222-782d, approved on 23 December 2026 under the operator's words, "yes to the ten frozen blocks and 391 and approced all you list"). In `scripts/verifier-clock-contract-smoke.sh`, the following assertions now print a distinct FAIL line and exit 1 when false. Bash 3.2 ignores the failure of bare tests under `set -e` in these positions.

- `[[ "$(stamp)" == "$first" ]]`

The conditions and expected values are unchanged.

Digest before `sha256:eb95160b1fdcd2ae6e561bfaf42bc6a52a758faee0b63d0568df9979964285b8`. Digest after `sha256:4e22de885cbd48567ff235456b8154c4ae7a862b3bab961f1227fe2e8e75331e`.
