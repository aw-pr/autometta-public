# Stage card 472: A rebased stage names the commit that landed

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/472-rebased-stage-names-its-landed-commit
- **Source:** Weekly review, 27 December 2026.
- **Proposal:** P-20261227-df7a
- **Approval:** Two answers. For the field, the operator on 27 December 2026, asked which weekly-review decisions they approve: "All as recommended (Recommended)", with the scope recorded for P-20261227-df7a: "stage commit field names the landed commit after a rebase, pre-rebase head kept in its own field". For the amendment of card 437's frozen test, the operator on 27 December 2026, asked about that test in the parent chat and relayed by the orchestrator: "yes you can change any frozen tests as you see fir in this run."
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Scope:** scripts/tick.sh, schemas/state.yaml.json, docs/tick-loop.md, docs/dependency-graph.md, scripts/reassessment-landing-smoke.sh, scripts/reassessment-bare-tests-can-fail-contract-smoke.sh, stage-cards/437-reassessment-bare-tests-can-fail.md, scripts/rebased-stage-names-its-landed-commit-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Frontier tier on the worker because the operator asked for the stronger models while quota is plentiful (P-20261222-7aa8). High effort: few lines, but in the landing path, where every reader of the field must stay right. Opus 5.6 judges from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at b610a912; findings folded in

## Surfacing concern

When dev has moved, the tick rebases a verified run branch and lands the rebased commit. The stage's `commit` in `state.yaml` still names the head from before the rebase, which is not on dev and may be collected once the run branch goes. On 25 December 2026 cards 464 and 450 landed as `5834e7db` and `4bf3d41b`, and their rows say `5dda36f4` and `ea298c90`. All 62 rebased rows in this machine's three Autometta checkouts have the same fault. A report or a ledger entry that reads `commit` cites a commit nobody can find. `integration.head` already keeps the head from before the rebase, so that field stays as it is.

## Objective

After a mechanical rebase, a stage's `commit` is the rebased commit, and `integration.head` still holds the head from before it.

## Inputs (read these in your own context)

- `scripts/rebased-stage-names-its-landed-commit-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: `_process_verifier_artefact` from "Capture the verified commit" to its end; `pipeline_prepare_tail_rebase`; `pipeline_order_link`; `stacked_replay`.
- `schemas/state.yaml.json`: `commit`, `integration`, `pair_rebased_onto`.
- `docs/tick-loop.md`, the paragraph that names `integration.rebased_tip`; `docs/dependency-graph.md`, the list under "The landed tip is the first non-empty value of".
- `scripts/reassessment-landing-smoke.sh`, the last `rebase` test; `scripts/reassessment-bare-tests-can-fail-contract-smoke.sh`, `BASE` and `DEAD`.
- `stage-cards/437-reassessment-bare-tests-can-fail.md`

## Rules

These are the records the tick writes. `scripts/reap-worktrees.sh` is a known exception and stays as it is: when it closes an `awaiting` record, it writes the current run tip as `integration.head` and drops `rebased_tip`.

| Landing | `commit` | `integration.head` | `integration.rebased_tip` |
|---|---|---|---|
| Fast-forward, no rebase | the verified commit | the same | null |
| Rebased, then landed | the rebased commit, now on dev | the head before the rebase | the rebased commit |
| The same, for a reassessed stage or a fixer round, also when a tick died between the rebase and the record | as above | as above | as above |
| Rebased, but dev could not be moved, so `awaiting` | the rebased commit, the only one `merge-awaiting` lands | the head before the rebase | the rebased commit |
| Parked without a rebase | the verified commit | the same | null |

## Deliverables

1. `scripts/tick.sh`: the rules above. In `pipeline_prepare_tail_rebase`, a pair with no order link still takes its head's own changes from the head before the rebase (`integration.head`, else `commit`), so that other cards' files never count as the head's.
2. `schemas/state.yaml.json`: the description of `commit` says what it names after a rebase, that `integration.head` keeps the earlier head, and that rows written before this card can name the earlier head in `commit`. Descriptions only.
3. `docs/tick-loop.md` and `docs/dependency-graph.md`: one sentence or clause each to match.
4. The amendment below, in three files.

| Owning card | Frozen test | Case and row | Digest before | Digest after |
| --- | --- | --- | --- | --- |
| `stage-cards/437-reassessment-bare-tests-can-fail.md` | `scripts/reassessment-bare-tests-can-fail-contract-smoke.sh` | `DEAD`, the second `landing rebase 1` row, read by `alive`, `kept` and `bites`; and `BASE["landing"]`, read by `kept` | `sha256:601e8c28798e4c1fd8fa1ab09872e4a6e2e04fbb490af9212c0ab03f16f0569b` | `sha256:d0d599f8e3f009ed819eea4f021367e9d2754ce59719f4cddf8cf9af733e143f` |

   - Old expectation, in `scripts/reassessment-landing-smoke.sh` and in the row: `[[ "$(yq -r '.stages[0].integration.head' "$yaml")" == "$(yq -r '.stages[0].commit' "$yaml")" ]]`
   - New expectation, in both: `[[ "$(yq -r '.stages[0].integration.rebased_tip' "$yaml")" == "$(yq -r '.stages[0].commit' "$yaml")" ]]`
   - The smoke's message on that line becomes `$fault: integration.rebased_tip is not the stage's commit`.
   - `BASE["landing"]` goes from `8dc5672a89509e1b980bffe844c7cadabe721af692b586c18615fbdaba5c68d6` to `47ab2b564faa3e448d51bad20cd49ebae193a2d701728aacf46670d8650f417f`.
   - What the case still proves: a reassessed landing that was rebased records one commit in both fields, the line can fail, it is reached, and nothing else in the smoke moved. That `integration.head` is the earlier head is now proved by this card's own test, in `rebased`, `awaiting` and `interrupted`.
   - Why it cannot be avoided: a fixer round lands as a reassessment, and both incidents did, so the old line asserts the fault this card repairs.
   - `stage-cards/437-reassessment-bare-tests-can-fail.md`: the `Assertions digest` line takes the digest after. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line and a note, which ends the card. The note names card 472, the smoke, both fields, the old and new expectation, the second quote on this card's Approval line, and both digests. No other line changes.

## Constraints

- `integration.head`, `integration.rebased_tip` and `integration.rebased` keep their meaning, and no field is added.
- Rows already written are not migrated. A reader that prefers `integration.rebased_tip` keeps doing so.
- No other line of the two reassessment smokes changes, and no other frozen test does.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/rebased-stage-names-its-landed-commit-contract-smoke.sh
- green: bash scripts/rebased-stage-names-its-landed-commit-contract-smoke.sh not-rebased
- green: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/reassessment-bare-tests-can-fail-contract-smoke.sh alive kept
- green: bash scripts/reassessment-smoke.sh
- green: bash scripts/landing-rebase-smoke.sh
- green: bash scripts/landing-correctness-contract-smoke.sh
- green: bash scripts/landing-hygiene-contract-smoke.sh
- green: bash scripts/landing-smoke-finds-the-rebase-contract-smoke.sh
- green: bash scripts/landing-carries-the-accepted-card-contract-smoke.sh
- green: bash scripts/ready-siblings-ordering-smoke.sh
- green: bash scripts/ready-siblings-landing-contract-smoke.sh
- green: bash scripts/rolling-pipeline-chain-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/tail-rebase-stash-smoke.sh
- green: bash scripts/merge-awaiting-recovery-smoke.sh
- green: bash scripts/portable-run-summary-contract-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh
- green: bash scripts/state-schema-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The landed commit is named (P-20261227-df7a).** `rebased`: `commit` is the new tip of dev. `awaiting`: `commit` is the rebased run tip, and is on dev after `merge-awaiting`.
2. **The earlier head is kept.** The same two cases: `integration.head` sits on the dispatch base, without dev's later commit.
3. **A reassessed stage too.** `interrupted`: the tick dies between the rebase and the record, and the retry records the landed commit in `commit` and `integration.rebased_tip` and keeps the earlier head in `integration.head`. Check 3 passes with the amended line.
4. **What stays.** Check 2, `not-rebased`: a plain landing and a parked overlap are as today. `no-order-link`: a pair with no order link does not count another card's file as its head's. The verifier lists every reader of a stage's `commit` in `scripts/` with one line each on why the new value is right for it. Every Check after the second passes.
5. **The amendment is exactly the one listed.** `owners`: card 437's test has the digest after; card 437 declares it, ends with the dated note and is otherwise unchanged. The verifier compares the diff of both smokes with Deliverable 4, runs `bash scripts/reassessment-bare-tests-can-fail-contract-smoke.sh bites` once, and checks that the note's heading carries the real date of the change.
6. **Told.** The verifier compares the schema description and both documents with the table under Rules.
7. **Scope.** Judged by the verifier with `git diff --name-only HEAD` and `git status --short --untracked-files=all` in the run worktree, new files included: only the files in Scope changed, the harness's own `state` link aside, and `scripts/check-contract-test-gate.sh print` on this card's frozen test prints the digest below.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/rebased-stage-names-its-landed-commit-contract-smoke.sh`
- **Assertions digest:** `sha256:3c24ec727db545cb873ff090073d30140ec1f556e5a4ca57cb4c665a39c78781`
- **Oracle proof:** Red on `8aa16f45`: `rebased`, `awaiting` and `interrupted` each exit 1 because `commit` is the head from before the rebase, `no-order-link` because the fallback reads a head's changes from `commit`, and `owners` because card 437's test still has the old digest. `not-rebased` is a control and passes there. A minimal stand-in passes all six cases and the amended `scripts/reassessment-landing-smoke.sh` on the host. Eight mutants, among them one that overwrites the earlier head on the retry and one that measures an unlinked pair from `commit`, each turn their case red. With the stand-in every Check passes, and so does `bites` of card 437's test. The logs are author scratch, not committed: `mut472.log`, `reg472.log`.
- **Residual risk:** `interrupted` runs the `rebase` fault of `scripts/reassessment-landing-smoke.sh` in a copy and fails as `setup` if a later card rewrites its loop. `owners` pins the digest after, so a later authorised amendment of card 437's block turns it red. An `awaiting` record from before ticks recorded `rebased_tip` keeps the earlier head in `commit` when `merge-awaiting` closes it.
- **Neighbours left out:** The other smokes strict lint names share only a file with this change, and do not read a stage's `commit` after a rebase. They stay out to keep a run of the Checks short.
- **Preparation receipt:** Harness card. Seats, every reader of `commit`, digest pins, base red, stand-in, mutants and regression rehearsal done. Usage recorded by the parent.

## Out of scope

- The `landed` event in `state/uat/<stage>/attempts.jsonl`, which the tick writes before it rebases and which still names the earlier head.
- `scripts/reap-worktrees.sh`, which closes an `awaiting` record without its `rebased_tip`.
- `scripts/phat-controller.sh`, and rows already written.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 90 minutes
- **Spend basis:** 8M cache-inclusive tokens per worker/verifier pair. The nearest landed card, 448-landing-carries-the-accepted-card, took 12.1M in the same landing path with a larger change. First attempt and up to nine diagnosed repairs within existing caps.

## Dispatch envelope

Worker and verifier: run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is the copy of this card inside the run worktree, and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. Colours in Checks describe the base; the candidate must exit 0 on all of them. A Check that times out on a busy host is run again alone, and both runs are recorded. Record revision, command, exit status and last line for each. Do not edit this card's frozen block, and leave the change uncommitted.

## Family-specific notes

None. Everything runs offline in throwaway repositories.
