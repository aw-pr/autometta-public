# Stage card 487: The full baseline keeps the output of a red smoke, and three smokes pass inside it

## Metadata

- **Authored:** 2026-12-28
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/487-baseline-keeps-red-output
- **Source:** Weekly review, 28 December 2026. Operator, asked whether to approve the fourteen proposals listed by id: "yes approve those 14".
- **Proposal:** P-20261228-4a4e
- **Capabilities:** testing
- **Path claims:** scripts/batch-baseline.sh, scripts/agent-activity-smoke.sh, scripts/agent-burn-smoke.sh, scripts/session-ancestry-contract-smoke.sh, scripts/baseline-keeps-red-output-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Astra 6.3 at medium effort for three lines of fixture setup and a small change to one script. The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), which answers the frontier-tier note. Opus 5.6 checks from the other family that no assertion moved.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 28 December 2026, at a5f6108d; findings folded in

## Surfacing concern

`scripts/batch-baseline.sh` runs every frozen smoke in homes of its own. Three smokes are red there and green by hand, so each batch has to explain them again:

- `agent-activity` and `agent-burn` point `PHAT_CONTROLLER_HOME` at their fixture and inherit `AUTOMETTA_HOME`. The baseline sets `AUTOMETTA_HOME`, which wins (`autometta_controller_home` in `scripts/resolve-root.sh`), so the fixture's subscriber is not found.
- `session-ancestry` runs a test that binds a Unix socket under `TMPDIR`. The baseline's temporary path makes the socket's path longer than macOS allows.

When a full sweep met one more red that did not come back, its cause stayed unknown, because the baseline discards what a smoke prints.

## Objective

The three smokes pass inside the baseline's isolation, and a baseline with a red smoke says where that smoke's output is.

## Inputs (read these in your own context)

- `scripts/baseline-keeps-red-output-contract-smoke.sh` (frozen). Read it first.
- `scripts/batch-baseline.sh`
- `scripts/agent-activity-smoke.sh` and `scripts/agent-burn-smoke.sh`: the setup above the frozen block, and the part of the block that sets `PHAT_CONTROLLER_HOME`.
- `scripts/session-ancestry-contract-smoke.sh`
- `scripts/lib/test_wakeups.py`: only `WakeupTests.setUp`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/agent-activity-smoke.sh`: above the frozen block, set `AUTOMETTA_HOME` to the controller directory that the block builds under `$tmp`.
2. `scripts/agent-burn-smoke.sh`: the same.
3. `scripts/session-ancestry-contract-smoke.sh`: above the frozen block, give the test a `TMPDIR` short enough for its socket, whatever `TMPDIR` the caller has. The smoke still removes what it creates.
4. `scripts/batch-baseline.sh`: keep what each red smoke printed.

   | Smoke or baseline | What is kept |
   | --- | --- |
   | Exit other than 0, a time limit (124) and a signal (128 plus its number) included | What it wrote to standard output and standard error, together, in the order written, byte for byte and with nothing added, as `NAME-smoke.log` for `scripts/NAME-smoke.sh`. A smoke that printed nothing gets an empty file |
   | Exit 0 | Nothing |
   | No red smoke | No directory, and nothing on standard error |
   | The baseline prints no report: refused, a failed clone, or stopped by SIGINT or SIGTERM, the two signals it handles today | Nothing, the output of smokes that had already finished included |

   The files go into one new directory under the caller's temporary directory, which only its owner can read. After the report, one line on standard error ends with that directory's path.
5. `scripts/baseline-keeps-red-output-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- No frozen block changes, in the three smokes or in any other test.
- The report on standard output, the exit status, the choice of smokes and the environment each smoke gets stay as they are.
- A smoke's child that outlives it and still holds its output open must not hold the baseline up, so the output goes to a file and not through a pipe.
- `scripts/known-red-smokes.tsv` stays as it is: none of the three is listed.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/baseline-keeps-red-output-contract-smoke.sh
- green: bash scripts/baseline-keeps-red-output-contract-smoke.sh green_keeps_nothing no_report_keeps_nothing frozen_blocks_stay
- green: env -u AUTOMETTA_HOME bash scripts/agent-activity-smoke.sh
- green: env -u AUTOMETTA_HOME bash scripts/agent-burn-smoke.sh
- green: env TMPDIR=/tmp bash scripts/session-ancestry-contract-smoke.sh
- green: bash scripts/batch-preparation-scripts-contract-smoke.sh
- green: bash scripts/red-smokes-have-an-owner-contract-smoke.sh
- green: bash scripts/merged-checks-run-every-smoke-contract-smoke.sh
- green: bash scripts/smokes-isolate-controller-home-contract-smoke.sh static

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The three smokes pass in the baseline (P-20261228-4a4e).** `three_smokes_pass` runs the baseline over the tree under test, cut down to those three, from a temporary directory with a long path. Checks 3 to 5 show that each still passes by hand.
2. **A red smoke's output is kept.** `red_output_kept` covers the first two rows of the table, the directory's mode and the line that names it. `descendant_does_not_delay` covers a smoke that exits while a child in a session of its own holds its output open. `green_keeps_nothing` and `no_report_keeps_nothing` cover the other two, except a refused baseline, which Check 7 shows running no smoke.
3. **Nothing else moved.** `frozen_blocks_stay` pins the frozen blocks of the three smokes. Checks 6 to 8 cover the report, the exits, the time limit and the caller that reads the report. The verifier reads the diff of the three smokes and confirms that only setup above the frozen block changed.
4. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only files under Path claims changed.

These criteria are the whole list. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/baseline-keeps-red-output-contract-smoke.sh`
- **Assertions digest:** `sha256:918782b5c9b7bb6784367064cd02d632f45d5a005c5c9347a31c20906999aec5`
- **Oracle proof:** At `c9a50f9c` Check 1 exits 1. First failure, `three_smokes_pass: exits {'agent-activity-smoke.sh': '1', 'agent-burn-smoke.sh': '1', 'session-ancestry-contract-smoke.sh': '1'}, expected three times 0`. `red_output_kept` and `descendant_does_not_delay` are red because nothing is kept. The other three cases are controls and pass (Check 2). All six pass on a disposable stand-in, and each of sixteen single changes to it turned only the case that covers it red. Author scratch, not committed.
- **Residual risk:** The output of a smoke goes to disk while it runs, so one that prints without end can fill the disk before its time limit. The kept directory is the operator's to delete.
- **Preparation receipt:** Harness card. Every Check exits 0 on the stand-in, and so do three more smokes: `merged-checks-contract`, the whole of `smokes-isolate-controller-home-contract` and `smokes-keep-their-mode-contract`. The other smokes that lint names for `scripts/batch-baseline.sh` came with cards 378 and 474 for their other files and do not run it. This card amends no frozen test. No Check needs the process table, the network or a browser. Usage recorded by the parent.

## Out of scope

- `scripts/merged-checks.sh`. It runs the baseline inside a temporary directory of its own, so the kept output goes when it ends, and it prints nothing about it.
- The cause of the one red that did not come back, `contract-check-fails-attempt-contract`.
- The two names in `scripts/smokes-isolate-controller-home-contract-smoke.sh` that excuse `agent-activity` and `agent-burn` from its reading. They are frozen and do no harm.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair. Comparable: 474-red-smokes-have-an-owner, a change to the same script with a list and amended smokes, measured 1,312,661 tokens on its first attempt. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit and the printed result line for each. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered frozen block fails acceptance.

## Family-specific notes

Bash 3.2, Git, jq, Node and Python 3. Everything runs offline in temporary repositories. In a Codex sandbox the test behind `session-ancestry` cannot bind its socket and models it instead, but a path that is too long still fails there. Do not run the full baseline: it takes the host for a long time and no criterion asks for it.
