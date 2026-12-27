# Stage card 343: Verify a collected repair before reusing a failure streak

## Metadata

- **Authored:** 2026-12-20
- **Orchestrator:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/343-verify-collected-fix
- **Source:** Fix-loop review, 20 December 2026.
- **Proposal:** P-20261218-26b4
- **Capabilities:** orchestration
- **Depends on:** 342-recovery-counts
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 traces the interaction between the tick and the referee. Opus 5.5 independently checks that the new candidate receives a verdict and that the previous verdicts still count. Both seats use subscriptions.
- **Open decisions:** none
- **Cold read:** Claude Opus 5.5, 20 December 2026, read-only. Added final-round coverage, confined the documentation check to its own list item and clarified the scope of the exception.
- **Scope:** scripts/tick.sh, docs/tick-loop.md, scripts/verify-collected-fix-contract-smoke.sh

## Surfacing concern

Market Emergence stage 03 received a referee rebrief after three verdicts. The tick accepted repair 48d0c5b and closed the loop on the old failure streak one second later. No verifier saw the repair. The attempt ledger for 03-derived-windows records this at events 15 to 19. An unconditional reset could hide a fourth failure of the same criterion.

## Objective

Give a collected repair the usual independent reassessment even when the verdicts on earlier candidates have already triggered the no-progress rule.

## Inputs (read these in your own context)

- `scripts/tick.sh` functions `fix_loop_drive`, `fix_loop_on_fail`, `fix_loop_stop_reason` and `fix_loop_referee_handoff`.
- `docs/tick-loop.md`, Fix loop. Use the existing reassessment path in `scripts/phat-controller.sh`.
- `scripts/verify-collected-fix-contract-smoke.sh` and the original `scripts/fix-loop-contract-smoke.sh`.

## Deliverables

1. In `scripts/tick.sh`, when processing a collected `fixed` outcome inside an open loop, do not stop on the existing criterion streak before attempting reassessment. Preserve that streak. An ensuing FAIL on the same criterion must still trigger the ordinary no-progress hand-off when the other stop rules allow. An existing final-round repair remains eligible for verification.
2. In `docs/tick-loop.md`, explain under `no-progress` that a collected `fixed` round may reach reassessment with the streak intact and that `allowance` still takes precedence.

## Constraints

Only the prior streak at the instant of processing a collected `fixed` repair gets this exception. Preserve allowance, claim checks, reassessment validation, quota, operator hold and verifier admission. Keep failure counting, refused collections and all other outcomes unchanged. A failed reassessment still follows the existing refusal path. A verifier that exits without a report keeps the existing stop priority and adds no verdict. A further no-progress hand-off goes through all existing referee gates. A new referee dispatch is only required in the eligible fixture. No extra rounds.

## Checks

- red: bash scripts/verify-collected-fix-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh d-no-progress

## Acceptance criteria

1. Both seats run Check 1. In `pass` and `fail`, the single collected commit is the repair reassessed once. One fresh verifier judges it. In `pass` the fixture allows only one round. A PASS on that final round lands the repaired output without a further referee. A fresh FAIL for that criterion produces one no-progress referee hand-off and the fixture stops without landing.
2. Both seats run Check 1, case `allowance`. When the recorded spend reaches the limit there is no reassessment and no new verifier. The recorded stop is `allowance`. Check 2 must still exit 0 on an ordinary three-verdict streak.
3. The verifier runs Check 1, including `docs`, and `git diff <dispatch-base-sha> HEAD` with the recorded dispatch SHA. Require the literal `fixed` inside the numbered `no-progress` entry, the explanation in Deliverable 2, and only the scoped paths. Check the exception is confined to processing an accepted repair, preserving all Constraints. Cite any violation with the relevant branch and a reproducer. Unrelated findings go in `additional_findings`.

## Contract test

- **Test file:** `scripts/verify-collected-fix-contract-smoke.sh`
- **Assertions digest:** `sha256:c3efcde6917260aa55c92e65d517c97baab1f50e0c4e1cd31e8ffed2455a86a0`
- **Oracle proof:** On `2d83f47e`, Check 1 exits 1. Both verdict paths report a fixed candidate that did not reach reassessment, with close reason `no-progress`. The documentation omits the exception. The spent allowance control passes. Preparation tightened the original draft digest `sha256:4fa5936c7c6a2178064a7e0775a7e9b32478d2a68c285a11af93b08143409793` before admission. The four cases passed against a disposable exception for fixed collections and the matching wording. The fixture starts a real tick and collects a changed commit before checking its identity.
- **Residual risk:** To isolate the decision after collection, the test sets the streak to three immediately before collection. The existing three-verdict regression separately exercises how the streak is formed. The reference fixture comes from this repository's history at the planning revision and stubs the seats.
- **Preparation receipt:** Harness card. Claims checked through the tick, reassessment and attempt-ledger consumers. Shared results and exclusions in `docs/reviews/2026-12-20-batch-341-347-baseline.md`. Only Check 2 is a mandatory pre-existing regression on this decision.

## Out of scope

Changes to the referee, budget or dispatch policy, the treatment of repeated collection refusals and any historical frozen test.

## Budget

- **Preparation allowance:** Separate shared receipt.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens for the worker and verifier together. Initial attempt plus at most nine diagnosed repairs under existing caps. Default fix rounds and loop allowance.

## Dispatch envelope

Run both Checks from the checkout root, recording exit status and final output. Both must exit 0 on the candidate. The independent verifier checks the digest and diff. Missing evidence or a skipped criterion prevents PASS.

## Family-specific notes

Use the offline fixture with the repository history available. No network, live providers or GUI required.
