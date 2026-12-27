# Stage card 402: The dead assertions in seven unfrozen smokes can fail

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/402-bare-tests-can-fail
- **Source:** Weekly backlog, 23 December 2026. Approved in the operator's words of 23 December 2026, about 16:00Z, as relayed by the orchestrator: "yes to both on 431, and run 402 and 413 as recommended". That covers this unfrozen part only.
- **Proposal:** P-20261222-782d (part)
- **Capabilities:** testing
- **Path claims:** scripts/card-test-replay-smoke.sh, scripts/fleet-lights-smoke.sh, scripts/merge-awaiting-recovery-smoke.sh, scripts/run-history-smoke.sh, scripts/usage-error-smoke.sh, scripts/verifier-attempt-cap-smoke.sh, scripts/verifier-tick-wake-smoke.sh, scripts/bare-tests-can-fail-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at high effort for a repeated edit where one careless line hides a fault again. Opus 5.6 independently reads each changed line and the one corrected comparison.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `4fa6693f`. Findings folded in at the commit titled `card(402): fold in the cold read`.

## Surfacing concern

Bash 3.2, the only bash on this host, does not stop a `set -e` script at a line that is only a `[[ ... ]]` test, unless it is the last command. Card 355 made the contract gate refuse new ones and left the old ones, of which its rule finds 134 at `7c1cc006`. This card repairs the 44 that sit in seven smokes outside every frozen block. The two reassessment smokes, with 53 more, and ten frozen blocks, with 37, are not here.

One of the 44 is false today and nobody saw it. `scripts/fleet-lights-smoke.sh` compares the compact form of `data.json` with the text of `data.js` as written, which is not compact. `scripts/attach-card-text.py` rewrites both files after `aggregate-dashboard.sh`, and Python's writer puts spaces after separators. `docs/dashboard.md` promises the same object in both files, not the same bytes, and the objects agree. So the comparison is at fault, not the dashboard.

## Objective

Each of those 44 assertions stops its smoke, with a line that says what failed, when it is false.

## Inputs (read these in your own context)

- `scripts/bare-tests-can-fail-contract-smoke.sh` (frozen). It lists the 44 as `smoke condition`. Read it first.
- `stage-cards/355-negated-assertions-can-fail.md`: the rule, and why bash ignores these lines.
- The seven smokes under Path claims.

## Deliverables

1. Each listed line becomes `[[ ... ]] || fail "<what was expected>"`, or `[[ ... ]] || { ...; exit 1; }` where the smoke has no `fail`. The condition stays word for word. The printed line contains `FAIL`, says what was expected, and differs from every other listed line in that smoke. A small `fail` helper may be added to a smoke without one.
2. `scripts/fleet-lights-smoke.sh`: pass the text taken from `data.js` through `jq -c '.'` before the comparison, so that both sides are compact.

## Constraints

- No condition is weakened, reworded, moved or removed, and no fixture changes.
- An assertion that turns out false for another reason is a finding. Report it and stop. Do not adjust the condition to today's value.
- `scripts/verifier-tick-wake-smoke.sh` holds card 197's frozen block. Its listed line is outside it. The block does not change.
- No script other than these smokes changes.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/bare-tests-can-fail-contract-smoke.sh
- red: bash scripts/bare-tests-can-fail-contract-smoke.sh kept
- green: bash scripts/card-test-replay-smoke.sh
- green: bash scripts/fleet-lights-smoke.sh
- green: bash scripts/merge-awaiting-recovery-smoke.sh
- green: bash scripts/run-history-smoke.sh
- green: bash scripts/usage-error-smoke.sh
- green: bash scripts/verifier-attempt-cap-smoke.sh
- green: bash scripts/verifier-tick-wake-smoke.sh

## Acceptance criteria

The worker and the verifier run all nine Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **No dead line is left in the seven (P-20261222-782d).** Check 1, `alive`, applies card 355's rule with ShellCheck.
2. **Nothing was dropped.** Check 2 finds each condition word for word, at least as often as before, with an ending written to stop the smoke.
3. **They bite.** Check 1, `bites`: each of the 44 in turn, made false in a copy, is reached, stops its smoke with a failing exit and prints a `FAIL` line that no other in that smoke prints. The verifier reads the 44 messages and confirms that each says what was expected.
4. **They hold.** Checks 3 to 9 pass with the assertions live. The verifier reads the fleet-lights change and confirms that it still compares the whole of both files.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed, and in them only what the Deliverables name. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/bare-tests-can-fail-contract-smoke.sh`
- **Assertions digest:** `sha256:dbfe7e258f2d301ef91a482d13cda1b2d04e0f7e96dcc8cd49679961c274b5b4`
- **Oracle proof:** At `7c1cc006` Check 1 exits 1: `alive: scripts/card-test-replay-smoke.sh:97 cannot fail: [[ "$rc" == 1 ]]`. `kept` and `bites` are red too, `bites` because that smoke passes with a false assertion. All three pass on a disposable stand-in, on the host in about two minutes and in the Codex worker sandbox, and so do Checks 3 to 9. Ten altered stand-ins each turned their named case red (`mut402.log`, `mut402b.log`). In a separate copy with all 134 dead lines made live, the seven smokes here passed except for the fleet-lights comparison (`reg402.log`). The logs and the stand-in are author scratch, not committed.
- **Residual risk:** `bites` makes a condition false by replacing it, so it shows that the smoke stops there, not that the condition itself is a good test. `alive` needs ShellCheck, which ran on the host and in the Codex worker sandbox.
- **Preparation receipt:** Harness card. Seats checked, dead lines counted by card 355's rule, every one of them made to stop its smoke and run once, base red and stand-in green recorded, mutants run. Usage recorded by the parent.

## Out of scope

- `scripts/reassessment-smoke.sh` and `scripts/reassessment-landing-smoke.sh`: a second card, after the cards in clone A that run them.
- The 37 dead lines inside the ten frozen blocks of cards 109, 176, 178, 180, 181, 182, 183, 187, 228 and 229. A later card may repair them, once the operator has approved a named amendment for each. It must also follow the digests that other tests pin.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair, for 44 one-line edits and one comparison. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash 3.2 and Python 3. Everything runs offline in temporary directories. Check 1 runs a smoke once for each of the 44 assertions, so it takes about two minutes, longer on a busy host.
