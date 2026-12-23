# Stage card 418: Strict lint finds every test that pins an amended test's digest

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/418-digest-pins
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261223-fb46
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 375-card-lint-checks
- **Scope:** scripts/card-lint.sh, scripts/digest-pins-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at high effort for one new reader in a linter that every card passes through. Opus 5.6 independently checks its precision.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `4fa6693f`. Findings folded in at the commit titled `card(418): fold in the cold read`.

## Surfacing concern

Some frozen tests hold the digest of another card's frozen test. Card 364 amended card 194's test by name and landed with a PASS, while card 206's test still pinned the old digest. `scripts/stacked-start-contract-smoke.sh` went red on the base and blocked the next card until card 404 repaired it. The author, the cold reader and the verifier all missed it. Card 398 has since told authors to search by hand. At `7c1cc006` thirteen frozen tests are pinned by another test, and strict lint passes a card that forgets one.

## Objective

Strict lint refuses a card that amends a frozen test and leaves out a test that pins its digest.

## Inputs (read these in your own context)

- `scripts/digest-pins-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lint.sh`: `claimed_owner_findings`, `declared_checks`, `shell_tokens`, `metadata_value` and the end of `lint_card`.
- `scripts/check-contract-test-gate.sh`, to read only: `print`.

## Deliverables

1. `scripts/card-lint.sh`: a `digest-pins` finding by the tables below.

| Term | Meaning |
| --- | --- |
| Claimed | Named in `Path claims` or in `Scope`, both comma-separated, or lying under a directory named there |
| Amended test | A `*-smoke.sh` named exactly in either field, with one frozen block that names one owner card, where that owner card is claimed too. An amendment must rewrite the digest on the owner card, so both are always claimed. The card's own test is never one. |
| Pin | Any other regular file under `scripts/` that contains the amended test's present digest, as `check-contract-test-gate.sh print` gives it, with or without `sha256:`. The card's own test is never one, and symlinks are not read. |

| A pin that is | Must be |
| --- | --- |
| Any file | Claimed |
| A `*-smoke.sh` | Also named, as a whole argument, by a command in Checks. What that command does with it is not judged. |
| A frozen test holding the digest inside its block | Also accompanied by its claimed owner card. Its own digest moves, so it counts as amended and its pins are followed in turn, whether or not it is claimed. |

Report one finding per pin, even when it holds the digests of several amended tests. It names the pin, each of those tests and everything that is missing: the claim, the Check, the owner card.

## Constraints

- Only files under `scripts/` are pins, whatever their kind. Cards and documents elsewhere that carry a digest are records of what was true then.
- A card that claims a smoke without its owner card is editing outside the block. It gets no finding.
- The finding is an ERROR under `--strict` and a WARN otherwise, like the others. The JSON plan keeps its keys.
- No test that is read is ever run. An unreadable file or a block with no digest is skipped without a finding. `owner-digest` reports such a block for a smoke in `Path claims`. For one in `Scope`, or one reached by following a pin, nothing does, and this card does not change that.
- `claimed_owner_findings` and every other finding stay as they are.

## Checks

- red: bash scripts/digest-pins-contract-smoke.sh
- green: bash scripts/digest-pins-contract-smoke.sh not_amending skipped records
- green: bash scripts/owner-digest-preflight-contract-smoke.sh
- green: bash scripts/owner-digest-preflight-contract-smoke.sh controls
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- red/green after 375-card-lint-checks: bash scripts/card-lint-checks-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all nine Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **A forgotten pin is refused (P-20261223-fb46).** Check 1. `missed`: the shape of card 364. `shared`: one pin of two amended tests. `half`: a pin that lacks only its claim, its Check or its owner. `scope_line`: a serial dependant's `Scope`. `in_turn`: the pin of a pin. `outside_block` and `helper`: a digest outside a frozen block, or in a file that is no test, and claims made by directory. Each of these seven ends with the complete card, which lints clean. `advisory`: without `--strict` the finding is a WARN and lint exits 0.
2. **Nothing else is.** Check 2, `not_amending`, `skipped` (a symlink, an unreadable file, the plan's keys) and `records`. Checks 3 to 9 stay green.
3. **The real cards.** The verifier runs `scripts/card-lint.sh stage-cards/364-requeue-keeps-unpinned-work.md` and `scripts/card-lint.sh stage-cards/404-stacked-start-pin-follows-card-194.md`. The first reports `scripts/stacked-start-contract-smoke.sh`. The second reports no `digest-pins` finding unless a test that landed after card 404 pins card 206's present digest.
4. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/digest-pins-contract-smoke.sh`
- **Assertions digest:** `sha256:b34979ff1318b57c07c9a4bcd0ff9ced3048e3fadddffdf418909ae303fbed33`
- **Oracle proof:** Red was proved on `7c1cc006`, without the prerequisite card 375: Check 1 exits 1 with `missed: a pin the card does not mention: want 1 digest-pins finding(s), got []`. `shared`, `advisory`, `half`, `scope_line`, `in_turn`, `outside_block` and `helper` are red the same way. `not_amending`, `skipped` and `records` are controls and pass on the base. All eleven pass on a disposable stand-in, on the host and in the Codex worker sandbox. Eighteen altered stand-ins each turned their named case red, at least one for each table row and constraint they cover (`mut418.log`, `mut418b.log`). Run over every card in `stage-cards/`, the stand-in reports three: 364 for the fault described above and for card 404's later test, and 358 and 359 for tests that landed after them. Card 404 is clean (`pins418.log`). Twenty existing smokes that run or read the linter have the same exit on the base and on the stand-in (`reg418.log`): all 0 except `scripts/card-check-contract-smoke.sh`, which exits 1 on both at `11-prefixed` and is not a Check. The logs and the stand-in are author scratch, not committed.
- **Residual risk:** No case holds a malformed block. A test that pins a digest in pieces, or computes it, is not found. A card that amends a test and forgets its owner card gets no finding here; the freeze gate refuses it at landing.
- **Preparation receipt:** Harness card. Seats checked, every pin in the tree mapped, base red and stand-in green recorded, mutants run, existing lint smokes compared between base and stand-in. The parent re-proves on the base that holds card 375. Usage recorded by the parent.

## Out of scope

Repairing a pin, a search in `scripts/card-test.sh`, pins outside `scripts/`, and reading `Scope` in `claimed_owner_findings`.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair, for one reader of about seventy lines. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Everything runs offline in temporary repositories. No Check needs the process table.
