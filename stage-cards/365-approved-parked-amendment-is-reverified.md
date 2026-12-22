# Stage card 365: Send an approved parked amendment to a fresh verifier

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/365-approved-parked-amendment-is-reverified
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261221-410a
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Path claims:** scripts/lib/reassessment.py, scripts/lib/referee.py, scripts/phat-controller.sh, scripts/approved-parked-amendment-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Astra 6.3 because the change adds an authority to the reassessment guard, where a loose rule lets an unapproved criterion change reach a verifier. Opus 5.6 independently checks the bindings and the untouched referee paths.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 3cd3b3a; findings folded in: approval record and its three copies, authorship, rollback after the commit, interruption, and frozen cases for each condition. The stub shows the verifier armed, not its judgement, as Residual risk says.

## Surfacing concern

On emergence-lab 220 the referee ruled `amend` on criterion 3 with the frozen test unchanged. Authority was `park`, so the ruling became a `PROPOSED-AMENDMENT` block on the card. The operator approved it, and nothing could act on the approval. `check_referee_decision` in `scripts/lib/reassessment.py` accepts an `amend` only under `decide-and-flag`, the card comparison refuses the proposal block, and no verb records a yes. The only route was a second worker that restored eight unchanged files so that a verifier could run.

## Objective

The operator's yes to a parked amendment is recorded once, bound to the ruling it approves, and lets `reassess` arm the unchanged candidate. The next eligible tick then dispatches the fresh verifier.

## Inputs (read these in your own context)

- `scripts/approved-parked-amendment-contract-smoke.sh` (frozen). Read it first.
- `scripts/lib/referee.py`: `checked_dispatch`, `ruling_section`, `commit_files`, `apply`.
- `scripts/lib/reassessment.py`: `check_referee_decision`, `validate_decision`, `verifier_context`, `check_manual_fix`.
- `scripts/phat-controller.sh`: `pc_referee_collect`, `pc_with_repair_lock`, `pc_reassessment_locked`, `pc_card_append_text`, `pc_main`.

## Deliverables

1. `scripts/phat-controller.sh`, with the checks in `scripts/lib/referee.py`: a verb `approve-amendment <repo> <stage-id> <round> --note TEXT`, listed in the usage text. It runs under the repo lock and journals its decision and outcome. A blank note is bad usage, exit 2. Any unmet condition below exits 3 with a reason and changes nothing except the journal.
2. On success it does the following in this order and prints the decision's absolute path as its last line of output:
   - commits one append to the card on the base branch: a `## Referee ruling` section like the one an applied amendment gets, ending in the approval record below in place of the line that credits the referee. The proposal block stays;
   - writes `evidence.md`, then `decision.json`, in the round directory: route `evidence`, the preserved commit as candidate, both digests equal, and the record as `referee.approval`;
   - appends the usual line to `state/referee-flags.jsonl`, with `meaning_changed` true and the record as `approval`.

   The commit follows the controller rule in `docs/dispatch-contract.md`: its author is the recording chat's identity (`PC_AGENT_IDENTITY`) and its trailers are those of `pc_controller_trailers`. It carries no `Autometta-Referee` trailer and does not name the referee's identity. The stage record, budget, candidate and frozen test are not touched and no agent starts.
3. `scripts/lib/reassessment.py`: accept an `amend` under `park` only with an approval record that is identical in the decision, the flag and the card section and whose `ruling_sha256` matches the round's `ruling.json`. The card comparison allows for the proposal block in that case alone. `verifier_context` gives the verifier the amended reading, the note, and `operator approved this amendment at <at>`.

### Approval record

| Key | Line on the card | Value |
| --- | --- | --- |
| `at` | `Approved by the operator: ` | UTC time of the approval, `YYYY-MM-DDTHH:MM:SSZ` |
| `by` | `Recorded by: ` | Identity of the chat that recorded it |
| `note` | `Operator's words: ` | The `--note` text, line breaks turned into spaces |
| `ruling_sha256` | `Ruling SHA-256: ` | SHA-256 of the round's `ruling.json` |

### When a step fails

- **Caught failure.** If the card commit or any later write fails, undo the earlier steps, exit 1 or 3 and leave only the journal entry.
- **Interruption.** A verb killed after the card commit leaves that commit and perhaps some of the files. `reassess` refuses, because the flag is written last. The next `approve-amendment` for the round finds the record on the card. With the same words it writes the missing files from that record, without a second commit. With other words it exits 3. A kill before the commit completes can leave an edited card, which is refused as dirty until it is restored.

### Conditions for an approval

| Bound to | Condition |
| --- | --- |
| Round | The stage's current referee round, collected, with no decision or flag yet, except after an interruption |
| Ruling | Kind `amend`, dispatched under `park`, with no `test_file`. Any other kind or authority is refused with `no parked amendment` before the round's files are looked at |
| Original dispatch | `checked_dispatch` passes: the record's digest, dispatch base, card and run authority, and the stage fields it set |
| Card | Committed, on the base branch, and exactly the card the referee was given plus the proposal block that this ruling produces |
| Candidate and evidence | The preserved commit, its ref and the FAIL report are those the ruling names. A run worktree, if present, matches the commit and is clean. If it is absent, `reassess` restores it |
| Stage | `verifier_failed`, no open fix loop, no live role, and no other chat's repair claim |

## Constraints

- Approval grants no attempt. `reassess` keeps every guard it has: attempt cap, budget, pause, claim, worktree and contract gate.
- An amendment that replaces the frozen test is refused. It needs the oracle procedure.
- `decide-and-flag` amendments, corrections, tightenings and reverify rulings behave as today.
- No change to `scripts/tick.sh`, any schema or any other frozen test.

## Checks

- red: bash scripts/approved-parked-amendment-contract-smoke.sh
- green: bash scripts/approved-parked-amendment-contract-smoke.sh forged
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/reassessment-smoke.sh

## Acceptance criteria

The worker and the verifier run all four Checks from the checkout root. Named cases belong to Check 1.

1. **An approved amendment is armed for a verifier (P-20261221-410a).** `card` and `run` approve an amendment parked by the card's and by the run's authority. They check the record in all three places, the commit's author and trailers, that `reassess` arms the unchanged candidate with its attempt count intact, and what the verifier is told. `absent` does it with the run worktree gone.
2. **The approval is bound.** `refuse` has one case for each row of the table and for each part of the dispatch check, and nothing but the journal changes. `bound` refuses a missing flag or card entry, and each of the four keys altered in the flag, the decision or the card. Check 2 refuses a parked amendment presented as the referee's own.
3. **A failure leaves no half approval.** `hook` fails the card commit, and `fault` fails the evidence, decision and flag writes after it. `interrupted` finishes a cut-off approval with the same words and refuses other words.
4. **Limits hold.** `limits` refuses `reassess` while the repo is halted and when the verifier allowance is spent. Checks 3 and 4 stay green.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base. Only claimed paths changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/approved-parked-amendment-contract-smoke.sh`
- **Assertions digest:** `sha256:d946e018deb661a76e29291cdcaa33b5d868ccca310e98adf4cd8857f3de135b`
- **Oracle proof:** At `6d9fa90d`, Check 1 exits 1. First failure, `card: approve-amendment exited 2 on a parked amendment`: the verb does not exist, and every other case but one fails for the same reason. `forged` is a control and passes on the base. All ten cases pass on a disposable stand-in. Thirty-five altered stand-ins, each with one rule removed or one effect changed, turned their named case red. In `refuse`, `dirty` turned red only when the card comparison was disabled too, because either rule refuses it. `ruling` is refused by the card comparison and by the search for the proposal block, and no single altered rule turned it red.
- **Residual risk:** The verb records what the chat says the operator said. It cannot prove that the operator said it. The fixture comes from Git history at `bd5202ad` and stubs the referee, so the smoke shows that the verifier is armed, not how it judges. Text added to the card after the proposal blocks the approval until it is reverted. If all three copies of the approval record are altered alike, only the card's Git history shows it. If all three copies of the approval record are altered alike, only the card's Git history shows it.
- **Preparation receipt:** Harness card. Seats checked, claims closed over the referee, reassessment, flag and card-comparison readers, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

Holding a decision until the subscriber is idle (P-20261217-aa23), which only the tick can do, any other route for a `park` ruling, and the skill and docs text, which cards 366, 361 and 363 own.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair, in line with card 348 on the same surface. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered test fails acceptance.

## Family-specific notes

Use Bash, Git with history, jq, yq and Python 3. Subscribers, homes and agents are disposable stubs. No network or live credentials.
