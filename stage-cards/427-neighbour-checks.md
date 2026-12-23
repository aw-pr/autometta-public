# Stage card 427: Lint notes the Checks a card's neighbours carry and it does not

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/427-neighbour-checks
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261223-b8e7, the lint half
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 418-digest-pins
- **Scope:** scripts/card-lint.sh, scripts/neighbour-checks-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at high effort for one new reader in a linter that every card passes through. Opus 5.6 independently checks that it never refuses a card.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

Card 393 changed how the tick calls `git rebase`. `scripts/reassessment-landing-smoke.sh` stands in for `git` and broke. It takes 36 seconds and was already a Check on cards 349, 362 and 388, but not on 393, and nobody saw it for five hours. Two of those cards were among the last five to land on `scripts/tick.sh` before 393. Lint reads the card and the repository, and says nothing about them.

Card 426 writes the rule for authors. This card has lint list what the author missed.

## Objective

A card that changes a file is told which Checks the last five cards to land on that file carried and it does not mention.

## Inputs (read these in your own context)

- `scripts/neighbour-checks-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lint.sh`: `sections_from`, `declared_checks`, `shell_tokens`, `metadata_value`, the `notes` dictionary and the end of `lint_card`.

## Deliverables

1. `scripts/card-lint.sh`: a `neighbour-checks` note by the tables below.

| Term | Meaning |
| --- | --- |
| Changed file | A path in `Path claims` or `Scope` that is a file in the tree, other than the card's own test. A directory is not read. |
| Neighbour | A card that landed on the changed file: a commit in `git log -- FILE` whose subject starts with `STAGE-ID: `, where `STAGE-ID.md` stands beside the card under lint. The card itself is not its own neighbour. |
| Window | The last five neighbours, counted as cards and not as commits. Fewer if there are fewer. |
| Carried test | The test file that a neighbour's Checks row runs, red, green or qualified, whatever its arguments. A row that runs no test file counts as its whole command, spaces collapsed. A test file that is no longer in the tree is skipped. |
| Named | The card under lint runs the test in Checks, or mentions its file name anywhere, as when it says why it is left out. |

2. The note, one for each changed file that has a carried test which is not named:

| Part | Content |
| --- | --- |
| Which file | The changed file |
| Which tests | Each such test with the numbers of the neighbours that carry it. Tests carried by more neighbours come first. |
| What to do | Add it to Checks, or name it on the card with the reason it is left out |

## Constraints

- It is a note, never a finding. It is printed as `NOTE` with and without `--strict`, the card still ends `OK`, and the exit status does not move. Making it a refusal would be a new gate, which needs the operator.
- The JSON plan keeps its keys. The note travels in `notes`.
- No test is run. If Git cannot answer, or a neighbour's card cannot be read, there is no note.
- Every existing finding and note stays as it is.

## Checks

- red: bash scripts/neighbour-checks-contract-smoke.sh
- green: bash scripts/neighbour-checks-contract-smoke.sh silent plan_kept
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/owner-digest-preflight-contract-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/fable-default-contract-smoke.sh
- green: bash scripts/card-baseline-guidance-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh
- red/green after 418-digest-pins: bash scripts/digest-pins-contract-smoke.sh
- red/green after 418-digest-pins: bash scripts/card-lint-checks-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **A neighbour's Check that the card never mentions is listed (P-20261223-b8e7).** `missed`, `window`, `most_carried_first`, `scope_line`, `each_file` and `row_forms`.
2. **It advises and never refuses.** `advice_only`, and every other case, since each expects exit 0 and no finding.
3. **A good card is left alone.** Check 2: `silent` and `plan_kept` pass before and after.
4. **Nothing else about lint changes.** Every Check after the second exits 0.
5. **The case that surfaced it.** In a scratch clone at the parent of commit `db924797`, where card 393 landed, the verifier runs the candidate's `card-lint.sh` on `stage-cards/393-landing-leaves-no-maintenance-lock.md`. The note names `scripts/reassessment-landing-smoke.sh` with 388 and 362, and lint exits 0.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files under Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/neighbour-checks-contract-smoke.sh`
- **Assertions digest:** `sha256:d13dd2ee2219a3a68571d8e6061d8530dd69116ee7498dfe794eb1dd4c2b7f7d`
- **Oracle proof:** Red was proved at `7c1cc006`, without the prerequisites 375 and 418: Check 1 exits 1 with `missed: want 1 neighbour-checks note, got []`. The other six cases under criteria 1 and 2 are red the same way, for want of the note. With the uncommitted stand-ins of cards 375 and 418 applied, the same seven are red. `silent` and `plan_kept` are controls and pass on both. All nine pass on a stand-in built on top of those two, on the host and in the Codex worker sandbox. Twenty-one altered stand-ins each turned red the cases they should (`mut427.log`), one of them by making the note a finding. In a scratch clone at the parent of `db924797` the stand-in puts `scripts/reassessment-landing-smoke.sh (388, 362)` fourth of the 39 tests that card 393 did not mention. The logs and the stand-in are author scratch, not committed.
- **Regression list:** Thirty-seven existing smokes were run on the stand-in (`st427.log`) and compared with the base (`b427.log`, and the base logs of cards 400, 414, 418 and 432), author scratch, not committed. They call card-lint, scan every smoke, or are carried by the last five cards that landed on `scripts/card-lint.sh` (354, 353, 339, 301 and 248). Thirty-four exit 0 on both. Three exit 1 on both with the same first failure, so they are not Checks here: `card-check-contract-smoke.sh` (`11-prefixed`), `shared-preflight-contract-smoke.sh` and `verifier-host-access-contract-smoke.sh` (`panel`). The rest exit 0 on both and are left out to keep the list to the tests closest to lint: `card-test-dependency-baselines-contract-smoke.sh`, `card-test-replay-contract-smoke.sh`, `card-test-gap-proof-contract-smoke.sh`, `card-test-phase-and-tmux-gap-contract-smoke.sh`, `card-test-unavailable-contract-smoke.sh`, `sandbox-grants-smoke.sh`, `sandbox-scope-smoke.sh`, `fixer-role-contract-smoke.sh`, `referee-contract-smoke.sh`, `panel-run-tree-smoke.sh`, `card-template-fields-smoke.sh`, `claude-model-routing-smoke.sh`, `model-window-smoke.sh`, `quota-follow-ups-contract-smoke.sh`, `advisor-order-smoke.sh`, `model-rates-smoke.sh`, `preparation-trial-contract-smoke.sh`, `preparation-tiers-contract-smoke.sh`, `batch-preparation-scripts-contract-smoke.sh`, `card-time-check-updates-contract-smoke.sh`, `contract-gate-end-marker-contract-smoke.sh`, `fixer-role-follow-ups-contract-smoke.sh`, `ignored-build-output-is-not-a-deliverable-contract-smoke.sh`, `offline-smoke-discovery-contract-smoke.sh` and `negated-assertions-contract-smoke.sh`. This card gives no full-suite baseline.
- **Residual risk:** The list can be long. Run over cards 370 to 405 as they stand today, it holds from none to 141 tests for a card; those counts include cards that landed later. Lint does not know which of a neighbour's Checks exercise the file. It cannot see a card that is queued, or landed only in another clone; a landing whose subject does not start with a stage id, as some older ones and every hand commit; history under a file's former name or cut off by a shallow clone; a test that only a criterion names; or a smoke that stubs a command whose call changes, which card 426 leaves to the author. The word search accepts any mention, so a card that names a test without a reason gets no note.
- **Preparation receipt:** Harness card. Seats checked, base red and stand-in green recorded, mutants run, existing lint smokes compared between base and stand-in. This card amends no frozen test. The parent records the cold read and usage, and re-proves on the base that holds card 418.

## Out of scope

- `skills/autometta-oracle/SKILL.md`, which card 426 changes with the same window of five.
- `scripts/card-test.sh`, and any refusal.
- Finding a smoke that stubs a command whose call changed.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair, the figure card 418 uses for a reader of the same size in the same script. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Everything runs offline in temporary repositories. No Check needs the process table.
