# Stage card 424: One command runs a card's Checks one at a time

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/424-run-checks
- **Source:** Weekly backlog, 23 December 2026. Carded on the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261223-f82e
- **Capabilities:** orchestration
- **Path claims:** scripts/run-checks.sh, skills/autometta-run-design/SKILL.md, scripts/run-checks-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at high effort for one new script that holds child processes and a resumable file. Opus 5.6 checks from the other family that it cannot report a stale or missing result as a pass.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `46037187`. Findings folded in at the commit titled `card(424): fold in the cold read`.

## Surfacing concern

Both roles run a card's Checks by hand, and it goes wrong in two ways. On 22 December 2026 the verifier of stage 380 began one at a time, was told by its own client to run slow commands together, and started four card-test smokes and a base run at once. Two then failed on wall-clock limits, which cost a referee round and a second verification. In 34 of the batch's 51 Claude sessions Checks were started in parallel. Workers do the opposite and poll: 86 of the 104 tool calls of the stage 350 worker only waited, and each one sent the whole context again.

A list of Checks often outlasts one tool call, and a one-shot session cannot wait for a background job. One long call is therefore not enough: the command has to carry on where the last call stopped.

## Objective

One command runs a card's Checks one at a time, over as many calls as it takes, and leaves one result file.

## Inputs (read these in your own context)

- `scripts/run-checks-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-lint.sh` (`declared_checks`, `lint_card`): `--json` gives the parsed rows as `checks`.
- `scripts/batch-baseline.sh` (`run_child`): how a child's process group is ended on this machine.
- `skills/autometta-run-design/SKILL.md`: "Card scope".

## Deliverables

1. `scripts/run-checks.sh` (new, executable), as below.
2. `skills/autometta-run-design/SKILL.md`, "Card scope": one passage. Each card's `Dispatch envelope` tells the worker and the verifier to run its Checks with `scripts/run-checks.sh --out FILE CARD` and to repeat the same call while it exits 3. It runs them one at a time. FILE goes in the verifier's evidence directory or the worker's temporary directory, never among the deliverables.

`bash scripts/run-checks.sh --out FILE [--timeout SECS] [--stop-after SECS] CARD...`

| Rule | Behaviour |
| --- | --- |
| What runs | Every row of `## Checks`, qualified rows included, in card order. With several cards, a command that repeats runs once, under the first card that has it. |
| Where | In the root of the checkout that holds the cards, which is one checkout: cards from two are refused. It runs them through `bash -c`, with no standard input and the caller's environment. |
| Colours | Not judged. They describe the base; the exit is recorded as it is. |
| `--timeout` | Seconds for one Check, 600 when absent. A Check past it is recorded as 124 and its process group is killed. |
| `--stop-after` | Seconds after which this call starts no further Check, 300 when absent. |
| Next call | Runs the Checks that have no result yet. When all have one, it reports them and runs nothing. |
| What FILE belongs to | One checkout, by its path, and one list of Checks: the cards, their order and their commands. With any of these changed, every result is dropped and the run starts again. Other limits do not restart it, so a recorded 124 stays: use a new FILE to run it again. |
| Changed checkout | If `HEAD`, or the content or executable bit of any tracked or untracked file that is not ignored, differs from what it was after the last recorded Check, every result is dropped and the run starts again. A deleted file counts, and a link counts by its target. FILE itself does not count. A change made while a Check ran, whoever made it, marks that Check's row and does not restart the run: the results before it stand. |
| Second run | While one is live in a checkout, another there is refused, whatever its FILE. |
| Cut off | On SIGTERM or SIGINT sent to its process group or to it alone, the running Check's process group is killed and gets no result. If that Check had changed the checkout, the next call starts again. A last line without its newline is dropped by the next call. |

| Exit | Meaning |
| --- | --- |
| 0 | Every Check has run and exited 0 |
| 1 | Every Check has run and at least one did not exit 0, in this call or an earlier one |
| 2 | Refused, with the reason on standard error. Nothing ran. FILE was neither created nor changed. |
| 3 | Checks are left. Run the same command again. |

It refuses an absent card, a card whose Checks are missing or malformed (also beside a good card), a bad option, and a FILE that holds anything this command did not write, apart from such an unfinished last line after its own first line. Lint findings about anything but the Checks do not matter to it.

FILE is JSON Lines. After a first line of the worker's own design there is one line for each Check: `card` (the stage id), `check` (its number on that card), `command`, `exit`, `seconds`, `load_before` and `load_after` (the one-minute load average), `output` (at least the last 1,000 bytes) and `changed_tree`. Standard output has one line for each Check, the last lines of a failed Check's output, and a summary such as `3 of 3`.

## Constraints

- Take the Checks from `scripts/card-lint.sh --json`. Do not parse the section again.
- `scripts/card-test.sh` and `scripts/batch-baseline.sh` answer other questions and stay as they are.
- Nothing is written in the checkout except FILE, if the caller puts it there.
- `templates/worker-prompt.md` and `templates/verifier-prompt.md` stay as they are. Both are at their size limits.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/run-checks-contract-smoke.sh
- green: bash scripts/run-design-modes-contract-smoke.sh
- green: bash scripts/run-design-batch-preparation-contract-smoke.sh
- green: bash scripts/preparation-tiers-contract-smoke.sh
- green: bash scripts/preparation-trial-contract-smoke.sh
- green: bash scripts/oracle-and-card-review-guidance-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The Checks run one at a time into one file (P-20261223-f82e).** `one_file`, `all_pass`, `output` and `several_cards`.
2. **A long list is finished over several calls, and no result is lost or run twice.** `goes_on` and `interrupted`. `interrupted_alone` gives the one exception.
3. **A result is used only for the checkout and Checks it was measured on.** `changed_tree` and `bound`. A change that a Check itself makes is the exception, and is marked: `check_writes`.
4. **It ends what it started, and is the only run in its checkout.** `times_out`, `interrupted`, `interrupted_alone` and `one_at_a_time`.
5. **It refuses rather than guesses.** `refuses`.
6. **Both roles are told.** `skill`. The verifier quotes the passage and confirms that it promises nothing the script does not do.
7. **It works on a real card.** The verifier runs `scripts/run-checks.sh` with this card and a FILE in its evidence directory, repeating the call while it exits 3, and cites FILE for the exits of all nine Checks.
8. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short --untracked-files=all` for uncommitted work, new files included. Only claimed paths changed, and in the skill only the one passage. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/run-checks-contract-smoke.sh`
- **Assertions digest:** `sha256:75dbd439fee67b29eb3bc69447b92d0ea1efee242d9f50c4e097a1b5be4391fa`
- **Oracle proof:** At `7c1cc006`, and again on the build clone's dev at `d4fe8df9` with cards 375, 414 and 417 landed, Check 1 exits 1: `one_file: scripts/run-checks.sh is missing`. Every other case is red the same way or on its own first line, `skill` on its missing passage. All fourteen pass on a disposable stand-in built on `d4fe8df9`, on the host and in the Codex worker sandbox (`n424.log`). Forty-seven altered stand-ins each turned their named case red, among them a runner that stops at the first red, one that keeps a half-written row, one that drops the lock, one that takes the results of another card or checkout and the passage in a comment (`mut424d.log`). One more changed nothing observable and is not counted. The other eight Checks exit 0 on that stand-in, run through its own `scripts/run-checks.sh` (`self424.jsonl`). The seventeen existing smokes that read the run-design skill or run the linter gave the same exits on the base and on an earlier form of the stand-in (`reg424.log`). The logs and the stand-in are author scratch, not committed.
- **Residual risk:** A role can still start Checks by hand. The client's advice to run slow commands together stays, and the prompts do not name this command, so only the card's envelope does. A Check that needs longer than one tool call may last is cut off at every call and never gets a result; its card must then say how to run it. A Check that is cut off each time after changing the checkout restarts the run each time. If the client kills this command with SIGKILL, the running Check survives it.
- **Preparation receipt:** Harness card. Seats checked: no Check needs the process table, the network or a browser. Readers of the skill searched for. Base red, stand-in green on both seats, altered stand-ins and existing smokes recorded above. Usage recorded by the parent.

## Out of scope

The wording of both role prompts. What a dispatched Claude role inherits from its client. Judging colours, comparing with a base, or running a Check again after a timeout. `scripts/card-test.sh`.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.5M cache-inclusive tokens per worker/verifier pair, from 6.0M measured for card 378 (a new script of this kind with the same pairing, one fixer round and two verifiers included). Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run Check 1 directly until the new script passes it. Then the worker and the verifier each run all the Checks with `bash scripts/run-checks.sh --out FILE stage-cards/424-run-checks.md`, and repeat the same call while it exits 3. The worker's FILE is in its temporary directory and the verifier's in its evidence directory.

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash, Git and Python 3. A Codex role's directory for FILE is `$TMPDIR`. Everything runs offline in temporary repositories.
