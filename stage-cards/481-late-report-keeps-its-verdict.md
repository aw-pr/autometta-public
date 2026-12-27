# Stage card 481: A late-stamped report keeps its verdict

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/481-late-report-keeps-its-verdict
- **Source:** Weekly review, 27 December 2026. Operator, asked which weekly-review decisions they approve: "All as recommended (Recommended)".
- **Proposal:** P-20261130-4b58
- **Capabilities:** orchestration
- **Path claims:** scripts/run-summary.sh, scripts/late-report-keeps-its-verdict-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), so Astra 6.3 takes a one-function fix at medium effort. Opus 5.6 judges from the other family that no unbound report gains a verdict.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

A verifier report's `ran_at` is written by the model and can be wrong. `verdict` in `scripts/run-summary.sh` takes it as the time of the report, so a stage whose report says a time after the stage's completion gets `verdict: null`, although the tick read that very report and landed the stage on it. The re-reader of card 182 reproduced this (`docs/experiments/2026-11-30-verifier-false-pass.md`, `03-clock`). Card 382 closed the other half of P-20261130-4b58 and left this one open.

The tick already records better evidence. `stamp_verifier_completion` in `scripts/tick.sh` writes `verifier_completed_at`, the time it saw the report, and `verifier_completed_receipt`, which names the dispatch, the file and the SHA-256 of its bytes. The run summary does not read the receipt.

## Objective

A run summary shows the verdict of the report the harness observed, even when the report's own `ran_at` is later than the stage's completion.

## Inputs (read these in your own context)

- `scripts/late-report-keeps-its-verdict-contract-smoke.sh` (frozen). Read it first.
- `scripts/run-summary.sh`: `verdict`, `attribution` and `within_membership`.
- `scripts/tick.sh`: only `stamp_verifier_completion`.
- `scripts/proposals.sh`: only the function that reads `verifier_completed_receipt`, as the existing pattern.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/run-summary.sh`: when `ran_at` is later than the stage's `completed_at` and the receipt is bound to the report, the observed time, `verifier_completed_at`, takes the place of `ran_at` in the check that the report belongs to the run. The receipt is bound when all three hold:

| Receipt field | Must equal |
| --- | --- |
| `artefact` | The report's path, `state/verifiers/STAGE.json` |
| `dispatch` | The stage's `verifier_attempts`, a colon, and its `verifier_started_at`, as the tick writes it |
| `sha256` | The SHA-256 of the report's bytes on disk |

| Late report | `verdict` |
| --- | --- |
| Bound, and the observed time belongs to this run | The report's `overall`, PASS or FAIL |
| Bound, but observed after the stage completed, after a halt of the run, or while another run also holds the card | null |
| Not bound, or with no receipt, a malformed one, or no readable observed time | null, as today, and no error |

2. `scripts/late-report-keeps-its-verdict-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- A report with `ran_at` at or before completion, or with none, is judged exactly as today, receipt or not. A `ran_at` before the verifier started still gives null.
- Only `verdict` may change, and through it nothing else in the stage's entry when `verifier_completed_at` is set.
- The command stays read-only and offline, with the same arguments and keys.
- No change to `scripts/tick.sh`, the schemas or any other frozen test.

## Checks

- red: bash scripts/late-report-keeps-its-verdict-contract-smoke.sh
- green: bash scripts/late-report-keeps-its-verdict-contract-smoke.sh unbound observed_time_decides controls
- green: bash scripts/portable-run-summary-contract-smoke.sh
- green: bash scripts/cost-reports-do-not-miscount-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The verdict is shown (P-20261130-4b58).** `late` reports ten minutes and a day after completion, PASS and FAIL, and compares the whole entry. `late_before_a_halt` does the same for a halted run.
2. **Nothing unbound gains one.** `unbound` changes each receipt field in turn, removes or breaks the receipt, and removes or breaks the observed time.
3. **The observed time decides.** `observed_time_decides` covers a halt, a completion and a second run holding the same card.
4. **Nothing else moves.** `controls`, and Checks 3 and 4.
5. **By reading.** The verifier cites the line for each row of both tables and confirms that the hash is taken from the same bytes the verdict is read from.
6. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD` and `git status --short --untracked-files=all`. Outside `state/`, only claimed paths changed.

The named cases are the whole of criteria 1 to 3. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/late-report-keeps-its-verdict-contract-smoke.sh`
- **Assertions digest:** `sha256:bb164dc67a7597f17c293edeae9d77219bde65209e7bbf5bfb79d513f5e0dca8`
- **Oracle proof:** At `8aa16f45` Check 1 exits 1. First failure, `late: PASS reported at 2026-12-19T09:41:00Z`, where the entry differs from the expected one only in `'verdict': None`. `late_before_a_halt` fails for the same reason. `unbound`, `observed_time_decides` and `controls` hold what must stay null or stay as it is, and pass on the base. All five cases pass on a disposable stand-in. Eleven single changes to it each turned their named case red: every receipt field ignored in turn, a malformed receipt, no membership check, PASS only, a halt that blocks every late report, a receipt demanded of every report, and an early report accepted. Author scratch, not committed: `run481.log`.
- **Residual risk:** A stage recorded before the tick wrote receipts keeps a null verdict when its report is late. Nothing on disk ties such a report to its dispatch.
- **Preparation receipt:** Harness card. Consumers read: `scripts/lib/run_history.py` passes the entry through. Base red, stand-in green and mutants recorded. Checks 3 and 4 exit 0 on the base and on the stand-in. `scripts/cost-headroom-contract-smoke.sh` and `scripts/reconcile-costs-contract-smoke.sh`, which card 382 listed, never run this renderer and are left out. Usage recorded by the parent.

## Out of scope

- A `ran_at` earlier than the verifier's start.
- What the verifier is told to write in `ran_at`.
- `docs/tick-loop.md`: "Portable run summary" already says that recorded verification times provide the link.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 25 minutes
- **Verifier wall-clock:** 25 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair, for one function and four Checks. 382-cost-reports-do-not-miscount, three small fixes to the same reports, landed on its first attempt for 1.26M tokens. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit and the printed result line for each. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash, Python 3 and PyYAML. All state is disposable. No network or live credentials.
