# Stage card 191: One card check at lint and queue insertion, with declared evidence capture

## Metadata

- **Authored:** 2026-11-26
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** Claude Sonnet 5.5 <claude-sonnet-5-5@local>
- **Verifier:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/191-one-card-check-at-lint-and-queue
- **Supersedes:** 185-shared-card-preflight
- **Proposal:** P-20261125-f756
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 3
- **Recovery attempt:** 3
- **Dispatch:** serial
- **Depends on:** 186-worktree-readiness
- **Pairing rationale:** Sonnet wires one existing validator into two entry points. Sol checks the three entry points agree and that prose never changes an exit code.
- **Open decisions:** none
- **Cold read:** Codex (GPT) read-only, 26 November 2026; findings folded in, see Surfacing concern.

## Surfacing concern

Stage 185 failed all three attempts by trying to infer evidence ownership and script references from free prose. Each attempt fixed some sentences and broke others. The operator approved P-20261125-f756 on 26 November 2026: declare evidence capture in one metadata line, keep prose checks advisory, and make strict lint, queue insertion and the installed contract checker share one static contract-declaration check. The template contradiction from 185's criterion 3 was fixed directly in `eda46fa`.

186 landed (`bf04c20`) and 187 was parked after three attempts (`b0e9c7f`), so `scripts/add-stage.sh` and the template are settled at the tip and the oracle was frozen there. This card depends on 186, not the parked 187. A Codex cold read raised six material points, all folded in: the checker keeps the current directory as its root, the metadata rules are lint and insertion only, prose neutrality is scoped to evidence and script mentions, `gate-smoke.sh` is dropped because it needs live DNS, the checker probe runs on a committed fixture, and the card and test are committed before queueing. `scripts/gate-smoke.sh` remains a host-only check if the operator wants it.

## Objective

A card that strict lint accepts is also accepted by queue insertion, and a card refused by one is refused by the other with the same check, for the contract declaration, the dependency metadata and the evidence-capture line. Free prose never decides admission.

## Inputs

- `scripts/card-lint.sh`
- `scripts/add-stage.sh`
- `scripts/check-contract-test-gate.sh`
- `templates/stage-card.md`
- `templates/worker-prompt.md`
- `templates/verifier-prompt.md`
- `skills/autometta-card-review/SKILL.md`
- `state/uat/185-shared-card-preflight/`

## Deliverables

1. `scripts/check-contract-test-gate.sh`: expose the static named-oracle declaration check that `--verify-card` already runs (one Test file and one Assertions digest declaration, a digest that is exactly `sha256:` and 64 hex characters, a test path relative to the subscriber root, one complete frozen block, a BEGIN marker naming this card, recomputed digest equal to the declared one) as one callable check without the worktree change gate, taking the subscriber root explicitly. `--verify-card` keeps its current behaviour by calling it with the current directory as root, so a dispatch that passes a main-checkout card from a run worktree still checks the run tree's copy of the oracle. Strict lint passes the root derived from the card path; insertion passes its repo argument. The checker stays contract-only.
2. `scripts/card-lint.sh`: the `contract-test` check uses that shared check. Add a `dependency-metadata` finding for a card with both a `Gate` and a `Depends on` line, and an `evidence-capture` finding for a `- **Evidence capture:**` line whose value is not `worker`. When Acceptance criteria tell the verifier to save or capture screenshots, print an advisory `evidence-capture` NOTE pointing at the metadata line. A NOTE never changes the exit code. Script paths mentioned in prose get no check at all.
3. `scripts/add-stage.sh`: before any queue mutation, refuse the same three cases through the same shared check and rules, with a diagnostic naming the check. A refusal leaves `state/state.yaml` byte for byte unchanged. Admission stays idempotent and never executes an acceptance command or a contract test body.
4. `templates/stage-card.md`, `templates/worker-prompt.md`, `templates/verifier-prompt.md` and `skills/autometta-card-review/SKILL.md`: document the optional `- **Evidence capture:** worker` line. The worker saves captures under `state/uat/<stage-id>/`; the verifier inspects them and writes only its JSON report. Document the line inside the template's existing metadata comment, not as a placeholder line, so the frozen card 156 fixture that fills every placeholder is unaffected.

## Acceptance criteria

1. Both seats run the frozen smoke `bash scripts/card-check-contract-smoke.sh` and the regressions below. For a digest prefixed with prose, two Assertions digest lines with the first correct, a stale well-formed digest, a BEGIN marker naming another card and a missing named test, `scripts/card-lint.sh --strict`, `scripts/add-stage.sh` and `scripts/check-contract-test-gate.sh --verify-card` all refuse, the checker on a committed fixture so only its static check decides. For mixed Gate and Depends on and `Evidence capture: verifier`, strict lint and insertion both refuse. Every refusal leaves the queue bytes unchanged. A valid card with a real oracle and `Evidence capture: worker` is admitted by both, repeat insertion is a no-op, and nothing executes its test body. The verifier also checks that an insertion refusal names its reason.
2. Prose about evidence capture or script paths never changes an exit code at either entry point; the existing lint rules for placeholders, absolute home paths and Inputs are unchanged. Use 185's attempt-3 counterexamples as fixtures: "The verifier must save a screenshot to the stage UAT directory and describe it in the report", a paraphrase of the Promo Flow 71 sentence quoted outside Acceptance criteria, and a bare backticked unused script path. Each is admitted by both. At most one literal NOTE case is asserted; NOTE precision beyond that is not judged.
3. Compatibility: a Contract test section reading `None`, and `Test file: None` with no digest line, are admitted by both; a legacy card with no Contract test section at all is still admitted by insertion (strict lint keeps requiring the heading). A card file outside the subscriber repo passed to `add-stage.sh` keeps the declaration-form check only, so card 131's fixture stays green. The verifier reads the four documentation surfaces for one consistent description of the line.

Regression commands, all green on base except where noted: `bash scripts/card-lint-smoke.sh`, `bash scripts/card-template-smoke.sh`, `bash scripts/card-template-fields-smoke.sh`, `bash scripts/named-verifier-contract-smoke.sh`, `bash scripts/serial-claims-contract-smoke.sh`, `bash scripts/pipeline-pair-smoke.sh`, `bash scripts/action-wake-policy-contract-smoke.sh`, `bash scripts/tui-smoke.sh`, `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH" bash scripts/dependency-graph-smoke.sh`, and `bash scripts/worktree-readiness-contract-smoke.sh` (186, landed). 187's `scripts/ready-siblings-contract-smoke.sh` stays red with 187 parked and is not a regression. `scripts/shared-preflight-contract-smoke.sh` belongs to the superseded 185, asserts prose refusals this card makes advisory, and is expected to stay red; it is not a regression and neither seat edits it.

## Constraints

Keep every prior frozen block intact, including card 131's fixture admitting a form-valid digest for a card outside the repo. Preserve historical and legacy card formats, role boundaries, subscription routes and existing caps. No new prose matcher decides admission. Paths in committed material are repo-relative.

## Contract test

- **Test file:** `scripts/card-check-contract-smoke.sh`
- **Assertions digest:** `sha256:07e8120ac55386a6c437bed1f44f30ebd696fb55050a47edbe453c199820178c`
- **Oracle proof:** On base `b0e9c7f` the valid fixture is admitted and checked, then strict lint accepts the prose-prefixed digest (first failure). Probing every case on base: lint also accepts the duplicate digest, mixed Gate and Depends on, and `Evidence capture: verifier`, and gives no NOTE for the must-save sentence; insertion admits the duplicate, stale, wrongly owned and missing-test oracles and the verifier capture line. The three prose cards and the three legacy forms are admitted on base, as they must stay. No reference implementation was built: the change is a reuse of the existing `--verify-card` check plus two metadata rules, and the assertions were reviewed for conflicts with the card 131, 156 and 157 fixtures instead.

## Out of scope

Restoring any of 185's preserved work (its prose refusals are superseded); retiring or editing `scripts/shared-preflight-contract-smoke.sh`; script-existence checks on prose; the panel dry-run order (P-20261126-fccc); any change to dependency rules beyond the mixed Gate and Depends on case.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3M cache-inclusive tokens for one worker and verifier, from 185's three pairs (2.05M, 2.50M, 1.93M). Preparation checkpoint 10% of that, about 300k.

## Recovery log

Attempt 1 started at 20:15:52 UTC on 26 November 2026 from `8dbe2ad`. Worker PASS, independent verifier FAIL at 20:24:09 on C1 and C2; C3 passed. The frozen smoke, every named refusal on committed fixtures, idempotent admission, the three prose fixtures, the existing lint regressions and the documentation all passed. The tick preserved `wip/191-one-card-check-at-lint-and-queue-attempt-1` at `3eec160076aa7fe8b134a904e450de2a4d8089f3`. Archive checksummed in `state/uat/191-one-card-check-at-lint-and-queue/attempt-1/`. The pair used 1,821,484 cache-inclusive tokens. Attempt 2 is a repair under the standing recovery policy; acceptance, the frozen digest and the pairing are unchanged.

## Re-brief for attempt 2

Apply the preserved change as a patch onto the dispatch base: `git diff 3eec1600^ 3eec1600 | git apply`. Do not check out whole files. Keep this card and the frozen smoke from the dispatch base. Reproduce each defect red before the fix and green after it, and cite both outputs in the envelope. Confine changes and new ordinary regressions to these three defects.

1. **Insertion keeps a second digest parser.** A correct backticked digest followed by two trailing spaces gave lint 0 and checker 0 but insertion 1: the shared check trims the declaration (`scripts/check-contract-test-gate.sh:169-187`), then `scripts/add-stage.sh:132-149,182-187` re-parses it and rejects. Insertion must decide the contract declaration through the shared check alone.
2. **`Evidence capture` accepts more than `worker`.** `- **Evidence capture:** worker.` was admitted and queued because the shared predicate allows a trailing period (`scripts/card-lint.sh:185-189,219-225,342-347`). Accept exactly `worker` (surrounding whitespace aside) and refuse anything else at both entry points.
3. **Metadata lines are read from anywhere in the card.** A fenced quotation of `- **Evidence capture:** verifier` under Surfacing concern, on a card with no such metadata, made both entry points refuse (`scripts/card-lint.sh:125-137,185-189,210-225,234-237,342-347`). Read `Evidence capture`, `Gate` and `Depends on` only from the Metadata section and outside fenced code, so prose and quotations never decide admission.

Both seats run the frozen smoke and the regressions again. The independent verifier repeats these three cases with committed fixtures at both entry points and the checker, and spot-checks the earlier passing cases.

Attempt 2 started at 20:33:14 UTC on 26 November 2026. The worker reported PASS with all three defects fixed and red-first evidence cited: insertion decides the contract declaration through the shared check alone, with a form-only mode for a card outside the subscriber root; `Evidence capture` accepts exactly `worker`; metadata is read only from the Metadata section outside fences. The verifier never started. The worker's new `scripts/card-check-metadata-scope-smoke.sh` writes a literal contract BEGIN marker naming `stage-cards/91-fixture.md`, so the installed contract gate rejected the candidate before dispatch, and the tick halted the repo as a dispatch-configuration fault. The work is preserved on `wip/191-one-card-check-at-lint-and-queue-attempt-2` at `ac6d3bef836030a23d624b4555def6cd3e65f94e`; the envelope, log and the gate output are in `state/uat/191-one-card-check-at-lint-and-queue/attempt-2/`. The operator approved this final attempt and the plain requeue that clears the halt on 26 November 2026.

## Re-brief for attempt 3

Apply the preserved change as a patch onto the dispatch base: `git diff ac6d3bef^ ac6d3bef | git apply`. Do not check out whole files. Keep this card and the frozen smoke from the dispatch base. Make one change: in `scripts/card-check-metadata-scope-smoke.sh`, assemble the contract marker text (`"AUTOMETTA-CONTRACT-""BEGIN"`, likewise END) instead of writing it literally, as the frozen smoke does. Then, from the run worktree, run `scripts/check-contract-test-gate.sh --verify-card stage-cards/191-one-card-check-at-lint-and-queue.md` and cite its exit 0 in the envelope, together with the frozen smoke and regressions. Make no other behaviour change.

The independent verifier repeats attempt 1's three failing cases and the gate check, and spot-checks the rest.


## Dispatch envelope

Worker writes `state/envelopes/191-one-card-check-at-lint-and-queue.json`. Verifier writes `state/verifiers/191-one-card-check-at-lint-and-queue.json`.

## Final disposition

Attempt 3 started at 20:44:36 UTC on 26 November 2026. The worker reported PASS and the candidate passed the installed contract gate. Independent verification failed C1 and C2 at 20:52:41; C3 passed. Every earlier defect is fixed: the trailing-space digest is admitted by all three entry points, `worker.` is refused, a backtick-fenced quotation outside Metadata is ignored, and the marker text is assembled. Three cases remain, all from the absence of one shared metadata parser. Two `Evidence capture` lines are read first-match only, so `worker` followed by `verifier` is admitted. A tilde fence is not recognised, so a fenced example decides admission. Insertion re-reads `Gate` and `Depends on` from the whole card after the shared check, so a fenced quotation of both lines is refused. The tick preserved `wip/191-one-card-check-at-lint-and-queue-attempt-3` at `303c030071ca71553f986b448b452f5cfc911bbf`. All three attempt archives are under `state/uat/191-one-card-check-at-lint-and-queue/`. The three pairs used 1,821,484, the attempt-2 worker alone and 1,622,480 cache-inclusive tokens. The stage is parked at its three-attempt cap. Recommended next step: a card whose single deliverable is one metadata parser shared by lint and insertion (Metadata section only, every fence style, duplicate fields refused), building on the preserved work.

## Retired contract test, 24 December 2026

This card was parked after three failed attempts and never landed. Its last attempt is preserved at `303c030071ca71553f986b448b452f5cfc911bbf` on `refs/heads/wip/191-one-card-check-at-lint-and-queue-attempt-3` in the operator's main checkout. The smoke passed on that attempt and independent verification failed.

The operator rejected P-20261125-f756 on 3 December 2026. The operator approved retiring both smokes on 24 December 2026 at 22:28 UTC: "accept your recomedations". Card 461 deleted `scripts/card-check-contract-smoke.sh`.

`222-card-test` replays a card's Checks and runs the contract gate before a card is queued. `225-card-lint-gaps` makes strict lint refuse a card with both Gate and Depends on.

`scripts/add-stage.sh` still admits cards with a stale digest, two digest lines, a test owned by another card or a missing test. Strict lint and the contract gate refuse all four. Strict lint still accepts a digest with prose before it. The contract gate refuses it. There is no `Evidence capture` line. The Test file and digest above describe the test as it was written.
