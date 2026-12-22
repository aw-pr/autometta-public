# Stage card 353: Card-test replays criterion commands in the Codex verifier's sandbox

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/353-card-test-replays-criterion-commands
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261219-c49c
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** scripts/card-test.sh, scripts/card-lint.sh, docs/dispatch-contract.md, scripts/card-test-replays-criterion-commands-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 implements a bounded change to two Python-in-bash scripts. Opus 5.6 verifies from the other family, and its host seat can start the real Codex launcher for criterion 3. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

Cat Herdr stages 84, 85, 87 and 88 had a GPT-6.1 Sol verifier and passed card-test on both seats. Criterion 2 of each also required `XDG_STATE_HOME="$(mktemp -d)" python3 -B -m unittest discover -s tests`, which was not a Checks row, so nothing ran it in the sandbox before queueing. The Codex sandbox denies `/bin/ps`, so the verifiers of 85 and 87 failed on two ancestry tests that no worker could repair. Stage 87 spent 1,225,387 tokens on one such verification.

The replay was chosen over a lint finding on this evidence:

- A command span is mechanically identifiable. The grammar below picks only real commands from those four cards: discovery in all four, `./cat-herdr --help` and `./als --help` in 87 and 88, two more contracts in 88, and the unfilled `python3 -B contracts/NAME.py` in 84.
- A finding cannot tell the harmless commands from the denied one. A scratch stand-in of this card, run with codex-cli 0.179.0 on clones of Cat Herdr at each card's receipt commit, gave discovery FAIL on all four, the NAME command FAIL on 84, and the other six commands PASS.
- At the commit for 87, discovery passes on the host (695 tests, exit 0) and exits 1 under `codex sandbox -P :workspace`. The two ancestry tests in `tests/test_native_status.py` are among the failures. The rest are private tmux sockets, which the replay sandbox also denies and those cards' `Requires network` seats allowed.

What stays out of reach: "every other file in `contracts`" on 84 is prose. No rule finds contract 77 there. The FAIL on the NAME command is what sends the author back to that sentence.

## Objective

When a card's verifier is a Codex seat, card-test runs each command its acceptance criteria name outside Checks in the Codex sandbox, so a denial is a FAIL in the receipt before the card is queued.

## Inputs (read these in your own context)

- `scripts/card-test.sh` (`replay`, `run_checks`, `codex_seat`, `check_card`)
- `scripts/card-lint.sh` (`declared_checks`, `outside_fences`, `inline_code_spans`, `metadata_value`, `lint_card`)
- `scripts/card-test-replays-criterion-commands-contract-smoke.sh`
- `scripts/declared-seat-gaps-contract-smoke.sh` (the subscriber fixture and offline seat launcher the smoke reuses)
- `docs/dispatch-contract.md` ("Test the card before dispatch")

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/card-lint.sh`: add the criterion commands to the `--json` plan, per the grammar table.
2. `scripts/card-test.sh`: replay them after the Checks rows, per the receipt table.
3. `docs/dispatch-contract.md`: in "Test the card before dispatch", say which criterion commands are replayed, in which seat, what each status means, and that the author answers a FAIL by adding the command to Checks with its expected colour.

`scripts/card-test-replays-criterion-commands-contract-smoke.sh` is the frozen contract test. It is in Path claims only so that it lands with the card. Do not edit it.

## Constraints

### Which text is a criterion command

| Element | Rule |
|---|---|
| Section | Numbered items (`N. ` at the start of a line) of `Acceptance criteria`, with their continuation lines and nested bullets. Text before the first item, fenced blocks and HTML comments are not read. |
| Operator criteria | Items listed in the card's `Operator criteria` metadata are not read. |
| Span | An inline code span, with one or more backticks as its delimiter. A line break inside it, with the white space around it, becomes one space. |
| Prefix | Leading `NAME=value` assignments are kept in the command and ignored when finding its first word. A value may be bare, single quoted or double quoted, and a double-quoted value may hold `$(...)`. |
| Runner | The first word is one of `bash sh zsh python python3 node npm npx pnpm yarn pytest make swift cargo go uv deno bun ruby perl` and at least one word follows it. |
| Repository program | Or the first word is a relative path containing `/` that names an executable file inside the repository. It needs a following word unless it starts with `./`, because a bare path is usually a file reference. |
| Anything else | Not a command. This includes `git`, `nl` and `grep`, absolute paths, and compounds that start with another word. |
| Already covered | A command equal to a Checks command, or to one already picked from the criteria, is not picked again. Compare the text literally after trimming. |
| Not literal | A picked command is not runnable if it contains a `<word>` placeholder, `...` or its single-character form, or a shell variable other than `HOME`, `PWD`, `TMPDIR` and `PATH` that the command does not itself assign. Shell redirection such as `< in > out` is not a placeholder. |

### What the receipt says

| Situation | Row |
|---|---|
| The verifier is not a Codex identity | No row, and nothing runs, even when the worker is Codex. |
| `Requires GUI` is true | One WARN row named `criterion-commands`, naming that field and each command. Nothing runs, because that seat is not sandboxed. |
| A command is not literal | WARN `criterion-N-command-M`, with the command and `not replayed`. |
| Exit 0 in the sandbox | PASS `criterion-N-command-M`, with the command and `exit 0`. |
| Any other result, including a timeout | FAIL `criterion-N-command-M`, with the command, the reason `replay` gives today (exit and output tail, or phase and executable) and the text `add this command to Checks`. |
| `Requires network` or `Requires agent home` is true | The command is still replayed. A FAIL also says `does not grant` and names the field, because the replay sandbox is narrower than the seat. |
| The Codex launcher is unavailable | The existing WARN `sandbox` row, once. No criterion row. The `inputs` row still follows. |

N is the criterion's number. M counts the rows of that criterion from 1. A field is true when its value is `true`, `yes` or `1` in any case.

A criterion command runs once, in the same `:workspace` sandbox as `sandbox-check-N`, in its own disposable clone. It never runs on the host: a Checks row is the author's consent to a host run and prose is not. It has no declared colour and never earns GAP. A command that is red on the base by design therefore FAILs until the author lists it as `- red:`, which is the intended answer.

These stay as they are: every existing row and its text, the order of Checks rows, the receipt's shape, exit status and advisory use by `add-stage.sh`, and `card-lint.sh` output and exit status without `--json`. Add no lint finding. Widen no sandbox. Use standard library Python only. Only the Path claims may change.

## Checks

- red: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/card-test-gap-proof-contract-smoke.sh
- green: bash scripts/card-test-phase-and-tmux-gap-contract-smoke.sh
- green: bash scripts/card-test-unavailable-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-test-dependency-baselines-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh

## Acceptance criteria

The verifier checks each criterion. Failure of any criterion is a failure of the stage.

1. Both seats run Check 1 and observe exit 0 and `PASS: 353-card-test-replays-criterion-commands` on the candidate (red on the base). Its six cases are the whole of this criterion: `denied` (the Cat Herdr sentence; FAIL with command, denial, exit and advice; `add-stage.sh` warns; listed in Checks it has no criterion row), `sandbox_only` (PASS on a card with no Checks, and no host run even when the host would fail), `seats` (Claude verifier, `Requires GUI`, the two narrower grants and their `false` forms), `grammar` (every row of the grammar table, the commands that actually ran, and unchanged plain lint output), `unavailable` and `timeout`.
2. Both seats run Checks 2 to 9 and observe exit 0 on each (all exit 0 on the base).
3. The verifier, on its host seat with the real Codex launcher, builds a disposable Git subscriber holding `parent.sh` with the one line `/bin/ps -p $$ -o ppid=`, and a card with a Claude worker, a GPT-6.1 Sol verifier, no frozen test, the one Check `- green: true` and the one criterion "Run `bash parent.sh` and `bash -c true`." It runs `scripts/card-test.sh SUBSCRIBER CARD` from the candidate and records the codex-cli and macOS versions. Expect `criterion-1-command-1` FAIL carrying `Operation not permitted`, `criterion-1-command-2` PASS, and exit 1. If the launcher cannot start, that is an environment gap and does not earn PASS. If the sandbox allows the read, record it and fail this criterion, so that the operator decides.
4. The verifier reads `git diff <dispatch-base-sha> --` for the four Path claims with the recorded SHA. It cites the lines that keep criterion commands off the host, choose the verifier's family and stop after an unavailable launcher, and confirms that deliverable 3 is present and matches the tables. It rejects a new lint finding, a changed existing row, a GAP for a criterion command, wider sandbox access and any change outside the Path claims. Anything else the verifier finds goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/card-test-replays-criterion-commands-contract-smoke.sh`
- **Assertions digest:** `sha256:dc4839e67612c1c915e1e2841d5db9cea5c46f38ba7958e2eb6b09b4830257c8`
- **Oracle proof:** At `c03c05d4` the smoke exits 1 at `FAIL: 353-card-test-replays-criterion-commands: denied: wanted one row, criterion-2-command-1, for the discovery command`, listing a receipt whose Checks rows did run in the sandbox. Run alone, each other case is red at its first new row: `sandbox_only` at the two PASS rows, `seats` at the `Requires GUI` WARN, after its Claude verifier control passes, `grammar` at the picked commands, `unavailable` at the missing `sandbox` WARN and `timeout` at the missing FAIL.
- **Residual risk:** The frozen cases use stage 248's offline seat launcher, so criterion 3 is the only live sandbox evidence. A command named only in prose, a compound that starts with another word, and a program the candidate has yet to add are not picked. A Codex worker's own commands outside Checks are not covered.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, regression rehearsal, strict lint and card-test ran. A scratch stand-in (not committed) passed the smoke on the host and under `codex sandbox -P :workspace`, and each of 25 mutants of it failed the smoke. Criterion 3 was rehearsed on the stand-in with codex-cli 0.179.0 on macOS 27.4 and gave the expected FAIL, PASS and exit 1. Of 24 card-test, card-lint and seat smokes run on the base and the stand-in, 22 exit 0 on both. `card-check-contract-smoke.sh` and `shared-preflight-contract-smoke.sh` exit 1 on both and are not Checks. No preparation usage meter ran. Cross-family cold read by the parent.

## Out of scope

Replaying Checks or criteria with `Requires network` granted. Any change to Codex sandbox access at dispatch (P-20261222-0f4c). Card-time checks in `skills/` or `templates/`. New Seat gap grammar.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit and the last output line. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, skipped criteria, an altered frozen block or changes outside Path claims fail acceptance. Record unrelated findings in `additional_findings`.

## Family-specific notes

The Codex worker runs the Checks under workspace-write. They use an offline seat launcher, disposable homes and `/tmp` replay directories, and need no network, tmux or process table. Only the Claude verifier runs the real Codex launcher, for criterion 3.
