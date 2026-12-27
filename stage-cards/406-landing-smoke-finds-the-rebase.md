# Stage card 406: The landing smoke finds the tick's rebase wherever git's options sit

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/406-landing-smoke-finds-the-rebase
- **Source:** Follow-up correction to card 393. Approved on 23 December 2026 under the operator's words of 22 December 2026, "Approve non-policy, report after (Recommended)".
- **Proposal:** P-20261223-2f6d
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Path claims:** scripts/reassessment-landing-smoke.sh, scripts/landing-smoke-finds-the-rebase-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 at medium for one shell function and one check in a smoke. Opus 5.6 independently checks that the fault is injected again and that the tick did not change.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at dda59bdb; findings folded in at the commit titled "card(406): fold in the cold read": the guard's eight faults and the three outside it are named, `forwards` freezes argument forwarding, the crash order is a verifier reading, and the Objective promises only the options the parser covers.

## Surfacing concern

`scripts/reassessment-landing-smoke.sh` kills the tick just after its rebase, then checks that a retry finishes the landing. Its `git()` stand-in knows a rebase only as the third argument, as in `git -C DIR rebase`. Card 393 (`db924797`) made the tick run `git -c maintenance.auto=false -C DIR rebase`, so the kill never happens and the landing completes. The `rebase` case then exits 128 with `cannot change to` the removed run worktree. The smoke is green at `ff1959df` and red from `db924797`. The tick does what card 393 specifies; the smoke is at fault.

The smoke has a check for a fault that did not fire, `[[ "$result" != 0 && -d "$work" ]]`. It has no effect: macOS ships bash 3.2, where a failing `[[ ]]` on its own line does not stop a `set -e` script.

## Objective

The landing smoke's fault injection finds the git subcommand after any run of leading global options, where `-C` and `-c` take the next argument and every other option is a single argument. The smoke fails by name when a fault that reaches its guard does not fire.

## Inputs (read these in your own context)

- `scripts/landing-smoke-finds-the-rebase-contract-smoke.sh` (frozen). Read it first.
- `scripts/reassessment-landing-smoke.sh`: the `git()` stand-in, `crash_tick`, and the check after `wait "$child"`.
- `scripts/tick.sh`: `rebase_disjoint_run_branch`, to read only.

## Deliverables

1. `scripts/reassessment-landing-smoke.sh`, the `git()` stand-in: find the subcommand by skipping git's global options first. `-C` and `-c` take the next argument as their value; any other argument that starts with `-` stands alone. Use that subcommand for both things the stand-in keys on, `rebase` and `update-ref HEAD`. Git still receives its arguments unchanged.
2. The same file, after `wait "$child"`: replace the check that has no effect. If the landing exited 0 or its run worktree is gone, print `FAIL <fault>: the fault did not fire` as the last line and exit 1. For example, `FAIL rebase: the fault did not fire`. This guard covers eight of the eleven faults: `charge`, `checkout`, `published`, `chmod`, `conflict`, `unrelated`, `rebase` and `completion`. `reject`, `interrupt` and `ref-refusal` stay outside it on purpose. Git hooks inject them, not the stand-in, their landing is meant to leave the stage failed, and they take an earlier branch that ends in `continue`. That branch already fails the smoke if the hook does nothing, because `reassessment_tree_matches` finds the candidate landed.

## Constraints

- `scripts/tick.sh` does not change.
- The smoke's fault list line, the names `git` and `crash_tick`, and its eleven `PASS` lines stay as they are. The frozen test uses them.
- A fault fires only on its own subcommand. `rebase` as an option's value or as a later argument does not count, and nor does an `update-ref` of any ref but `HEAD`.
- The order stays: `checkout`, `chmod`, `conflict` and `unrelated` crash before git runs `update-ref HEAD`; `published` and `rebase` crash after git has succeeded.
- Leave the smoke's other bare `[[ ]]` checks alone.

## Checks

- red: bash scripts/landing-smoke-finds-the-rebase-contract-smoke.sh
- red: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh
- green: bash scripts/landing-rebase-smoke.sh
- green: bash scripts/landing-subject-from-card-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all five Checks from the checkout root, one at a time. Each exits 0 after the change.

1. **The landing smoke passes again (P-20261223-2f6d).** Check 1, `landing`, and Check 2: the smoke exits 0 and prints all eleven `PASS` lines.
2. **The fault fires wherever the options sit.** Check 1, `fires`: nine literal git commands, with and without a leading `-c`, each trigger the fault.
3. **It fires on nothing else.** Check 1, `quiet`: seven literal commands leave it alone. Check 1, `forwards`: git receives its options, their values, spaces and empty words unchanged. The verifier also reads the order of crash and git, which no case measures, and cites the line of each `crash_tick` call and of the `command git` call between them.
4. **A fault that does not fire fails the smoke.** Check 1, `missed`: with the stand-in switched off, the smoke exits 1 and its last line is `FAIL rebase: the fault did not fire`. The verifier cites the guard's line to show that it is not limited to `rebase`.
5. **No other smoke has the same fault.** The worker runs `git grep -nE '(^|[^[:alnum:]_.-])git *\(\)|function +git\b|command git|(real_git|REAL_GIT)|/ *"git"' -- 'scripts/*smoke*.sh'` and records the result in the envelope. The author's run at `a784897e` found the landing smoke and two other files (this card's frozen test now matches too, for its own `missed` case), and neither keys on a command the tick now prefixes: `scripts/card-test-phase-and-tmux-gap-contract-smoke.sh` keys on card-test's own `git clone`, and `scripts/seat-probe-contract-smoke.sh` keys on no subcommand. If the worker finds a stand-in that keys on `commit` or `rebase` by position in another smoke, it leaves the file alone and names it in the envelope. The verifier repeats the search and compares.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base. Only claimed paths changed. `git diff --quiet <dispatch-base-sha> HEAD -- scripts/tick.sh` exits 0. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/landing-smoke-finds-the-rebase-contract-smoke.sh`
- **Assertions digest:** `sha256:c772dcf440eaafc103a2da146291491f20b8a53f6517d0e1591127b95d4e300f`
- **Oracle proof:** At `a784897e`, Check 1 exits 1 with `fires`, `quiet`, `missed` and `landing` red. `forwards` is a control and passes on the base. The first failure is `fires: the stand-in is quiet, want fires, under rebase: git -c maintenance.auto=false -C . rebase HEAD`. Check 2 exits 128 in its `rebase` case (`base-landing.log`). All five cases pass on a disposable stand-in. Seventeen altered stand-ins each turned their named case red (`mutants.log`): five for `fires`, four for `quiet`, three for `forwards`, three for `missed`, two for `landing`. With its hook disabled, each of `reject`, `interrupt` and `ref-refusal` made the landing smoke exit 1 (`hk-reject.log`, `hk-interrupt.log`, `hk-ref-refusal.log`). The logs are author scratch, not committed.
- **Residual risk:** Check 1 runs the whole landing smoke once, so it takes about 50 seconds on a busy host. The probes cover `-C`, `-c` and `--no-pager`; an option such as `--git-dir DIR`, whose value is a separate argument, is not covered and the tick does not use one.
- **Preparation receipt:** Harness card. Seats checked, stand-ins searched for in every smoke, base red and stand-in green recorded. Usage recorded by the parent.

## Out of scope

`scripts/tick.sh`, card 393's test, and the other bare `[[ ]]` checks in this or any other smoke.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1M cache-inclusive tokens per worker/verifier pair, for one function and one check. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check, and the search result for criterion 5. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. Repositories and homes are disposable. No network or live credentials.
