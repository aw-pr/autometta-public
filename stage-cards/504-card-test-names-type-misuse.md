# Stage card 504: Card-test warns when a red Check misuses a type that already exists

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/504-card-test-names-type-misuse
- **Source:** Harness review, 31 December 2026, P-20261231-949f, approved as "an advisory warning, not a refusal". Operator, 31 December 2026, shown the plan of this batch: "Yes to all please and take your recomednations".
- **Proposal:** P-20261231-949f
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 503-card-test-gui-verifier-access
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** scripts/card-test.sh, docs/dispatch-contract.md, scripts/card-test-names-type-misuse-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at medium effort for one closed table of patterns and one extra row in one script. Opus 5.6 judges from the other family that no verdict moves.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026; findings folded in

## Surfacing concern

The frozen test of emergence-viewer card 111 was written against a stand-in for card 107. It called an initialiser with six arguments where the landed one takes nine. Card-test had no replay runner for a Swift test, so its red proof was the card's red Check, which any compile failure satisfies. The worker spent 2.45M tokens before it reported that the test could not compile. The receipt keeps the last 1,000 bytes of what a Check printed, and there they held only a linker path and `error: Build failed`.

## Objective

When a Check that is red as expected printed a compiler error about a type that already exists, card-test says so in a WARN row of its own.

## Inputs (read these in your own context)

- `scripts/card-test-names-type-misuse-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-test.sh`: `record`, `run`, `server_start_failure` and `replay`.
- `docs/dispatch-contract.md`: the passage from "Commit the card and test on the intended dispatch base" to "Read the results in order".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/card-test.sh`: the row described below.
2. `docs/dispatch-contract.md`, in the passage named under Inputs: a short paragraph on what a `check-N-types` WARN reports and what to do about it.

The errors, a closed list. Letters in capitals stand for any text.

| Language and form | These earn the warning |
| --- | --- |
| Swift: `PATH.swift:LINE:COLUMN: error: MESSAGE` | `missing argument for parameter X in call`, `missing arguments for parameters X in call` |
| | `extra argument X in call`, `extra argument in call`, `extra arguments at positions X in call` |
| | `argument passed to call that takes no arguments` |
| | `missing argument label X in call`, `extraneous argument label X in call`, `incorrect argument label in call (have X, expected Y)`, and each with `labels` |
| | `argument X must precede argument Y` |
| | `cannot assign to property: X is a 'let' constant`, `X is a get-only property`, `X setter is inaccessible` |
| | `cannot assign through subscript: subscript is get-only` |
| TypeScript: `PATH(LINE,COLUMN): error TSn: MESSAGE` or `PATH:LINE:COLUMN - error TSn: MESSAGE` | TS2554, TS2555: the number of arguments |
| | TS2540, TS2542: a read-only member |
| | TS2739, TS2740, TS2741: a required property is missing |

Everything else is silent. These were considered and stay silent: a name, type, member, module or export that cannot be found (the red a card expects: Swift `cannot find`, `has no member`, `no such module`; TS2304, TS2305, TS2307, TS2339, TS2551, TS2353), a type that does not convert (TS2345 and the Swift form), a private member (TS2341 and the Swift form), an assignment to a constant variable (TS2588), a warning, and the same words in any other form of line.

| Subject | Rule |
| --- | --- |
| Which replays are read | The host replay of the frozen test and of each Check, when it was expected to be red, was red, and its own row is PASS. Not the sandbox replays, which run the same code, and not criterion commands |
| What is read | All the replay printed, not the tail on the receipt. Colour codes are removed. Bytes that are not text do not stop the reading |
| The row | WARN, named after the Check with `-types` added (`check-1-types`, `frozen-test-types`), directly after that Check's row |
| Its reason | `compiler errors about types that already exist: `, then the errors separated by `; `, then `. Expected only if this card changes that signature` |
| An error's text | The line as printed, with the disposable checkout's path removed, so that it starts at the repository. Only its first 300 characters |
| How many | The first three, in the order printed. With more, `; and N more` after the third |
| Repeats | An error counts once in a run. One already named or counted under an earlier Check is left out, and a Check with nothing new earns no row |

## Constraints

- Advice only. The exit status, every other row, the outputs on the receipt and the receipt's form stay as they are. `scripts/add-stage.sh` already accepts PASS, WARN and GAP, and does not change.
- No compiler is run, and none is looked for.
- No frozen test of another card changes.
- A removal that the worker or the verifier runs is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script. Claude Code prompts for a removal it cannot inspect, and no rule can allow it. This governs the commands they run, not code inside the frozen test.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/card-test-names-type-misuse-contract-smoke.sh
- green: bash scripts/card-test-names-type-misuse-contract-smoke.sh swift_quiet
- green: bash scripts/card-test-names-type-misuse-contract-smoke.sh typescript_quiet
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-test-replay-and-codex-rules-contract-smoke.sh
- green: bash scripts/server-start-and-remotes-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/one-history-copy-contract-smoke.sh
- red/green after 503-card-test-gui-verifier-access: bash scripts/gui-verifier-replay-access-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The listed errors are named (P-20261231-949f).** `swift`, `typescript` and `pretty`: one Check per message, each in a compiler's own words, the one from card 111 first.
2. **Nothing else is.** `swift_quiet` and `typescript_quiet`, which are green on the base too. They hold a listed message in a warning and in a plain log line as well.
3. **The whole output is read.** `beyond_the_tail` puts the error in the middle of a long build log. `odd_output` puts it among bytes that are not text, and beside a server that never started.
4. **The row is what the table says.** `bounded`, `long_line`, `said_once`, `frozen_test`, `only_an_expected_red` and `criterion_command`.
5. **It is advice.** `advisory`: exit 0, the Check's own row and the sandbox row unchanged, and `scripts/add-stage.sh` takes the receipt as passing. Every case also holds the receipt to its present fields, and `outputs_kept` holds the output of a warned Check to the bytes it has today. Checks 4 to 9 are green.
6. **The document is true.** `docs`, and the verifier reads the paragraph against the tables.
7. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/card-test-names-type-misuse-contract-smoke.sh`
- **Assertions digest:** `sha256:35fe059fbd37a846c4520dc22c6a9923d5588344115c4c2b57f4e259c910db46`
- **Oracle proof:** Red on `a0b780d3`, exit 1, at the first message of `swift`, the one from card 111. `swift_quiet`, `typescript_quiet` and `criterion_command` pass on it. A disposable stand-in passes every case. Twenty-two altered stand-ins each fail the case meant for them: only the tail read, missing names warned about, every TypeScript error warned about, the colon form missed, four errors named, a cut at 299 and at 301 characters, repeats named again, green Checks read, sandbox replays read, a FAIL in place of the warning, bytes that are not text refused, the frozen test left out, no closing sentence, errors joined by commas, the count joined otherwise, a field added to the receipt, the plural of an extraneous label missed, an error only counted before named again, a TypeScript code matched in a warning, one matched in a log line, and a warned Check's output changed on the receipt
- **Residual risk:** The messages are those of Swift 6.4 and TypeScript 5.9.3, and a later compiler may reword them, which makes the row silent, never wrong. A runner that writes the compiler's output to a file and prints only its path is not seen. A card that changes a signature on purpose earns a warning it can disregard.
- **Preparation receipt:** On the stand-in, which stands on card 503's, every Check exits 0, run one at a time at the final digest. Lint names more smokes that read `scripts/card-test.sh` or `docs/dispatch-contract.md`. They are left out of Checks because they cover other passages and card-test's other rows, which do not change. The parent runs the full suite on the merged result

## Out of scope

Running a type check. Refusing or failing a card. Other languages. A replay runner for Swift or TypeScript tests. Rechecking waiting cards when a dependency lands.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 1.7M cache-inclusive tokens per worker/verifier pair. 471-server-start-and-remotes, a pattern and a row in the same script, took 1,697,394. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. Compiler output is a fixture. No compiler, network or live credentials.

## Recovery log

- Fixer round 1, dispatched 2026-12-31T19:08:06Z on base 5ea21436dfa62643edc44db3e92b1f003fb88dc4. Fixed from b40fe345d001fe0fd303126197e6e4e89b6ece8a (wip/504-card-test-names-type-misuse-attempt-1) in f406f360a743a4abc55e74acaf637ac3ce45cd95. Checkout path normalisation applied only at the start of compiler diagnostics. Checkout-specific paths in their messages consumed the display limit and prevented deduplication across host replays.. Evidence in state/uat/504-card-test-names-type-misuse/fix/1/evidence.md.

## Amendment, 31 December 2026

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. In `scripts/card-test-names-type-misuse-contract-smoke.sh`, the `only_an_expected_red` case moves: the passing green's PASS is read from `sandbox-check-1`, where it was read from `check-1`, and the case now also requires that no `check-1` row exists. The other three rows and the single `check-4-types` warning are as frozen.

The assertions digest moves from `sha256:26315f85190cfca7b10abc2994fe60e711260921a112e5f9d5852c18d20e231d` to `sha256:35fe059fbd37a846c4520dc22c6a9923d5588344115c4c2b57f4e259c910db46`.
