# Stage card 479: An attending chat may fix card wording when the operator allows it at the start

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/479-yolo-card-wording-permission
- **Source:** Weekly review, 27 December 2026.
- **Proposal:** P-20261122-abed
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 477-session-rules-need-a-window
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Bounded wording with exact agreed lines and a frozen test, read for meaning by the other family. A cheaper coding tier would do the edit; the operator asked for the stronger models while quota is plentiful (P-20261222-7aa8) and approved this pairing, which answers the frontier-tier note.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at cd28daea; one blocking finding, a case name in criterion 1, corrected
- **Scope:** skills/yolo/SKILL.md, scripts/yolo-card-wording-permission-contract-smoke.sh, scripts/yolo-start-checks-contract-smoke.sh, scripts/answers-from-another-chat-contract-smoke.sh, stage-cards/271-yolo-start-checks.md, stage-cards/456-answers-from-another-chat.md, scripts/routine-landing-conflicts-contract-smoke.sh, stage-cards/457-routine-landing-conflicts.md

## Surfacing concern

An unattended chat parks every card defect, a stale path or command included. On an emergence-viewer run the operator widened the authority by hand so that wording wrong about the code could be corrected (run log `20261122T1658Z-emergence-viewer`, entry 3). The operator approved on 27 December the card-wording half of P-20261122-abed, as a yolo start-prompt permission that is off by default. The merge half is settled by card 457.

## Objective

The yolo skill offers a start-prompt permission, default no, to correct card wording that is wrong about the code, and never criteria, thresholds or frozen tests.

## Inputs (read these in your own context)

- `skills/yolo/SKILL.md`
- `scripts/yolo-card-wording-permission-contract-smoke.sh`: the frozen test. Read it, do not edit it.
- `scripts/yolo-start-checks-contract-smoke.sh` and `scripts/answers-from-another-chat-contract-smoke.sh`: amend only as under Frozen test amendments.
- `stage-cards/271-yolo-start-checks.md` and `stage-cards/456-answers-from-another-chat.md`
- `scripts/routine-landing-conflicts-contract-smoke.sh`: read only.

## Deliverables

1. `skills/yolo/SKILL.md`, step 2 of Before the operator leaves: one start question, **Card wording fixes**, default no. A yes lets the chat correct a path or command that is wrong about the code, never criteria, thresholds or a frozen test.
2. The same file, Run yolo, I'm off: an unanswered start gives no permission for card wording fixes; park each one.
3. The same file, a new section `## Card wording fixes` directly before Landing conflicts, saying:
   - Fix only if the operator answered yes at the start prompt. A later message, the fleet chat or a relayed answer grants nothing.
   - It covers a stale path or command, a preflight that cannot pass as written and wording that contradicts landed code.
   - Never change the objective, acceptance criteria, thresholds, a frozen block or its digest, Path claims or a Check's expected colour, and never add or drop a Check. Park those.
   - In doubt whether the card or the code is wrong, park.
   - For each fix: log the old and new text with the file and line as evidence, make its own commit, run `scripts/card-lint.sh --strict`, requeue with `--keep-budget`, leave a card with an open fix loop alone, never use `approve-amendment` for it, and list it at hand-back. It lifts no cap, gate or attempt ceiling.
4. The same file, Deciding alone: the Card defect row becomes exactly this line.

```text
| Card defect, or a contract that contradicts a criterion | Park. Append `propose-amendment`; never apply it, unless the operator's own answer says so (see An answer given in another chat). A wording fix the start prompt allowed is made as Card wording fixes says. |
```

5. The same file, Hard stops: the first bullet of the Never list becomes exactly this.

```text
- edit a card's objective, criteria, specification or thresholds, or change
  what a frozen oracle accepts, unless the operator's own answer to that
  parked question says so (see An answer given in another chat). A wording
  correction that Card wording fixes allows, by a yes at the start prompt, is
  the one other exception and reaches no criterion, threshold or frozen test;
```

6. The two amendments below.

## Frozen test amendments

The operator said in the parent chat of this batch: "yes you can change any frozen tests as you see fir in this run." Two frozen tests compare the passages that deliverables 4 and 5 change. Without the change they would refuse the approved permission. Change only what is listed. The date in both note headings, 27 December 2026, is the day the operator approved the amendment: keep it even if the card lands later.

**Card 271, `scripts/yolo-start-checks-contract-smoke.sh`, case `scope_unchanged`.** Old expectation: the table and the Never list hash to the values card 457 left. New expectation: they hash to the text in deliverables 4 and 5.

- `DECIDING_ROWS_SHA`: `5ea5c411ef8395d9d3a7f8d3d54b7cdbc89651d6482e9d08224df959f8e396a0` becomes `c0f9f56e291b9599eff766e02aa5c33aa8cab20fbd70ab875e900abbe5d3aef3`
- `NEVER_SHA`: `16e2ec95b29b6a924e7c09f097fda30139da61ae600d8ebc60f79680d98cccce` becomes `b83856db661f606282320fcc0f317dd8e09898bb1948ee9f7fa6a60664b5b58a`
- Test digest: `sha256:402b581ec1eef2f7a98a9af2208d1d7e0e36439c0d0a1f1e21bfb6cb76e55723` becomes `sha256:325d32b1cbc5665d701530a14127fd8bdbc5ba976331999f5749c94bd36192b0`
- Still proves: neither the table nor the list changes unnoticed.

In `stage-cards/271-yolo-start-checks.md`, set `Assertions digest` to the new digest and append this, after a blank line:

```text
## Amendment, 27 December 2026

Card 479 (P-20261122-abed) changes two passages of `skills/yolo/SKILL.md` that this card's `scope_unchanged` case pins by hash: the Card defect row of the table in Deciding alone and the first bullet of the Never list in Hard stops, for a card wording fix the operator allows at the start prompt. `DECIDING_ROWS_SHA` and `NEVER_SHA` take the hashes of the new text. The case still proves that neither the table nor the list changes unnoticed. Nothing else in the block changes.

Digest before: `sha256:402b581ec1eef2f7a98a9af2208d1d7e0e36439c0d0a1f1e21bfb6cb76e55723`. Digest after: `sha256:325d32b1cbc5665d701530a14127fd8bdbc5ba976331999f5749c94bd36192b0`.
```

**Card 456, `scripts/answers-from-another-chat-contract-smoke.sh`, cases `defect_row` and `hard_stop`.** Old expectation: the row and bullet as card 456 agreed them. New expectation: deliverables 4 and 5, word for word. `DEFECT` takes the line in deliverable 4 and `STOP` the bullet in deliverable 5, each inside the existing quotes.

- Test digest: `sha256:f66805a39d03bbb6dc7635763719a00cbac7f75069b6baa7eb153a26fcc927f0` becomes `sha256:063a359b2e4a0d7a396f5704415f0580ff40bf9840c9202c94b821de711801ac`
- Still proves: the row and bullet read exactly as agreed, once, and the older forms are gone.

In `stage-cards/456-answers-from-another-chat.md`, set `Assertions digest` to the new digest and append this, after a blank line:

```text
## Amendment, 27 December 2026

Card 479 (P-20261122-abed) changes the text that this card's `defect_row` and `hard_stop` cases compare word for word. `DEFECT` and `STOP` take the new text. The cases still prove that the row and the bullet read exactly as agreed, once, and that the older forms are gone. Nothing else in the block changes.

Digest before: `sha256:f66805a39d03bbb6dc7635763719a00cbac7f75069b6baa7eb153a26fcc927f0`. Digest after: `sha256:063a359b2e4a0d7a396f5704415f0580ff40bf9840c9202c94b821de711801ac`.
```

## Constraints

- Change only the files on the Scope line. `scripts/routine-landing-conflicts-contract-smoke.sh` and card 457 are claimed only because that smoke pins card 271's digest chain. Its `owners` case accepts a further link, so neither file changes.
- The default is no. Nothing lets a chat infer, renew or widen the permission.
- The permission covers wording only. It never reaches a criterion, threshold, frozen test, cap, gate, lease, push verdict or landing conflict.
- Leave the Standing authority bullets, the Halts table, every other row and Never bullet, Landing conflicts and An answer given in another chat unchanged.
- Add at most 40 lines to the skill. No proposal ids or card numbers in the added prose.
- Prose in British English, with no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/yolo-card-wording-permission-contract-smoke.sh
- red/green after 477-session-rules-need-a-window: bash scripts/session-rules-need-a-window-contract-smoke.sh
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/answers-from-another-chat-contract-smoke.sh
- green: bash scripts/routine-landing-conflicts-contract-smoke.sh
- green: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh
- green: bash scripts/yolo-park-card-defect-contract-smoke.sh
- green: bash scripts/questions-go-up-to-the-fleet-chat-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh

## Acceptance criteria

The verifier judges each; both seats run the named commands and every Check, and observe exit 0 on the candidate.

1. `bash scripts/yolo-card-wording-permission-contract-smoke.sh start_question` and `unanswered_means_no`. Read them against deliverables 1 and 2: the default is no on both routes.
2. Case `only_from_start_prompt`. Read the diff: no other route gives the permission.
3. Cases `what_it_covers`, `what_it_never_touches` and `doubt_parks`. Read each against deliverable 3 and reject any sentence that widens it.
4. Case `how_it_is_done`, read against the last item of deliverable 3.
5. Cases `defect_row` and `never_bullet`. Compare both passages with deliverables 4 and 5.
6. Case `owners`. Compare the two earlier smokes and cards with Frozen test amendments: nothing else in them changed.
7. Case `kept`, and the verifier confirms the Constraints. The candidate's changes are the working tree against the commit the run worktree sits on, new files included (`git diff --name-only HEAD` with `git status --short --untracked-files=all`), and name only files on the Scope line.

## Contract test

- **Test file:** `scripts/yolo-card-wording-permission-contract-smoke.sh`
- **Assertions digest:** `sha256:b9a2a4f3526ec2368c9c800333e66f26aa9d786118a83220ff4a589a67ca5d02`
- **Oracle proof:** At base `8aa16f45` the test exits 1. The first failing assertion is `start_question`; every other case but `kept` fails at its own assertion, `owners` on the unamended digest, and `kept` passes as the control. A scratch stand-in with the 477 wording, this card's wording and both amendments passes every case, and the three amended or pinned contracts (271, 456, 457) pass there. Twelve mutants, each removing one rule or record, turn only the matching case red. Author scratch, not committed: `apply479.py`, `cards479.py`, `mutants479only.py`.
- **Neighbour checks left out:** the other smokes that read `skills/yolo/SKILL.md` ran in the regression rehearsal on a stand-in, so they are left out of Checks. The smokes lint lists that do not read it are left out as unaffected.
- **Residual risk:** The new section is checked for its elements, not its meaning, so the verifier reads it.
- **Preparation receipt:** Harness card. Proposal, approval and run log read, pinned passages traced to cards 271 and 456, base red, stand-in, mutants, regression rehearsal, strict lint and card-test.

## Out of scope

- Merge conflict authority, the escalations and watch-the-watchers skills, and every script other than the three smokes on the Scope line.
- Any change to what a referee or `Amendment authority` may do.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair. Card 457, the nearest comparable authority change, took 2.4M. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD` from the checkout root, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3, with FILE outside the deliverables. Colours describe the base; require exit 0 on the candidate. Return the revision, the runner's result for each Check and the changed files. The verifier checks the three frozen digests and reads the full diff. Missing evidence, a changed frozen block outside the listed amendments or a change outside Scope fails acceptance.

## Family-specific notes

None. The tests read repository files. They need no network, provider or process table.
