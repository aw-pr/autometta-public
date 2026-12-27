# Stage card 329-failure-cap-counts-a-stage-once: A failed reassessment counts once toward the failure cap

## Metadata

- **Authored:** 2026-12-18
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/329-failure-cap-counts-a-stage-once
- **Source:** Weekly review, 18 December 2026.
- **Proposal:** P-20261211-01a7
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a bounded change to the tick's failure accounting. Opus 5.5 in the other family checks every counting site against the closed table and the frozen cases. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 19 December 2026, pool-e.review, read-only without execution. Resolved how a counting call added by a card that landed in between is treated, and that the cases are the frozen coverage. The reader counted eighteen call sites; the preparation base holds sixteen, checked.
- **Path claims:** scripts/tick.sh, schemas/state.yaml.json, docs/tick-loop.md, scripts/failure-cap-counts-a-stage-once-contract-smoke.sh

## Surfacing concern

`budget_record_failure` in `scripts/budget.sh` adds one to `consecutive_failures` every time it is called, and `scripts/tick.sh` calls it from sixteen places. A stage that fails, is sent back to its verifier with `autometta phat-controller reassess` and fails again is counted again at the verdict settlement, so one stubborn stage can halt a repo on `failure-cap` alone. On 11 December the operator decided that a failed reassessment of the same stage counts once (recorded in `stage-cards/271-yolo-start-checks.md`, the Failure cap deliverable, which leaves the counting to a tick card). P-20261211-01a7 was approved on 18 December with the scope: "policy by substance: a failed reassessment of the same stage counts once toward the consecutive-failure cap, as the operator decided on 11 December; the cap value is unchanged."

At base `69c2a725` the frozen smoke shows it: a stage fails once (count 1), an evidence reassessment fails (count 2), and with a cap of 2 the repo halts.

## Objective

When a reassessment of a stage fails and that stage's failure is already counted in the current run of consecutive failures, the tick does not count it again. Every other failure counts exactly as today. The cap value, the halt at the cap and every reset of the count are unchanged.

## Inputs (read these in your own context)

- `scripts/tick.sh`: every `budget_record_failure` call; the verdict settlement that calls `fix_loop_on_fail` and, on its return 1, marks the stage `verifier_failed` and counts it; `fix_loop_close`; the landing that calls `budget_reset_failures`.
- `scripts/budget.sh`: `budget_record_failure`, `budget_reset_failures`, `budget_ensure_window`, `budget_reset_halt` (read only).
- `scripts/phat-controller.sh`: `pc_reassessment_locked`, which arms `.reassessment` on the stage row (read only).
- `scripts/lib/reassessment.py`: `validate_decision` and `archive_episode`, which write the record and its archived `decision.json` (read only).
- `scripts/requeue-stage.sh`: the per-attempt fields it deletes, `reassessment` among them (read only).
- `schemas/state.yaml.json`: the stage row properties.
- `docs/tick-loop.md`: the budget bullets under "The budget window" and the Fix loop paragraph on the failure count.
- `scripts/failure-cap-counts-a-stage-once-contract-smoke.sh`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/tick.sh`, the memory. Whenever the tick counts a failure for a stage, at any of the sites in the table below, it sets `failure_counted: true` on that stage's row in `state/state.yaml`. When the count it adds to was 0, it first removes `failure_counted` from every stage row, so the field only ever marks stages counted in the current run of consecutive failures. A landing, a window reset of a halted repo, `--reset-halt` and a requeue that clears the halt all zero the count; the next counted failure then clears every stale mark. No reset path needs a new write.
2. `scripts/tick.sh`, the rule. At the verdict settlement (the FAIL that `fix_loop_on_fail` returns to the ordinary path), the tick does not add to `consecutive_failures` when all of these hold, and logs one line saying the failed reassessment was already counted:
   - the stage row carries a `reassessment` record with no `fixer_round`;
   - the record's archived decision, `<reassessment.archive>/decision.json`, has `route` `evidence` or `oracle`;
   - the stage row has `failure_counted: true`;
   - `consecutive_failures` in `state/budget.json` is above 0.
   Everything else that settlement does is unchanged: the status, preservation, fact and escalation steps, and the pipeline and stacked resolution. When any condition fails, it counts as today and sets the mark as in deliverable 1.
3. `schemas/state.yaml.json`: declare `failure_counted` on stage rows as a boolean with a one-line description.
4. `docs/tick-loop.md`: under "The budget window", beside the bullet that says `consecutive_failures` halts the repo at `consecutive_failure_cap`, state the rule in a sentence or two: an evidence or oracle reassessment whose FAIL reaches the ordinary path counts once per stage while that stage's failure is still in the current count; a repair-route reassessment, a requeued attempt, a fix loop and every other failure count as before. Edit only that bullet or a sentence directly after it.

Counting sites. This table is the whole of the change's reach. "Counts" means exactly as at the base, plus setting the mark. It lists the sixteen calls to `budget_record_failure` in `scripts/tick.sh` at the preparation base. A call the dispatch base holds beyond those, because a card that landed in between added it, counts as today and sets the mark like the rest; name each such call in the envelope.

| Site in `scripts/tick.sh` | After this card |
|---|---|
| Worker collection: no envelope, invalid envelope, worker envelope `fail` | counts |
| Worker supervision: silence kill, wall-clock stall, repeated API errors | counts |
| Dispatch: run worktree not cut, dispatch base tip unresolved | counts |
| Verdict settlement, FAIL on the ordinary path, row meets all four conditions in deliverable 2 | does not count |
| Verdict settlement, FAIL on the ordinary path, any other row | counts |
| `fix_loop_close` with a reason other than `passed` | counts |
| PASS whose commit fails, PASS of a linked pipeline tail with no run worktree | counts |
| Verifier supervision: silence kill, wall-clock stall, attempt cap or stall marker, spawn failure | counts |

## Constraints

- The memory lives on the stage row. Add no field to `state/budget.json` and do not change `schemas/budget.json` or `scripts/budget.sh`.
- `consecutive_failure_cap`, its default, the halt check and `halt_reason` `failure-cap` are unchanged. `budget_reset_failures`, `budget_ensure_window`, `budget_reset_halt` and the requeue's own budget reset zero the count exactly as today.
- Do not extend the rule to a requeued worker attempt, an automatic retry, a fixer round, the referee's reassessment inside an open fix loop, a fix loop that closes without a PASS, a repair-route reassessment, a verifier stall or any site in the table marked "counts". The rule only ever removes the one increment named in deliverable 2.
- `scripts/phat-controller.sh`, `scripts/lib/reassessment.py` and `scripts/requeue-stage.sh` are read only. A requeue already deletes `reassessment`, so the rule cannot fire on a new attempt until that attempt has failed and been counted itself; a mark left on a requeued row with `--keep-budget` is still true, because the earlier failure is still in the count. The decision route comes from the archived `decision.json` the verb already writes: the decision route comes from the archived `decision.json` the verb already writes.
- A row with no `failure_counted` (a stage failed before this card lands) counts on its next failure, so the change is safe to land with failed stages in the queue.
- Do not edit the frozen block of `scripts/failure-cap-counts-a-stage-once-contract-smoke.sh` or any other frozen contract test.
- `skills/yolo/SKILL.md` is out of scope; it says nothing about how a reassessment counts.

## Checks

- red: bash scripts/failure-cap-counts-a-stage-once-contract-smoke.sh
- green: bash scripts/repo-halt-reset-contract-smoke.sh
- green: bash scripts/auto-retry-smoke.sh
- green: bash scripts/failed-stage-not-awaiting-contract-smoke.sh
- green: bash scripts/reassess-same-visit-contract-smoke.sh
- green: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh

## Acceptance criteria

The verifier checks each criterion. Failure of any criterion is a failure of the stage.

1. **The rule and its controls.** Seat: verifier, host shell in the run worktree. Command: `bash scripts/failure-cap-counts-a-stage-once-contract-smoke.sh` exits 0 and prints `PASS: 329-failure-cap-counts-a-stage-once (8 cases)`. Its cases are the frozen coverage, and the Deliverables bind beyond them: a first failure counts (`first`); evidence reassessments of a counted stage fail without counting and the repo is not halted under a cap of 2 (`once`); another stage's failure in between counts, the reassessed stage stays counted once, and three distinct stages halt on `failure-cap` (`between`); a landing resets the count and a stage reassessed after another failure that followed it counts once more (`landing`); a stage reassessed straight after a landing, with nothing failed since, counts once more (`reset`); a repair-route reassessment counts (`repair`); a requeued attempt that keeps the budget counts and its own reassessment then counts once (`requeue`); a stage failed with no mark counts on its reassessment (`unmarked`). Red at base `69c2a725`.
2. **Nothing else moves.** Seat: verifier, host shell. Command: every green Check above exits 0. All exit 0 at base `69c2a725`.
3. **The closed table.** Seat: verifier, by reading `git diff <dispatch base> HEAD -- scripts/tick.sh`. Every site in the table still counts except the one named row, every counting site sets the mark, the clear-on-zero step runs before the mark on every counting site, and the four conditions in deliverable 2 are all checked at that one site. A site added or removed, or a condition dropped, fails this criterion. A counting call the dispatch base already held beyond the table is not an added site, and it must set the mark and run the clear-on-zero step like the rest: no call to `budget_record_failure` may remain that skips them. A Deliverables row the candidate violates fails the stage when the verifier shows it with a reproducing command. Anything further the verifier finds goes in `additional_findings` as a proposed follow-up with its reproduction, failing the stage only when it breaks a listed case or another criterion.
4. **Schema and docs.** Seat: verifier, by reading the diff of `schemas/state.yaml.json` and `docs/tick-loop.md` against deliverables 3 and 4. `python3 -c 'import json; json.load(open("schemas/state.yaml.json"))'` exits 0.
5. **Scope.** Seat: verifier. `git diff --name-only <dispatch base> HEAD` lists only Path claims, and the frozen block's digest matches the Contract test section (`scripts/check-contract-test-gate.sh print scripts/failure-cap-counts-a-stage-once-contract-smoke.sh`).

## Contract test

- **Test file:** `scripts/failure-cap-counts-a-stage-once-contract-smoke.sh`
- **Assertions digest:** `sha256:dd665ff0329b7dbcae06f532cb545515f687fdd7444e8ec1f4a7649a41946d5c`
- **Oracle proof:** At `69c2a725` the smoke exits 1 at four cases. `once`: "a failed reassessment of a stage already counted: consecutive_failures is 2, expected 1". `between`: "a failed reassessment of a stage counted before another stage failed: consecutive_failures is 3, expected 2". `landing`: "a further failed reassessment of that stage: consecutive_failures is 3, expected 2". `reset`: "a further failed reassessment of that stage: consecutive_failures is 2, expected 1". `requeue` stops at its setup reassessment for the same reason. `first`, `repair` and `unmarked` pass on the base, which witnesses that each reaches its counting path through the real tick. A scratch stand-in of deliverables 1 to 4 passes all eight cases, `requeue` included, which witnesses the requeue path. Each single-change mutant of the stand-in fails the case meant to catch it: verdict failures never counted (`first`), any verdict failure skipped while the count is above 0 (`between`), the halt moved from `>=` to `>` (`between`), every route covered (`repair`), no mark required (`unmarked`), any verdict failure of a marked stage skipped without a reassessment (`requeue`), clear-on-zero dropped (`landing`), and the count-above-0 condition dropped (`reset`; `landing` passes on that mutant).
- **Residual risk:** The smoke drives the ordinary verdict path and the evidence and repair routes only. The oracle route, the mark at the other counting sites and the schema entry have no frozen case; criterion 3, criterion 4 and the green Checks judge them, `fix-loop-contract-smoke.sh` for a loop that closes without a PASS and `reassessment-landing-smoke.sh` for a reassessed PASS whose commit fails.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check with eight single-change mutants and regression rehearsal of seventeen existing smokes against a scratch stand-in, done by the author. Strict lint and card-test at the committed HEAD. Cold read by the parent.

## Out of scope

- The cap value or its default, any budget field, `schemas/budget.json` (card 338) and `scripts/budget.sh`.
- Fix loop accounting: rounds, the opening FAIL and the single count at an unsuccessful close.
- `scripts/phat-controller.sh` (cards 327 and 328) and `scripts/lib/reassessment.py`.
- `skills/yolo/SKILL.md` and every other skill.
- Card 331's refusal to land after a verifier changed the run worktree. It is a new failure site, and this card does not anticipate it.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 5M cache-inclusive tokens per worker and verifier pair. The Checks take about twenty-five minutes on the host. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Record each Check with its exit status and last line, the revision, and the counting sites you changed with their function names. Record unrelated findings separately.

## Family-specific notes

None. Every Check is offline and builds its own temporary homes and subscriber repositories.
