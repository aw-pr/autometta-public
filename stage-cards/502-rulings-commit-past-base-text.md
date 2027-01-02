# Stage card 502: Rulings and fixer notes commit past text the base already holds

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/502-rulings-commit-past-base-text
- **Source:** P-20261230-985f, approved 31 December 2026. The operator, shown decision 3 below with this card in the plan for the batch on 31 December 2026: "Yes to all please and take your recomednations".
- **Proposal:** P-20261230-985f
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 501-leak-guard-compares-findings
- **Scope:** scripts/lib/leak_guard.py, scripts/lib/referee.py, scripts/phat-controller.sh, scripts/tick.sh, docs/tick-loop.md, docs/dispatch-contract.md, scripts/rulings-commit-past-base-text-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The change moves the operator's own branch from a second worktree and decides what a publish guard lets through, so it takes Astra 6.3 at high effort. Opus 5.6 judges from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, at b3ad5297; no blockers, six gaps and two wording points folded in

## Surfacing concern

The controller commits a referee's ruling and a fixer's note to the card in the subscriber's primary checkout. The gitignored pattern files sit there, and the strict scan reads the whole working tree, so once the base holds one match every such commit is refused. In one night this refused sound rulings or notes on four cards in one subscriber. The loop closed as `class` and the escalation did not say why. The attempt ledger did, by quoting the pattern and the matched text.

A landing passes because it commits in a run worktree, which has no pattern files. The same hook refused a commit in the primary checkout, accepted it in a run worktree, and refused it there once the pattern file was copied in.

## Objective

A ruling or note that adds no guarded text is committed whatever the base holds, one that does is refused, and the escalation says so in plain words.

## Decision 3, as the operator approved it

"A referee ruling or fixer note: the controller compares the lines the commit adds with the guard's patterns itself, refuses any it adds, and otherwise commits from a clean worktree the way a landing does. The hook still runs. No `--no-verify`, no skip variable, no `core.hooksPath` override that disables it."

## Inputs (read these in your own context)

- `scripts/rulings-commit-past-base-text-contract-smoke.sh` (frozen). Read it first.
- The `added-lines` command that card 501 adds in `leak_guard.py`, under `scripts/lib`. Its rules are in `stage-cards/501-leak-guard-compares-findings.md`.
- `scripts/lib/referee.py`: `commit_files` and its three callers.
- `scripts/phat-controller.sh`: `pc_card_commit` and its callers, `pc_referee_collect`, `pc_use_operator_hooks`.
- `scripts/tick.sh`: `fix_loop_record_refusal`, `fix_loop_referee_handoff`, `fix_loop_close`. Find them by name.
- `scripts/escalations.sh`: only `escalations_scan`, to see that `fix_loop.refusal` already reaches the escalation.
- `docs/tick-loop.md`: the paragraph that begins "If a repair verb refuses" and the one that names `pc_card_append`; `docs/dispatch-contract.md`: the leak guard.

Do not read anything else unless you need to; keep your context lean.

## Rules

These hold for every commit the controller makes to a card in the primary checkout: a ruling, an approval, a parked proposal, a re-brief and a fixer's note. The merge that the operator's `accept` verb makes is not one of them and stays as it is. The commit of a corrected test in the run worktree stays as it is, because card 501's guard judges that candidate before its verifier starts.

| The subscriber | What happens |
| --- | --- |
| has neither pattern file, or no executable `pre-commit` hook | The commit is made in the primary checkout, as today |
| is guarded (has either pattern file and the hook), and `added-lines` accepts the commit | It is made in a clean worktree and lands on the branch the primary checkout is on |
| is guarded, and `added-lines` refuses it | Refused |
| is guarded, and `added-lines` cannot judge | Refused, and the text says the guard could not judge |

| Then | What happens |
| --- | --- |
| Any hook, or Git, refuses the commit | Refused. Every operator hook still runs, and a protected branch still refuses |
| The branch moves at any time before the commit | Refused, and the branch keeps what moved it |
| The checkout is on another branch, or the card has uncommitted changes, before a ruling | Refused before anything is written, as today |
| The same, before `rebrief` or `propose-amendment` | Neither verb checks, as today: it appends its text and commits the card as it then stands, earlier edits included, to the branch that is checked out |
| A later step of the ruling fails | The commit is undone, as today |
| It succeeds | The branch, its index and the card on disk agree. The commit changes only the card, with today's author, message and trailers |

A refusal leaves the branch, the index, the card and any other staged or unsaved work in the checkout as they were, and no worktree behind. The one exception is today's: a refused `rebrief` or `propose-amendment` leaves its text on the card for review.

A hint: point the clean worktree's `HEAD` at the same branch. The commit then moves the branch itself, so branch protection applies and Git checks for a move. A detached commit followed by a ref update loses the first.

**How a refusal is told.** The text is one line that says what refused, such as the publish guard or a hook, and names `state/logs/<stage-id>-leak-guard.log`. It never holds a phrase, a pattern or a hook's output. All hook output, guarded or not, goes only to that log.

| Refused | The loop | Where the text appears |
| --- | --- | --- |
| A ruling | Closes with the reason that called the referee, such as `class`, as today | `fix_loop.refusal`, so also the closing log line, the `fix_loop_closed` event and the escalation. It is also the ruling's `reason` |
| A fixer's note | Collects the round as `refused` and carries on, as today | The round's `reason` |
| A fixer's note, and the loop then closes on that refused round | Closes as today, for example `repeated-refusals` | `fix_loop.refusal`, as above |

No new closing reason is added. The reason says what the loop could not settle, its readers and both schemas already accept every value used here, and `refusal` is already in both. A loop that closes as `passed` gains no refusal. The two `fix_loop.refusal` rows hold for a refusal of any cause, not only the guard's.

## Deliverables

1. `scripts/lib/leak_guard.py`: one shared routine that commits a card under these rules. `added-lines` does the comparison; do not write a second one.
2. `scripts/lib/referee.py`: rulings and approvals use it, inside the existing undo.
3. `scripts/phat-controller.sh`: `pc_card_commit` uses it, and a refused parked proposal says why.
4. `scripts/tick.sh`: a refused ruling, and a refused round the loop closes on, reach `fix_loop.refusal`.
5. `docs/tick-loop.md` and `docs/dispatch-contract.md`: when `fix_loop.refusal` is set, and how a card commit is judged and made.
6. `scripts/rulings-commit-past-base-text-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- No `--no-verify`, no skip variable, and no `core.hooksPath` that disables a hook on the commit itself. Pinning it to the operator's own hooks directory is what the controller does today.
- The pattern files are never copied into the worktree that makes the commit, and never moved or edited.
- The repo may be reached through a symlinked path. The card is still found and committed.
- No change to a schema, `scripts/escalations.sh`, the hook, the scanner or another frozen test.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/rulings-commit-past-base-text-contract-smoke.sh
- green: bash scripts/rulings-commit-past-base-text-contract-smoke.sh controls
- green: bash scripts/leak-guard-compares-findings-contract-smoke.sh
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/referee-handoff-contract-smoke.sh
- green: bash scripts/approved-parked-amendment-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh
- green: bash scripts/fixer-collection-refusal-reason-contract-smoke.sh
- green: bash scripts/repeated-fixer-refusals-contract-smoke.sh
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/fix-loop-follow-ups-contract-smoke.sh
- green: bash scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh
- green: bash scripts/evidence-only-repair-contract-smoke.sh
- green: bash scripts/environment-reverify-contract-smoke.sh
- green: bash scripts/phat-controller-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **Base text refuses nothing (P-20261230-985f).** `ruling-lands-over-strict-text`, `ruling-lands-over-personal-text`, `corrected-test-lands`, `parked-and-approved-lands`, `rebrief-follows-the-same-rules`, `loop-goes-on-after-a-ruling` and `fixer-note-lands`.
2. **Added text still does.** `ruling-that-adds-text-is-refused`, `proposal-that-adds-text-is-refused` and `fixer-note-that-adds-text-is-refused`.
3. **Every other refusal holds, and nothing is left behind.** `another-hook-refusal-is-plain`, `protected-branch-still-refuses`, `guard-that-cannot-judge-refuses`, `moved-branch-refuses` and `failed-decision-undoes-the-commit`.
4. **The refusal is named.** `loop-names-a-refused-ruling` and `fixer-note-that-adds-text-is-refused`: the same plain line is on the stage, the closing log line, the closing event and the escalation, and nothing is quoted. `loop-names-a-ruling-refused-for-another-cause`, `refused-round-of-another-cause-is-named` and `loop-that-passes-keeps-no-refusal`.
5. **What stays.** The controls, which include `guard-without-a-hook-commits-as-before` and `checkout-that-is-not-ready-refuses`. Checks 3 to 17 pass.
6. **Verifier probes.** Run these in throwaway repos with synthetic patterns, and record each command and what it showed.
   - Both docs match the tables. Each commit named in the first sentence of Rules goes through the shared routine, the `accept` merge does not, and the commit runs with the operator's hooks.
   - Install a hook that prints a marker to stdout and to stderr, once accepting and once refusing a ruling: the marker is in `state/logs/<stage-id>-leak-guard.log` and nowhere else under `state/`, the escalations or the verb's own output.
   - Run `rebrief` and `propose-amendment` with another branch checked out, then with an earlier edit on the card: the text is appended and the card committed as the table says, and with text that adds a phrase the commit is refused and the text stays on the card.
   - Record the working directory from the hook during a guarded ruling that lands: the commit's run is outside the primary checkout. The checksums of both pattern files are the same before and after.
   - Run `rebrief` on a guarded repo named through a symlink to it: the card is committed on its branch.
7. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the Scope paths changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/rulings-commit-past-base-text-contract-smoke.sh`
- **Assertions digest:** `sha256:a75ac16577f93d1e4362bc0359376cc37d05775e0ee6b0fceb5a378faeead998`
- **Oracle proof:** Red on card 501's stand-in without this change, first at `ruling-lands-over-strict-text`: the ruling is refused because the hook refuses the commit. Eighteen of the 19 risk cases exit 1 there. `failed-decision-undoes-the-commit` passes there, because it keeps today's undo, and so do the four controls. An uncommitted stand-in passes all 23 cases. All 24 altered stand-ins turn their case red. The logs are author scratch, not committed.
- **Residual risk:** A clean worktree checks out the whole base tree for each card commit. A pattern file that a subscriber tracks in Git would be present in that worktree and would refuse as today.
- **Neighbours left out:** Smokes that name a repair verb or `fix_loop.refusal` but do not commit a card, such as `scripts/fix-loop-forecast-contract-smoke.sh`, `scripts/pipeline-pair-smoke.sh`, `scripts/first-attempt-history-smoke.sh`, `scripts/verifier-not-judged-contract-smoke.sh` and `scripts/reports-show-recovered-failures-contract-smoke.sh`, and those that only read the two docs. They did not run on the stand-in and are left to the parent's full run on the merged result.
- **Preparation receipt:** Harness card. Seats, base red, stand-in, altered stand-ins, every Check on the stand-in and strict lint done. card-test is the parent's, at admission, once card 501 is on the base. Usage recorded by the parent.

## Out of scope

- Commits a chat makes by hand in the primary checkout.
- Rows already in a subscriber's attempt ledger.
- Giving a second fixer the reason the first one's note was refused.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 75 minutes
- **Spend basis:** 7M cache-inclusive tokens per worker/verifier pair. Comparable: 472-rebased-stage-names-its-landed-commit measured 5,673,906 tokens for a smaller change to the landing path. First attempt and up to nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the run worktree, and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit and the printed result line for each. A Check that times out on a busy host is run again alone, and both runs are recorded. Leave the change uncommitted. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash 3.2, Git, jq, yq and Python 3. Everything runs offline in throwaway repositories with synthetic phrases. The fixtures are read from this repo's Git history. No Check reads the process table or opens a socket.
