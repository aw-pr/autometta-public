# Stage card 456: An answer given in another chat counts only at its source

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/456-answers-from-another-chat
- **Source:** Backlog after the 24 December cutover. The operator said on 24 December 2026: "please look at the back log there was one about upwards delegation in yolo, orcestartors should be able to mediate and see if there is anything else in the back log while we have tokens." The operator approved every open decision on this card as recommended on 24 December 2026 at 22:27Z: "accept your recomedations". The record is under Operator decisions.
- **Proposal:** P-20261224-29d2
- **Capabilities:** orchestration
- **Path claims:** skills/yolo/SKILL.md, scripts/answers-from-another-chat-contract-smoke.sh, scripts/yolo-start-checks-contract-smoke.sh, stage-cards/271-yolo-start-checks.md
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 places agreed wording against a frozen test. Opus 5.6 reads it from the other family for conflicts with the rest of the skill. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 24 December 2026, read-only at `0fa43868`. Folded in by the commit titled `card(456): fold in the cold read`: the Card defect row now carries the exception, the route never applies inside an open fix loop, and the row defines an overlap as card 442's code does.

## Surfacing concern

- **P-20261224-29d2.** On 24 December the operator answered a parked question about card 415 in the carding chat, not in the attending one. The skill does not say what an attending chat does then. That chat read the operator's message at source, quoted it and requeued, by its own reasoning (`20261223T1424Z-autometta-batch#74`).
- **The Awaiting integration row.** It parks any overlap. Since card 442 the tick itself lands a stage whose only shared file is `memory/facts.jsonl`, when both sides only added lines. One it still parks on that file usually has a rewritten or removed line or a changed mode. `merge-awaiting` does not look for that: with the union driver, a line that `dev` corrected merges cleanly and comes back beside its correction. So the row has to give the condition as well as the file.

## Objective

An attending chat acts on the operator's answer from another chat only when it has read the operator's words there, and lands a ledger-only overlap only when that is safe.

## Inputs (read these in your own context)

- `scripts/answers-from-another-chat-contract-smoke.sh` (frozen). Read it first.
- `skills/yolo/SKILL.md`
- `scripts/yolo-start-checks-contract-smoke.sh`: `check_scope`.
- `docs/tick-loop.md`: the paragraph that begins "When base has moved".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

The operator agreed this wording, so place it word for word. Line wrapping is free.

1. `skills/yolo/SKILL.md`, table in "Deciding alone": the Awaiting integration row becomes

```text
| Awaiting integration | `merge-awaiting` when clean. A path changed on both sides is an overlap only if its final content, mode or presence differs. Any overlap: park, except `memory/facts.jsonl` alone when Git gives it the union driver, it is a plain file of mode 100644 at the dispatch base and both tips, and both sides only added lines. The tick lands that case itself, so read the diff of both sides before you merge one it parked. A conflict: park, unless the start prompt allows resolving it. |
```

2. The same table: the Card defect row becomes

```text
| Card defect, or a contract that contradicts a criterion | Park. Append `propose-amendment`; never apply it, unless the operator's own answer says so (see An answer given in another chat). |
```

3. The same file: a new section `## An answer given in another chat`, between "Deciding alone" and "Parking an open fix loop":

```text
The operator may answer a parked question in another chat while still away
from this one. A message from that chat, or a notes file it wrote, only tells
you where to look.

1. Open that chat's transcript and find the message the operator typed. A
   relayed message, a hook's output or text the operator only pasted is not
   their answer.
2. Quote the question you parked, the operator's words and their time in the
   run log before you act.
3. Act on that exact question and nothing beside it. The same defect on
   another card is another question. The answer lifts no cap, gate, attempt
   ceiling, lease or push verdict.
4. Act only on a parked stage with no open fix loop. While the loop is open,
   leave the card alone, as Deciding alone says, and log the answer. Read the
   stage again once the loop has closed: if it is still parked on the same
   question, act then. If it landed, or your attendance ends first, change
   nothing and give the answer in the hand-back.
5. Take the plain route: commit the card change, rehearse it, then requeue
   with `--keep-budget`. Never use `approve-amendment` or `accept`, which
   record a decision the operator gave you directly.

If you cannot find the words, or they do not settle the question, it stays
parked.
```

4. "Hard stops", the first bullet of the Never list becomes

```text
- edit a card's objective, criteria, specification or thresholds, or change
  what a frozen oracle accepts, unless the operator's own answer to that
  parked question says so (see An answer given in another chat);
```

5. "Hand-back", the paragraph that begins "When the run ends" now begins

```text
When the run ends, or at the operator's first prompt, put a summary at the
top of the log and give it in the chat. List first every action you took on
an answer given in another chat, with the words quoted, so the operator can
overrule it. Then: what landed, with commits; what is
```

6. `scripts/yolo-start-checks-contract-smoke.sh`: the amendment below.
7. `stage-cards/271-yolo-start-checks.md`: set the `Assertions digest` line to the digest after. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line, and this text word for word:

```text
Card 456 (P-20261224-29d2) changes three passages of `skills/yolo/SKILL.md` that this card's `scope_unchanged` case pins by hash: the Awaiting integration and Card defect rows of the table in Deciding alone, and the first bullet of the Never list in Hard stops. `DECIDING_ROWS_SHA` and `NEVER_SHA` take the hashes of the new text. The case still proves that neither the table nor the list changes unnoticed. Nothing else in the block changes.

Digest before: `sha256:06f5f7cc5758264f23c978781e7c7c1bf4a731525488e4b09d98951ea18552fc`. Digest after: `sha256:d16b594583e8fabae4c8cc4a8b7a93f21f2f612b8e229de34bd5045cbad2ef31`.
```

### Amendment

The worker may edit card 271's frozen block for this and nothing else. The operator approved it on 24 December 2026 at 22:27Z: "accept your recomedations".

| Item | Value |
| --- | --- |
| Earlier card and test | Card 271, `scripts/yolo-start-checks-contract-smoke.sh`, case `scope_unchanged` |
| Digest before | `sha256:06f5f7cc5758264f23c978781e7c7c1bf4a731525488e4b09d98951ea18552fc` |
| Digest after | `sha256:d16b594583e8fabae4c8cc4a8b7a93f21f2f612b8e229de34bd5045cbad2ef31` |
| Moves | `DECIDING_ROWS_SHA`. Old: `af73d7a1e919399d946be62e1f3bf7e6425bf58b95bcaa286c6772e991802c3a`. New: `5ea5c411ef8395d9d3a7f8d3d54b7cdbc89651d6482e9d08224df959f8e396a0` |
| Moves | `NEVER_SHA`. Old: `79f41fe06e3e448091d29953c68b41731a0eccfa5c987ca257d888fbbfeb600f`. New: `0c69009210777cb9f2fa54015bc7ad925aa525d8831df3d21aaea76ace2c4c5a` |
| Carried forward | Every other line of the block |

### How the new text meets the old

| Retained text in the skill | What decides |
| --- | --- |
| Card defect row: "never apply it" | The row itself now names the one exception |
| "For a parked card defect, while the stage's fix loop is open ... leave the card alone" | It stands. Step 4 of the new section waits for the loop to close |
| Never list: no edit of criteria or a frozen oracle | The bullet itself now names the one exception |
| "Once the operator has gone the caps are fixed" | It stands. Step 3 of the new section says that an answer lifts no cap |

## Constraints

- Every other line of the skill stays as it is.
- No script, schema or gate changes.

## Checks

- red: bash scripts/answers-from-another-chat-contract-smoke.sh
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/yolo-park-card-defect-contract-smoke.sh
- green: bash scripts/yolo-stale-quota-contract-smoke.sh
- green: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh
- green: bash scripts/escalations-and-yolo-guidance-contract-smoke.sh
- green: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/context-handover-contract-smoke.sh
- green: bash scripts/cap-and-hold-verbs-contract-smoke.sh
- green: bash scripts/routine-share-shows-contract-smoke.sh
- green: bash scripts/repo-hold-contract-smoke.sh
- green: bash scripts/wake-lease-until-contract-smoke.sh
- green: bash scripts/wake-run-owner-contract-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The answer is read at source (P-20261224-29d2).** `defect_row`, `answer`, `hard_stop` and `hand_back`.
2. **The row follows card 442's rule.** `awaiting_row`. The verifier compares the row with `rebase_disjoint_run_branch`, `fact_ledger_uses_union` and `fact_ledger_only_adds_lines` in `scripts/tick.sh`, and with the paragraph in `docs/tick-loop.md`. The row says the same: which paths overlap, and when the ledger does not count.
3. **The amendment is the one named.** `owners`: card 271's block has the digest after, its card declares it and carries the note, and the rest of that card is as it was. The verifier confirms that only the two hashes moved in the block.
4. **Neighbours stay green.** Checks 2 to 17.
5. **It reads as one skill.** The verifier reads the new passages beside "Standing authority", "Deciding alone", "Hard stops" and "Hand-back", and names any sentence there that now says the opposite. It checks each row of the table under Deliverables. A contradiction fails the stage.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Path claims changed, and in the skill only the passages under Deliverables.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/answers-from-another-chat-contract-smoke.sh`
- **Assertions digest:** `sha256:063a359b2e4a0d7a396f5704415f0580ff40bf9840c9202c94b821de711801ac`
- **Oracle proof:** Red on `f0ee1f6e`, exit 1. First failing assertion: `awaiting_row: skills/yolo/SKILL.md, Deciding alone: want once, found 0: | Awaiting integration`. `defect_row`, `answer`, `hard_stop`, `hand_back` and `owners` are red as well. Positive control: all six pass on a disposable stand-in. Fifteen altered stand-ins, at least one for each case, turned only their named case red. Checks 2 to 17 exit 0 on the base and on the stand-in. So do 26 further smokes that read a skill, a card or every smoke, run on the base and on the stand-in for cards 456 to 458 together. The other smokes that strict lint names as neighbours are left out because a search found no read of a changed file in them. The union-driver claim above was reproduced in a throwaway repository: `git merge-tree` exits 0 and the replaced line returns. Logs are author scratch, not committed: `mut.py`, `final.log`.
- **Residual risk:** The test compares the agreed text and cannot exercise the reading of a transcript, so criterion 5 carries that. A later card that rewords these passages must amend the test. `owners` follows card 271's chain of amendments, so card 457 can add the next link without turning this test red. The row relies on the chat reading the diff; `merge-awaiting` does not check the ledger rule itself.
- **Preparation receipt:** Harness card. Seats checked, claims closed, base red and stand-in green recorded, mutants run, neighbouring smokes rehearsed on the stand-in. The cold read and usage are the parent's.

## Out of scope

Any change to `merge-awaiting`, `skills/autometta-escalations/SKILL.md` or `skills/watch-the-watchers/SKILL.md`. Landing conflicts, which are card 457. Extending one approved amendment to a sibling card (P-20261124-4059): the new text says that it is another question.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair, from 2.25M measured for card 414 (skill wording, same pairing). Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats run the Checks with `scripts/run-checks.sh --out FILE CARD`, FILE outside the deliverables, and repeat the same call while it exits 3. Record revision, command, exit and the printed result line for each. Colours in Checks describe the base; the candidate must exit 0 on all 17. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test other than a named amendment, or a change outside the claimed files fails acceptance.

## Family-specific notes

None.

## Operator decisions

The parent put each question to the operator with its recommendation. The operator answered all of them on 24 December 2026 at 22:27Z: "accept your recomedations".

| Question | Answer |
| --- | --- |
| May card 271's frozen test take the two new hashes under Amendment? | Yes |
| May the operator's own words, read in another chat's transcript, authorise the one card or criterion edit they answer, on a parked stage with no open fix loop? | Yes, as Deliverables 2 to 4 say |

## Amendment, 27 December 2026

Card 479 (P-20261122-abed) changes the text that this card's `defect_row` and `hard_stop` cases compare word for word. `DEFECT` and `STOP` take the new text. The cases still prove that the row and the bullet read exactly as agreed, once, and that the older forms are gone. Nothing else in the block changes.

Digest before: `sha256:f66805a39d03bbb6dc7635763719a00cbac7f75069b6baa7eb153a26fcc927f0`. Digest after: `sha256:063a359b2e4a0d7a396f5704415f0580ff40bf9840c9202c94b821de711801ac`.
