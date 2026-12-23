# Stage card 436: The dead assertions in nine frozen blocks can fail

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/436-frozen-bare-tests-can-fail
- **Source:** Weekly backlog, 23 December 2026. Approved in the operator's words of 23 December 2026, as relayed by the orchestrator: "yes to the ten frozen blocks and 391 and approced all you list". They answered this card's question about an eleventh block, card 364's, on 23 December 2026: "Take your recondations on those two approved." The recommendation was yes. The other of the two was to retire card 183's smoke, which card 446 does.
- **Proposal:** P-20261222-782d (part)
- **Capabilities:** testing
- **Path claims:** scripts/stall-kill-smoke.sh, scripts/interrupted-spend-smoke.sh, scripts/readiness-headroom-contract-smoke.sh, scripts/verifier-clock-contract-smoke.sh, scripts/scoped-headroom-contract-smoke.sh, scripts/portable-run-summary-contract-smoke.sh, scripts/ready-siblings-contract-smoke.sh, scripts/fix-round-ceiling-contract-smoke.sh, scripts/tick-loop-signals-contract-smoke.sh, scripts/requeue-keeps-unpinned-work-contract-smoke.sh, stage-cards/109-a-worker-retrying-a-dead-api-is-not-working.md, stage-cards/176-interrupted-dispatch-spend.md, stage-cards/178-readiness-headroom.md, stage-cards/180-verifier-clock.md, stage-cards/181-scoped-headroom.md, stage-cards/182-portable-run-summary.md, stage-cards/187-ready-sibling-overlap.md, stage-cards/228-fix-round-ceiling.md, stage-cards/229-tick-loop-signals.md, stage-cards/364-requeue-keeps-unpinned-work.md, scripts/frozen-bare-tests-can-fail-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at high effort for exact edits inside other cards' frozen blocks. Opus 5.6 independently compares the diff with the list on this card.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `21ebff88`. Findings folded in at the commit titled `card(436): fold in the cold read`: `owners` now requires the whole quotation, every moved condition and the special points of cards 187 and 364 in the notes, and the first table names each owning card by path.

## Surfacing concern

Bash 3.2, the only bash on this host, does not stop a `set -e` script at a line that is only a `[[ ... ]]` test, unless it is the last command. Card 355 refuses new ones and card 402 repaired those outside frozen blocks. Of the 37 inside, 23 sit in the nine blocks below and are repaired here. So is a 24th, in card 229's block: the `settings)` arm of a `case`. ShellCheck's SC2251 does not look inside a `case` arm, so card 355's rule never counted it.

The other 14 are in `scripts/commit-run-summary-contract-smoke.sh`, card 183's test. Card 183 was parked after three failed attempts and its `scripts/commit-run-summary.sh` never landed, so the smoke stops at `halted run has no private summary commit` before it reaches eleven of them. A repair there could not be shown to work. The operator has approved retiring that test, and card 446 deletes it with those 14 lines.

One of the 24 is false today. In card 187's smoke the ready pair is refused with `head 02-head records no dispatch base tip`. Card 195 (`3bf4d116`) added that rule, and every dispatched stage now records the tip, but this fixture does not. The fixture is at fault. With the tip recorded the whole smoke passes, its three refusals included.

Card 364's `owners` case pins card 228's digest, so it follows. Card 359's `owners` reads card 228's declared digest from the card and passes unedited. No test in the tree pins the new digest of card 364's block.

## Objective

Each of the 24 assertions stops its smoke, with a line that says what failed, when it is false, and each owning card records the amendment.

## Inputs (read these in your own context)

- `scripts/frozen-bare-tests-can-fail-contract-smoke.sh` (frozen). Read it first.
- `stage-cards/402-bare-tests-can-fail.md`: the same repair outside frozen blocks.
- `stage-cards/404-stacked-start-pin-follows-card-194.md` and the last section of `stage-cards/206-stacked-start.md`: how an amendment is recorded.
- The ten smokes and ten cards under Path claims.

## Deliverables

This card authorises one amendment to each frozen block in the first table, and nothing else in those blocks moves. The digests are exact, so copy the text exactly.

| Owning card | Smoke | Lines that move | Digest before | Digest after |
| --- | --- | --- | --- | --- |
| `stage-cards/109-a-worker-retrying-a-dead-api-is-not-working.md` | `scripts/stall-kill-smoke.sh` | 3 | `sha256:de40674491978f7a5882e41b90ef374193d89d3f2277fb6191299f67411a4123` | `sha256:cbe1ab4b19e7269ceeaacc179af4eae81d38f402b660e3f568ba9345594b3e54` |
| `stage-cards/176-interrupted-dispatch-spend.md` | `scripts/interrupted-spend-smoke.sh` | 1 | `sha256:c670af3a3e62440f508a83bce424473b1aaeb2bae4207eeed1d5349a2f76ceec` | `sha256:539bc78a518a2e13da6f76df95347d5f65a5823cf2b4e563384d101a17aaa404` |
| `stage-cards/178-readiness-headroom.md` | `scripts/readiness-headroom-contract-smoke.sh` | 1 | `sha256:cd5c2ecf8d5b5d197d21d98f357e478413a1568bd43ab95f03ce77c8458b9519` | `sha256:be2d6c9afe7ba26fe2365a92035db18393d81e20c0e95a34e48ce2893bd3a0c6` |
| `stage-cards/180-verifier-clock.md` | `scripts/verifier-clock-contract-smoke.sh` | 1 | `sha256:eb95160b1fdcd2ae6e561bfaf42bc6a52a758faee0b63d0568df9979964285b8` | `sha256:4e22de885cbd48567ff235456b8154c4ae7a862b3bab961f1227fe2e8e75331e` |
| `stage-cards/181-scoped-headroom.md` | `scripts/scoped-headroom-contract-smoke.sh` | 2 | `sha256:0fde50ba7b6dedca16de13f23b389a2dd9d50dd909367b8339943c235a89ef9e` | `sha256:caad2c18b0b310e4d85a122d522477bb3abfcce765f78ceba03cde3463667724` |
| `stage-cards/182-portable-run-summary.md` | `scripts/portable-run-summary-contract-smoke.sh` | 3 | `sha256:01d187b1d1193c8ab6eecdefee1d6741baca6a37da77d72560060a34f2989a74` | `sha256:c0446cfe3fa48f03c512e829e03bfc8ca8a23fa657b638a95dda9ffb5a69f311` |
| `stage-cards/187-ready-sibling-overlap.md` | `scripts/ready-siblings-contract-smoke.sh` | 2 | `sha256:a88347abeccbbf50b5d76c56789369a1f2a996821e733b0d3e83826a23c5196c` | `sha256:33e3548a9b0286dae1088307d007fe03be3397d26ac2eab26fe2433962aa7410` |
| `stage-cards/228-fix-round-ceiling.md` | `scripts/fix-round-ceiling-contract-smoke.sh` | 4 | `sha256:54a824c02e74acab1918a99305dd6328bf79eb6e69e2c0fc068ebd19ba3f503e` | `sha256:5fa1de6c6ba5879f9b6feff227b4cc5fc59b78c0b636715487d253047c3d4985` |
| `stage-cards/229-tick-loop-signals.md` | `scripts/tick-loop-signals-contract-smoke.sh` | 7 | `sha256:419ff5a1885c623d9f7938e7481d767ec30d5acee190b31eaa7da68907fcc007` | `sha256:e882dcfd3c386418fdabc9f5d9479e863ef18f5a7bccb3fb724d012b70b41ac5` |
| `stage-cards/364-requeue-keeps-unpinned-work.md` | `scripts/requeue-keeps-unpinned-work-contract-smoke.sh` | none, one pinned digest | `sha256:a965abab4b8d64dc0534e24915839228cc2e4910c5f8d5c386f0c116fffd84e6` | `sha256:9d3c050185a243cbd50a35acb0e2a6e7d4eda5d7f69d4f0b63a7ecd1de320e45` |

1. The nine smokes of the second table. Each listed line gains, after its condition and one space, `|| { echo "FAIL: <card>: <message>" >&2; exit 1; }`. In the `settings)` arm of card 229 that comes before the ` ;;`. Old expectation: none, a false condition was ignored, except that card 229's `completed` line, which an `exit` follows, stopped the smoke without a word. New expectation: a false condition stops the smoke with that line. The condition stays word for word.

| Card | Condition | Message |
| --- | --- | --- |
| 109 | `[[ "$(claude_api_error_stall_count "$errors_only" 10 "$now_epoch")" == "6" ]]` | a run of six trailing API errors is not counted as six |
| 109 | `[[ "$(claude_api_error_stall_count "$errors_and_tool" 10 "$now_epoch")" == "0" ]]` | a tool result after the errors does not reset the count to 0 |
| 109 | `[[ "$(claude_api_error_stall_count "$missing" 10 "$now_epoch")" == "0" ]]` | a missing transcript is not counted as 0 |
| 176 | `[[ "$(yq -r '.stages[0].status' state/state.yaml)" == pending ]]` | an interrupted worker's stage did not go back to pending |
| 178 | `[[ "$(cksum < "$budget")" == "$unchanged" ]]` | reading the headroom changed the budget file |
| 180 | `[[ "$(stamp)" == "$first" ]]` | a second consume moved the recorded completion time |
| 181 | `[[ "$(cksum "$drain" */state/budget.json)" == "$before" ]]` | reading the headroom changed the drain or a budget file |
| 181 | `[[ ! -e ./absent ]]` | asking about a missing repo created it |
| 182 | `[[ ! -s "$tmp/missing" && ! -e "$repo/runs" ]]` | an unknown run printed a summary or created runs/ |
| 182 | `[[ ! -s "$tmp/invalid" ]]` | an invalid outcome printed a summary |
| 182 | `[[ "$(cksum "$repo"/state/{state.yaml,budget.json,cost-log.jsonl} "$repo"/state/verifiers/01-good.json)" == "$before" ]]` | writing a summary changed one of its inputs |
| 187 | `[[ "$paired" == yes && -e "$repo/spawned" ]]` | the ready sibling was not paired and started |
| 187 | `[[ "$paired" == no && ! -e "$repo/spawned" ]]` | a pair was formed or a tail started in the $scenario case |
| 228 | `[[ "$(field '.referee_pid // "none"')" == none && "$(count_event referee_started)" == 0 ]]` | a referee started when no fix round was allowed |
| 228 | `[[ "$(field .fixer_round)" == 3 && "$(yq -o=json ' .stages[0]' "$yaml" \| jq '[.fixer_pid,.fix_loop,.reassessment] \| all(. == null)')" == true ]]` | a requeue lost the fixer round or kept live fixer fields |
| 228 | `[[ "$(yq -r '.stages[0].status' "$yaml")" == in_progress ]]` | arming from the archived report did not put the stage in progress |
| 228 | `[[ "$ran" == true ]]` | no test case ran |
| 229 | `[[ "$(loop_phase)" == open && "$(field .fix_loop_admission)" == null ]]` | opens: no open loop, or a refusal was recorded |
| 229 | `[[ "$(field .status)" == completed && "$(field .fix_loop_admission)" == null ]]` | opens: the stage did not complete, or a refusal was recorded |
| 229 | `[[ "$(failures)" == 1 && "$(escalations)" == 1 && "$(count_event fix_loop_opened)" == 0 ]]` | $kind: want one failure, one escalation and no opened loop |
| 229 | `[[ "$detail" == *'invalid Loop allowance'* ]]` | settings: the recorded detail does not name the invalid Loop allowance |
| 229 | `[[ "$(escalations)" == 1 && "$(failures)" == 1 && "$(yq -o=json '.stages[0].fix_loop_admission' "$yaml")" == "$record" ]]` | $kind: a second fire changed the counts or the record |
| 229 | `[[ "$(verifier_starts 03-tail)" == 0 && "$(st 03-tail .status)" == in_progress ]]` | $kind: the tail's verifier started, or the tail left in_progress |
| 229 | `[[ "$(st 03-tail .dispatch_base_tip)" == "$(dev_tip)" ]]` | $kind: the tail does not record dev's tip as its dispatch base |

2. `scripts/ready-siblings-contract-smoke.sh`: in the same block, in the `yq -i` line that prepares the state, `| .stages[1].status="in_progress"'` becomes `| .stages[1].status="in_progress" | .stages[1].dispatch_base_tip=strenv(TIP)'`.
3. `scripts/requeue-keeps-unpinned-work-contract-smoke.sh`: the second digest that `case_owners` gives for card 228 becomes card 228's digest after. Below the comment line that ends `` `--discard` added there and nothing else changed. `` add this line: `# Card 436 later let four of card 228's assertions fail, which moved its second digest.`
4. Each of the ten owning cards, named in the first table and claimed: the `Assertions digest` line takes the digest after. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line and a note. The note names card 436, P-20261222-782d, the operator's words quoted whole from the Source line, the smoke, why the lines moved, the conditions that moved, and both digests. It ends the card. In card 228 the heading takes three hashes, `### Amendment`, as card 364's does, because card 359's test reads both digests from the section above it. Card 187's note also says that the fixture now records the head's dispatch base tip and that its smoke is no longer red by design, as that card's disposition says. Card 364's note names card 228, whose pin moved, and says that `owners` proves what it did.

## Constraints

- No condition, expected value or other fixture line changes, and no listed line moves to another place.
- Above the new note, each owning card changes in its digest line alone. Older digests in its text are records.
- `scripts/commit-run-summary-contract-smoke.sh` and card 183 are not touched.
- No script other than these smokes changes.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/frozen-bare-tests-can-fail-contract-smoke.sh
- green: bash scripts/frozen-bare-tests-can-fail-contract-smoke.sh history
- red: bash scripts/ready-siblings-contract-smoke.sh
- green: bash scripts/interrupted-spend-smoke.sh
- green: bash scripts/readiness-headroom-contract-smoke.sh
- green: bash scripts/verifier-clock-contract-smoke.sh
- green: bash scripts/scoped-headroom-contract-smoke.sh
- green: bash scripts/portable-run-summary-contract-smoke.sh
- green: bash scripts/fix-round-ceiling-contract-smoke.sh
- green: bash scripts/tick-loop-signals-contract-smoke.sh
- green: bash scripts/requeue-keeps-unpinned-work-contract-smoke.sh owners
- green: bash scripts/overtaken-smokes-contract-smoke.sh owners
- green: bash scripts/negated-assertions-contract-smoke.sh gate

## Acceptance criteria

The worker and the verifier run all thirteen Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **No dead line is left in the nine (P-20261222-782d).** Check 1, `alive`, applies card 355's rule with ShellCheck. The verifier reads the `settings)` arm.
2. **They bite.** Check 1, `bites`: each of the 24 in turn, made false in a copy, is reached, stops its smoke with a failing exit and prints a `FAIL` line that no other prints.
3. **Only the list moved, and it is recorded.** Check 1, `owners`: each block has the digest after, and its card declares it and ends with a dated note that quotes the approval, each moved condition and both digests. Check 2, `history`: the rest of each card is unchanged. The verifier compares the diff of the ten smokes with the tables, reads the ten notes against Deliverable 4, and runs `bash scripts/check-contract-test-gate.sh --verify-card <card> --base <dispatch-base-sha>` for each of the ten owning cards. Each exits 0.
4. **They hold.** Checks 3 to 13 pass with the assertions live. The verifier also runs `bash scripts/stall-kill-smoke.sh` and `bash scripts/negated-assertions-contract-smoke.sh stall` on the host, and both exit 0. They read the process table, which the Codex worker's sandbox denies, so the worker does not run them and says so in its envelope.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/frozen-bare-tests-can-fail-contract-smoke.sh`
- **Assertions digest:** `sha256:ab4372c8794ba731df056faa54eb46b7d3f619af8e73fdad70be858e7b5e87d4`
- **Oracle proof:** At `b14ff905` Check 1 exits 1. First failure, `alive: scripts/stall-kill-smoke.sh:47 cannot fail`. `owners` fails with `stall-kill-smoke.sh is not amended` and `bites` with `scripts/stall-kill-smoke.sh:47 is false and the smoke passes`. Each of the 24 was made false in turn on the base: 21 smokes passed, card 229's `completed` line exited 1 with no message, card 187's first line failed for the fixture's reason and its second was not reached. `history` is a control and passes on the base. Red was proved again at `2e756412`, where none of the twenty amended files differs from `b14ff905`. All four cases pass on a stand-in at each of the two revisions, on the host and in the Codex worker sandbox. Thirteen altered stand-ins each turned red the case they should: a line left bare or ended with `|| true`, another line of a block changed, the pin left, a digest line, a note, the whole approval, a moved condition, card 187's special point or earlier text wrong, a missing or repeated `FAIL` line, and an `exit 0`. The logs are author scratch, not committed.
- **Regression list:** Base and stand-in were compared (`reg436.log`, author scratch). Every smoke under Checks except the first three, with `scripts/stall-kill-smoke.sh`, `scripts/negated-assertions-contract-smoke.sh stall`, the whole of `scripts/requeue-keeps-unpinned-work-contract-smoke.sh`, and `scripts/bare-tests-can-fail-contract-smoke.sh`, exits 0 on both. The whole of `scripts/overtaken-smokes-contract-smoke.sh` exits 0 on the base; on a stand-in it failed only at `owners`, until card 228's heading had three hashes. No other test in the tree runs these ten smokes or pins their digests. Lint also names twelve tests that cards 228, 229, 359 and 364 carry: `scripts/auto-retry-smoke.sh`, `scripts/escalations-and-yolo-guidance-contract-smoke.sh`, `scripts/escalations-smoke.sh`, `scripts/fix-loop-contract-smoke.sh`, `scripts/fix-loop-follow-ups-contract-smoke.sh`, `scripts/landing-dispatch-smoke.sh`, `scripts/preserve-failed-work-smoke.sh`, `scripts/ready-siblings-landing-contract-smoke.sh`, `scripts/reassessment-smoke.sh`, `scripts/repeated-fixer-refusals-contract-smoke.sh`, `scripts/requeue-handoff-guidance-contract-smoke.sh` and `scripts/stacked-start-contract-smoke.sh`. They are left out because none names any file this card changes. This card gives no full-suite baseline
- **Residual risk:** `owners` pins today's digests, so a later authorised amendment of one of these ten blocks turns it red, as card 364's `owners` would. `bites` replaces a condition to make it false, so it shows that the smoke stops there, not that the condition is a good test. For cards 228 and 229 it runs only the part of the smoke that reaches the line. `alive` needs ShellCheck, which both seats have, and cannot see a `case` arm. A search for bare tests in `case` arms found one in these nine smokes, the `settings)` arm, and six in `scripts/reassessment-landing-smoke.sh`, which card 437 repairs.
- **Preparation receipt:** Harness card. Seats checked, dead lines counted by card 355's rule, each amended smoke's digest searched for in the whole tree, base red and stand-in green recorded, mutants run. Usage recorded by the parent.

## Out of scope

- Card 183's test, which card 446 retires.
- The two reassessment smokes, which card 437 repairs.
- Teaching card 355's gate about `case` arms.
- Any new behaviour in the scripts these smokes test.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for 26 one-line edits and ten notes. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, a frozen block changed beyond the tables, or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash 3.2, Git and Python 3. Everything runs offline in temporary directories. Checks 1, 9 and 10 take two minutes or more each, longer on a busy host.
