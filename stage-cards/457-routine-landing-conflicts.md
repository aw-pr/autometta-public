# Stage card 457: A routine landing conflict no longer stops the night

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/457-routine-landing-conflicts
- **Source:** Backlog after the 24 December cutover. The operator chose "Owed work + 1ac0" on 24 December 2026, and had said that day: "it seems silly t break a run when i normally just go with the recomendation".
- **Proposal:** P-20261224-1ac0
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 456-answers-from-another-chat
- **Scope:** skills/yolo/SKILL.md, scripts/routine-landing-conflicts-contract-smoke.sh, scripts/yolo-start-checks-contract-smoke.sh, stage-cards/271-yolo-start-checks.md, scripts/answers-from-another-chat-contract-smoke.sh, stage-cards/456-answers-from-another-chat.md
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 places agreed wording against a frozen test. Opus 5.6 reads it from the other family for conflicts with the rest of the skill. No Check needs the process table, a socket or the network.
- **Open decisions:** (1) Final yes to the default, word for word as in Deliverables 1 to 3? In short: the start prompt asks, with yes filled in. On a yes the chat may resolve a conflict alone when it lies only in the stage card's recovery record or `memory/facts.jsonl`, no other path overlaps, and a fresh independent verifier passes the result. Everything else parks. Recommended: yes. (2) May the chat start that verifier itself, outside the tick, at most twice for one landing, and only when `scripts/readiness-headroom.sh` shows room for the card's Spend basis? The tick has no route that verifies a completed stage again, so without this the permission cannot be used. The repo's token cap does not count these sessions, so the chat adds them to the estimate itself. Recommended: yes. (3) If the operator leaves without answering the start questions, conflicts park as they do today. Is that right? Recommended: yes. The hard stop and two docs say that the start prompt must allow it, and nobody has then seen the question. A yes here instead would mean amending that hard stop, its frozen hash, `docs/dispatch-contract.md` and `docs/tick-loop.md`. (4) May card 271's frozen test take the new `NEVER_SHA` under Amendment? Recommended: yes.
- **Cold read:** GPT-6.1 Sol, 24 December 2026, read-only at `0fa43868`. Folded in by the commit titled `card(457): fold in the cold read`: leaving without an answer now parks conflicts, two verifiers are the limit for one landing, their spend is bounded before they start, and the scope comparison is given as commands.

## Surfacing concern

**P-20261224-1ac0.** On promo-flow, stage 126 passed its verifier at 01:27Z on 24 December. The run branch and `dev` conflicted only in the stage's own card, where `dev` held two more recovery entries. The skill parks every conflict unless the start prompt allows resolving it, and the prompt never asks. The run waited until 07:18Z for the operator, who accepted the chat's recommendation. Stages 127 and 128 waited with it (`20261223T2014Z-promo-flow#19` to `#22`).

The rule it parked on also asks for "a fresh verifier PASS" and gives no way to get one. `reassess` refuses a stage that is not failed or stalled, and `spawn-verifier.sh` writes to the path that holds the recorded PASS. On promo-flow the chat started a separate review session by hand once the operator had agreed.

## Objective

A conflict in the harness's own records is resolved overnight behind a fresh independent PASS. Every other conflict still waits for the operator.

## Inputs (read these in your own context)

- `scripts/routine-landing-conflicts-contract-smoke.sh` (frozen). Read it first.
- `skills/yolo/SKILL.md`
- `scripts/yolo-start-checks-contract-smoke.sh`: `check_scope`.
- `CLAUDE.md`: "Manual orchestrator dispatch pattern".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

The wording is what the operator is asked to agree, so place it word for word. Line wrapping is free.

1. `skills/yolo/SKILL.md`, "Before the operator leaves", step 2: a new start question before "Stop time":

```text
   - **Routine landing conflicts:** default yes: you may resolve one alone
     within the limits under Landing conflicts, behind a fresh independent
     PASS. A no parks every conflict, and so does leaving without an answer.
```

2. "Run yolo, I'm off", at the end of the first paragraph: `Park every landing conflict, because no start prompt allowed resolving one.`
3. A new section `## Landing conflicts`, just before "Parking an open fix loop". Card 277's test keeps that section directly before "Session holds":

```text
If the operator accepted routine landing conflicts at the start prompt, you
may resolve one alone when all of these hold. Otherwise park it.

- Every conflicting line is one the harness writes for its own record: a
  `## Recovery log` entry or the `Recovery attempt` line in the stage's own
  card, or a line added to `memory/facts.jsonl`.
- The rest of that card is the same on both sides, its criteria and
  `Assertions digest` included.
- No other path overlaps, as the Awaiting integration row defines it. A
  conflict or overlap in source, a test, a frozen block or any other file
  always parks.

Then, logging each step:

1. Record the base branch's tip as `$base` and the verified run tip as
   `$run`. In a detached throwaway worktree on `$base`, run
   `git merge --no-ff --no-commit "$run"`. Keep every recovery entry and fact
   from both sides once, and the higher attempt number. Change nothing else.
   Commit the result there and record it as `$candidate`.
2. Show that you changed nothing else. Take Git's own merge with
   `tree=$(git merge-tree --write-tree "$base" "$run" | head -n 1)`, which
   reports the conflict and still prints a tree.
   `git diff --name-only "$tree" "$candidate"` must name only the files that
   conflicted.
3. Bound the spend before you start a verifier. Run
   `scripts/readiness-headroom.sh <repo> CARD BATCH 0`. CARD is the card's
   `Spend basis` in tokens. BATCH adds the `Spend basis` of every stage in
   flight and the tokens of every verifier you started this way today, which
   the repo's token cap does not count. Log the output. A card with no
   figure, a nonzero exit or any shortfall parks the landing. So does a halt,
   pause or hold in force, or a session at its ceiling.
4. Start one fresh verifier on `$candidate`, with the card's verifier
   identity and effort, by the manual dispatch pattern in Autometta's
   `CLAUDE.md`. Do not use `scripts/spawn-verifier.sh`, which would overwrite
   the recorded PASS. Register it with the card's verifier wall-clock and
   stop it by its process id when that runs out. Log its tokens and keep its
   verdict under `state/uat/<stage>/`.
5. Give it `$base`, `$run` and `$candidate`. It runs the card's Checks, judges
   every criterion and repeats step 2. For a scope criterion it uses
   `git diff --name-only "$base" "$candidate"` in place of the card's own
   diff, since the card's dispatch base would also show what others landed.
6. On a PASS, move the base branch to `$candidate` with
   `git merge --ff-only`, then run `merge-awaiting` to record the landing.

If the base branch is no longer at `$base` when the PASS arrives, that PASS
does not carry over. Test the conditions again and repeat the steps once,
with a second and last verifier. Two verifiers are the limit for one landing.
A FAIL, a missing verdict or a base branch that moves again parks it. Name
every conflict you resolved in the hand-back.
```

4. "Hard stops", the bullet on queueing and dispatch becomes

```text
- queue a card the operator did not queue, or dispatch outside the tick,
  except a verifier that Landing conflicts allows, at most two per landing;
```

5. `scripts/yolo-start-checks-contract-smoke.sh`: the amendment below.
6. `stage-cards/271-yolo-start-checks.md`: set the `Assertions digest` line to the digest after. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line, and this text word for word:

```text
Card 457 (P-20261224-1ac0) changes one bullet of the Never list in Hard stops of `skills/yolo/SKILL.md`, which this card's `scope_unchanged` case pins by hash: a verifier that Landing conflicts allows, at most two per landing, is now an exception to dispatching outside the tick. `NEVER_SHA` takes the hash of the new text. The case still proves that the list does not change unnoticed. Nothing else in the block changes.

Digest before: `sha256:d16b594583e8fabae4c8cc4a8b7a93f21f2f612b8e229de34bd5045cbad2ef31`. Digest after: `sha256:402b581ec1eef2f7a98a9af2208d1d7e0e36439c0d0a1f1e21bfb6cb76e55723`.
```

### Amendment

The worker may edit card 271's frozen block for this and nothing else.

| Item | Value |
| --- | --- |
| Earlier card and test | Card 271, `scripts/yolo-start-checks-contract-smoke.sh`, case `scope_unchanged` |
| Digest before | `sha256:d16b594583e8fabae4c8cc4a8b7a93f21f2f612b8e229de34bd5045cbad2ef31` |
| Digest after | `sha256:402b581ec1eef2f7a98a9af2208d1d7e0e36439c0d0a1f1e21bfb6cb76e55723` |
| Moves | `NEVER_SHA`. Old: `0c69009210777cb9f2fa54015bc7ad925aa525d8831df3d21aaea76ace2c4c5a`. New: `16e2ec95b29b6a924e7c09f097fda30139da61ae600d8ebc60f79680d98cccce` |
| Carried forward | Every other line of the block |

### What the steps compare

`$base` is the base branch's tip, `$run` the verified run tip and `$candidate` the resolved commit.

| Command | Must show |
| --- | --- |
| `git diff --name-only "$tree" "$candidate"`, `$tree` being Git's own merge of the two tips | Only the files that conflicted, so nothing else was touched by hand |
| `git diff --name-only "$base" "$candidate"` | What this landing brings to the base branch. Scope criteria are judged on it |

The author ran both in a throwaway repository. With a conflict in the card, a union-merged ledger and one file that both sides had changed alike, the first named the card alone and the second left out what the base already had. A later hand edit to a source file appeared in the first.

## Constraints

- The Never bullet on resolving a landing conflict stays as it is: an accepted start question is the start prompt allowing it, and without one every conflict parks. `docs/dispatch-contract.md` and `docs/tick-loop.md` say the same and stay true.
- The Awaiting integration row stays as card 456 leaves it.
- Card 456 and its test are in Scope only because strict lint treats a test that names card 271's old digest as a pin. That test follows card 271's chain of amendments, so neither file changes.
- Every other line of the skill stays as it is. No script, schema or gate changes.

## Checks

- red: bash scripts/routine-landing-conflicts-contract-smoke.sh
- red/green after 456-answers-from-another-chat: bash scripts/answers-from-another-chat-contract-smoke.sh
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

1. **The operator is asked, with a default of yes, and leaving without an answer parks (P-20261224-1ac0).** `question` and `operator_gone`.
2. **The limits, the fresh PASS, the two-verifier limit and the spend check are stated.** `landing` and `hard_stop`.
3. **The amendment is the one named.** `owners`: card 271's block has the digest after, its card declares it and carries this note after card 456's, and the rest of that card is as it was. The verifier confirms that only `NEVER_SHA` moved in the block.
4. **Neighbours stay green.** Checks 2 to 18.
5. **It reads as one skill, and the steps exist.** The verifier reads the new passages beside "Standing authority", "Deciding alone" and "Hard stops", and names any sentence there that now says the opposite. It confirms in `pc_merge_awaiting_candidate` and `pc_merge_clean` in `scripts/phat-controller.sh` that `merge-awaiting` records a run tip the base already contains. It confirms that `scripts/readiness-headroom.sh` takes the arguments in step 3 and reports the shortfalls. A contradiction, or a step the code refuses, fails the stage.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed, and in the skill only the passages under Deliverables.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/routine-landing-conflicts-contract-smoke.sh`
- **Assertions digest:** `sha256:e3c1fbb8c0ef2aeab75fb7b0452516d66261ceb4a521aa1ef45fc37fa0260997`
- **Oracle proof:** Red was proved on the base `f0ee1f6e` without card 456, exit 1. First failing assertion: `question: skills/yolo/SKILL.md, Before the operator leaves: want once, found 0`. `operator_gone`, `landing`, `hard_stop` and `owners` are red as well. The same five are red on a stand-in for card 456 alone, so none of them depends on it for its red. Positive control: all five pass with this card's stand-in on top. Twelve altered stand-ins, at least one for each case, turned only their named case red. Checks 3 to 18 exit 0 on the base and on the stand-in. So do 26 further smokes that read a skill, a card or every smoke, run on the base and on the stand-in for cards 456 to 458 together. The other smokes that strict lint names as neighbours are left out because a search found no read of a changed file in them. A first draft put the new section before "Session holds" and turned card 277's test red, which is why Deliverable 3 names the place. Logs are author scratch, not committed: `mut.py`, `final.log`.
- **Residual risk:** The test compares the agreed text, so a later card that rewords it must amend it. The tokens of the extra verifiers reach the run log, not the cost ledger. The spend check is an estimate made before the start, and the wall-clock is the only stop on a session once it runs. No test runs the whole workflow. Card 448 keeps the recovery log whole at landing, which should make this conflict rarer.
- **Preparation receipt:** Harness card. Seats checked, claims closed, base red and stand-in green recorded, mutants run, neighbouring smokes rehearsed on the stand-in. The cold read and usage are the parent's.

## Out of scope

A controller verb that builds and verifies the resolved tree, which would be the better home for these steps. The same permission for a fleet chat: `skills/watch-the-watchers/SKILL.md` keeps its own rule. `docs/dispatch-contract.md` and `docs/tick-loop.md`, whose sentence on landing conflicts stays true. A general grant for mechanical merges (P-20261122-abed).

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair, from 2.25M measured for card 414 (skill wording, same pairing). Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats run the Checks with `scripts/run-checks.sh --out FILE CARD`, FILE outside the deliverables, and repeat the same call while it exits 3. Record revision, command, exit and the printed result line for each. Colours in Checks describe the base; the candidate must exit 0 on all 18. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test other than a named amendment, or a change outside the claimed files fails acceptance.

## Family-specific notes

None.
