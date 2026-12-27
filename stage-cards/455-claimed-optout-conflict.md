# Stage card 455: Card-test refuses a claim on a smoke that no candidate could change

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/455-claimed-optout-conflict
- **Source:** Backlog after the 24 December cutover. Carded on the operator's words of 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens."
- **Proposal:** P-20261223-7479 (admission half)
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 454-case-arm-assertions-can-fail
- **Scope:** scripts/check-contract-test-gate.sh, scripts/card-test.sh, scripts/claimed-optout-conflict-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort to reuse a check the gate already has at an earlier moment. Opus 5.6 independently checks that it refuses only what the gate would refuse. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 24 December 2026, read-only at `64fd69a8`. No blocking finding. Folded in at the commit titled `card(455): fold in the cold read`: a card with both claims lines is frozen, and `in_flight` covers the staged gate, `--worktree` and `print` as well as `--verify-card`.

## Surfacing concern

A smoke that no card freezes carries `AUTOMETTA-CONTRACT-NONE`. When an earlier card names that smoke as its Test file and its `Assertions digest` line holds anything but `None`, the contract gate refuses every candidate that changes the smoke: `AUTOMETTA-CONTRACT-NONE contradicts <card>, which declares ...`. The gate looks at changed files only, so the base passes, and strict lint and card-test pass at admission.

Card 415 claimed `scripts/verifier-route-matrix-smoke.sh` while card 99's digest line held prose. The worker spent an attempt to find out, and the tick opened a fix loop that nothing inside the card could close. Commit `50a58a77` corrected cards 99, 97 and 32, and no such pair is left in this tree at `f0ee1f6e`. The next one, here or in a subscriber, should be found before the card is queued.

Strict lint already checks a claimed smoke that has a frozen block (`owner-digest`). This card covers the opt-out marker.

## Objective

`autometta card-test` fails a card that claims a smoke whose opt-out marker another card contradicts, until the card claims that other card too.

## Inputs (read these in your own context)

- `scripts/claimed-optout-conflict-contract-smoke.sh` (frozen). Read it first.
- `scripts/check-contract-test-gate.sh` (`test_file_declarations`, `card_metadata`, `cmd_gate`)
- `scripts/card-test.sh` (`check_card`, `tool_result`)

## Deliverables

1. `scripts/check-contract-test-gate.sh`: a verb that takes a card and reports the conflicts among its claims. It and the change gate use one function for the contradiction, so the two cannot come to differ. The usage comment at the top names the verb.
2. `scripts/card-test.sh`: run that verb on the card under test, in the disposable clone, after the `contract-gate` row.

## Constraints

| Element | Rule |
|---|---|
| Claims read | The entries of the `Path claims` line and of the `Scope` line, together where a card has both. An entry that is not a file on the base is passed over, a directory included. |
| Conflict | The claimed file carries the opt-out marker, and a card that names it as a Test file has a digest line the change gate reads as a contradiction, one it cannot read included. |
| Lifted | The card under test also claims the contradicting card, by its path or a directory above it. That is how it names the amendment. It lifts the refusal for that card alone. |
| Refusal | One row, `FAIL contract-claims`, and exit 1. For every conflict the reason holds the change gate's own words, `<smoke>: AUTOMETTA-CONTRACT-NONE contradicts <card>, which declares <text>`, and `claim <card>`. |
| No conflict | No row, or a `PASS` row. |
| Work in flight | `--verify-card`, `--worktree`, the staged gate and `print` give the verdicts they gave before. None of them judges claims. |

Do not change card-lint, add-stage or the tick. Do not edit any smoke. The frozen smoke is under Scope because this card brings it in: it stays byte for byte as committed. Leave `docs/dispatch-contract.md` alone. The gate stays one self-contained file.

## Checks

- red: bash scripts/claimed-optout-conflict-contract-smoke.sh
- green: bash scripts/claimed-optout-conflict-contract-smoke.sh quiet in_flight
- green: bash scripts/contract-optout-smoke.sh
- green: bash scripts/contract-gate-reliable-contract-smoke.sh
- green: bash scripts/contract-gate-renames-contract-smoke.sh
- green: bash scripts/contract-gate-digest-line-contract-smoke.sh
- green: bash scripts/contract-gate-end-marker-contract-smoke.sh
- green: bash scripts/named-verifier-contract-smoke.sh
- green: bash scripts/gate-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-dependency-baselines-contract-smoke.sh
- green: bash scripts/card-test-gap-proof-contract-smoke.sh
- green: bash scripts/card-test-phase-and-tmux-gap-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-test-replay-and-codex-rules-contract-smoke.sh
- green: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh
- green: bash scripts/card-test-unavailable-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root. Each exits 0 after the change.

1. **A conflict is refused at admission (P-20261223-7479).** Check 1, `conflict`, `scope`, `union` and `every`: card-test fails each shape of contradicting digest line, card 99's and card 32's among them, on either claims line or on both, and names every conflict at once. `conflict` also shows that the change gate refuses a candidate that touches the same smoke.
2. **Naming the amendment lifts it.** Check 1, `amended` and `union`.
3. **Nothing else is refused.** Check 1, `quiet` and `in_flight`. Checks 3 onwards pass.
4. **One reading.** The verifier runs `git diff <dispatch-base-sha> -- scripts/check-contract-test-gate.sh scripts/card-test.sh`, cites the one function both callers use for the contradiction and the usage comment that names the verb.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only `scripts/check-contract-test-gate.sh` and `scripts/card-test.sh` changed, apart from the harness's own records.

The frozen cases are the whole of criteria 1 to 3. Put anything further in `additional_findings` with its reproduction.

## Contract test

- **Test file:** `scripts/claimed-optout-conflict-contract-smoke.sh`
- **Assertions digest:** `sha256:d83cb5cb30f2b715d47dfb6764f522109da43e935faa421f2215148dbd5595bc`
- **Oracle proof:** Red was proved on `f0ee1f6e`, the base without this card's prerequisite 454, and the parent proves it again at admission. Check 1 exits 1 there. First failure, `conflict: prose, as card 99 had: wanted one FAIL contract-claims row and exit 1, got exit 0 and []`: card-test passes the card. Run alone, `scope`, `union`, `every` and `amended` fail there too, for the same reason. `quiet` and `in_flight` are controls and pass on the base. All seven cases pass against a scratch stand-in. Run on card 415 with cards 99, 97 and 32 as they stood before `50a58a77`, the stand-in names card 99, and on today's tree it is silent. Seventeen altered stand-ins, each breaking one rule, each turn red the case for that rule. The logs are author scratch, not committed.
- **Regression list:** Every other smoke under Checks exits 0 on the base and against the stand-in. So do these, left out of Checks because none meets a claim on an opt-out smoke and the Checks already hold the gate and card-test still: `scripts/card-digest-at-queue-contract-smoke.sh`, `scripts/card-lint-smoke.sh`, `scripts/collect-missing-failure-class-contract-smoke.sh`, `scripts/fix-collect-contract-smoke.sh`, `scripts/offline-smoke-discovery-contract-smoke.sh`, `scripts/verifier-not-judged-contract-smoke.sh`, `scripts/card-test-group-teardown-contract-smoke.sh`, `scripts/card-test-replay-smoke.sh`, `scripts/card-lint-checks-contract-smoke.sh`, `scripts/contract-check-fails-attempt-contract-smoke.sh`, `scripts/gate-consistency-smoke.sh`, `scripts/vendor-staleness-smoke.sh`, `scripts/verifier-host-access-contract-smoke.sh` and `scripts/worktree-readiness-contract-smoke.sh`, with `tests/contract-gate-smoke.sh` and the `gate` group of `scripts/negated-assertions-contract-smoke.sh`. Lint also names these, which were not run against the stand-in, because they exercise the tick, a spawner, a template or another reader and no verb this card adds: `scripts/card-template-smoke.sh`, `scripts/effort-flags-smoke.sh`, `scripts/fix-loop-contract-smoke.sh`, `scripts/fix-loop-follow-ups-contract-smoke.sh`, `scripts/fixer-role-follow-ups-contract-smoke.sh`, `scripts/log-streams-smoke.sh`, `scripts/mcp-isolation-smoke.sh`, `scripts/no-operator-dotfiles-contract-smoke.sh`, `scripts/reassess-same-visit-contract-smoke.sh`, `scripts/reassessment-smoke.sh`, `scripts/red-smokes-green-contract-smoke.sh`, `scripts/referee-contract-smoke.sh`, `scripts/small-dispatch-fixes-smoke.sh`, `scripts/stacked-start-contract-smoke.sh`, `scripts/tier-checks-contract-smoke.sh`, `scripts/verdict-class-contract-smoke.sh`, `scripts/verifier-tick-wake-smoke.sh`, `scripts/card-template-fields-smoke.sh`, `scripts/fixer-role-contract-smoke.sh`, `scripts/panel-run-tree-smoke.sh`, `scripts/sandbox-grants-smoke.sh` and `scripts/sandbox-scope-smoke.sh`. The stand-in was also stacked on card 454's, and both new smokes pass there. This card gives no full-suite baseline.
- **Residual risk:** A claim on a directory is not opened, so a conflict under it is found only when a candidate touches the smoke. The refusal is a card-test row: `add-stage.sh` still queues a card without a passing receipt and prints one WARN line. The row does not check that the card's prose describes the amendment, only that it claims the other card.
- **Preparation receipt:** Harness card. Seats, claims, base red, negative-case cross-check, stand-in, altered stand-ins and regression rehearsal done. Usage recorded by the parent.

## Out of scope

- How the tick classes such a gate refusal, which is the other half of the proposal and another card.
- Any edit to an earlier card's digest line.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, from 2.4M measured for card 418 and 3.5M for card 376 (readers of the same size, the second in `scripts/card-test.sh`). Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE stage-cards/455-claimed-optout-conflict.md` and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. The colours describe the base; the candidate must exit 0 on all of them. Record revision, command, exit and the printed result line for each. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash 3.2, Git and Python 3. Everything runs offline in temporary repositories, and no Check starts the real Codex CLI. Check 1 takes about a minute and a half.

On a busy host `scripts/contract-gate-reliable-contract-smoke.sh` can fail at `base-tip-in-command` after a `Broken pipe` line. It pipes a prompt into `grep -m1` under `pipefail`, which is a fault of that smoke and not of the candidate. Run it again alone, and record both runs. Any other failure counts.
