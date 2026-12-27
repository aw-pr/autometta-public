# Stage card 454: The contract gate refuses an assertion in a case arm that cannot fail

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/454-case-arm-assertions-can-fail
- **Source:** Backlog after the 24 December cutover. Carded on the operator's words of 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens."
- **Proposal:** P-20261223-d097
- **Capabilities:** orchestration
- **Path claims:** scripts/check-contract-test-gate.sh, scripts/case-arm-assertions-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at high effort for a fresh rule in a gate that every stage passes through. Opus 5.6 independently checks it for false refusals. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 24 December 2026, read-only at `64fd69a8`. Findings folded in at the commit titled `card(454): fold in the cold read`: one rule for a test that does not end its arm, with a fixture beside `esac || exit 1`, an expected result for each form that is not judged, and a sweep of the tree that tells arms from other lines.

## Surfacing concern

Card 355 made the contract gate refuse a new `! cmd` line or bare `[[ ]]` test that errexit ignores. It asks ShellCheck's SC2251, which does not look at a command directly inside a `case` arm, so a dead assertion there is still accepted. Bash 3.2, the only bash on this host, ignores it in an arm just as it does elsewhere.

The proposal counted seven such lines: one in card 229's frozen block and six in `scripts/reassessment-landing-smoke.sh`. Cards 436 and 437 have repaired all seven, so this card amends no frozen test and touches no smoke but its own. It stops the next one.

A test in an arm is not always dead. When the `case` is the last command of a function and the test ends its arm, the test is the function's status. Predicates are written that way: at `f0ee1f6e` `scripts/tick.sh` has two, and `scripts/spawn-verifier.sh` and `scripts/verifier-bake-off.sh` one each. The gate must keep accepting that form.

## Objective

`scripts/check-contract-test-gate.sh` refuses a changed shell test that gains, directly in a `case` arm, a negated command or a bare `[[ ]]` test errexit ignores, and names its file and line.

## Inputs (read these in your own context)

- `scripts/case-arm-assertions-contract-smoke.sh` (frozen). Read it first.
- `scripts/check-contract-test-gate.sh` (`new_ignored_assertions`, `cmd_gate`)
- `stage-cards/355-negated-assertions-can-fail.md`: the rules this card extends.

## Deliverables

1. `scripts/check-contract-test-gate.sh`: in `new_ignored_assertions`, judge arms by the rules under Constraints.
2. The usage comment at the top of the same file: say that a test in a `case` arm is judged too, and that one which ends its arm is accepted where the `case` itself would be the status of a function or script.

## Constraints

| Element | Rule |
|---|---|
| Line judged | A line in a `case` arm that holds one whole `! cmd` or one bare `[[ ]]` test, as card 355 defines them. The arm's pattern may stand before it on the line, and `;;` and a comment after it. |
| Ends its arm | It is judged as if the same command stood where the `case` statement stands, so `esac \|\| fail`, `if case ...` and a `case` that ends a function or script make it live. In a nested `case` the same question is then asked of the outer arm. |
| Does not end its arm | It is refused, whatever stands around the `case`. The rest of the arm decides the arm's status, so `esac \|\| fail` after it, or an `if` before it, never sees it. A handler on its own line still makes it live. |
| Detector | ShellCheck still decides whether a place is one errexit ignores. `bash -n` may be used to tell what a line is. Do not write a shell parser, and never run any part of a candidate. |
| Not commands | Text in a here-document, a quoted string or a comment that looks like an arm is not judged. |
| Not judged | A command that goes on over several lines, a `case` written on one line, a line with several commands, and an arm inside a command substitution, whether or not the test ends its arm. Each is accepted. Bash 3.2 does not parse the inside of `$( )` under `-n`. |
| Everything else | As card 355 has it: directives do not silence a finding, a line already dead on the comparison base is accepted, the report keeps its form and kinds, each finding is one violation, all three modes agree, an unchanged named oracle is not judged, `print` is unchanged, and without a working ShellCheck there is one note and no finding. |

The gate is vendored into subscriber repositories, so it stays one self-contained file with no new dependency. Do not edit any smoke. The frozen smoke is under Path claims because this card brings it in: it stays byte for byte as committed. Leave `docs/dispatch-contract.md` alone.

## Checks

- red: bash scripts/case-arm-assertions-contract-smoke.sh
- green: bash scripts/case-arm-assertions-contract-smoke.sh accepted not_judged
- green: bash scripts/negated-assertions-contract-smoke.sh gate
- green: bash scripts/gate-smoke.sh
- green: bash scripts/gate-consistency-smoke.sh
- green: bash scripts/contract-gate-digest-line-contract-smoke.sh
- green: bash scripts/contract-gate-end-marker-contract-smoke.sh
- green: bash scripts/contract-gate-reliable-contract-smoke.sh
- green: bash scripts/contract-gate-renames-contract-smoke.sh
- green: bash scripts/contract-optout-smoke.sh
- green: bash scripts/named-verifier-contract-smoke.sh
- green: bash scripts/contract-check-fails-attempt-contract-smoke.sh
- green: bash tests/contract-gate-smoke.sh

## Acceptance criteria

The worker and the verifier run all thirteen Checks from the checkout root. Each exits 0 after the change.

1. **Dead arms are refused (P-20261223-d097).** Check 1, `refused`: for each kind, each dead place in an arm, alone in a new smoke, is refused at its own line, a test inside an arm whose `case` has a handler after `esac` among them. `seven`: the seven lines the proposal counted, as they stood before their repair, are refused.
2. **Live ones are not.** Check 1, `accepted`: for each kind, each place where a failure is seen, and text that is no command, is accepted. `not_judged`: so is each of the four forms the card leaves alone. `tree`: every smoke in `scripts/`, offered as new, has no refused assertion in an arm. The case tells an arm by what the shell accepts in the line's place, not by the look of the line, and names two planted ones.
3. **The base side and the modes hold.** Check 1, `legacy` and `modes`. Checks 3 to 13 pass.
4. **The rules and the comment.** The verifier runs `git diff <dispatch-base-sha> -- scripts/check-contract-test-gate.sh`, cites the lines that implement each row of the table, confirms that no part of a candidate is executed, and confirms that the usage comment says what Deliverable 2 asks.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only `scripts/check-contract-test-gate.sh` changed, apart from the harness's own records.

The frozen cases are the whole of criteria 1 to 3 and the rows of the table are the whole of criterion 4. Put anything further in `additional_findings` with its reproduction.

## Contract test

- **Test file:** `scripts/case-arm-assertions-contract-smoke.sh`
- **Assertions digest:** `sha256:9fabe78dd1672b4a1d4db534acff3944988e7399d814d7cd950ff8a05eb7b2c6`
- **Oracle proof:** At `f0ee1f6e` Check 1 exits 1. First failure, `refused: negated command: on-the-pattern-line: wanted [(5, 'negated command')], got exit 0`: the gate accepts a new smoke with a dead line in an arm. Run alone, `seven`, `legacy`, `modes` and `tree` fail there too, each because a dead arm is accepted. `accepted` and `not_judged` are controls and pass on the base. Every fixture of `refused` and `accepted` that a run can settle was also run under Bash 3.2.57: the dead ones ran on to exit 0 and the live ones stopped. All seven cases pass against a scratch stand-in. Eighteen altered stand-ins, each breaking one rule, each turn red the case for that rule. One that lets a handler after `esac` excuse a test inside its arm fails at `inside-its-arm-with-a-handler-after-esac`. One that judges lines by their shape alone fails 23 of the `accepted` fixtures and all twelve of `not_judged`. One that refuses every arm fails `tree`, at the live arm in `scripts/facts-ledger-is-no-overlap-contract-smoke.sh`. The logs are author scratch, not committed.
- **Regression list:** Every other smoke under Checks exits 0 on the base and against the stand-in, as do `scripts/negated-assertions-contract-smoke.sh dashboard`, `scripts/vendor-staleness-smoke.sh` and the `alive`, `owners` and `history` cases of `scripts/frozen-bare-tests-can-fail-contract-smoke.sh`. The last two are left out of Checks because neither reads what this card changes. The `stall` group of card 355's smoke needs the process table and does not exercise the gate. Of the tests lint names that cards 224 and 267 carry, six were run on both and exit 0 on both: `scripts/card-digest-at-queue-contract-smoke.sh`, `scripts/card-lint-smoke.sh`, `scripts/collect-missing-failure-class-contract-smoke.sh`, `scripts/fix-collect-contract-smoke.sh`, `scripts/offline-smoke-discovery-contract-smoke.sh` and `scripts/verifier-not-judged-contract-smoke.sh`. They are left out because their fixtures offer the gate no `case` arm. The others were not run against the stand-in, and are left out because they exercise the tick, a spawner, a template or another reader and reach the gate, if at all, through behaviour the Checks hold still: `scripts/card-template-smoke.sh`, `scripts/card-test-contract-smoke.sh`, `scripts/card-test-dependency-baselines-contract-smoke.sh`, `scripts/card-test-replay-contract-smoke.sh`, `scripts/card-test-replay-smoke.sh`, `scripts/effort-flags-smoke.sh`, `scripts/fix-loop-contract-smoke.sh`, `scripts/fix-loop-follow-ups-contract-smoke.sh`, `scripts/fixer-role-follow-ups-contract-smoke.sh`, `scripts/log-streams-smoke.sh`, `scripts/mcp-isolation-smoke.sh`, `scripts/no-operator-dotfiles-contract-smoke.sh`, `scripts/reassess-same-visit-contract-smoke.sh`, `scripts/reassessment-smoke.sh`, `scripts/red-smokes-green-contract-smoke.sh`, `scripts/referee-contract-smoke.sh`, `scripts/small-dispatch-fixes-smoke.sh`, `scripts/stacked-start-contract-smoke.sh`, `scripts/tier-checks-contract-smoke.sh`, `scripts/verdict-class-contract-smoke.sh` and `scripts/verifier-tick-wake-smoke.sh`. This card gives no full-suite baseline.
- **Residual risk:** The four forms of the "Not judged" row can still hide a dead assertion, and `not_judged` holds each as accepted. A test that ends an arm at the end of a loop body is refused, as card 355 refuses one that ends a loop body anywhere. Vendored copies in subscribers get the rule when they are refreshed.
- **Preparation receipt:** Harness card. Seats, claims, base red, negative-case cross-check, stand-in, altered stand-ins and regression rehearsal done. Usage recorded by the parent.

## Out of scope

- Any edit to an existing smoke, and any check in card-lint, card-test or a skill.
- A bare `(( ))` line, which card 355 leaves out.
- Refreshing vendored copies in subscribers.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair. The figure is below the 6.7M measured for card 355, the same reader in the same file, which took one fixer round. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE stage-cards/454-case-arm-assertions-can-fail.md` and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. The colours describe the base; the candidate must exit 0 on all of them. Record revision, command, exit and the printed result line for each. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, Python 3 and ShellCheck. Everything runs offline in temporary repositories. Checks 1 and 3 take two to three minutes each, longer on a busy host.

On a busy host `scripts/contract-gate-reliable-contract-smoke.sh` can fail at `base-tip-in-command` after a `Broken pipe` line. It pipes a prompt into `grep -m1` under `pipefail`, which is a fault of that smoke and not of the candidate. Run it again alone, and record both runs. Any other failure counts.
