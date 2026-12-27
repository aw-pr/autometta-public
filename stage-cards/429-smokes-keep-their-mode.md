# Stage card 429: A smoke is committed executable, and the installer changes no modes

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/429-smokes-keep-their-mode
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return." On 23 December 2026 the operator answered the open question of this card, whether strict lint may refuse a card dated 2026-12-24 or later whose own smoke is not executable, with "yes to 428 and take your reconmednations"; the recommendation was yes.
- **Proposal:** P-20261223-19a6
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 425-measured-basis
- **Scope:** scripts/card-lint.sh, scripts/install-homebrew-local.sh, scripts/smokes-keep-their-mode-contract-smoke.sh, scripts/cap-and-hold-verbs-contract-smoke.sh, scripts/card-lint-checks-contract-smoke.sh, scripts/card-test-replay-and-codex-rules-contract-smoke.sh, scripts/card-review-claims-scope-and-replay-contract-smoke.sh, scripts/card-review-interview-guidance-contract-smoke.sh, scripts/card-test-group-teardown-contract-smoke.sh, scripts/card-test-phase-and-tmux-gap-contract-smoke.sh, scripts/card-test-replays-criterion-commands-contract-smoke.sh, scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh, scripts/fixer-collection-refusal-reason-contract-smoke.sh, scripts/ignored-build-output-is-not-a-deliverable-contract-smoke.sh, scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh, scripts/overtaken-smokes-contract-smoke.sh, scripts/referee-missing-ruling-reason-contract-smoke.sh, scripts/small-truth-ups-contract-smoke.sh, scripts/verify-collected-fix-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium effort for one lint finding, one removed line and the smokes' modes. Opus 5.6 checks from the other family that lint refuses nothing else.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `902eda4e`. Findings folded in at the commit titled `card(429): fold in the cold read`.

## Surfacing concern

`scripts/install-homebrew-local.sh` runs `chmod +x` on every script in the checkout it packages. Fifteen smokes were committed without the executable bit when it last ran, so it left fifteen uncommitted mode changes. Two more have landed since, from cards 375 and 376. On 23 December 2026 one of them blocked the fast-forward that puts a batch live. Every other script already has the bit in Git.

All seventeen came in with a card, committed by its author or with the batch's cards before dispatch. A gate on a worker's change would have seen none of them.

## Objective

An install changes no file's mode, and a card's smoke cannot be queued without its executable bit.

## The operator's decision

This adds a refusal to a gate, which was the operator's to grant. They chose A on 23 December 2026.

| Option | Effect |
| --- | --- |
| **A. Strict lint refuses (chosen)** | The author is told the one command that repairs it, before the card is queued. It covers `scripts/*-smoke.sh` only, on cards dated 2026-12-24 or later. |
| B. No refusal (not chosen) | The installer no longer changes modes, so a missing bit is untidy but blocks nothing: the harness runs smokes through `bash`. |

`scripts/check-contract-test-gate.sh`, which the proposal named, is not the place. It acts when a stage lands, too late for a file the author committed, and it also runs in subscriber repositories.

## Inputs (read these in your own context)

- `scripts/smokes-keep-their-mode-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lint.sh`: `contract_test_finding`.
- `scripts/install-homebrew-local.sh`: the `chmod` line.
- `scripts/halt-guards-contract-smoke.sh`, to read only: it runs the installer.

## Deliverables

1. Every tracked `scripts/*smoke*.sh` but the one under Constraints has mode 100755. Their content does not change. Sixteen lacked the bit when this card was written, and Scope names them. Any other that lacks it at the dispatch base is yours to set too, and counts as in Scope for its mode.
2. `scripts/install-homebrew-local.sh`: the `chmod` line is removed and nothing takes its place. The installer changes no file's mode in the checkout.
3. `scripts/card-lint.sh`: when a card is dated 2026-12-24 or later under `Authored`, and its `Test file` is `scripts/<name>-smoke.sh` and is not executable, a `contract-test` finding gives the repair: run `chmod +x` on that path and commit the mode with the card. Not executable means that the file lacks the bit, or that Git tracks the file and its index has it as 100644. An executable file that Git does not track yet passes.

## Constraints

- A test file elsewhere, or with another name, may have any mode. A card without a test file, with an earlier date or with no date is unaffected: card 224's frozen lint fixture has a smoke without the bit, on an undated card, and must still pass.
- `scripts/verifier-host-access-contract-smoke.sh`, the seventeenth, is left alone: card 413 in the other build clone claims it, and does not mention its mode.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/smokes-keep-their-mode-contract-smoke.sh
- green: bash scripts/smokes-keep-their-mode-contract-smoke.sh lint_silent
- green: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-lint-gaps-contract-smoke.sh
- green: bash scripts/card-lint-checks-contract-smoke.sh
- green: bash scripts/contract-gate-end-marker-contract-smoke.sh
- green: bash scripts/tier-checks-contract-smoke.sh
- green: bash scripts/owner-digest-preflight-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- red/green after 425-measured-basis: bash scripts/measured-basis-contract-smoke.sh advisory
- green: bash scripts/digest-pins-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The modes are set (P-20261223-19a6).** `bits`. The verifier runs `git diff --summary <dispatch-base-sha>` and finds one line `mode change 100644 => 100755` for each smoke that `git ls-tree <dispatch-base-sha> scripts/` shows as 100644, the one under Constraints apart, and no other mode change.
2. **An install changes no mode.** `installer_leaves_modes`, on a copied tree with a stand-in for `brew`.
3. **Lint refuses a smoke without the bit and says how to repair it.** `lint_refuses`.
4. **It refuses nothing else.** `lint_silent` and Checks 4 to 13.
5. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short --untracked-files=all` for uncommitted work, new files included. Only files under Scope changed, with any further smoke that Deliverable 1 covers, and the smokes by mode alone. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/smokes-keep-their-mode-contract-smoke.sh`
- **Assertions digest:** `sha256:72ed4a6cb659598aa50664ea353f7d2b6cba15e93dc4e1f7dd1c0a01a6c87375`
- **Oracle proof:** Red was proved on `7c1cc006`, and again on the build clone's dev at `b8cafc4f`, both without the prerequisite card 425: Check 1 exits 1 with `bits: 14 smokes are not executable` on the first and `16 smokes` on the second, and names them. `installer_leaves_modes` fails on the changed modes and `lint_refuses` with `exit 0, findings []`. `lint_silent` is a control and passes on the base. All four pass on a disposable stand-in built on card 425's, on the host and in the Codex worker sandbox (`n429b.log`). Thirteen altered stand-ins each turned their named case red, among them a smoke left out, a narrower `chmod`, a finding that reads only the file's mode or only Git's, one on an older or undated card, and one for any file under `scripts/` (`mut429e.log`). Every other Check passes there, and so do two further smokes that run `card-test` (`reg429e.log`). Two frozen fixtures, of cards 224 and 301, went red on an earlier form of the finding, and pass now that it applies to dated cards only. `scripts/check-contract-test-gate.sh` accepted the mode changes in all three of its forms, beside the rest of the change. The logs and the stand-in are author scratch, not committed.
- **Residual risk:** Lint does not look at a smoke that is not a card's named test file, or at a card dated before 2026-12-24. `bits` does, so a card that lands such a smoke without the bit turns this test red. The seventeenth smoke keeps mode 100644 until a later card sets it. Nothing depends on that.
- **Preparation receipt:** Harness card. Seats checked: no Check needs the process table, the network or a browser. Callers of the installer and fixtures that lint a card with a test file searched for. Base red, stand-in green on both seats, altered stand-ins and existing smokes recorded above. The parent re-proves on the base that holds card 425. Usage recorded by the parent.

## Out of scope

Running the installer on this machine. `scripts/check-contract-test-gate.sh`. Modes of files outside `scripts/`.

## Before the cutover

An installed checkout already has modes of this kind as uncommitted changes, and this commit changes the same files, so the fast-forward would be refused. The operator's chat clears them first, once it has seen that they are mode changes only. That is a step for that chat, not for the worker or the verifier.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, from 2.8M measured for card 377 and 3.3M for card 369 (small script and skill edits with the same pairing). Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. Everything runs offline in temporary directories. Never run `scripts/install-homebrew-local.sh` itself: the frozen test runs a copy.
