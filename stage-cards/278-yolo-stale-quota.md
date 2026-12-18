# Stage card 278: Close the unattended restart gap on stale quota readings

## Metadata

- **Authored:** 2026-12-11
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/278-yolo-stale-quota
- **Proposal:** P-20261211-3a54
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 277-yolo-park-card-defect
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol handles a wording change. Opus checks the proposed permission against the actual hold and pause semantics.
- **Open decisions:** none
- **Admission:** Proposed contract only. Obtain operator approval of the stated behaviour before queueing.
- **Cold read:** Claude Opus 5.5, read-only, 11 December. Added ordering, duplicate-timeout rejection and hold regressions. Check the preceding parking section again after 277 lands.

## Surfacing concern

A stale reading can block each tick without creating a pause. A hold armed for the next pause then stays armed. After attendance ends, a fresh reading can start work unattended. The proposed immediate hold needs operator agreement before queueing.

## Objective

Make the 30-minute rule explicit for both carry-over choices. Leave a confirmed hold for the operator when carry-over was declined, or report a failed confirmation.

## Inputs (read these in your own context)

- `skills/yolo/SKILL.md` (Session holds and Hard stops)
- `scripts/budget.sh` (effective_hold, budget_pause_until and the operator hold record)
- `scripts/tick.sh` (stale reading deferral)
- `scripts/yolo-stale-quota-contract-smoke.sh` (frozen paragraphs)

## Deliverables

1. In `skills/yolo/SKILL.md` insert the following two paragraphs under Session holds, before the carry-over branches. Remove the redundant stale-reading timeout inside the agreed branch, retaining the warning about repairing the exporter.

   > For either carry-over choice, record a stale or unknown quota reading. If it still prevents dispatch after 30 minutes without a start, end the run. A tick-by-tick refusal can leave the operator hold armed.
   >
   > If carry-over was declined, before signing off for that refusal, run `autometta hold <repo>` and confirm `operator_hold.state` is `held`. If confirmation fails, alert the operator that dispatch may resume. Log the result and leave release to the operator with `autometta release <repo>`.

## Constraints

Keep all other rules intact. An actual pause still applies its armed hold normally. The stop time and wake lease remain binding. The proposed extra hold applies only to the declined branch at the stated hand-back. No live holds or releases in tests.

## Checks

- red: bash scripts/yolo-stale-quota-contract-smoke.sh
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh armed-at-pause
- green: bash scripts/repo-hold-contract-smoke.sh docs-and-skill
- green: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh skill-yolo
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/quota-pause-clears-early-contract-smoke.sh docs
- green: bash scripts/quota-hold-next-card-contract-smoke.sh docs
- green: bash scripts/limit-refusal-reset-contract-smoke.sh docs
- green: bash scripts/wake-lease-until-contract-smoke.sh docs-and-skill
- green: bash scripts/honest-budget-limits-contract-smoke.sh hard-stops-kept
- red/green after 277-yolo-park-card-defect: bash scripts/yolo-park-card-defect-contract-smoke.sh

## Acceptance criteria

1. After 277 lands both seats run every Check and require exit 0. Also run `bash scripts/escalations-and-yolo-guidance-contract-smoke.sh` and require the same inherited first failure as on 277, `233: 1: missing recovery log`, or a pass. The two paragraphs are exact apart from line wrapping. The controls reject a longer timeout and confirmation of an armed hold.
2. The verifier compares `git diff` with the dispatch base and checks only the named section changed. Read the two carry-over choices for prolonged staleness, a real session pause and a reading that recovers before 30 minutes. Fail for contradictory timeouts, early or wider hold authority, a claim that an unconfirmed hold prevents dispatch, or changing an existing time value. The declined branch gains the same 30-minute rule. Preserve the preceding parking section.

## Contract test

- **Test file:** `scripts/yolo-stale-quota-contract-smoke.sh`
- **Assertions digest:** `sha256:38884b052133df69abceef51ddd31de252dbd5f9ffd4a38f440de607d5ee979c`
- **Oracle proof:** On `765f92e0` both mutation controls completed and the smoke exited 1 at `shared stale rule`. The existing timeout appears only under carry-over agreed.

- **Preparation receipt:** See `docs/reviews/2026-12-11-run-fixes-and-wave-2.md` for the shared 143/163 baseline, all 20 exclusions and rehearsal method. Reviewed consumers and lessons, reproduced the stated red and checked a disposable positive control. The Checks select regressions for the listed deliverables.

## Out of scope

Changes to the exporter, pause logic, caps, carry-over defaults, session scheduler or other skills.

## Budget

- **Preparation allowance:** Measured separately in the shared batch receipt. No runtime cap change.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker and verifier attempt combined. Initial attempt plus at most nine diagnosed repairs within existing limits.

## Dispatch envelope

Both seats record each Check, revision, result and exit status. The verifier records the digest and the diff against the dispatch base. Further findings go in `additional_findings` with a reproduction and fail the stage only if they break a listed criterion.

## Family-specific notes

Use the offline fixtures in a disposable directory. No live dispatch, provider access or GUI is needed.
