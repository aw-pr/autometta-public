# Stage card 355: The contract gate refuses an assertion that cannot fail

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/355-negated-assertions-can-fail
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261222-6207
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol handles a bounded change to the gate. Opus checks it independently for false refusals and, from a host seat, runs the group that needs the process table. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 3178e03; findings folded in at 45d2786d: the adopted-base case asserts exit 0, the `&&` forms are spelled out, indentation, the final semicolon and staged against unstaged content are frozen, the claim on the smoke is explained and the receipts are named. A first read at 4222cc5, before the bare `[[ ]]` rule was added, confirmed the five corrected lines and found gaps that are also closed. The read at 3178e03 covers that rule.
- **Path claims:** scripts/check-contract-test-gate.sh, scripts/negated-assertions-contract-smoke.sh

## Surfacing concern

Bash exempts a command prefixed with `!` from `set -e`. A bare `! cmd` line in the middle of a smoke is therefore not an assertion: the script carries on whatever `cmd` returned. ShellCheck reports this as SC2251. Five such lines were found on 22 December, in `scripts/stall-kill-smoke.sh` (card 109) and `scripts/dashboard-fail-closed-smoke.sh` (card 103). The orchestrator corrected them in `fd7c0b35` and both cards record it.

Bash 3.2, the only bash on this host, also exempts a line that is only a `[[ ... ]]` test. Later versions do not. ShellCheck says nothing about it. Probes of 29 positions under `/bin/bash` 3.2.57 gave the same answer for `! :` and `[[ 1 == 2 ]]` in every one:

- ignored: top level, the middle of a function or subshell, and a loop, `if`, `case` or brace body with anything after it;
- not ignored: the last command of the script, of a function called plainly, or of a subshell.

An audit at `b7153139` found 142 dead `[[ ]]` tests in 19 smokes, 39 of them inside frozen blocks. The rule on this card finds 134 of them: `reassessment-smoke.sh` 34, `reassessment-landing-smoke.sh` 19, `usage-error-smoke.sh` 15, `commit-run-summary-contract-smoke.sh` 14, `run-history-smoke.sh` 9, `fleet-lights-smoke.sh` 7, `merge-awaiting-recovery-smoke.sh` and `tick-loop-signals-contract-smoke.sh` 6 each, and 24 in eleven others. With each of them made to fail, three smokes stop at one that is false today: `fleet-lights-smoke.sh` line 137, `ready-siblings-contract-smoke.sh` line 51 and `reassessment-smoke.sh` line 214. Tracing those is not this card's work.

Nothing stops the next one of either kind.

## Objective

`scripts/check-contract-test-gate.sh` refuses a changed shell test that gains a negated command or a bare `[[ ]]` test errexit ignores, and names its file and line.

## Inputs (read these in your own context)

- `scripts/check-contract-test-gate.sh` (`cmd_gate`, `cmd_verify_card`, `cmd_print`)
- `scripts/negated-assertions-contract-smoke.sh` (frozen contract)
- `docs/dispatch-contract.md`, the section "The gate"
- `stage-cards/275-contract-gate-renames.md` (how the gate reads the base side of a rename)

## Deliverables

1. `scripts/check-contract-test-gate.sh`: in `cmd_gate`, judge each changed candidate whose path ends in `.sh` by the rules under Constraints.
2. The usage comment at the top of the same file: state what is refused, that lines already dead on the base are not, what happens without ShellCheck, and the forms to write instead (`if cmd; then fail ...; fi`, `! cmd || fail ...` or `[[ ... ]] || fail ...`).

## Constraints

| Element | Rule |
|---|---|
| Detector | ShellCheck's SC2251, read as bash, with no user or repository configuration file. Do not write a parser. No version floor: tested with 0.11.0, and one that rejects these options exits above 1, which is the "failing" row. |
| Bare test | A line that starts with `[[ ` and ends with ` ]]`, apart from indentation, a final `;` and a trailing comment. In the copy given to ShellCheck each such line reads `! :`, so ShellCheck decides whether its place is one errexit ignores. What stands between is not examined, so `[[ a ]] && [[ b ]]` and `[[ a ]] || [[ b ]]` are bare tests: bash 3.2 ignores a failure of either half. These are not: `[[ a ]] && cmd`, which is a guard, and whose `cmd` can fail the script; `cmd && [[ b ]]`, which is ignored too but is left alone; and a line that ends in `||`, `&&` or `\`, because the command goes on below. |
| Text judged | The whole candidate, inside and outside the frozen block, from the content the mode already reads (index or working tree). |
| Directives | A `# shellcheck` directive in the candidate does not silence the finding. Line numbers stay those of the file. |
| Base side | A finding counts only when the same line of text, indentation included, is not itself a finding in the file at the comparison revision, read from the old path for a rename. Text that was there but could fail does not excuse it. A new file has no base side. The existing dead lines therefore stop nobody, and need no allowlist. |
| Report | One line per finding on stderr, starting `contract-gate: PATH:LINE: ` and containing `negated command` or `bare [[ ]] test`. Each is one violation in the existing count, and the gate exits 1. The other checks on that file still run. |
| Modes | The same in the staged gate, `--worktree` and `--verify-card`. |
| Unchanged oracle | `--verify-card` does not judge a named oracle that did not change. A card already in flight must not stop on a line its worker may not edit. |
| `print` | Unchanged: same digest, nothing on stderr. |
| ShellCheck absent or failing | The verdict is as it was before this card. One note per run on stderr, starting `contract-gate: ` and naming shellcheck, and only when a `.sh` candidate was there to judge. Exit 1 from ShellCheck means findings, not failure. |

Do not edit any smoke. The frozen smoke is under Path claims because this card brings it in: it stays byte for byte as committed. The existing dead lines are for the orchestrator to correct, because many sit in other cards' frozen blocks. Leave `docs/dispatch-contract.md` alone: other cards in this batch claim it. Do not add the check to `scripts/card-lint.sh`, `scripts/card-test.sh` or a skill. The gate is vendored into subscriber repositories, so it must stay one self-contained file.

## Checks

- red: bash scripts/negated-assertions-contract-smoke.sh gate
- green: bash scripts/negated-assertions-contract-smoke.sh dashboard
- green: bash scripts/gate-smoke.sh
- green: bash scripts/gate-consistency-smoke.sh
- green: bash scripts/contract-gate-digest-line-contract-smoke.sh
- green: bash scripts/contract-gate-end-marker-contract-smoke.sh
- green: bash scripts/contract-gate-reliable-contract-smoke.sh
- green: bash scripts/contract-gate-renames-contract-smoke.sh
- green: bash scripts/contract-optout-smoke.sh
- green: bash scripts/named-verifier-contract-smoke.sh
- green: bash scripts/contract-check-fails-attempt-contract-smoke.sh
- green: bash tests/contract-gate-smoke.sh

## Acceptance criteria

1. Both seats run `bash scripts/negated-assertions-contract-smoke.sh gate` and it exits 0. It takes about a minute and a half. It runs the production gate in temporary Git repositories:
   - for each kind, five dead places, each alone in a new smoke, are refused at the right line: top level, a loop body, an `if` body, the middle of a function, and under a directive that disables SC2251. Also a negated pipeline, two bare tests joined by `&&`, and a bare test with a final semicolon or a trailing comment;
   - for each kind, ten live or non-command forms are accepted: a handler on the same line, a handler on the next line, a condition, a condition over two lines, a function's last command, a one-line function, the script's last command, a here-document, quoted text and a comment. Also a bare test that guards a command;
   - a `.shellcheckrc` that disables SC2251, in the repository or the home, changes nothing;
   - `--worktree` on an untracked smoke and `--verify-card` on a committed one refuse the same line. The staged gate reads the index and `--worktree` the working tree when the two differ, either way round;
   - a dead line inside a frozen block with its digest recorded is refused, and one beside a stale digest is reported with the digest violation, two in all;
   - for each kind, a line already dead on the base is accepted when it moves and when its file is renamed, a new dead line beside it, or the same text at another indentation, is the only one reported, and a line that could fail on the base is refused once it no longer can;
   - `print` keeps its output, and a test that is not a `.sh` file is not judged;
   - with ShellCheck absent, and with one that exits 2, two dead smokes pass with a single note, a change with no shell candidate and an unchanged named oracle bring no note, and an unmarked smoke is still refused;
   - every smoke in `scripts/`, offered as new beside a planted line of each kind, yields one negated finding, the planted one, and bare findings only on lines of that shape. The copies opt out of their cards, so nothing else can be refused. Once they are committed, a later edit to the smokes that have such lines exits 0.
2. The verifier runs `bash scripts/negated-assertions-contract-smoke.sh` with no argument, on the host, and it exits 0 with all three groups passing. The `dashboard` and `stall` groups plant each failure that the five corrected lines guard against and require the smoke to fail with that line's own message. The `stall` group needs the process table, so the Codex worker does not run it and says so in its envelope.
3. Both seats run the remaining green Checks one at a time, and each exits 0.
4. The verifier runs `git diff <dispatch-base-sha> -- scripts/check-contract-test-gate.sh` with the recorded SHA. It cites the lines that implement each row of the table and confirms the usage comment states the four points of deliverable 2. It runs `git diff --name-only <dispatch-base-sha>` and confirms that only that file changed, apart from the harness's own records.

The listed cases are the whole of criterion 1, and the rows of the Constraints table are the whole of criterion 4: a demonstrated breach of a row fails the stage. Anything else the verifier finds goes in `additional_findings` with its reproduction, and fails the stage only if it breaks a listed case, a row or another criterion.

## Contract test

- **Test file:** `scripts/negated-assertions-contract-smoke.sh`
- **Assertions digest:** `sha256:74df446ae00fbf7f03b1088c73513505c451fc240ed0678d2263f0295d46bb73`
- **Oracle proof:** At base `9344718b07b5c3d18eb76f948e3a3d88c8acb15e` on the host, the `gate` group exits 1 at `negated-dead-top-level: wanted negated command at [4] of 1, got exit 0`: the gate accepts a new smoke with a dead line. The `dashboard` and `stall` groups exit 0 there, because the five lines are already corrected; against those two smokes as they were before `fd7c0b35` both groups fail with "the smoke passes with the failure planted". The `gate` group passes against a scratch stand-in. Thirty-one faulty stand-ins, at least one for each rule, each fail at the case for that rule. Receipts: `mut2.log`, `equiv.py` (the 29 positions), `audit.out` and `live.log` (the audit). They are author scratch, not committed. For the bare kind alone, a stand-in without that rule fails at `bare-dead-top-level`.
- **Residual risk:** ShellCheck does not judge `case` arms, the inside of a command substitution, a list such as `a && ! b`, or a script that never sets errexit, so a dead line there is not refused. Seven of the 142 are in `case` arms and one is in an `if` with a handler after `fi`. It does refuse a test that ends an `if` or loop body at the end of a function or script, which can fail, at least on the last pass: one of the 134 today. The author adds `|| fail` or `|| return 1`. A bare `(( ... ))` line is ignored in the same way and is not covered, because the same shape is ordinary arithmetic; five exist, in `usage-error-smoke.sh` and `verifier-attempt-cap-smoke.sh`. A second copy of a line that is already dead on the base is not reported.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in and regression rehearsal done. The parent records the cold read, both seat replays and usage before queueing.

## Out of scope

- Correcting the dead `[[ ]]` and `(( ))` lines that exist, and any edit to a smoke.
- A check in card-lint, card-test or the card skills.
- Installing ShellCheck anywhere, or refreshing vendored copies in subscribers.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker and verifier pair. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run the Checks from the checkout root, one at a time. The colours describe the base. Record the revision, command, exit status and last line of each. The worker cites the red run before the change and the green run after it. Missing evidence fails.

## Family-specific notes

The Codex worker runs under `workspace-write`, where `ps` and `pgrep` are denied. It runs the `gate` and `dashboard` groups there and leaves `stall` to the verifier. `scripts/stall-kill-smoke.sh` itself now fails in that seat, and that is not a defect of the candidate.

## Recovery log

- Fixer round 1, dispatched 2026-12-22T22:23:54Z on base f22bee2afdc42d86a0f26255eb60008f199ebea4. Fixed from 4b22a0f5202746ae21c16c0e82400d2a551aee46 (wip/355-negated-assertions-can-fail-attempt-1) in f921524b5d23b799f50df11e2d64c69b1057d774. Same-line ShellCheck directives escaped the line-leading-only neutralisation and suppressed SC2251 (both negated and bare assertions, all change gate entry points).. Evidence in state/uat/355-negated-assertions-can-fail/fix/1/evidence.md.
