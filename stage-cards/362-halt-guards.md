# Stage card 362: A passing host fault does not halt or fail a run

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/362-halt-guards
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261218-79af
- **Also closes:** P-20261219-14d8
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 361-pipeline-eligibility-is-explained
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a bounded change to load-bearing shell. Opus 5.6 verifies it from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** 22 December 2026, read-only at 0ede015d; findings folded in at the commit titled "card(362): fold in the cold read and settle the slept-verifier rule": the once-only bound, the idle charge, the kept verdict and the uncovered table rows settled and frozen.
- **Scope:** scripts/tick.sh, scripts/install-homebrew-local.sh, scripts/halt-guards-contract-smoke.sh

## Surfacing concern

On 18 December 2026 a Homebrew install took `yq` off PATH for a few seconds while the fleet tick was loaded. One fire met the gap, `ensure_yq_or_halt` halted that subscriber as `yq-missing`, and the halt stayed until a person cleared it. The timing link is inferred from timestamps; that a single miss halts the repo is reproduced by the frozen test.

On 19 December a GUI verifier ran a frame-time suite for 55 minutes on battery while the host slept repeatedly. Two cases timed out, three criteria failed as `environment`, and a fix loop opened on work that had not been shown to be wrong.

## Objective

The first fire that misses `yq` is skipped and does not halt the repo, and the first slept verdict of a worker dispatch is verified again and does not fail the attempt. A second miss in a row halts, and a second slept verdict stands.

## Settled decisions

1. P-20261219-14d8: when the host slept during a GUI verifier's run and the FAIL includes an `environment` failure, the whole verdict is set aside once and the candidate is verified again, implementation failures included. No field says which criteria are timings, and `environment` is the class the verifier already gives them. This was decided 22 December 2026 by the attending orchestrator, flagged for the operator at hand-back; rests on the approved proposal, costs one extra verifier dispatch, and a real failure repeats.

## Inputs (read these in your own context)

- `scripts/halt-guards-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: `ensure_yq_or_halt` and its caller `_process_repo_locked`; `worker_admission_routes_ok`, which every worker start passes through; the verifier dispatch block in `_process_repo_locked`; `operator_hold_dispatch_gate` for how a hold charges an idle tick; `consume_verifier_artefact`.
- `scripts/subscribers.sh`: `sort_subscribers`, `read_subscriber_field`, `acquire_repo_lock`, `release_repo_lock`.
- `scripts/install-homebrew-local.sh`.

Earlier cards change `scripts/tick.sh` before this one. Find these by name, not by line.

## Deliverables

1. `scripts/tick.sh`, missing `yq`: the first fire that finds no `yq` is skipped. It changes no stage, sets no halt and writes one tick-log line naming `yq`. If the next fire misses too, the repo halts as `yq-missing`, as today. A fire that finds `yq` clears the memory of an earlier miss.
2. `scripts/install-homebrew-local.sh`: hold the tick lock of every enabled subscriber from before the first `brew` command that changes the installation until the script exits, whatever its exit.
3. `scripts/tick.sh`, battery: hold a new worker or verifier start for a `Requires GUI: true` card while the host is on battery with idle sleep enabled.
4. `scripts/tick.sh`, host sleep: set aside, once per worker dispatch, a verdict the table below selects, and verify the same candidate again.

## Constraints

**Missing `yq`.** Remember the miss in a file under `state/`. Do not add a field to `state/state.yaml` or `state/budget.json`; their schemas are closed. Keep the function name `ensure_yq_or_halt`, which other smokes replace. `scripts/check-deps.sh` already stops a whole fleet fire that starts without `yq`, so this path is reached only when `yq` goes missing during a fire. Leave that preflight alone.

**Installer locks.** Use the functions in `scripts/subscribers.sh`.

| Subscriber or run | Installer |
|---|---|
| Enabled, lock free or left by a dead process | takes the lock and holds it |
| Enabled, lock held by a live process | waits up to `AUTOMETTA_INSTALL_LOCK_WAIT_SECONDS` (default 120) |
| Still held after the wait | exits non-zero, names the subscriber's path, runs no install, releases its own locks and leaves the other alone |
| Disabled, or its path or `state/` directory is missing | skipped |
| `--dry-run` | takes no lock and waits for none |
| `brew` fails | exits non-zero with every lock released |

**Battery hold.** Read `pmset -g batt` and `pmset -g`, and nothing else.

| Reading | GUI start |
|---|---|
| `Battery Power`, `sleep` above 0, `SleepDisabled` not 1 | held, even if the `sleep` row says an assertion prevents it |
| `AC Power`, or `sleep` 0, or `SleepDisabled` 1 | starts |
| `pmset` missing or failing | starts |

A held start leaves the stage where it is, cuts no run worktree, spends no attempt, counts no failure, and sets no halt. It is charged by the rule in `operator_hold_dispatch_gate`: an idle tick if nothing in `state/state.yaml` changed earlier in the fire, and one work tick if something did, such as collecting the finished worker. This holds for the verifier too, whose quota and network deferrals charge no tick at all: do not copy those. One tick-log line names the stage and the battery. Cards without `Requires GUI: true` are never held.

**Host sleep.** Read `pmset -g log` only once the other conditions hold; it can take several seconds. A sleep is a row of type `Sleep` whose text begins `Entering Sleep state`. Honour the row's own UTC offset. `DarkWake`, `Wake` and assertion rows are not sleeps.

| Condition | All must hold to set a verdict aside |
|---|---|
| Card | `Requires GUI: true` |
| Verdict | overall FAIL, with at least one failed criterion classed `environment` |
| Sleep | at least one between `verifier_started_at` and the time the verdict file was written |
| Stage | not reassessed, and no fix loop open |
| Bound | no verdict already set aside for this worker dispatch |

A worker dispatch is identified by the stage's `started_at`, which every worker start stamps. An automatic retry, a requeue and a new run each start a worker, so each has one set-aside of its own. A fresh verifier or a fixer round does not start a worker and gets no new one. The kept file is the record of the bound; nothing clears it.

Take the file's time before intake, which can rewrite the verdict to add a missing failure class or to fail a claimed PASS with a criterion not judged. Decide on the verdict as intake leaves it, which is what the tick would otherwise judge. Setting aside moves that file, byte for byte, to one file under `state/uat/<stage-id>/host-sleep/`. When intake rewrote it, the verifier's own bytes stay in `state/verifiers/<stage-id>.as-written.json`, as today. It also returns the verifier attempt, counts no failure, opens no fix loop or referee, sets no halt and leaves the candidate as it was. All the verifier's tokens are still charged, once. One tick-log line says the host slept and names the stage. Every other verdict, and an unreadable power log, is handled as today.

- Do not change the text of `network_preflight_ok` or the pattern in `dispatch_configuration_fault_line`: `scripts/network-fault-smoke.sh` replaces both by exact text.
- Do not change `scripts/phat-controller.sh`, `scripts/subscribers.sh`, `scripts/check-deps.sh`, any schema or any doc. Card 363 updates `docs/dispatch-contract.md`.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/halt-guards-contract-smoke.sh controls
- green: bash scripts/network-fault-smoke.sh
- green: bash scripts/usage-error-smoke.sh
- green: bash scripts/environment-reverify-contract-smoke.sh
- green: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/quota-hold-visibility-contract-smoke.sh
- green: bash scripts/stacked-start-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh

## Acceptance criteria

Both seats run every Check. The verifier judges each criterion from its own runs on the candidate.

1. P-20261218-79af: in `bash scripts/halt-guards-contract-smoke.sh`, the three `yq-` cases and the four `install-` cases print PASS. Base: red at `yq-one-miss-does-not-halt`.
2. P-20261219-14d8: in the same run, `battery-holds-a-gui-worker`, `battery-holds-a-gui-verifier`, `other-starts-are-not-held`, `slept-verdict-is-set-aside-once`, `rewritten-verdict-keeps-its-time`, `sleep-outside-the-run-is-ignored`, `other-verdicts-stand` and `repair-verdicts-stand` print PASS. Base: red at `battery-holds-a-gui-worker`.
3. That run exits 0 with fifteen PASS cases, and `scripts/check-contract-test-gate.sh print` on the file prints the digest below. The remaining Checks exit 0.
4. `git diff --name-only <dispatch-base-sha>`, with the recorded SHA, lists only Scope paths and the card outside `state/`. From the diff, cite the line that enforces each row of the four tables. No case covers the installer's 120 second default, a held pair tail or stacked start, the failure-class rewrite, or the automatic retry as a new worker dispatch: judge those by reading, and fail this criterion if the code contradicts the card.

These named cases are the whole of criteria 1 and 2. Anything further goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/halt-guards-contract-smoke.sh`
- **Assertions digest:** `sha256:5335da9b347640f4c5b9962295d79d24246cd0668d881714719bb1adcebf7862`
- **Oracle proof:** At `bd5202ad` the smoke exits 1. First failure: `yq-one-miss-does-not-halt: one fire without yq halted the repo: yq-missing`. All eight risk cases fail and the seven controls pass. A scratch stand-in passed all fifteen. Mutants failed at the intended case: a miss that never halts or is never cleared; an installer that never waits, never releases, locks disabled subscribers or locks before a dry run; a battery hold that ignores the card, the source or either sleep setting, fails closed, always charges work, always charges idle, charges nothing or misses the verifier; and a sleep rule that ignores the window, the offset, the row type, the card, the class or the overall verdict, keeps the attempt, loses the token charge, takes the time after intake, applies to a reassessed stage or an open fix loop, has no bound, or never resets it. An installer that waits its default instead of the time it was given also failed.
- **Residual risk:** The fixtures reproduce the layout of `pmset` output; no case reads a real power log. The installer runs from a copied tree with a stub `brew`. If `yq` goes missing between two checks in one fire, the state-integrity guard can still halt the repo as `state-corrupt`. A battery hold placed in the shared worker admission check may make card 361's new pair line call a held tail a route refusal.
- **Preparation receipt:** Harness card. Claims closed, base red, stand-in, mutants and regression rehearsal done. This branch does not contain card 361. Replay `autometta card-test` on the build clone once 361 has landed there. The parent records the final replay and usage.

## Out of scope

- P-20261219-e5b0, a plain label in the dispatch-fault halt reason. It needs an amendment to card 108's frozen test and is a separate decision.
- A fixer or referee seat that ran across a sleep, or would start on battery. Their dispatch and collection live in `scripts/phat-controller.sh`.
- Keeping the host awake.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run every command from the checkout root, in the foreground, one at a time. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. A missing result fails its criterion. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Both seats work on disposable subscribers in temporary homes. Stubs stand in for `brew` and `pmset`, so no run touches this host's packages or power settings. No network or provider access is needed.
