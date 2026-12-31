# Stage card 496: The smokes give the same answer under load

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/496-smokes-hold-under-load
- **Source:** Harness review, 29 December 2026, P-20261229-1e82 and P-20261229-c63f
- **Approval:** the operator, 31 December 2026, shown the plan and four numbered decisions with a recommendation each: "Yes to all please and take your recomednations". Decision 1: card 279's test pins only its declaration line. Decision 2: this card repairs the pipes throughout card-lint-smoke.sh and the loose ones in the other smokes, and lists those in other frozen blocks.
- **Proposal:** P-20261229-c63f
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** scripts/card-lint-smoke.sh, scripts/fleet-watch-smoke.sh, scripts/lesson-receipts-smoke.sh, scripts/proposals-smoke.sh, scripts/repo-ticker-smoke.sh, scripts/state-branch-smoke.sh, scripts/ticker-spend-smoke.sh, scripts/verifier-route-matrix-smoke.sh, tests/contract-gate-smoke.sh, scripts/usage-smoke-declaration-contract-smoke.sh, stage-cards/157-a-card-is-linted-before-it-is-queued.md, stage-cards/279-usage-smoke-declaration.md, scripts/smokes-hold-under-load-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at medium effort for a mechanical edit with exact rules. Opus 5.6 judges from the other family that no assertion changed meaning.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, at 485f8a43; findings folded in

## Surfacing concern

With `pipefail` on, `COMMAND | grep -q PATTERN` can fail although the pattern is there: grep exits at the first match, COMMAND takes SIGPIPE and the pipeline reports that. It made card-lint-smoke.sh red once in the baseline of 29 December, printing the very note it said was missing. A negative assertion of this form is worse: it passes although the forbidden text is there.

Separately, card 279's test pins every byte of claude-usage-segments-smoke.sh, so commit 0fb9a685, which added cases to that smoke, turned it red.

## Objective

Every loose assertion in nine smokes, and the four in card 157's block, gives the same answer whatever the load. Card 279's test protects its declaration line and nothing else.

## Inputs (read these in your own context)

- `scripts/smokes-hold-under-load-contract-smoke.sh` (frozen). Read it first.
- The files in Scope, at the lines `grep -n 'grep.*-[A-Za-z]*q'` finds.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. The 43 lines below, repaired by the table of rules.

| File | Lines that pipe into a quiet grep |
| --- | --- |
| `scripts/card-lint-smoke.sh` | 9, of which 4 are in card 157's block |
| `scripts/fleet-watch-smoke.sh` | 3 |
| `scripts/lesson-receipts-smoke.sh` | 2 |
| `scripts/proposals-smoke.sh` | 18 |
| `scripts/repo-ticker-smoke.sh` | 1 |
| `scripts/state-branch-smoke.sh` | 4. The one in card 116's block stays |
| `scripts/ticker-spend-smoke.sh` | 4 |
| `scripts/verifier-route-matrix-smoke.sh` | 1 |
| `tests/contract-gate-smoke.sh` | 1 |

| What feeds grep | Repair |
| --- | --- |
| A variable, through `printf` | `grep -q PATTERN <<<"$variable"` |
| A command, in an assertion that wants a match | `seen="$(COMMAND)" && grep -q PATTERN <<<"$seen"`, so that a command that exits non-zero still fails the assertion |
| A command, in an assertion that wants no match | `seen="$(COMMAND)"` as a statement of its own at the top level, then the grep. A command that exits non-zero now stops the smoke. Before, it passed the assertion unread |
| The same, where the assertion stands inside `"$(...)"`: the `ls-tree` line of `scripts/state-branch-smoke.sh` | The capture is a statement before the whole `check` call, not inside the `"$(...)"`. Bash 3.2 drops `errexit` there, so a bare capture would let a failed command through |

2. `scripts/card-lint-smoke.sh`, card 157's frozen block. This card authorises one amendment, these four lines, and nothing else in the block moves. The digest is exact, so copy the text exactly.

```text
  grep -Eq "^card-lint: ERROR .*/$id\.md: $check: " <<<"$out" \
  grep -Eq "^card-lint: WARN .*/$id\.md: $check: " <<<"$out" \
grep -Eq '^card-lint: OK .*/20-good\.md$' <<<"$out" \
grep -Eq '^card-lint: OK .*/20-good\.md$' <<<"$both" \
```

3. `scripts/usage-smoke-declaration-contract-smoke.sh`, card 279's frozen block. This card authorises one amendment: remove the line `from hashlib import sha256` and the two lines from `if sha256(` to `return "unexpected edit to the usage regression"`. Nothing else moves.

| Owning card | Digest before | Digest after |
| --- | --- | --- |
| 157 | `b6d3cfde3cab2fed1bf4df98674e6fa43821a75a16589882f05cb9c955b52ef1` | `4f639e123d59338f0bd6f3d80c40a05c89a210521a6a51c7478e9ed236fce527` |
| 279 | `bcc57400be57f6c88a6ab6663d0757b20f3252790531e36e629d7478fc4c4ab5` | `5c2a148bd6c8873519ebc57039231cabb91a55833bcf082a05d11e9d2b6756a0` |

| Assertion in the two blocks | Standing |
| --- | --- |
| 157: the four lines above | moves in form only: same options, same pattern, same text read |
| 157: every other line | carried forward |
| 279: the marker line is present, second and exact | carried forward |
| 279: every other byte of the usage smoke matches a digest | removed, decision 1 |

4. `stage-cards/157-a-card-is-linted-before-it-is-queued.md` and `stage-cards/279-usage-smoke-declaration.md`: in each, the `Assertions digest` line takes the digest after, in the form it has now. At the end append a blank line, `## Amendment, <day> <month> <year>` with the date of the change, a blank line and a note, which ends the card. The note names card 496, quotes the operator's words on this card's Approval line exactly as spelt there, and gives the path of the amended smoke, why the lines moved, what the test still proves, and both digests.

## Constraints

- No assertion changes meaning. Each grep keeps its options and its pattern character for character, each failure message stays, and no assertion is added, dropped or reversed.
- Write no quiet grep that reads from a pipe or from `< <(COMMAND)`, which loses the exit status.
- The same form stays, untouched, inside other cards' frozen blocks: 177 pipes in 69 files, listed under Out of scope.
- A removal is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script. Claude Code prompts for a removal it cannot inspect, and no rule can allow it.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/smokes-hold-under-load-contract-smoke.sh
- green: bash scripts/smokes-hold-under-load-contract-smoke.sh kept
- red: bash scripts/usage-smoke-declaration-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/fleet-watch-smoke.sh
- green: bash scripts/lesson-receipts-smoke.sh
- green: bash scripts/proposals-smoke.sh
- green: bash scripts/repo-ticker-smoke.sh
- green: bash scripts/state-branch-smoke.sh
- green: bash scripts/ticker-spend-smoke.sh
- green: bash scripts/verifier-route-matrix-smoke.sh
- green: bash tests/contract-gate-smoke.sh
- green: bash scripts/claude-usage-segments-smoke.sh
- green: bash scripts/contract-optout-smoke.sh
- green: bash scripts/strong-seating-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The form is gone (P-20261229-c63f).** `piped`: no line in the nine files pipes into a quiet grep, however it is spelt, apart from card 116's, and none reads a process substitution.
2. **Length and load no longer decide.** `flooded`: three of the smokes pass when the script they read prints 300,000 bytes after the match, which fails the old form every time. `bites`: planted forbidden text turns three negative assertions red, long output included.
3. **A failing command still fails its assertion.** `status`: three script calls, and the two `git` calls that `scripts/state-branch-smoke.sh` reads inside `"$(...)"`.
4. **Card 279's test holds one line (P-20261229-1e82).** `declaration`, and Check 3.
5. **No assertion changed meaning.** Check 2, `kept`, compares every quiet grep in the nine files with `HEAD`. The verifier reads the diff of each of the 43 lines and confirms that a match and a miss lead where they did, and that each failure message is unchanged.
6. **Both amendments are the listed ones, on record.** `owners`. The verifier reads both notes against Deliverable 4 and runs `bash scripts/check-contract-test-gate.sh --verify-card CARD --base <dispatch-base-sha>` for cards 157 and 279, which exits 0.
7. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/smokes-hold-under-load-contract-smoke.sh`
- **Assertions digest:** `sha256:79dcf5fd6bd620047ff7a9409958361b685ec2dde2e901ea961a11d9f4b436fc`
- **Oracle proof:** Red on `a0b780d3`, exit 1, first at `piped: 43 lines still pipe into a quiet grep, first scripts/card-lint-smoke.sh`. `flooded`, `bites`, `status`, `declaration` and `owners` are red there too, and `kept` passes. A disposable stand-in that makes the 43 edits and both amendments passes every case. Seventeen altered stand-ins each fail the case meant for them: the old form once, the old form under length, the old negative form, a dropped negative in `scripts/proposals-smoke.sh` and in `scripts/card-lint-smoke.sh`, a failing command ignored in a positive, a negative and `scripts/fleet-watch-smoke.sh`, a capture left inside `"$(...)"` for each of the two `git` calls, a quiet grep on a process substitution, a loosened pattern, a missing declaration, a declaration on the third line, another line changed in card 157's block, changed history on card 279, and a misquoted approval
- **Residual risk:** `piped` reads text, so a quiet grep reached through a variable or a function would escape it. `flooded` drives three of the nine smokes; the rest rest on `piped`. `owners` pins both new digests, so a later authorised amendment of either block turns it red. `kept` compares with `HEAD` and means something only before the landing, so the whole test leaves it out.
- **Preparation receipt:** On the stand-in every Check exits 0. Checks 1 and 2 were run again on the final text of the test. Checks 3 to 15 were run before the cold read, and neither the stand-in nor those smokes have changed since. `scripts/case-arm-assertions-contract-smoke.sh` and `scripts/reassessment-bare-tests-can-fail-contract-smoke.sh`, which read these smokes as text, exit 0 too. They are left out of Checks because they take three and five minutes. The parent runs card-test on the commit it queues. Repeat run of 14 more neighbours: pending

## Out of scope

The pipes into a quiet grep in other cards' frozen blocks, counted by smoke (a line can hold more than one; the `-contract` and `-smoke.sh` endings left off): approved-parked-amendment 1, attempt-ledger 3, automatic-retry-after-reap 2, budget-fail-closed 2, canonical-ledger 3, cap-and-hold-verbs 2, card-template-fields 4, card-test 1, card-text-atomic 2, case-arm-assertions 1, contract-check-fails-attempt 8, contract-gate-digest-line 6, corrected-contract-base 2, cost-tolerance-resolver 4, escalations 4, evidence-only-repair 4, fable-default 8, failed-stage-not-awaiting 1, first-attempt-history 3, fix-loop 1, fix-loop-follow-ups 1, fix-loop-waits-for-pipeline-tail 1, fixer-role 2, fixer-role-follow-ups 3, fleet-fire-parallel 3, fleet-watch-sees-parked-and-waiting 1, halt-guards 2, hermetic-smokes 1, killed-and-refused-roles-are-accounted 1, landing-carries-the-accepted-card 1, landing-correctness 1, landing-hygiene 3, landing-subject-from-card 1, launchagent-fleet 1, ledger-recurrence-event 7, limit-resume 2, loop-policy-docs 2, negated-assertions 1, one-history-copy 1, operator-hold-is-announced 5, panel-cleanup 1, panel-run-tree 5, pipeline-eligibility-is-explained 1, preparation-launcher 1, preserve-stays-inside 3, preserved-work-and-candidate-leaks 7, prompt-scratch-and-scope 1, provider-error-classification 1, ready-siblings-landing 4, reassessment-waits-for-idle 1, referee 2, review-due-notice 4, session-start-escalations 8, stacked-start 3, state-branch 1, status-live-agents-when-off 1, status-loop-label 1, tail-liveness 1, tail-rebase-stash 3, tick-stops-leaving-loose-objects 1, ticker-shared-reader 1, tier-checks 10, unwatched-fleet-escalates 3, verifier-evidence-per-dispatch 2, verifier-launch-hygiene 2, verifier-prompt-from-base 2, verify-collected-fix 1, wake-lease-until 1, worker-prompt-guidance 3.

One loose line, the `Hook-Receipt` one in `scripts/reassessment-landing-smoke.sh`: card 437 pins that whole file, and one line is not worth amending it.

The same form in the scripts themselves (`tick.sh`, `attach.sh`, `candidate-viability.sh` and others), which is a change of behaviour. A lint rule against it.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 2.6M cache-inclusive tokens per worker/verifier pair. 466-cost-smoke-switches-sharing-off, a smoke repair with an amendment, took 2,636,963. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. Homes and ledgers are disposable stand-ins. No network or live credentials.
