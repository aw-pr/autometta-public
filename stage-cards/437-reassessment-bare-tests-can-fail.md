# Stage card 437: The dead assertions in the reassessment smokes can fail

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/437-reassessment-bare-tests-can-fail
- **Source:** Weekly backlog, 23 December 2026. Approved in the operator's words of 23 December 2026, as relayed by the orchestrator: "yes to the ten frozen blocks and 391 and approced all you list".
- **Proposal:** P-20261222-782d (part)
- **Capabilities:** testing
- **Path claims:** scripts/reassessment-landing-smoke.sh, scripts/reassessment-smoke.sh, scripts/reassessment-bare-tests-can-fail-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for 58 given line endings and one fixture line. Opus 5.6 independently checks that no condition moved.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `22396c67`. Findings folded in at the commit titled `card(437): fold in the cold read`: `kept` now counts the new endings, so none can go on a line that is not listed, and criterion 3 gives the verifier the messages to read.

## Surfacing concern

Bash 3.2, the only bash on this host, does not stop a `set -e` script at a line that is only a `[[ ... ]]` test, unless it is the last command. Card 355 refuses new ones, and card 402 repaired seven smokes but left out the two reassessment smokes.

Card 355's rule finds 52 such lines in the two, 18 in the landing smoke and 34 in the other. The proposal counted 53. Card 406 has since repaired one in the landing smoke. Six more sit in `case` arms of the landing smoke, where ShellCheck's SC2251 does not look, so that rule never counted them. All 58 are listed here.

One is false today. `scripts/reassessment-smoke.sh` expects the landing to start the waiting successor, but the tick logs `dispatch deferred: 100-next worker route preflight could not identify the family from the card`. Card 236 (`b3aa7424`) added that check, and the fixture's successor card names no worker or verifier. The fixture is at fault. With both seats named the successor starts and the whole smoke passes.

**Where it runs.** This card runs in the build clone that holds card 406, whose landed change to `scripts/reassessment-landing-smoke.sh` is in the base, and it need not wait for a merge. A clone without card 406 must wait for the merge that brings it, because the landing smoke fails there and Check 2 pins this base.

**Beside the tick cards.** Cards that change `scripts/tick.sh` in the same clone, 407 among them, run these two smokes as Checks, and this card may run beside one of them or land first. It claims none of their files. On sound code both smokes pass before and after it. If it lands first, a neighbour's worker sees the same two passes and has nothing to do. If one of the two then fails with a `FAIL:` line listed here, the neighbour's own change has broken something that the smoke used to pass over in silence. That is a finding for that card, not a reason to edit these smokes. This card needs nothing from those cards: its stand-in changed only these two smokes and passed on the clone's own `scripts/tick.sh`. In rehearsal both smokes, with live assertions, also passed on the author stand-ins of 407, 408, 409 and 391 stacked on `99d8b42c`. Later tick cards were not tried.

## Objective

Each of the 58 assertions stops its smoke, with a line that says what failed, when it is false.

## Inputs (read these in your own context)

- `scripts/reassessment-bare-tests-can-fail-contract-smoke.sh` (frozen). Read it first.
- `scripts/reassessment-landing-smoke.sh` and `scripts/reassessment-smoke.sh`.

## Deliverables

1. Each listed line gains, after its condition and one space, `|| { echo "FAIL: <message>" >&2; exit 1; }`. On a `case` arm that comes before the ` ;;`. The condition stays word for word. The messages below are a recommendation. Another wording passes if it says what failed and differs from every other in that smoke. Line numbers are those of the base.
2. `scripts/reassessment-smoke.sh`, in `fixture`: the successor's card is written with `printf '# Successor fixture\n\n- **Worker:** Claude Opus 5 <claude-opus-5@local>\n- **Verifier:** Claude Opus 5 <claude-opus-5@local>\n'`.

`scripts/reassessment-landing-smoke.sh`:

| Line | Condition | Message |
| --- | --- | --- |
| 130 | `[[ "$(wc -l < "$repo/state/cost-log.jsonl" \| tr -d ' ')" == 1 ]]` | $fault: the first landing did not log exactly one cost line |
| 133 | `[[ "$spent" == 17 ]]` | $fault: the first landing did not charge 17 tokens once |
| 136 | `[[ "$(yq -r '.stages[0].status' "$yaml")" == verifier_failed ]]` | $fault: a landing that failed did not end at verifier_failed |
| 137 | `[[ "$(git hash-object "$repo/$artefact")" == "$digest" && -s "$(facts_pending_path "$repo")" ]]` | $fault: a landing that failed lost its verdict or its pending facts |
| 140 | `[[ "$(yq -r '.stages[0].status' "$yaml")" == pending ]]` | $fault: an authorised requeue did not return the stage to pending |
| 141 | `[[ "$(git hash-object "$repo/$archive/landing-pass.json")" == "$digest" ]]` | $fault: the requeue did not archive the verdict that passed |
| 142 | `[[ "$(jq -r '.consecutive_failures' "$repo/state/budget.json")" == 1 ]]` | $fault: the requeue changed the failure count |
| 143 | `[[ "$(git -C "$repo" rev-parse "wip/$stage")" == "$candidate" ]]` | $fault: the requeue moved the preserved candidate |
| 163 | `[[ "$(reassessment_file_mode "$work/memory/facts.jsonl")" == 600 ]]` | $fault: the index lost the operator's file mode |
| 168 | `[[ "$(git -C "$work" ls-files --stage)" == "$before" ]]` | $fault: a refused retry changed the index |
| 169 | `[[ "$(git -C "$work" rev-parse HEAD)" == "$candidate" && "$(git -C "$repo" rev-parse HEAD)" == "$base" ]]` | $fault: a refused retry moved the candidate or dev |
| 170 | `[[ "$(yq -r '.stages[0].status' "$yaml")" == stalled ]]` | $fault: a refused retry did not stall the stage |
| 172 | `[[ "$(reassessment_file_mode "$work/memory/facts.jsonl")" == 700 ]]` | $fault: a refused retry changed the operator's file mode |
| 173 | `[[ "$(cat "$work/operator")" == operator ]]` | $fault: a refused retry lost the operator's file |
| 175 | `[[ "$(wc -l < "$repo/state/cost-log.jsonl" \| tr -d ' ')" == 1 ]]` | $fault: a refused retry did not log exactly one cost line |
| 179 | `[[ "$(jq -r '.tokens_spent' "$repo/state/budget.json")" == "$spent" ]]` | $fault: the retry charged the tokens again |
| 180 | `[[ "$(git -C "$repo" show -s --format=%P)" == "$landing_parent" ]]` | $fault: the retry did not land one commit on the landing parent |
| 181 | `[[ "$(git -C "$repo" rev-parse "wip/$stage")" == "$candidate" ]]` | $fault: the retry moved the preserved candidate |
| 182 | `[[ "$(git hash-object "$repo/$artefact")" == "$digest" && ! -s "$(facts_pending_path "$repo")" ]]` | $fault: the retry changed the verdict or left facts pending |
| 184 | `[[ -z "$(git -C "$repo" status --porcelain)" ]]` | $fault: the retry left the checkout dirty |
| 188 | `[[ "$(yq -r '.stages[0].integration.rebased_tip' "$yaml")" == "$(git -C "$repo" rev-parse HEAD)" ]]` | $fault: integration.rebased_tip is not the landed head |
| 189 | `[[ "$(yq -r '.stages[0].integration.head' "$yaml")" == "$(yq -r '.stages[0].commit' "$yaml")" ]]` | $fault: integration.head is not the stage's commit |
| 191 | `[[ "$(wc -l < "$repo/state/cost-log.jsonl" \| tr -d ' ')" == 1 ]]` | $fault: the retry logged the cost again |
| 192 | `[[ "$(git -C "$repo" worktree list --porcelain \| grep -c '^worktree ')" == 1 ]]` | $fault: the run worktree is still registered |

`scripts/reassessment-smoke.sh`:

| Line | Condition | Message |
| --- | --- | --- |
| 64 | `[[ "$(git -C "$repo" rev-parse dev)" != "$candidate" ]]` | the candidate itself became dev's head |
| 65 | `[[ "$(git -C "$repo" show -s --format=%P dev)" == "$base" ]]` | the landing is not one commit on the base |
| 66 | `[[ "$(git -C "$repo" rev-parse "wip/$stage-attempt-1")" == "$wip" ]]` | the landing moved the preserved branch |
| 90 | `[[ ! -e "$claim" ]]` | a claim exists before anyone made one |
| 118 | `[[ ! -e "$queue/pending" ]]` | a repair activity asked for a tick |
| 129 | `[[ -f "$work/output" ]]` | the reaper removed a worktree under repair |
| 137 | `[[ ! -e "$claim" && -f "$AUTOMETTA_HOME/escalations/pending/episode.md" ]]` | releasing a claim left it, or removed the escalation |
| 138 | `[[ "$(shasum "$yaml" "$report" "$repo/state/budget.json")" == "$before" ]]` | claiming and releasing changed state, report or budget |
| 158 | `[[ ! -e "$queue/pending" ]]` | a refused arm asked for a tick |
| 170 | `[[ -d "$queue/pending" ]]` | arming did not ask for a tick |
| 173 | `[[ ! -e "$queue/pending" ]]` | a second arm asked for a tick |
| 174 | `[[ ! -e "$claim" ]]` | arming left the repair claim |
| 179 | `[[ ! -e "$report" && -L "$work/state" && "$(git -C "$work" rev-parse HEAD)" == "$wip" ]]` | arming left the report, or did not restore the preserved worktree |
| 180 | `[[ "$(yq -r '.stages[0].verifier_attempts' "$yaml")" == 1 ]]` | arming changed the verifier attempts |
| 181 | `[[ "$(jq -r '.consecutive_failures' "$repo/state/budget.json")" == 1 ]]` | arming changed the failure count |
| 199 | `[[ "$(cat "$tmp/spawns")" == verifier && "$(yq '.stages[0].verifier_attempts' "$yaml")" == 2 ]]` | the first tick did not dispatch one verifier as attempt 2 |
| 209 | `[[ "$(yq -r '.stages[0].status' "$yaml")" == in_progress ]]` | a live verifier's stage left in_progress |
| 210 | `[[ "$(yq -r '.stages[1].status' "$yaml")" == pending ]]` | a successor started before its dependency landed |
| 212 | `[[ "$(yq -r '.stages[0].status' "$yaml")" == completed && "$(yq -r '.stages[0].integration.state' "$yaml")" == merged ]]` | the PASS did not complete and merge the stage |
| 214 | `[[ "$(tail -n1 "$tmp/spawns")" == successor && "$(yq -r '.stages[1].status' "$yaml")" == in_progress ]]` | the landing did not start the successor |
| 230 | `[[ -f "$queue/pending" ]]` | arming lost a tick request already waiting |
| 232 | `[[ "$(yq '.stages[0].reassessment.implementation_attempt' "$yaml")" == 2 ]]` | a repair on attempt 2 was not recorded as attempt 2 |
| 235 | `[[ "$(yq '.stages[0].integration.state' "$yaml")" == merged ]]` | the repaired candidate did not merge |
| 245 | `[[ "$(yq '.stages[0].reassessment.implementation_attempt' "$yaml")" == 1 ]]` | evidence with no report was not recorded as attempt 1 |
| 249 | `[[ "$(yq '.stages[0].status' "$yaml")" == stalled ]]` | drift after dispatch did not stall the stage |
| 250 | `[[ "$(git -C "$repo" rev-parse dev)" == "$base" ]]` | drift after dispatch moved dev |
| 261 | `[[ -f "$report" && "$(yq '.stages[0].status' "$yaml")" == verifier_failed ]]` | a refused candidate lost the report or changed the status |
| 284 | `[[ "$(yq '.stages[0].reassessment.implementation_attempt' "$yaml")" == 1 ]]` | an oracle correction was not recorded as attempt 1 |
| 288 | `[[ "$(yq '.stages[0].status' "$yaml")" == stalled ]]` | tampered evidence did not stall the stage |
| 293 | `[[ ! -e "$claim" && "$(yq '.stages[0].status' "$yaml")" == pending ]]` | a requeue left the claim, or did not return the stage to pending |
| 309 | `[[ -d "$queue/pending" && "$(shasum "$yaml" "$report" "$repo/state/budget.json")" == "$before" ]]` | $verdict: the tick request is missing, or making it changed state |
| 312 | `[[ ! -s "$tmp/spawns" && "$(yq -r '.stages[1].status' "$yaml")" == pending ]]` | $verdict: a successor started without its dependency landing |
| 314 | `[[ "$(yq -r '.stages[0].integration.state' "$yaml")" == awaiting ]]` | $verdict: a conflicted landing is not awaiting integration |
| 316 | `[[ "$(yq -r '.stages[0].status' "$yaml")" == verifier_failed ]]` | $verdict: a failed verdict did not end at verifier_failed |

## Constraints

- Nothing else in either smoke changes: no condition, other fixture line, order or helper.
- An assertion that turns out false for another reason is a finding. Report it and stop. Do not adjust the condition to today's value.
- No other script changes.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/reassessment-bare-tests-can-fail-contract-smoke.sh
- red: bash scripts/reassessment-bare-tests-can-fail-contract-smoke.sh kept
- green: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/reassessment-smoke.sh
- green: bash scripts/landing-smoke-finds-the-rebase-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all five Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **No dead line is left (P-20261222-782d).** Check 1, `alive`: card 355's rule finds none in either smoke, and each of the 58 ends its smoke, on a `case` arm too.
2. **They bite.** Check 1, `bites`: each of the 58 in turn, made false in a copy, is reached, stops its smoke with a failing exit and prints a `FAIL` line that no other in that smoke prints.
3. **Nothing else moved.** Check 2, `kept`: without the new endings and the successor's two seats, each smoke is the file at the base, and the new endings number 24 in the landing smoke and 34 in the other. The verifier reads the messages: each says what failed.
4. **They hold.** Checks 3 to 5 pass with the assertions live.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/reassessment-bare-tests-can-fail-contract-smoke.sh`
- **Assertions digest:** `sha256:d0d599f8e3f009ed819eea4f021367e9d2754ce59719f4cddf8cf9af733e143f`
- **Oracle proof:** At `2695f099`, the `dev` of the clone that holds card 406, Check 1 exits 1. First failure, `alive: scripts/reassessment-landing-smoke.sh:130 cannot fail`. `kept` fails with `reassessment-landing-smoke.sh has 0 such endings and card 437 lists 24` and `bites` with `scripts/reassessment-landing-smoke.sh:130 is false and the smoke passes`. All three cases pass on a stand-in, on the host and in the Codex worker sandbox. Ten altered stand-ins each turned red the case they should: a line and a `case` arm left bare, a condition weakened, an `|| true`, a missing seat, an ending on a line that is not listed, another fixture line changed, an `exit 0`, and a repeated or missing `FAIL` line. The logs are author scratch, not committed.
- **Regression list:** Base and stand-in were compared (`reg437.log`, author scratch). Checks 3 to 5 and `scripts/fix-round-ceiling-contract-smoke.sh`, which reads an old commit of `scripts/reassessment-smoke.sh`, exit 0 on both. No other test in the tree names either smoke. This card gives no full-suite baseline.
- **Residual risk:** `kept` pins both files at this base, so a card that changes either first turns it red, and so does any later one. `bites` replaces a condition to make it false, so it shows that the smoke stops there, not that the condition is a good test. For the landing smoke it runs only the fault that reaches the line. It runs four copies at once.
- **Preparation receipt:** Harness card. Seats checked, dead lines counted by card 355's rule and by a search of `case` arms, the false assertion diagnosed, base red and stand-in green recorded, mutants run. Usage recorded by the parent.

## Out of scope

- Teaching card 355's gate about `case` arms.
- Any behaviour in the scripts these smokes test.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair, for 58 given line endings and one fixture line. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, a changed condition or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq, ShellCheck and Python 3. Every home and repo is disposable, and no agent or network is used. Check 1 took six minutes on a busy host.

## Amendment, 27 December 2026

Under card 472, line 189 of `scripts/reassessment-landing-smoke.sh` and the
matching frozen assertion now require `commit` to equal `integration.rebased_tip`.
They previously required it to equal `integration.head`, which keeps the verified
tip from before the rebase. The operator approved the amendment with
"yes you can change any frozen tests as you see fir in this run."
The assertions digest changed from
`sha256:601e8c28798e4c1fd8fa1ab09872e4a6e2e04fbb490af9212c0ab03f16f0569b`
to `sha256:d0d599f8e3f009ed819eea4f021367e9d2754ce59719f4cddf8cf9af733e143f`.
