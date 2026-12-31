# Stage card 501: The leak guard compares findings, not exit statuses

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/501-leak-guard-compares-findings
- **Source:** P-20261228-f187, approved 29 December 2026. The operator, shown this card in the plan for the batch on 31 December 2026: "Yes to all please and take your recomednations".
- **Proposal:** P-20261228-f187
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 498-interrupted-landing-finishes
- **Scope:** scripts/tick.sh, scripts/lib/leak_guard.py, scripts/lib/lifecycle_events.py, docs/dispatch-contract.md, docs/tick-loop.md, scripts/leak-guard-compares-findings-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** This code decides whether private text reaches a verifier and then the base branch, and a wrong pass is silent, so it takes Astra 6.3, at medium effort because every rule is settled below. Opus 5.6 judges from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, at c4734283; no blockers, six gaps folded in

## Surfacing concern

Before a verifier starts, `candidate_leak_guard` runs the subscriber's `pre-commit` hook on the candidate and, if it refuses, on the dispatch base. If both are refused the candidate goes through with a log line. In a repo whose base already trips a pattern, every candidate is therefore passed, and a new private phrase passes with it. This happens in a live subscriber, where a short pattern matches inside base64 fixture data.

## Objective

When the guard refuses both trees, the candidate is refused for a finding only it has, goes through with a notice when it has none, and is held when the refusal cannot be explained.

## Inputs (read these in your own context)

- `scripts/leak-guard-compares-findings-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: the functions whose names start `leak_guard_`, `candidate_leak_guard`, `write_leak_guard_verdict`, `fail_attempt_on_leak_guard`, and the block in `_process_repo_locked` that calls the guard. Find them by name.
- `scripts/git-hooks/pre-commit` and `scripts/publish-guard-strict-scan.sh`: the guard.
- `scripts/lib/lifecycle_events.py`: `emit` and `main`.
- `docs/dispatch-contract.md`, the paragraph on the leak guard; `docs/tick-loop.md`, "Lifecycle notices".

Do not read anything else unless you need to; keep your context lean.

## The comparison

The hook stays the only judge of what matches. Its output is not parsed: it stops at the first scanner that refuses, the personal scan names no line, and its format belongs to the subscriber. Instead the tick offers the hook a tree that holds only what the candidate adds. The patterns, exemptions and binary rules then come from the hook itself.

The tree of added lines holds each path outside `state/` that the candidate changes and does not delete:

| Path in the candidate | Its content in that tree |
| --- | --- |
| A file the base also has | The lines the base's version lacks, counting repeats |
| A renamed file (`git diff -M`) | The lines its old path lacks, counting repeats |
| A new file, or a text file whose old version was binary | Every line |
| A file that is binary in the candidate | As above, and still binary to the scanner |
| Anything that is not a regular file, such as a symlink | As the candidate has it |

A changed line is an added line and is judged whole, so text joined to a long old line is caught. A line that only moves within its file is old. Every path in this tree must reach the hook as newly staged, even when its added lines equal the base's file. The old lines of each renamed file, judged one file at a time, are old only if the hook also refuses them at the old path: a phrase that leaves an exempt path such as `HANDOFF.md` is new.

The strict scanner runs from the dispatch base's copy, as today, and a copy the candidate changed is scanned as content. The installed scanner and pattern files are not themselves candidate content. `scripts/check-secrets.sh` reads a whole tree, so it is not run on the added lines; the last two rows below cover it.

When the hook has refused both the candidate and the base, the first row that fits decides:

| Added lines | Candidate without pattern files | Base without pattern files | Outcome |
| --- | --- | --- | --- |
| refused | not needed | not needed | the attempt fails, as when the base passes; a reassessed stage's open loop closes as `fix-refused` |
| accepted | accepted | not needed | the verifier starts, with a log line and a notice |
| accepted | refused | accepted | the attempt fails |
| accepted | refused | refused | held as a guard that cannot judge: `leak guard: cannot attribute the refusal to a pattern` |

A run marked "not needed" does not change the outcome. An exit other than 0 or 1 from a run that is needed, or a tree for it that cannot be built, is held as well. A hook refusal that is not a pattern finding is therefore the candidate's if only the candidate has it, and is held if both have it. Holding loses nothing, because a landing runs the same hook in a worktree without pattern files and would be refused there. A path the hook refuses by name, such as a `.log` file, is the candidate's if the candidate changes it.

## Deliverables

1. `scripts/lib/leak_guard.py`, new, with the command `added-lines REPO BASE TREE HOOK`. BASE is a commit and TREE a tree or commit. It reads the pattern files at the top of REPO. It exits 0 when the hook accepts the added lines, 1 when it refuses them and 2 when it cannot judge, and leaves no worktree behind. Its output may quote findings, so every caller must send both streams to the guard's log. Card 502 calls it.
2. `scripts/tick.sh`: the second table. Everything before the second refusal stays as it is.
3. `scripts/tick.sh`: the verdict's evidence must not say the base passed when it did not.
4. `scripts/lib/lifecycle_events.py`, called from the tick: one `leak_guard_masked` notice for each candidate, however many times its verifier is started, with the stage, `wake_action` false, `evidence` naming the guard's log and always the same summary: `Leak guard masked: the dispatch base already holds findings; this candidate adds none`. A fixer round makes a new candidate. No notice when the guard passes, refuses or holds. A notice that cannot be written does not stop the verifier.
5. `docs/dispatch-contract.md`: replace the sentences that say a second refusal starts the verifier and permits an additional finding with the rules above, including the hold. `docs/tick-loop.md`, "Lifecycle notices": one entry for the notice.
6. `scripts/leak-guard-compares-findings-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- No phrase and no pattern reaches the tick log, a verdict, state, an escalation, a notice or a commit message. Only `state/logs/<stage-id>-leak-guard.log` holds hook output.
- The operator's checkout, the run worktree and the candidate are left as they were. Scratch commits, trees and blobs go to a scratch object store, as `leak_guard_scan` does now.
- A repo with no pattern file, a clean candidate, and a candidate refused where the base passes behave as today.
- No change to the hook, the scanner, `scripts/phat-controller.sh`, a schema or another frozen test. The notice is not added to the kinds that wake a chat.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/leak-guard-compares-findings-contract-smoke.sh
- green: bash scripts/leak-guard-compares-findings-contract-smoke.sh controls
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/publish-guard-strict-smoke.sh
- green: bash scripts/contract-check-fails-attempt-contract-smoke.sh
- green: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/dispatch-fault-halts-are-labelled-contract-smoke.sh
- green: bash scripts/finished-notice-precedes-landing-contract-smoke.sh
- green: bash scripts/rebased-stage-names-its-landed-commit-contract-smoke.sh
- green: bash scripts/card-conflict-opens-no-loop-contract-smoke.sh
- green: bash scripts/operator-hold-is-announced-contract-smoke.sh
- green: bash scripts/loop-notices-contract-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/automatic-retry-after-reap-contract-smoke.sh
- green: bash scripts/reassess-same-visit-contract-smoke.sh
- green: bash scripts/escalations-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/owed-prose-truth-ups-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **A new finding fails the attempt (P-20261228-f187).** `new-phrase-in-a-file-the-base-trips`, `same-phrase-a-second-time`, `new-phrase-on-a-long-line`, `pattern-in-the-other-file`, `old-phrase-leaves-an-exempt-path`, `renamed-file-gains-a-phrase`, `binary-becomes-text`, `worker-scanner-is-content`, `path-the-hook-refuses-by-name`, `absolute-symlink-is-refused`, `new-phrase-beside-an-unexplained-refusal`, `reassessed-finding-closes-the-loop` and `chained-check-refuses-the-candidate-alone`.
2. **An old finding does not.** `old-finding-passes-with-a-notice`, `moved-line-is-old`, `renamed-file-is-old`, `deleted-file-is-no-finding`, `binary-stays-binary`, `relative-symlink-is-no-finding`, `installed-scanner-is-not-the-candidates`, `exempt-path-stays-exempt`, `one-notice-for-a-candidate` and `changed-candidate-is-announced-again`.
3. **An unexplained refusal is held.** `chained-check-refuses-both`, `unexpected-exit-is-not-a-pass` and `tree-that-cannot-be-built-is-not-a-pass`.
4. **The command and the controls.** `command-judges-a-commit`, `clean-candidate-makes-no-notice` and `unwritable-notice-does-not-stop-the-verifier`.
5. **Nothing leaks.** Every case checks that no phrase or pattern is quoted outside the guard's log. Checks 3 to 18 pass.
6. **By reading.** The verifier compares the two passages in the docs with the tables, and confirms that scratch objects do not reach the subscriber's object store.
7. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the Scope paths changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/leak-guard-compares-findings-contract-smoke.sh`
- **Assertions digest:** `sha256:c92d29a1a57d404a2ae316cfe83a6d8d97d47924b69d9263d3375348a930423a`
- **Oracle proof:** Red on `a0b780d3`, first at `new-phrase-in-a-file-the-base-trips`: "a verifier started on a candidate that adds a finding". All 27 risk cases exit 1 there, each on its own assertion, and both controls pass. An uncommitted stand-in passes all 29 cases. Of 44 altered stand-ins, 42 turn their case red. The other two change no outcome: a symlink left out of the added lines is still refused by the runs without pattern files, and a deleted file has no new lines to read. The logs are author scratch, not committed.
- **Residual risk:** A line that moves to another file, or an edit to a line that already holds an old finding, counts as new. That refuses more than it must, never less. If the base's strict scanner is missing, the strict patterns are not judged, as today.
- **Neighbours left out:** The other smokes strict lint names share a file with this change but read neither the guard nor its notice. They are left to the parent's full run on the merged result. The author ran 105 smokes on the stand-in, chosen from those that read a changed function, a lifecycle notice or these docs, and all passed.
- **Preparation receipt:** Harness card. Seats, base red, stand-in, altered stand-ins, regression rehearsal, strict lint and card-test done. Usage recorded by the parent.

## Out of scope

- The canonical hook and a subscriber's scanner.
- A referee's ruling or a fixer's note committed in the primary checkout (card 502).
- Findings already on a base branch.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair. Comparable: 472-rebased-stage-names-its-landed-commit, a change to the same script with a run of landing smokes, measured 5,673,906 tokens. First attempt and up to nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the run worktree, and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit and the printed result line for each. A Check that times out on a busy host is run again alone, and both runs are recorded. Leave the change uncommitted. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash 3.2, Git, jq, yq and Python 3. Everything runs offline in throwaway repositories with synthetic phrases. No Check reads the process table or opens a socket.
