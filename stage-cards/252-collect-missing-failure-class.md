# Stage card 252: The tick asks the verifier for a missing failure class

## Metadata

- **Authored:** 2026-12-08
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/252-collect-missing-failure-class
- **Proposal:** P-20261206-1c26
- **Capabilities:** orchestration
- **Depends on:** 251-verifier-not-judged
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Batch 245 to 254 design (docs/reviews/2026-12-08-batch-245-254-design.md), following the batch 236 to 244 pattern. Sol at high effort, because the card changes fix-loop entry in `tick.sh`; Opus, in the other family, checks the verdict path.
- **Open decisions:** none
- **Cold read:** pooled batch cold read by the Codex family, recorded in the preparation receipt.

## Surfacing concern

A verifier FAIL whose failed criterion has no valid `failure_class` cannot open the fix loop. The tick declines it as `unclassified`, counts it, and escalates it as an ordinary FAIL. Emergence-lab viewer 72 hit this three times on 6 December and viewer 85 once on 7 December. Each escalation reads "No fix loop opened: unclassified", and each cost an attempt that a fixer round could have repaired. The operator approved P-20261206-1c26: ask for the missing field while the verifier still has its evidence, and keep the original failure. No verifier session id is recorded anywhere, so on 8 December the operator chose a same-visit re-ask over resuming the session. The tick makes one short classify-only call in the verifier's family and model. If that ask fails, today's path runs unchanged.

## Objective

Before `fix_loop_on_fail` declines a FAIL as `unclassified`, the tick asks once for the missing classes. It does this only while the verifier's log and the stage's run worktree still stand. The answer may supply only `failure_class`, `defect_class` and `breaks` for the criteria that lack a valid class. These are merged into the artefact, verdicts and evidence are kept, and routing continues in the same visit as if the verifier had written them. Anything short of a complete, valid answer leaves today's path.

## Inputs (read these in your own context)

- `scripts/tick.sh`: `fix_loop_on_fail` (about 4273; the `unclassified` decline at about 4295 to 4298), `fix_loop_record_decline`, and the attempt-ledger writers.
- `scripts/spawn-verifier.sh`: the Claude launch (about 1016), `claude_model_for_identity`, the Codex branch, the auth route, and `render_prompt`.
- `templates/verifier-prompt.md`: items 9 and 10 (the FAIL fields and the class tests)
- `scripts/fix-loop-contract-smoke.sh` `case_e_unclassified` and `scripts/fix-loop-follow-ups-contract-smoke.sh` `case_t_opening_unclassified`. Their fixtures write no verifier log, so they must stay on today's path unchanged.
- `scripts/collect-missing-failure-class-contract-smoke.sh` (this card's frozen oracle; its fixture is card 201's)

## Deliverables

1. `scripts/spawn-verifier.sh`: a classify mode, for example `spawn-verifier.sh --classify <card> <repo-root> <work-dir>`. It runs synchronously in the work dir, with the verifier's family, model and auth route through `op-fetch`, as the ordinary verifier launch does. For Claude that is `claude --model <verifier model> ... -p`, and for Codex `codex exec ... </dev/null`.
   - The prompt names the stage card, the verdict artefact, the verifier log, the ids of the criteria that lack a valid class, and the output path `state/verifiers/<stage>-classify.json`.
   - It asks for item 10's class test and nothing else.
   - The call is bounded by `AUTOMETTA_CLASSIFY_TIMEOUT_SECONDS`, default 300. It is registered and cost-logged as a verifier call, and its exit status is returned.
2. `templates/verifier-prompt.md`: a short classify-only section that the classify mode renders. It reuses item 10's tests and says the answer must not change any verdict, evidence or criterion.
3. `scripts/tick.sh` `fix_loop_on_fail`:
   - When the only bar to opening is unclassified FAIL criteria, `state/logs/<stage>-verifier.log` exists, the run worktree stands, and this verdict has not already been asked about, call the classify mode once.
   - Accept the answer only if every unclassified id gets one of the four classes with a non-empty `defect_class` and `breaks`. Merge only those three fields into the matching criteria of `state/verifiers/<stage>.json`. Ignore everything else in the answer, including any `verdict`, `evidence`, `overall` or extra criterion.
   - Append a `failure_class_collected` event naming the criteria to the attempt ledger, then continue in the same visit as though the verdict had arrived classified.
   - Otherwise (no log, no worktree, non-zero exit, timeout, missing or invalid answer, any id left unclassified), take today's `unclassified` decline unchanged. Record the ask's outcome in that decline's detail.
   - Never ask twice for the same verdict.

## Constraints

Path claims: `scripts/tick.sh`, `scripts/spawn-verifier.sh`, `templates/verifier-prompt.md`.

- `fix-loop-contract-smoke.sh` (201) and `fix-loop-follow-ups-contract-smoke.sh` (217) stay green unchanged. Neither fixture writes a verifier log, so neither asks. Do not amend them.
- `failure_class` keeps its four values. Card 251's `NOT JUDGED` and `OPERATOR` verdicts, landed before this card, are not FAIL criteria and are never asked about.
- The ask never runs inside a fixer, referee or reassessment visit, only on a verifier verdict that is opening the loop.
- Baseline: 14 frozen contracts are red on the preparation base and excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). Several exercise `tick.sh`. Their first failures must not change.

## Checks

- red: bash scripts/collect-missing-failure-class-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh
- green: bash scripts/verdict-class-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/effort-flags-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh
- red/green after 251-verifier-not-judged: bash scripts/verifier-not-judged-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's eight cases are the whole of its coverage. Each runs the tick's own fire against a throwaway subscriber whose verifier wrote an unclassified FAIL. A stub `op-fetch` answers a Claude call whose arguments name `<stage>-classify.json`.
   - `collected-implementation`: one ask in the first visit, in the verifier's model. The class, defect class and breaks are merged, with verdict and evidence kept. The fix loop opens in that visit, the ledger has one `failure_class_collected` event naming criterion 1, nothing is counted, and the stage lands with no second ask.
   - `collected-environment`: a collected environment class goes to one class referee.
   - `ask-fails`, `answer-invalid`, `answer-partial`: exactly one ask, then today's path (no loop, no referee, no fixer, counted once and escalated once). An invalid class is not merged.
   - `answer-cannot-change-verdict`: an answer carrying a PASS verdict and rewritten evidence changes neither.
   - `no-verifier-log`: no ask, today's path.
   - `classified-not-asked`: a classified FAIL is not asked about.
2. The green Checks are the fix-loop, verdict, referee, prompt, effort and ledger regressions. 201 and 217 are among them unchanged. The qualified row guards card 251 once it lands.
3. The independent verifier confirms from the diff that the ask runs through the verifier's family route via `op-fetch` with a bounded timeout, and that the Codex family is handled. It also reads deliverable 2. These are the complete prose cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/collect-missing-failure-class-contract-smoke.sh`
- **Assertions digest:** `sha256:ec9126a45910761584c40d127c76990143b1b47f5247698cf62a933b5d5c2fc4`
- **Oracle proof:** On dev `653c687`:
  - `collected-implementation` exits 1 at "expected one classify ask in the first visit, got 0".
  - `collected-environment` exits 1 at "no class referee".
  - `ask-fails`, `answer-invalid`, `answer-partial` and `answer-cannot-change-verdict` exit 1 at "expected ... one ask, got 0".
  - `no-verifier-log` and `classified-not-asked` pass, as regression guards should.

  The stub's referee branch is the one witnessed on card 251. No positive control was built.

## Out of scope

Resuming the verifier's own session, recording session ids, asking inside fixer or referee visits, and changing the unclassified escalation's wording beyond the ask's outcome.

## Budget

- **Preparation allowance:** 2.5M cache-inclusive tokens (design planning figure), including a share of the pooled cold read.
- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 50 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline and start no agent: the classify call, fixer and referee are stubs on `PATH`. `fix-loop-contract-smoke.sh` takes about three minutes.
