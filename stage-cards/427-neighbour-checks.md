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
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `90f3379b`. It found that the card did not say what one unreadable neighbour does to the note, how a test file is recognised, or that a card refused for another fault stays refused, and that Git failure and the card's own test had no case. It also asked how 375 is required. All are folded in by the commit that adds this line.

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
| Window | The last five neighbours, counted as cards and not as commits. Fewer if there are fewer. A neighbour whose card cannot be read keeps its place, adds nothing, and hides no other neighbour. |
| Test file | A word of the command, quotes removed, whose file name contains `smoke` or `test` and ends in `.sh`, `.py` or a JavaScript or TypeScript suffix. Lint reads words and does not work out what the shell runs, so a wrapper such as `nice bash` changes nothing, a command can have several test files, and a script that is only an argument counts if it is named that way. Other arguments do not count. |
| Carried test | Every test file in a neighbour's Checks row, red, green or qualified. A row with none counts as its whole command, spaces collapsed. A test file that is no longer in the tree is skipped. |
| Named | The card under lint runs the test in Checks, or mentions its file name anywhere, as when it says why it is left out. |

2. The note, one for each changed file that has a carried test which is not named:

| Part | Content |
| --- | --- |
| Which file | The changed file |
| Which tests | Each such test with the numbers of the neighbours that carry it. Tests carried by more neighbours come first. |
| What to do | Add it to Checks, or name it on the card with the reason it is left out |

## Constraints

- It is a note, never a finding. It is printed as `NOTE` with and without `--strict`. The findings, the last line and the exit status are what they would be without it: a good card ends `OK` and exits 0, and a card refused for another fault is still refused for that fault alone, with the note beside it. Making it a refusal would be a new gate, which needs the operator.
- The JSON plan keeps its keys. The note travels in `notes`.
- No test is run. If `git log` fails for a changed file, that file gets no note, whatever Git printed first.
- The frozen test is supplied with the card. It is under Scope because the card brings it, and nobody edits it.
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
- green: bash scripts/card-lint-checks-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **A neighbour's Check that the card never mentions is listed (P-20261223-b8e7).** `missed`, `window`, `unreadable`, `most_carried_first`, `scope_line`, `each_file`, `row_forms`, `own_test` and `git_fails`.
2. **It advises and never refuses.** `advice_only` for a good card, and `refused_card` for one with another fault: same findings, same exit status, and the note.
3. **A good card is left alone.** Check 2: `silent` and `plan_kept` pass before and after.
4. **Nothing else about lint changes.** Every Check after the second exits 0.
5. **The case that surfaced it.** In a scratch clone at the parent of commit `db924797`, where card 393 landed, the verifier runs the candidate's `card-lint.sh` on `stage-cards/393-landing-leaves-no-maintenance-lock.md`. The note names `scripts/reassessment-landing-smoke.sh` with 388 and 362, and lint exits 0.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files under Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/neighbour-checks-contract-smoke.sh`
- **Assertions digest:** `sha256:58b94fc44f16e563209e7564fbd48e425f881c4cbf41bdac9544ecb44aab9a5d`
- **Oracle proof:** Card 418 depends on card 375, so naming 418 requires both. Card 375 has landed on the build clone that runs this card (`1a5c8194`), so its smoke is an ordinary green Check there. That smoke is absent at `7c1cc006`, where the row fails. Card 418 is queued, so its smoke keeps a dependency row. Red was proved at `7c1cc006`, without either: Check 1 exits 1 with `missed: want 1 neighbour-checks note, got []`. The other ten cases under criteria 1 and 2 are red the same way, for want of the note. The same eleven are red at `a608c4c5`, which holds the landed card 375, with the uncommitted stand-in of card 418 applied. `silent` and `plan_kept` are controls and pass on both. All thirteen pass on a stand-in built on top of that, on the host and in the Codex worker sandbox. Thirty altered stand-ins each turned red the cases they should (`mut427r.log`), one of them by making the note a finding. In a scratch clone at the parent of `db924797` the stand-in puts `scripts/reassessment-landing-smoke.sh (388, 362)` fourth of the 39 tests that card 393 did not mention. The logs and the stand-in are author scratch, not committed.
- **Regression list:** The nine existing smokes under Checks, and card 375's, were run at `a608c4c5` with and without the stand-ins (`st427r.log`, `r300.log`), and all exit 0. `card-template-smoke.sh`, which card 375 carries, exits 0 at `7c1cc006`, at `a608c4c5` and with the stand-ins. It reads the template and not lint, so it is left out. Before card 375 landed, thirty-seven existing smokes were run on a stand-in at `7c1cc006` (`st427.log`) and compared with the base (`b427.log`, and the base logs of cards 400, 414, 418 and 432), author scratch, not committed. They call card-lint, scan every smoke, or are carried by the last five cards that landed on `scripts/card-lint.sh` (354, 353, 339, 301 and 248). Thirty-four exit 0 on both. Three exit 1 on both with the same first failure, so they are not Checks here: `card-check-contract-smoke.sh` (`11-prefixed`), `shared-preflight-contract-smoke.sh` and `verifier-host-access-contract-smoke.sh` (`panel`). The rest exit 0 on both and are left out to keep the list to the tests closest to lint: `card-test-dependency-baselines-contract-smoke.sh`, `card-test-replay-contract-smoke.sh`, `card-test-gap-proof-contract-smoke.sh`, `card-test-phase-and-tmux-gap-contract-smoke.sh`, `card-test-unavailable-contract-smoke.sh`, `sandbox-grants-smoke.sh`, `sandbox-scope-smoke.sh`, `fixer-role-contract-smoke.sh`, `referee-contract-smoke.sh`, `panel-run-tree-smoke.sh`, `card-template-fields-smoke.sh`, `claude-model-routing-smoke.sh`, `model-window-smoke.sh`, `quota-follow-ups-contract-smoke.sh`, `advisor-order-smoke.sh`, `model-rates-smoke.sh`, `preparation-trial-contract-smoke.sh`, `preparation-tiers-contract-smoke.sh`, `batch-preparation-scripts-contract-smoke.sh`, `card-time-check-updates-contract-smoke.sh`, `contract-gate-end-marker-contract-smoke.sh`, `fixer-role-follow-ups-contract-smoke.sh`, `ignored-build-output-is-not-a-deliverable-contract-smoke.sh`, `offline-smoke-discovery-contract-smoke.sh` and `negated-assertions-contract-smoke.sh`. This card gives no full-suite baseline.
- **Residual risk:** The list can be long. Run over cards 370 to 405 as they stand today, it holds from none to 141 tests for a card; those counts include cards that landed later. Lint does not know which of a neighbour's Checks exercise the file. It cannot see a card that is queued, or landed only in another clone; a landing whose subject does not start with a stage id, as some older ones and every hand commit; history under a file's former name or cut off by a shallow clone; a test that only a criterion names; or a smoke that stubs a command whose call changes, which card 426 leaves to the author. A test whose file name has neither `smoke` nor `test` counts only when the whole command matches. The word search accepts any mention, so a card that names a test without a reason gets no note.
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

## Recovery log

- Fixer round 1, dispatched 2026-12-23T19:20:13Z on base b14ff9058c70e4073b33698f400c9c83fa33ad17. Fixed from b00a64027e2d4a506c9380ca99c9aee194eecd99 (wip/427-neighbour-checks-attempt-1) in 2ff73e55e7d1e7e737daeb1371fb6e2212aa28cc. Substring-based file-name mention detection suppresses a carried test when the card names a different file containing its basename. This affects both leading and trailing filename extensions or affixes, in Checks and prose, through all output modes. The fix matches escaped literal basenames with file-name boundaries, preserving punctuation such as a sentence-ending full stop and the existing exact Checks-path match.. Evidence in state/uat/427-neighbour-checks/fix/1/evidence.md.

## Amendment, 31 December 2026

The operator's tuning change, made in chat, alters the `neighbour-checks` note. The tests it lists stay ranked by how many neighbours carry them, it lists at most six for each claimed file and counts the rest, and it no longer asks for every test to be added to Checks. A card whose Preparation is `small` gets no note. The case `missed` wanted the word `reason`, from the old closing instruction. It now wants `Rehearse`, from the new one. Nothing else in the block changes. The "What to do" row above describes the note as it was.

Digest before: `sha256:0dc9f6bff10992385a99ec1c56a9b51b6c49755c75f9068e3f4ea5f7fb10e9b7`. Digest after: `sha256:58b94fc44f16e563209e7564fbd48e425f881c4cbf41bdac9544ecb44aab9a5d`.
