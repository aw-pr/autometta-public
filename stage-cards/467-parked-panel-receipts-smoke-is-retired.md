# Stage card 467: The frozen smoke of parked card 193 is retired

## Metadata

- **Authored:** 2026-12-25
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/467-parked-panel-receipts-smoke-is-retired
- **Source:** Backlog after the 24 December cutover. The operator approved this on 25 December 2026 at 08:57 UTC, in a question dialog in the carding chat (Claude session 3aab9da0), by choosing the option "Cards + retire 193's (Recommended)", described there as: "Run cards 461, 465 and 466 as written, and add one small card that retires parked card 193's smoke the same way card 461 retires the smokes of parked cards 185 and 191."
- **Capabilities:** testing
- **Path claims:** scripts/panel-receipts-contract-smoke.sh, stage-cards/193-panel-lesson-receipts.md, scripts/parked-panel-receipts-smoke-is-retired-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for one deletion and one note. Opus 5.6 judges it from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 25 December 2026, read-only at `079250ba`. No blocking finding. It noted that `record` checks selected phrases only, so the Dispatch envelope now tells the verifier to compare the whole note; folded in by the commit that adds this line. It ran no Checks, and could not verify the operator approval, the preserved attempts or the author's scratch logs from its checkout.

## Surfacing concern

`scripts/panel-receipts-contract-smoke.sh` is the frozen test of card 193, which was to record a lesson exposure for each panel member. The card was parked in November after three failed attempts. The smoke passes on all three of its preserved candidates, but verification failed each of them on other cases and none landed. It exits 1 on every landed revision sampled, eight in all: `8a5bb5e7`, `7e2ac418`, `7fbf6d8b`, `37689355`, `f1f9bb16`, `f6d1a5e7`, `eec025a9` and `f0ee1f6e`. Each stops at the same assertion, `before consumption, want exposures for members 1 (Sonnet) and 2 (Codex) only`, because panels write no receipts.

Later cards keep excluding it from their Checks and explaining it again. Card 461 retires the smokes of parked cards 185 and 191 for the same reason.

## Objective

The test of the parked design is gone, and card 193 says why and how it comes back.

## Inputs (read these in your own context)

- `scripts/parked-panel-receipts-smoke-is-retired-contract-smoke.sh` (frozen). Read it first.
- `stage-cards/193-panel-lesson-receipts.md`: Contract test and Final disposition.
- `stage-cards/183-commit-run-summary.md`, the last section: the form this repo uses to retire a frozen test.
- `docs/learning-log.md`, "Lesson outcomes": what panels do today.

## Deliverables

1. Delete `scripts/panel-receipts-contract-smoke.sh`.
2. After the last line of `stage-cards/193-panel-lesson-receipts.md` leave one blank line and add one last section, `## Retired contract test, 25 December 2026`. It says each of these:

   - The card was parked after three failed attempts and never landed. Its last attempt, on which this smoke passed and verification failed, is `c97ee69b06f72c7c4302a12586cbf11273c2d3c4` on `refs/heads/wip/193-panel-lesson-receipts-attempt-3` in the operator's main checkout. Card 467 deleted `scripts/panel-receipts-contract-smoke.sh`.
   - The operator approved this on 25 December 2026 by choosing the option "Cards + retire 193's (Recommended)", described as: "Run cards 461, 465 and 466 as written, and add one small card that retires parked card 193's smoke the same way card 461 retires the smokes of parked cards 185 and 191."
   - What did land: `192-lesson-receipts-core` records receipts for ordinary workers and verifiers, and `385-receipt-handover-never-waits` removed the waits from their hand-over. `scripts/lesson-receipts-panel-smoke.sh` checks that a panel launch, a read-only panel and a panel dry run write no receipts.
   - Nothing took over the rest: no panel member's exposure is recorded, no panel verdict is joined to a member or to the worker it verified, and a member's `USED-LESSON:` line is ignored.
   - To take the card up again, restore the test from `git show f0ee1f6e:scripts/panel-receipts-contract-smoke.sh`, which matches the digest above, or freeze a new one that injects the delays, as the Final disposition recommends. Either way `scripts/lesson-receipts-panel-smoke.sh` has to change with it, because it asserts the opposite.
   - Landed cards `198-verdict-failure-class`, `205-tier-checks`, `234-verifier-prompt-wording`, `268-lesson-lookup-and-ledger-guard` and `270-verifier-launch-hygiene` tell a verifier to run this smoke and confirm it still fails as it did on the base. A rerun of those criteria leaves it out.
   - The Test file and digest above describe the test as it was written.

   The preserved commit is in that checkout, not on the private remote, so do not expect to open it from the run worktree. The author ran the smoke on all three attempts on 25 December 2026.

## Constraints

- Nothing above the new section of card 193 changes. The card stays parked, and no stage row is edited.
- Dated records that name the smoke stay as they are: `docs/`, `HANDOFF.md`, `memory/` and every other card.
- No other script, test, skill or template changes.

## Checks

- red: bash scripts/parked-panel-receipts-smoke-is-retired-contract-smoke.sh
- green: bash scripts/parked-panel-receipts-smoke-is-retired-contract-smoke.sh history
- green: bash scripts/parked-panel-receipts-smoke-is-retired-contract-smoke.sh replaced
- green: bash scripts/lesson-receipts-panel-smoke.sh
- green: bash scripts/lesson-receipts-core-contract-smoke.sh
- green: bash scripts/receipt-handover-never-waits-contract-smoke.sh
- green: bash scripts/check-contract-test-gate.sh --verify-card stage-cards/467-parked-panel-receipts-smoke-is-retired.md

## Acceptance criteria

Each Check exits 0 after the change. Named cases belong to Check 1.

1. **The test is gone.** `gone`: the file is deleted, and nothing under `scripts/`, `bin/`, `skills/`, `templates/` or `tests/` names it, except this card's own frozen test, which has to.
2. **The record says why, and how it comes back.** `record`. The verifier reads the note against Deliverable 2, the Source line and card 193's own record.
3. **History stands.** Check 2: card 193 still begins with every byte it had at `f0ee1f6e`, and only one blank line and the note follow.
4. **What did land is there and works.** Checks 3, 4, 5 and 6.
5. **The gate accepts the deletion.** Check 7 is green, and the verifier also runs it with `--base <dispatch-base-sha>` added, which exits 0.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/parked-panel-receipts-smoke-is-retired-contract-smoke.sh`
- **Assertions digest:** `sha256:d9a6b7e9a5e2e77b3d814b6ce09e7cf6af110e7bc0a3062ff73b8eb1c15c9721`
- **Oracle proof:** At `f0ee1f6e`, with this card's own files added, Check 1 exits 1. First failure, `gone: scripts/panel-receipts-contract-smoke.sh is still there`. `record` is red too. `history` and `replaced` are controls and pass. All four pass on a disposable stand-in, on the host and in the Codex sandbox. The stand-in's note holds the wording of Deliverable 2 as written. Thirty-two altered stand-ins each turned their named case red (`mut467.log`). The gate passes on the stand-in with the deletion uncommitted, and with it committed and `--base` given, because it inspects no deleted file. The runs of the retired smoke on landed revisions and on card 193's three attempts are in `hist467.log`. The logs are author scratch, not committed.
- **Regression list:** No test names the retired smoke, apart from this card's own. Fourteen that read the whole set of smokes or the gate, or drive lesson receipts, exit 0 on the stand-in (`reg467.tsv`, author scratch). With card 461's stand-in applied to the same tree, both cards' tests pass.
- **Residual risk:** The `record` case looks for names and phrases. Whether the note is true is the verifier's reading under criterion 2.
- **Preparation receipt:** Harness card. No Check needs the network. Usage recorded by the parent.

## Out of scope

- Building any part of card 193, closing any gap named in Deliverable 2, or removing the preserved branches.
- The smokes of cards 185 and 191, which card 461 retires. The two cards share no file and can land in either order.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair. The same work on card 446, one deletion and one note, measured 1,290,802 tokens. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

The worker and the verifier each run the Checks with `scripts/run-checks.sh --out FILE stage-cards/467-parked-panel-receipts-smoke-is-retired.md`, FILE outside the deliverables, and repeat the same call while it exits 3. Record the revision and, for each Check, the command, exit and result line. The verifier checks the frozen digest and the diff independently, and compares the retirement note on card 193 with Deliverable 2 in full, statement by statement, because the `record` case checks selected phrases only. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash, Git and jq on macOS.
