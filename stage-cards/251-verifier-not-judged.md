# Stage card 251: A verifier may record NOT JUDGED or OPERATOR on a criterion

## Metadata

- **Authored:** 2026-12-08
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/251-verifier-not-judged
- **Proposal:** P-20261113-6a44
- **Capabilities:** orchestration
- **Depends on:** 249-card-digest-at-queue
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Batch 245 to 254 design (docs/reviews/2026-12-08-batch-245-254-design.md), following the batch 236 to 244 pattern. Sol at high effort, because the card changes verdict semantics in `tick.sh`; Opus, in the other family, checks the verdict paths.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol (Codex, medium effort, read-only), pooled read of cards 249, 251 and 252 on 8 December 2026. 249 READY; 251 and 252 NOT READY on verdict sealing (the completion receipt seals the artefact's bytes before routing), the SDK reminder that overall FAIL needs a FAIL criterion, and card 234's prompt structure. All folded in before queueing.

## Surfacing concern

The verifier schema admits only PASS or FAIL per criterion. Cards ask for "not judged" when a measurement is meaningless or evidence is missing, so missing evidence is reported as FAIL and reads as a product defect (P-20261113-6a44, from emergence-lab 169). Emergence-lab card 205 added a second case: criterion 9 reads "Operator, not judged by either seat". No verdict fits it, so it can only be PASS (untrue) or FAIL (blocks landing for ever). The operator approved the proposal on 8 December: "add a NOT JUDGED verdict for criteria no seat judges, blocking overall PASS without counting as a product failure". The design splits the two cases. On 8 December the operator ruled that a NOT JUDGED stage goes to the referee, as an environment-class FAIL does.

## Objective

A criterion verdict may be `PASS`, `FAIL`, `NOT JUDGED` or `OPERATOR`. `NOT JUDGED` blocks an overall PASS. The tick hands it to the referee as it hands an environment-class FAIL: no fixer starts, and nothing is counted or escalated before the ruling. `OPERATOR` is valid only on a criterion the card declares in `Operator criteria`. There it does not block PASS, and the landing notice lists it for the operator. On any other criterion it counts as `NOT JUDGED`. The verifier never decides which criteria are the operator's.

## Grammar

| Line | Where | Form | Meaning |
|---|---|---|---|
| `- **Operator criteria:** 9` | card Metadata | one or more acceptance-criterion numbers, comma-separated | these criteria are the operator's; the verifier records `OPERATOR` for them |
| `"verdict": "NOT JUDGED"` | verifier artefact criterion | exact string | this seat was meant to judge the criterion and could not; `evidence` says why and what would let it judge |
| `"verdict": "OPERATOR"` | verifier artefact criterion | exact string | the card assigns the criterion to the operator; `evidence` says what the operator should look at |

`overall` stays `PASS` or `FAIL`. A verifier writes `FAIL` when any criterion is `FAIL` or `NOT JUDGED`. The tick does not trust `overall` alone. A criterion `NOT JUDGED`, or `OPERATOR` on an undeclared criterion, blocks landing whatever `overall` says.

## Inputs (read these in your own context)

- `schemas/verifier.json` (criterion `verdict` enum, `overall`)
- `templates/verifier-prompt.md` (required method items 2, 3, 9 and 10, and the sample JSON)
- `templates/stage-card.md` (the Metadata list, and the Acceptance criteria note "Failure of any one is a failure of the stage")
- `scripts/tick.sh`: `_process_verifier_artefact` (about 4521, reads `overall`) and `fix_loop_on_fail` (about 4273). Today, a criterion whose verdict is neither PASS nor FAIL falls to the `malformed-verdict` decline. The class route is `fix_loop_referee_handoff ... class`.
- `scripts/lib/lifecycle_events.py` (the landing notice, about 312 to 330)
- Consumers that read a failed criterion as `verdict != "PASS"`: `scripts/lib/attempt_ledger.py`, `scripts/lib/recovery_report.py`, `scripts/lib/reassessment.py`, `scripts/lib/referee.py`
- `scripts/verifier-not-judged-contract-smoke.sh` (this card's frozen oracle; its fixture is card 201's)

## Deliverables

1. `schemas/verifier.json`: the criterion `verdict` enum admits `NOT JUDGED` and `OPERATOR`. `overall` stays `PASS` or `FAIL`. `schemas/verifier-panel.json` is not changed.
2. `templates/verifier-prompt.md` and the dispatch-contract reminders in `scripts/verify-sdk.py`: the rule "overall is FAIL exactly when at least one criteria entry is FAIL" becomes "... is FAIL or NOT JUDGED". Keep the wording matched by card 198's frozen `RULE` pattern in `verdict-class-contract-smoke.sh`. In the template, say when to use each verdict, as in the grammar table, without adding or renumbering the twelve numbered method rules (card 234). `OPERATOR` is only for a criterion the card's `Operator criteria` line names. `NOT JUDGED` is not a failure class and carries no `failure_class`. Keep item 9's FAIL fields as they are.
3. `templates/stage-card.md`: document the `Operator criteria` Metadata line. Qualify "Failure of any one is a failure of the stage" so that it excludes declared operator criteria.
4. `scripts/tick.sh`:
   - Landing is unchanged except in two ways. A criterion `NOT JUDGED`, or `OPERATOR` on an undeclared criterion, sends the verdict down the FAIL path even when `overall` reads PASS. A declared `OPERATOR` criterion never stops an overall PASS from landing. Do not change how any other overall-PASS verdict lands.
   - Make that correction at intake, in `consume_verifier_artefact` before `stamp_verifier_completion`. Copy the verifier's bytes to `state/verifiers/<stage>.as-written.json`, then set `overall` to `FAIL` in the artefact and change nothing else. The completion receipt, cost log, attempt ledger, recovery report, referee and reassessment then all read one sealed FAIL. `referee.py` and `reassessment.py` require an actual overall FAIL, and the recovery report rejects bytes that differ from the receipt, so a routing-only override does not work.
   - In `fix_loop_on_fail`, a `NOT JUDGED` criterion, or an undeclared `OPERATOR`, counts as a classed non-implementation finding, like `environment`. So it alone, or beside implementation FAILs, opens the referee route with trigger `class`. A declared `OPERATOR` criterion is ignored there. An implementation FAIL beside it opens an ordinary fix loop.
   - Read the declaration from the stage card.
5. The landing notice: a `stage_landed` (or `stage_awaiting_integration`) lifecycle event for a stage whose PASS verdict carries declared `OPERATOR` criteria has an `operator_criteria` field. It lists their ids, and its summary says the operator has criteria to check. A landing with none omits the field or leaves it empty. If the route is a field on the stage record, admit it in `schemas/state.yaml.json`.
6. Folder readers: `scripts/validate-verifier-artefacts.sh` (its default `state/verifiers/*.json` list) and `scripts/proposals.sh` (the `state/verifiers` glob that harvests `HARNESS:` lines) skip `*.as-written.json` and `*-classify.json` (the latter is card 252's answer file). This avoids a duplicate harvest and a false schema failure.
7. Consumers: wherever the listed `scripts/lib/` files treat `verdict != "PASS"` as a failed criterion, a declared `OPERATOR` criterion is not failed. A `NOT JUDGED` one is reported as not judged, not as a product defect.

## Constraints

Path claims: `scripts/verify-sdk.py`, `schemas/verifier.json`, `schemas/state.yaml.json`, `templates/verifier-prompt.md`, `templates/stage-card.md`, `scripts/tick.sh`, `scripts/lib/lifecycle_events.py`, `scripts/lib/attempt_ledger.py`, `scripts/lib/recovery_report.py`, `scripts/lib/reassessment.py`, `scripts/lib/referee.py`, `scripts/validate-verifier-artefacts.sh`, `scripts/proposals.sh`.

- `failure_class` keeps its four values. `NOT JUDGED` is not a fifth class.
- The unclassified-FAIL path (`fix_loop_record_decline ... unclassified`) is unchanged; card 252 changes it next.
- Verifier panels, `card-lint` validation of the new line, and the bake-off scorer are out of scope.
- Frozen contracts that stay green unchanged: `verdict-class-contract-smoke.sh` (198), `fix-loop-contract-smoke.sh` (201), `fix-loop-follow-ups-contract-smoke.sh` (217), `referee-contract-smoke.sh`, `contract-check-fails-attempt-contract-smoke.sh` (it validates artefacts against `schemas/verifier.json`), `verifier-prompt-wording-contract-smoke.sh` (234) and `attempt-ledger-contract-smoke.sh`.
- Baseline: 14 frozen contracts are red on the preparation base and excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). Several of them exercise `tick.sh`: `commit-run-summary`, `budget-fail-closed`, `landing-dispatch`, `retry-after-reap` and `ready-siblings`. Their first failures must not change.

## Checks

- red: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/verdict-class-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/contract-check-fails-attempt-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh
- green: bash scripts/reassess-same-visit-contract-smoke.sh
- green: bash scripts/card-template-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh
- green: bash scripts/landing-correctness-contract-smoke.sh
- green: bash scripts/verify-sdk-schema-path-smoke.sh
- red/green after 249-card-digest-at-queue: bash scripts/card-digest-at-queue-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's eight cases are the whole of its coverage. Each runs the tick's own fire (`_process_repo_locked`) against a throwaway subscriber whose verifier has just written its verdict, with a stub referee and fixer.
   - `not-judged-fail`, `not-judged-overall-pass`, `not-judged-beside-implementation` and `operator-undeclared`: the first fire dispatches one class referee. No fixer starts, nothing is counted or escalated, and the stage does not land, even when `overall` reads PASS. The completion receipt seals the live artefact, whose overall is FAIL, and the recovery report accepts it. `not-judged-overall-pass` also finds the verifier's own bytes in `<stage>.as-written.json`.
   - `operator-declared-lands`: with `Operator criteria: 2`, PASS beside OPERATOR lands. The single landing notice lists `["2"]` in `operator_criteria`.
   - `plain-pass-no-operator`: an ordinary PASS lands with no operator criteria listed.
   - `operator-beside-implementation`: an implementation FAIL beside a declared OPERATOR opens the fix loop and dispatches no referee.
   - `schema-and-text`: the schema's verdict enum has all four values, `overall` stays two-valued, and the prompt and template name the new verdicts and line.
2. The green Checks are the verdict, fix-loop, referee, schema, prompt, template, landing and ledger regressions. The qualified row guards card 249 once it lands.
3. The independent verifier reads deliverables 2, 3, 6 and 7 against the grammar table. It also confirms from the diff that the unclassified path and `failure_class`'s four values are unchanged. These are the complete prose cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/verifier-not-judged-contract-smoke.sh`
- **Assertions digest:** `sha256:dffc39e84267685ee805d4a6ff72c0f9c3e844dffcacd034493f2bbfaa7f5561`
- **Oracle proof:** On dev `736ad4c`, each case run alone:
  - `not-judged-fail` and `not-judged-beside-implementation` exit 1 at "no class referee was dispatched (stage verifier_failed, loop none)": today's malformed-verdict path.
  - `not-judged-overall-pass` and `operator-undeclared` exit 1 at "the stage landed".
  - `operator-declared-lands` exits 1 at "the landing notice does not list operator criterion 2" with `operator_criteria: null` on a real `stage_landed` event.
  - `operator-beside-implementation` exits 1 at "the fix loop did not open".
  - `schema-and-text` exits 1 at "no criterion verdict enum admits".
  - `plain-pass-no-operator` passes, as a regression guard should.

  The sealing assertions were added after the cold read; the cases above were re-run on dev `7661dda` with the same first failures.

  Witness: a scratch copy of the oracle with an environment-class FAIL in place of NOT JUDGED passed `not-judged-fail` on the base. So the referee helper can pass, and the red cases are red for the verdict alone. The copy was deleted.

## Out of scope

Verifier panels, the bake-off scorer, `card-lint` grammar checks for `Operator criteria`, the unclassified-FAIL path (card 252), and permission for a verifier to create throwaway worktrees (the second half of P-20261113-6a44, not in the approval).

## Budget

- **Preparation allowance:** 2.5M cache-inclusive tokens (design planning figure), including a share of the pooled cold read.
- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 50 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline. `fix-loop-contract-smoke.sh` takes about three minutes and the oracle about two. The oracle starts no agent: its referee and fixer are stubs on `PATH`.
