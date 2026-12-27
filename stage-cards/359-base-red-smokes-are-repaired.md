# Stage card 359: Three smokes that later cards overtook exit 0 again

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/359-base-red-smokes-are-repaired
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261222-98b9
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Path claims:** scripts/landing-dispatch-smoke.sh, scripts/fix-round-ceiling-contract-smoke.sh, scripts/escalations-and-yolo-guidance-contract-smoke.sh, stage-cards/228-fix-round-ceiling.md, stage-cards/233-escalations-and-yolo-guidance.md, scripts/overtaken-smokes-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** The card edits two frozen tests, and one repair rebuilds the starting state of a fix loop, so a frontier worker is used by the batch plan. Opus 5.6 is the other family and judges that no coverage was lost.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 8530533; no blocking contradiction, two wordings clarified by the orchestrator (the `case_1` function body, the inherited controller home); the `owners` case does not replace the criterion 4 diff reading.

## Surfacing concern

P-20261222-98b9 lists five smokes that are red on `dev` with no recorded cause. This card repairs three. In each the smoke is wrong and the harness is right. Each was run at the commit named here and at its parent, in a clone.

1. `scripts/landing-dispatch-smoke.sh` (card 115) exits 0 at the parent of `b3aa7424` and 1 at it: `FAIL: missing log line: worker 02-next`. That commit, card 236, made the tick check both roles' routes before it starts a worker (`worker_admission_routes_ok`, `scripts/tick.sh`). The fixture cards name no Worker or Verifier, so the tick logs `dispatch deferred: 02-next worker route preflight could not identify the family from the card`.
2. `scripts/escalations-and-yolo-guidance-contract-smoke.sh` (card 233) exits 0 at the parent of `1ce19d53` and 1 at it: `FAIL: 233: 1: missing recovery log`. That commit, card 244, moved the Recovery log rule out of the repair row of the diagnosis table into a passage below it, with an example. The row now says `use the appendix format below`. The rule is still there. The smoke looks for it only in the row.
3. `scripts/fix-round-ceiling-contract-smoke.sh` (card 228) exits 1 in `requeue_and_rounds`: `cumulative: the loop closed with reason repeated-refusals, not rounds-spent`. It passes at the parent of `6971256d`, card 347, which stops a loop after two refused collections in a row. The older pass was hollow. The fixture commits `Recovery attempt: 2` to the card after the stage's dispatch base is recorded, so all five collections, rounds 4 to 8, were refused with `card changed outside recovery metadata or an appended Recovery log`, and the case reached `rounds-spent` without one accepted round. Card 347 only made that visible.
   The same smoke has a second fault. `archive_cases` claims a repair without setting `AUTOMETTA_REPAIR_SESSION`, so it exits 3 wherever no chat identity is in the environment, which is what the baselines of 13, 14 and 20 December recorded.

The other two smokes, `scripts/card-check-contract-smoke.sh` and `scripts/shared-preflight-contract-smoke.sh`, belong to cards 191 and 185. Neither card landed, so neither smoke has been green on `dev`. They are out of scope here.

## Objective

The three smokes exit 0 on `dev`, from a shell with no chat identity, and each still fails when the behaviour it covers is broken.

## Inputs (read these in your own context)

- `scripts/landing-dispatch-smoke.sh`, `scripts/fix-round-ceiling-contract-smoke.sh` and `scripts/escalations-and-yolo-guidance-contract-smoke.sh`
- `scripts/tick.sh`: `worker_admission_routes_ok`, `fix_loop_stop_reason`
- `scripts/fix-loop-contract-smoke.sh`: `fixture`, `drive` and `stopped`, close to the pinned copy that card 228's smoke loads from Git history
- `skills/autometta-escalations/SKILL.md`: the diagnosis table and the passage after it, from `For a repair from attempt 1 to 2` to `For a chat-led reassessment`
- `stage-cards/228-fix-round-ceiling.md` and `stage-cards/233-escalations-and-yolo-guidance.md`: the Contract test sections
- `scripts/overtaken-smokes-contract-smoke.sh`, the frozen test

## Deliverables

1. `scripts/landing-dispatch-smoke.sh`: both fixture cards name a Worker and a Verifier, one from each family. The harness directory gains a stub `auth.sh` that exits 0, because the tick calls it from there. The real `worker_admission_routes_ok` runs and is not replaced. Every edit is outside the frozen block, so card 115 and its digest do not change.
2. `scripts/fix-round-ceiling-contract-smoke.sh`: this card authorises an amendment to card 228's frozen block, additions only.
   - In the `next-attempt` case, after the `record attempt two` commit, the stage starts from that commit: the run worktree and the row's `dispatch_base_tip` both move to it before the loop is driven.
   - The case then asserts that the ledger's `fix_collected` events are exactly rounds 4, 5, 6, 7 and 8, each `fixed`. `rounds_limit == 8` and `stopped cumulative rounds-spent 5` stay as written.
   - `archive_cases` sets its own `AUTOMETTA_REPAIR_SESSION`.
3. `scripts/escalations-and-yolo-guidance-contract-smoke.sh`: this card authorises an amendment to `case_1` of card 233's frozen block and to nothing else in it.
   - Old expectation, all in the repair row: `own branch`, `wip/`, `preserved commit`, `preservation ref does not match`, `recovery log`, `new`, `trailing`, `heading`.
   - New expectation: the row holds the first four and `appendix format below`. The passage from `For a repair from attempt 1 to 2` to `For a chat-led reassessment` holds `recovery log`, `fresh heading`, `end of the card`, `blank line` and `under the old heading is refused`.
4. `stage-cards/228-fix-round-ceiling.md` and `stage-cards/233-escalations-and-yolo-guidance.md`: replace the value on the `Assertions digest` line with the output of `scripts/check-contract-test-gate.sh print` for the amended smoke, alone on its line. Append a section headed exactly `## Orchestrator amendment for stage 359` that gives the reason in one or two sentences and both digests in full. The old digests are:
   - card 228: `sha256:309bb67c9a7c45c78f080942848e7b8a74cc80bfb560919f1e91418a21891e71`
   - card 233: `sha256:98cda712778ca003866ff8b16a5b2810233293077893e8f88fd736526a927cf9`
5. `scripts/overtaken-smokes-contract-smoke.sh`: this card's frozen test, committed with the card. Leave it unchanged.

## Constraints

- No harness, skill, schema or documentation file changes. If a smoke cannot be made green without one, stop and report it.
- `repeated-refusals` does not become an expected reason in card 228's smoke. That would drop the coverage of five more rounds.
- No assertion is removed, loosened, skipped or made conditional on the host, apart from the three terms `new`, `trailing` and `heading` that Deliverable 3 replaces.
- Apart from the digest line and the new section, cards 228 and 233 stay as they are.

## Checks

- red: bash scripts/overtaken-smokes-contract-smoke.sh
- red: bash scripts/landing-dispatch-smoke.sh
- red: bash scripts/fix-round-ceiling-contract-smoke.sh
- red: bash scripts/escalations-and-yolo-guidance-contract-smoke.sh
- green: bash scripts/repeated-fixer-refusals-contract-smoke.sh

## Acceptance criteria

Worker and verifier each run every Check from the checkout root, one at a time, and each exits 0 on the candidate. The frozen test took about four minutes in preparation, so give it a timeout of at least fifteen.

1. **The three smokes are green (P-20261222-98b9).** Cases `landing`, `ceiling` and `guidance` of the frozen test run each real smoke with an empty home, no inherited controller home (each smoke still creates its own) and no chat identity. Baseline: all three red, with the lines quoted above.
2. **Each still catches a break.** Same command. `landing-control` breaks the route check, then the gate. `ceiling-control` turns every collection into a refusal, with the two-refusal stop in place and then removed. `guidance-control` takes a rule out of the repair row, then removes the passage below the table. Each amended smoke must fail in each broken copy. Baseline: `landing-control` and `ceiling-control` red. The second half of `ceiling-control` is red because the old smoke passes with every round refused. `guidance-control` is green because the smoke fails there anyway.
3. **The amendments are recorded.** Same command, case `owners`. Baseline: red, `the frozen block of fix-round-ceiling-contract-smoke.sh is not amended`.
4. **Nothing else moved.** The verifier runs `git diff <dispatch-base-sha> HEAD` with the recorded SHA. Only claimed files change. In card 228's smoke no line is removed. In card 233's smoke only the body of the `case_1` function changes (more than one statement is allowed). In `scripts/landing-dispatch-smoke.sh` the frozen block and every `assert_` line are unchanged and no tick function beyond those already stubbed is replaced. These cases are the whole of this criterion. Anything else goes in `additional_findings` as a follow-up.

## Contract test

- **Test file:** `scripts/overtaken-smokes-contract-smoke.sh`
- **Assertions digest:** `sha256:6ca7a852236a6817e251730e8e3230a2ae193907a0daac55a9af456cbdb5d3f5`
- **Oracle proof:** At `bd5202ad` the test exits 1 at `landing: landing-dispatch-smoke.sh exited 1: FAIL: missing log line: worker 02-next`. Run alone on the same base, `landing-control`, `ceiling`, `ceiling-control` and `owners` exit 1, `guidance` exits 1 at `FAIL: 233: 1: missing recovery log` and `guidance-control` exits 0. `ceiling-control` fails at `refused rounds without the stop: fix-round-ceiling-contract-smoke.sh exited 0 with the behaviour broken`, which is the hollow pass described above. All seven cases exit 0 on a throwaway stand-in, where the amended smoke collected rounds 4 to 8 as `fixed`. Smokes amended the wrong way were each caught: a stubbed route check, a dropped gate assertion, an unchecked passage, a dropped row term, an unrecorded digest, no session set, and `repeated-refusals` as the expected reason.
- **Residual risk:** `ceiling-control` does not say which assertion failed in the broken copy. It first proves the copy can still run the loop. Criterion 4 covers assertions removed outside the broken behaviours.
- **Preparation receipt:** Harness card. Seats checked, claims closed (no script runs these smokes), base red, stand-in green and wrong amendments recorded. Usage recorded by the parent.

## Out of scope

- `scripts/card-check-contract-smoke.sh` and `scripts/shared-preflight-contract-smoke.sh`. Making them pass means building work the operator rejected on 3 December 2026 (P-20261125-f756 and P-20261125-f01a) or cutting two frozen tests down to what passes today. That is the operator's decision.
- `scripts/tick-cost-smoke.sh`, which card 357 repairs.
- Any change to the fix loop, the route check or the escalations skill.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens for one worker and verifier attempt. Three small smoke edits whose causes are given and two card notes. Most of the time is spent waiting for the frozen test.

## Dispatch envelope

Worker writes `state/envelopes/359-base-red-smokes-are-repaired.json`. Verifier writes `state/verifiers/359-base-red-smokes-are-repaired.json`. Record each Check's command, exit status and last line, and the revision. Give both new digests.

## Family-specific notes

None. Every case runs offline with stub agents in temporary directories.
