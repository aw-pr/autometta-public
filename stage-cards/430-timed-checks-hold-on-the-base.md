# Stage card 430: A timed Check must hold on the base before a card requires it

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/430-timed-checks-hold-on-the-base
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261223-cc15
- **Capabilities:** orchestration, card-authoring
- **Dispatch:** serial
- **Depends on:** 414-author-fixer-and-cutover-guidance, 426-oracle-race-values-and-neighbour-checks
- **Scope:** scripts/tui-smoke.sh, skills/autometta-card-review/SKILL.md, scripts/timed-checks-hold-on-the-base-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for one limit in a smoke and one passage. Opus 5.6 checks from the other family that the smoke still catches a quit that waits. The TUI itself does not change, so no display verifier is needed.
- **Open decisions:** May the limit for `q` in `scripts/tui-smoke.sh` go from one second to three? Recommended: yes, as written here. Set out below.
- **Cold read:** pending, parent

## Surfacing concern

`scripts/tui-smoke.sh` fails when the TUI takes more than one second to end after `q`. On the unchanged base it took a median of 0.89 seconds and missed the limit in 6 of 20 runs on 23 December 2026, on a 12-core host with one-minute load averages of 19 to 22. Card 381 listed the smoke as a green Check. Its verifier missed the limit twice and failed the stage, and a referee and a second verifier followed. The referee found the two trees level and said that a further miss would need the operator, because the limit is a test's.

Nothing in card review asks whether a Check with its own time limit holds on the base.

## Objective

A card does not list a timed Check that the base itself misses, and this smoke fails only for a quit that waits for the poll.

## The decision for the operator

"`q` during an in-flight poll exits within one second" is criterion 3 of landed card 73. Its purpose is that `q` does not wait for the poll. Changing a test's limit is the operator's to grant.

| Option | Effect |
| --- | --- |
| **A. Three seconds, against a ten-second poll (recommended, written here)** | About three times the median. A quit that waits for the poll takes far longer and still fails. A quit that slows from one second to two would no longer be caught. |
| B. Keep one second | Delete deliverable 1 and the two timing cases. The skill rule alone then keeps this smoke off new cards until the limit is repaired. |
| C. Two seconds | Tighter, with about twice the median as its margin. The slowest of the recorded runs took 1.14 seconds, at a lower load than this host often has. |

## Inputs (read these in your own context)

- `scripts/timed-checks-hold-on-the-base-contract-smoke.sh` (frozen). Read it first.
- `scripts/tui-smoke.sh`: `RunningApp.quit` and the plan passed to `primary`. No part of this smoke is frozen.
- `skills/autometta-card-review/SKILL.md`: step 3, Baseline.

## Deliverables

1. `scripts/tui-smoke.sh`: `q` may take three seconds, and the failure message says so. The poll during which `primary` quits takes ten seconds instead of three, so that a quit that waits for it is still far outside the limit.
2. `skills/autometta-card-review/SKILL.md`, step 3: before a card lists as green a Check that can fail on its own time limit, run it ten times in a row on the base, and record the misses with the load from `uptime`. If any run misses, leave the Check out or have its limit repaired first.

## Constraints

- No other limit in `scripts/tui-smoke.sh` changes, and no other assertion.
- `scripts/lib/tui/` does not change.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/timed-checks-hold-on-the-base-contract-smoke.sh
- green: bash scripts/timed-checks-hold-on-the-base-contract-smoke.sh waiting_quit_fails
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/card-review-interview-guidance-contract-smoke.sh
- green: bash scripts/card-review-claims-scope-and-replay-contract-smoke.sh
- red/green after 414-author-fixer-and-cutover-guidance: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh
- red/green after 426-oracle-race-values-and-neighbour-checks: bash scripts/oracle-race-values-and-neighbour-checks-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **A slow quit on a busy host passes (P-20261223-cc15).** `slow_host_passes` runs the smoke on a copy whose TUI takes 1.2 seconds longer to end.
2. **A quit that waits still fails.** `waiting_quit_fails` does the same with four seconds. The verifier confirms in the diff that the limit is three seconds and that the poll `primary` quits during takes ten.
3. **The rule is where a card's Checks are drafted.** `skill`. The verifier quotes it.
4. **The smoke itself.** The verifier runs `bash scripts/tui-smoke.sh` and records the quit time from its `non-blocking evidence` line. A miss on another of its limits is recorded, not a failure of this card.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short --untracked-files=all` for uncommitted work, new files included. Only files under Scope changed, and in the skill only the added passage. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/timed-checks-hold-on-the-base-contract-smoke.sh`
- **Assertions digest:** `sha256:378bf97075243a94fc16aed2de2bde2da680e935e60f8dde8b7827513559ad91`
- **Oracle proof:** Red was proved on `7c1cc006`, without the prerequisites, cards 414 and 426: Check 1 exits 1 with `slow_host_passes: a quit that takes 1.2 seconds longer fails tui-smoke.sh`. `skill` is red on its missing passage. `waiting_quit_fails` is a control and passes on the base. All three pass on a disposable stand-in, on the host and in the Codex worker sandbox. Six altered stand-ins each turned their named case red, among them the old limit, limits of six and sixty seconds and a rule with no consequence (`mut430.log`). Run ten times each at load averages of 9 to 18, `slow_host_passes` on the stand-in and `waiting_quit_fails` on the base missed none (`ten430.log`). No run was made at a higher load. A seventh, a limit of two seconds, passes: the test bounds the limit and does not fix it, so criterion 2 reads the diff for three. The 47 existing smokes run on a stand-in that holds this card and the other cards of its lane have the same exit there as on the base (`regall.log`), `scripts/tui-smoke.sh` among them, except two frozen lint fixtures that went red on an earlier form of card 429's finding and pass since it was corrected. Three of the 47 exit 1 on both and are not Checks. The logs and the stand-in are author scratch, not committed.
- **Residual risk:** The smoke has other one-second limits, for frames, which card 73 also set. None has been seen to miss, so they stay. The frozen test repeats a run that fails at one of them, at most twice. Ten runs find a Check that misses 3 runs in 10 with a probability of 97%, and one that misses 1 in 20 with only 40%.
- **Preparation receipt:** Harness card. Seats checked: the timing cases need a pseudo-terminal and Python's `curses`, no network and no browser. Readers of the skill searched for. Base red, stand-in green on both seats, altered stand-ins and existing smokes recorded above. The parent re-proves on the base that holds cards 414 and 426. Usage recorded by the parent.

## Out of scope

Making the TUI end faster. `RunningApp.stop`, which waits without a limit. What a verifier does after a timeout, which is card 417. A lint finding for timed Checks.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, from 2.8M measured for card 377 and 3.3M for card 369 (small script and skill edits with the same pairing). Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Check 1 takes a minute or more: do not run it beside another Check.
