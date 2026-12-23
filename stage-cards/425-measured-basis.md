# Stage card 425: A Spend basis names the measured card it came from, and a batch leaves one receipt

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/425-measured-basis
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261223-49c6
- **Capabilities:** orchestration, card-authoring
- **Dispatch:** serial
- **Depends on:** 427-neighbour-checks, 423-shared-files-between-clones
- **Scope:** scripts/card-lint.sh, skills/autometta-run-design/SKILL.md, scripts/measured-basis-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for one advisory note in the linter and one passage. Opus 5.6 checks from the other family that the note blocks nothing.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `46037187`. Findings folded in at the commit titled `card(425): fold in the cold read`.

## Surfacing concern

Ten of the 40 cards of the batch that ended on 23 December 2026 carried the same Spend basis, 4.3M tokens. They spent 1.9M to 15.8M. The fix loop's allowance is three times that figure, so a stock figure sets a real limit. Card 374 had already told authors to take the basis from a landed card's measured cost, but lint says nothing when a card does not.

The same batch left no preparation receipt. The newest in either clone was from 8 December. Preparation and attendance had cost about 481 USD against 185 USD of dispatch, which was found only by a review afterwards. The skills ask for a receipt "at admission" and do not say where it goes, that one covers a batch, or that the authors' transcripts lie outside the parent's.

## Objective

An author who writes an unmeasured Spend basis is told so by lint, and a batch leaves one preparation receipt in a known place.

## Inputs (read these in your own context)

- `scripts/measured-basis-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lint.sh`: `lint_card`, `metadata_value`, `stage_id_pattern`, and how the `astra-version` note is given and dated.
- `scripts/attempts.sh`, to read only: `show` prints a stage's measured tokens.
- `skills/autometta-run-design/SKILL.md`: section 5.

## Deliverables

1. `scripts/card-lint.sh`: a `basis-source` note, given once for a card whose Spend basis does not show where it came from. It says how to answer: name a landed comparable card and its tokens, which `autometta attempts show REPO STAGE` prints, or say that there is no comparable card.

| The Spend basis has a source when it | Example |
| --- | --- |
| names a card and, after the leading figure, a token figure | `4M cache-inclusive tokens, from 3.6M measured for card 374` |
| or says "no comparable card", in any case | `5M cache-inclusive tokens. No comparable card has landed.` |

| A card is named by | Not by |
| --- | --- |
| `card` or `cards` and its number, also in a list such as `cards 100, 207a and 374`, or its full stage id | A number without `card`, or the number at the start of another stage id |
| when a file for it lies beside this card in the same directory. One such card is enough in a list. | A number with no file, or this card itself |

2. `skills/autometta-run-design/SKILL.md`, section 5: how a batch leaves its receipts, in at most three paragraphs together.

| When | File in the target repo, whose directory the author makes | Sources |
| --- | --- | --- |
| Before the first card of the batch is queued | `state/prep-receipts/BATCH.json` | Role `preparation` for the parent chat and each author, `cold-read` for each cold read |
| At hand-back, as a second receipt. The first is kept, as card review asks. | `state/prep-receipts/BATCH-hand-back.json` | Role `attendance` for the attending chat, from admission onwards |

The command is `autometta prep-usage --since START --source ROLE FAMILY FILE ...`, with its output sent to that file. The passage says that Claude Code keeps subagent transcripts under the session's `subagents/` directory, and that the handover names the receipt. `ROLE` takes only the three words above.

## Constraints

- The note is advice. It never changes an exit status, with or without `--strict`, and is not a finding.
- It applies to cards with an `Authored` date of 2026-12-24 or later. Older, undated and basis-free cards get none.
- The existing `spend-basis` finding, every other note and finding, and the keys of the JSON plan stay as they are.
- Lint does not read the cost log or check the figure. A card is linted where that log may be absent.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/measured-basis-contract-smoke.sh
- green: bash scripts/measured-basis-contract-smoke.sh measured
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/fable-default-contract-smoke.sh
- green: bash scripts/owner-digest-preflight-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/run-design-batch-preparation-contract-smoke.sh
- green: bash scripts/preparation-tiers-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh
- green: bash scripts/digest-pins-contract-smoke.sh
- red/green after 427-neighbour-checks: bash scripts/neighbour-checks-contract-smoke.sh
- green: bash scripts/card-lint-checks-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **An unmeasured basis is noted, with the way to answer it (P-20261223-49c6).** `unmeasured`, which begins with the stock line ten cards shared.
2. **A sourced one is not.** `measured`.
3. **It is advice, for new cards only.** `advisory` and `older_cards`.
4. **A batch leaves one receipt.** `receipt`. The verifier quotes the passage and confirms that its command and roles match `python3 scripts/lib/prep-usage.py --help`.
5. **Nothing else about lint changes.** Every other Check exits 0.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short --untracked-files=all` for uncommitted work, new files included. Only files under Scope changed, and in the skill only the added passage. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/measured-basis-contract-smoke.sh`
- **Assertions digest:** `sha256:7cebd96a89ba80e73223ff7d6c6e167d08ded56f51d31a2a241c91a96bc182c8`
- **Oracle proof:** Red was proved on `7c1cc006`, and again on the build clone's dev at `e2a86941` with cards 375, 418 and 426 landed, both without the prerequisites 427 and 423: Check 1 exits 1 with `unmeasured: 0 notes, expected 1` for the stock line. `advisory`, `older_cards` (its last line) and `receipt` are red too. `measured` is a control and passes on the base. All five pass on a disposable stand-in built on card 423's, on the host and in the Codex worker sandbox (`n425.log`). Twenty-four altered stand-ins each turned their named case red, among them a finding in place of a note, a note on older cards, any card number taken as a source and a hand-back that overwrites the first receipt (`mut425d.log`). On a second stand-in with card 418 landed, every Check that exists there passes, card 418's own test among them, and so do five further smokes that run the linter or `card-test` (`reg425e.log`). Card 427 had not landed: the parent runs its test with this change. The logs and the stand-ins are author scratch, not committed.
- **Residual risk:** The note checks that a source is named, not that it is comparable or that its figure is right. The receipt is still an instruction: nothing reports a batch that has none, and the test reads the wording only. `autometta prep-usage` does not count the advisor model's tokens, so a receipt reads low until card 421 lands.
- **Preparation receipt:** Harness card. Seats checked: no Check needs the process table, the network or a browser. Readers of lint output and of the skill searched for. Base red, stand-in green on both seats, altered stand-ins and existing smokes recorded above. The parent re-proves on the base that holds cards 427 and 423. Cards 375 and 418 come first through 427. Usage recorded by the parent.

## Out of scope

`scripts/lib/prep-usage.py` and `docs/cost-log.md`, which the other build clone owns: finding a session's subagents by itself, and counting the advisor. `templates/stage-card.md`, which other cards own. A finding or gate on either subject, and correcting older cards.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, from 2.8M measured for card 377 and 3.3M for card 369 (small script and skill edits with the same pairing). Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Everything runs offline in temporary repositories.
