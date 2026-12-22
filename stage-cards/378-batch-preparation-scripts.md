# Stage card 378: Scripts report the batch baseline and an operator hold before queue review

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/378-batch-preparation-scripts
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261218-8819
- **Also closes:** P-20261219-4444
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 374-run-design-batch-preparation
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 writes one bounded script and a small report change. Opus 5.6 verifies from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at `d513732`; findings folded in at `072ed955`: incomplete holds, run failures, one checkout per smoke, default limits, resistant children and interrupts, each frozen; limits re-measured; named proof files.
- **Scope:** scripts/batch-baseline.sh, scripts/readiness-headroom.sh, skills/autometta-run-design/SKILL.md, docs/runbook.md, scripts/batch-preparation-scripts-contract-smoke.sh

## Surfacing concern

Two facts the parent needs before queue review have to be gathered by hand.

- P-20261218-8819: run design tells the parent to run the common baseline once, and no script produces it. The `smokes` verb of `scripts/phat-controller.sh` is a different tool: it runs every smoke in the caller's checkout, one after another, isolates only the controller home, has no time limit and reports one overall result. The baselines of 13, 14, 18 and 20 December (`docs/reviews/`) describe the same method, rebuilt each time. The 18 December runner also picked up `scripts/card-lint.sh` and `scripts/check-contract-test-gate.sh`, which carry the contract marker and are not smokes.
- P-20261219-4444: batch 327 to 340 was put to the operator as ready while one clone had a hold in force and the other an armed one. `scripts/readiness-headroom.sh` never reads `operator_hold`, and run design does not mention it, so eight of thirteen cards queued behind a hold.

## Objective

The parent gets the shared baseline and any operator hold from scripts, and run design says when to read each.

## Inputs (read these in your own context)

- `scripts/batch-preparation-scripts-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- `scripts/readiness-headroom.sh`, and `effective_hold` in `scripts/budget.sh`.
- `schemas/budget.json`: `operator_hold`.
- `scripts/tick-headroom-contract-smoke.sh` and `scripts/scoped-headroom-contract-smoke.sh`: both compare the whole report object.
- `skills/autometta-run-design/SKILL.md`: section 1 step 4 and section 5.
- `docs/reviews/2026-12-20-batch-341-347-baseline.md`, first 25 lines: the method and the table.
- `docs/runbook.md`: the paragraph on `readiness-headroom.sh`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/readiness-headroom.sh`: add `operator_hold` to the JSON report when the budget records a hold, by the table below. A readable hold is advisory: it changes no token figure, tick forecast or exit status. An unreadable one is refused, as the last row says.
2. `scripts/batch-baseline.sh REPO [--jobs N] [--timeout SECONDS]`, new and executable, by the second table.
3. `skills/autometta-run-design/SKILL.md`. Section 1 step 4: name `scripts/batch-baseline.sh` where the parent runs the common baseline once. Section 5, in one paragraph: report an `operator_hold` before queue review, whether held, armed or scheduled; only `autometta release` lifts it, and a release needs the operator's word.
4. `docs/runbook.md`: where it lists what `scripts/readiness-headroom.sh` prints, add that the report names an operator hold when one is recorded, in one clause.

### The reported hold

`operator_hold` is an object with exactly `state`, `cause`, `since` and `at`.

| Stored in the budget | Reported |
|---|---|
| absent or null | no `operator_hold` key; the report is exactly as it is today |
| `held` | `held`, the stored cause, since `held_at`, the stored `at` |
| `armed` | `armed`, cause null, since `set_at`, `at` null |
| `scheduled`, cutoff ahead | `scheduled`, cause null, since `set_at`, the stored `at` |
| `scheduled`, cutoff reached | `held`, cause `cutoff`, since and `at` both the stored `at`; the budget file is not written |
| any of these with recorded spend unknown | reported as above, with the existing exit 1 |
| not an object; an unknown state; any of the six schema fields missing; or a time this table reports that is not a real UTC second (`YYYY-MM-DDTHH:MM:SSZ`), such as a null, text or impossible cutoff | exit 2, nothing on stdout, a reason on stderr that names `operator_hold` and no traceback |

### The baseline script

| Element | Rule |
|---|---|
| Selection | Files at REPO's committed HEAD matching `scripts/*-smoke.sh` with a `CONTRACT-BEGIN card=` marker. Not `NONE` smokes, other scripts, uncommitted edits or untracked files |
| Where | Each smoke runs in its own new temporary checkout of that commit, never one another smoke has used. Take the copies with `git clone`, not `git worktree`. REPO, its worktree list and its state are unchanged, and the temporary files are removed |
| Isolation | Each smoke has its own new, existing `HOME`, `AUTOMETTA_HOME`, `PHAT_CONTROLLER_HOME` and `AI_QUOTA_DIR`. `AUTOMETTA_CODEX_LIVE_READ` and `AUTOMETTA_CLAUDE_LIVE_READ` are `0` whatever the caller set. Smokes share no checkout, home or controller, so they may run in parallel by default |
| Jobs | At most N at once and N when enough remain. Default 4 |
| Timeout | Default 600 seconds a smoke. A timed-out smoke is killed with every process in its group, including a child that ignores TERM, and reported as 124 |
| Killed smoke | A smoke that dies on signal N is reported as 128 plus N |
| Output | The full base commit, the line `Jobs: N. Timeout: S seconds.` with the values in force, then one Markdown row a smoke in name order, beginning ``| `scripts/NAME` | EXIT |`` |
| Exit | 0 when the baseline completes, whatever the smokes returned. 2 with a reason on stderr and no table for a bad REPO, no frozen smoke, a jobs or timeout value that is not a positive integer, or an unknown option. 1 with the reason on stderr, no table and no traceback when the clone or a checkout fails, or a smoke cannot be started or its result collected |
| Interrupt | On INT or TERM: kill the running smokes and their groups, remove every temporary path, print no table and exit 130 or 143 (or die on that same signal) |

## Constraints

- Stop a timed-out smoke through its process group or an equivalent in the script. Do not use `ps`, `pgrep`, `timeout` or `gtimeout`: a Codex seat is denied the first two and macOS ships neither of the others.
- `scripts/budget.sh` belongs to another card and does not change. Do not call `budget_apply_hold_cutoff`; it writes.
- No change to caps, holds, ticks or admission.
- In the run-design skill add only the two passages above, and leave section 4 byte for byte as it is.
- British English in prose and messages, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/batch-preparation-scripts-contract-smoke.sh
- green: bash scripts/tick-headroom-contract-smoke.sh
- green: bash scripts/scoped-headroom-contract-smoke.sh
- green: bash scripts/readiness-headroom-contract-smoke.sh
- green: bash scripts/run-design-modes-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/wake-owner-handoff-contract-smoke.sh
- red/green after 374-run-design-batch-preparation: bash scripts/run-design-batch-preparation-contract-smoke.sh

## Acceptance criteria

Seat for criteria 1 to 3: both. Command: `bash scripts/batch-preparation-scripts-contract-smoke.sh CASE`, exit 0.

1. P-20261219-4444: cases `hold_reported`, `hold_with_unknown_spend`, `no_hold_unchanged` and `hold_unreadable`, one row or more each of the first table.
2. P-20261218-8819: cases `baseline_selects_and_isolates`, `baseline_bounds_jobs`, `baseline_times_out`, `baseline_reports_a_signal`, `baseline_clone_fails`, `baseline_interrupted` and `baseline_refuses`, for the second table.
3. Both proposals: case `skill_names_both`.
4. Both seats run every other Check and each exits 0. The three headroom smokes show the report is unchanged where no hold exists.
5. The verifier runs `git diff <dispatch-base-sha>` with the recorded SHA and confirms that only the Scope files changed, that the runbook clause is there, that the hold is only read, that the baseline script stops a whole process group on timeout and uses none of the barred commands, and that its temporary checkouts and homes are removed on a normal exit and on a refusal. Three rows are judged by reading, not by a case: a smoke that cannot be started, a result that cannot be collected, and a checkout that fails after the first clone each end in exit 1 with no table and no process or path left behind.

## Contract test

- **Test file:** `scripts/batch-preparation-scripts-contract-smoke.sh`
- **Assertions digest:** `sha256:343f16615657a2b2f77dbe93af0c3610d9cecefe78a85c5f6121063d30526181`
- **Oracle proof:** At `bd5202ad` the test exits 1 at `hold_reported: held: operator_hold is None`. Run alone, `hold_with_unknown_spend` and `hold_unreadable` fail because the hold is not read, the seven baseline cases at `scripts/batch-baseline.sh is missing`, and `skill_names_both` at the unnamed script. `no_hold_unchanged` is a control and passes. A throwaway stand-in passed all twelve cases. Thirty-five single-change mutants each failed the intended case, among them a key printed with no hold, a due cutoff read as scheduled, marker-carrying scripts selected, the working tree run instead of the commit, a shared home or checkout, another default limit, `--jobs` ignored, a timeout that killed only the shell or sent only TERM, and an unhandled INT or TERM. Author scratch, not committed: `apply378.py` and `batch-baseline.standin.sh` (stand-in), `mut378.py`, `mut378-final.log`, `timing378.log`, `regress-final.log`.
- **Time limits:** Re-measured on 22 December 2026 on the stand-in, three serial runs with nothing else from this author running and other lanes loading the host. One-minute load at the start of each run: 38, 67 and 109. `baseline_bounds_jobs` took 24, 25 and 25 seconds, `baseline_times_out` 15, 15 and 16, and `baseline_interrupted` 24, 23 and 23. All nine exited 0.
- **Residual risk:** The fixtures are small. The script is not run over the full suite here, because that takes the host for a long time; the parent's next baseline is its first full use. A child that starts its own session leaves the process group and is not covered. Cleanup after KILL is not possible and not required.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in, mutants and regression rehearsal done. The parent records the cold read and usage.

## Out of scope

- Which cards depend on which smoke, and the review note around the table. The parent writes both.
- Keeping smoke output, re-running a failure or judging its cause.
- A helper that merges stand-ins (P-20261219-e317).
- `autometta hold`, `autometta release` and `autometta status`.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker and verifier pair, from 2.9M measured for card 294 (the same report script) plus one new script. First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, exit status and output for each. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block of this card or a change outside scope fails acceptance. The listed cases are exhaustive. Put unrelated findings in `additional_findings`.

## Family-specific notes

Everything runs offline in temporary directories. No Check needs the process table: the timeout case looks for a file the child would have written.

## Recovery log

- Fixer round 1, dispatched 2026-12-22T20:00:45Z on base b6d23b26c92132784957eb23c1ea001399fd2d20. Fixed from 406bdc7786e9f56a3ae887332aed63bdb80abf15 (wip/378-batch-preparation-scripts-attempt-1) in f39668420c6c373861ae0e76d3f7f054d116244c. Darwin killpg(SIGKILL) can raise EPERM when the group consists of unreaped dead processes. run_child allowed that cleanup error to override the smoke or Git subprocess result, aborting collection. The shared finally block now tolerates Darwin EPERM specifically, still attempts SIGKILL and waits for the leader, and propagates other permission errors.. Evidence in state/uat/378-batch-preparation-scripts/fix/1/evidence.md.
