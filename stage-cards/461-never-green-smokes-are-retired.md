# Stage card 461: Two frozen smokes that never passed are retired

## Metadata

- **Authored:** 2026-12-24
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/461-never-green-smokes-are-retired
- **Source:** Backlog after the 24 December cutover. The operator's words that approve the retirement go here when they are given.
- **Capabilities:** testing
- **Path claims:** scripts/shared-preflight-contract-smoke.sh, scripts/card-check-contract-smoke.sh, stage-cards/185-shared-card-preflight.md, stage-cards/191-one-card-check-at-lint-and-queue.md, stage-cards/225-card-lint-gaps.md, scripts/never-green-smokes-are-retired-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** medium
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for two deletions and three notes. Opus 5.6 judges it from the other family.
- **Open decisions:** needs operator: retire two never-green frozen smokes. (1) Neither exits 0 on any revision tried, ten in all, from the commits that froze them (`dca709dd`, `995d5a98`) to `f0ee1f6e`. (2) Their cards, 185 and 191, were each parked after three failed attempts and never landed. (3) The operator rejected the proposals behind them, P-20261125-f01a and P-20261125-f756, on 3 December 2026. Recommendation: retire both.
- **Cold read:** pending, parent

## Surfacing concern

`scripts/shared-preflight-contract-smoke.sh` is the frozen test of card 185, and `scripts/card-check-contract-smoke.sh` of card 191, which superseded it. Both cards were parked in November and their work never landed, so both smokes have been red ever since. Baselines from 8 December on list them, and card 359 left them to the operator. Batch briefs have since called them repaired, and authors keep explaining them again.

The first wants lint to refuse a card on its prose, which card 191 made advisory on purpose. The second wants one shared check at lint and at queue insertion, and an `Evidence capture` line. The ledger records the rejection as "superseded by card-test and the prep meter".

Card 225 landed with the second as Check 3, declared red, and named both in its criterion 2.

## Objective

The two tests of parked designs are gone, and the cards that name them as their test or their Check say so.

## Inputs (read these in your own context)

- `scripts/never-green-smokes-are-retired-contract-smoke.sh` (frozen). Read it first.
- `stage-cards/185-shared-card-preflight.md` and `stage-cards/191-one-card-check-at-lint-and-queue.md`: Final disposition.
- `stage-cards/225-card-lint-gaps.md`: Checks, criterion 2 and row A15.
- `stage-cards/183-commit-run-summary.md`, the last section: the form this repo uses to retire a frozen test.

## Deliverables

1. Delete `scripts/shared-preflight-contract-smoke.sh` and `scripts/card-check-contract-smoke.sh`.
2. Three notes. After the last line of each card leave one blank line and add one last section, `## Retired contract test, 24 December 2026`:

| Card | The note says |
| --- | --- |
| `stage-cards/185-shared-card-preflight.md` | The card was parked after three failed attempts and never landed; its last attempt is preserved at `628bbe9261eccca0c1c001ddfa1027c6275df3b2`. `191-one-card-check-at-lint-and-queue` superseded it and did not land either. The operator rejected P-20261125-f01a and P-20261125-f756 on 3 December 2026. Card 461 deleted `scripts/shared-preflight-contract-smoke.sh`. |
| `stage-cards/191-one-card-check-at-lint-and-queue.md` | The card was parked after three failed attempts and never landed; its last attempt is preserved at `303c030071ca71553f986b448b452f5cfc911bbf`. The operator rejected P-20261125-f756 on 3 December 2026. Card 461 deleted `scripts/card-check-contract-smoke.sh`. |
| `stage-cards/225-card-lint-gaps.md` | Card 461 deleted `scripts/card-check-contract-smoke.sh`, which is Check 3 here, and `scripts/shared-preflight-contract-smoke.sh`. Criterion 2 names both. Both were red when this card landed, and the cards that own them never landed. |

3. The notes on cards 185 and 191 also quote the operator's approval from the Source line, and say:
   - what took over: `222-card-test` replays a card's Checks and runs the contract gate before a card is queued, and `225-card-lint-gaps` makes strict lint refuse a card with both Gate and Depends on;
   - what nothing took over, on card 191: `scripts/add-stage.sh` still admits a card with a stale digest, two digest lines, a test owned by another card or a missing test, which strict lint and the contract gate refuse. Strict lint still accepts a digest with prose before it, which the contract gate refuses. There is no `Evidence capture` line;
   - that the Test file and digest above describe the test as it was written.

## Constraints

- Nothing above the new section of each card changes. Cards 185 and 191 stay parked, and no stage row is edited.
- Dated records that name either smoke stay as they are: `docs/reviews/`, `HANDOFF.md`, `memory/` and every other card.
- No other script, test, skill or template changes.

## Checks

- red: bash scripts/never-green-smokes-are-retired-contract-smoke.sh
- green: bash scripts/never-green-smokes-are-retired-contract-smoke.sh history
- green: bash scripts/never-green-smokes-are-retired-contract-smoke.sh replaced
- green: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/check-contract-test-gate.sh --verify-card stage-cards/461-never-green-smokes-are-retired.md

## Acceptance criteria

Each Check exits 0 after the change. Named cases belong to Check 1.

1. **Both tests are gone.** `gone`: the files are deleted, and nothing under `scripts/`, `bin/`, `skills/`, `templates/` or `tests/` names them, except this card's own frozen test, which has to.
2. **The record says why.** `record`. The verifier reads the three notes against Deliverables 2 and 3, the Source line and each card's own record.
3. **History stands.** Check 2: every byte of the three cards above the notes is unchanged, but for the one blank line before each.
4. **What took over is there and works.** Checks 3, 4 and 5.
5. **The gate accepts the deletions.** Check 6 is green, and the verifier also runs it with `--base <dispatch-base-sha>` added, which exits 0.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/never-green-smokes-are-retired-contract-smoke.sh`
- **Assertions digest:** `sha256:730d7c67ad324901e23fa7e2644eb314f18c8bbaf72363d7f79c06c58ace7639`
- **Oracle proof:** At `f0ee1f6e`, with this card's own files added, Check 1 exits 1. First failure, `gone: scripts/shared-preflight-contract-smoke.sh is still there`. `record` is red too. `history` and `replaced` are controls and pass. All four pass on a disposable stand-in, on the host and in the Codex sandbox. Forty-seven altered stand-ins each turned their named case red. The gate passes on the stand-in with the deletions uncommitted, and with them committed and `--base` given, because it inspects no deleted file. The logs are author scratch, not committed.
- **Regression list:** No test names either retired smoke, apart from this card's own. Ten that read the whole set of smokes or the gate, among them the two earlier retirements' tests, exit 0 on the stand-in (`reg461.tsv`, author scratch).
- **Residual risk:** The `record` case looks for names and phrases. Whether a note is true is the verifier's reading under criterion 2. A rerun of card 225's Checks as they were written now fails on Check 3, which is why that card gets a note.
- **Preparation receipt:** Harness card. No Check needs the process table, a socket or the network. Usage recorded by the parent.

## Out of scope

- Building any part of cards 185 or 191, closing any gap named in Deliverable 3, or removing the preserved branches.
- Card 226, whose criterion 2 also names both smokes but accepts a name that is absent from the base.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 20 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair. The same work on card 446, one deletion and one note, measured 1,290,802 tokens. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

The worker and the verifier each run the Checks with `scripts/run-checks.sh --out FILE stage-cards/461-never-green-smokes-are-retired.md`, FILE outside the deliverables, and repeat the same call while it exits 3. Record the revision and, for each Check, the command, exit and result line. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash, Git and jq on macOS.
