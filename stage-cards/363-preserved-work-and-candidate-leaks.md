# Stage card 363: Refused work is still pinned and a leaking candidate is not verified

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/363-preserved-work-and-candidate-leaks
- **Source:** Weekly review, 22 December 2026. Leak-guard rules settled on 23 December 2026; see "Decisions the operator made".
- **Proposal:** P-20261130-8069
- **Also closes:** P-20261211-7379, P-20261206-b83e
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 406-landing-smoke-finds-the-rebase
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a bounded change to load-bearing shell. Opus 5.6 verifies it from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** 22 December 2026, read-only at 0ede015d; findings folded in at the commit titled "card(363): fold in the cold read": base staging, pin ancestry, guard faults, hook output and worker-edited scripts settled and frozen. The operator has since settled both questions, and the card was re-proved on 23 December 2026 with the frozen block unchanged.
- **Scope:** scripts/tick.sh, docs/dispatch-contract.md, scripts/preserved-work-and-candidate-leaks-contract-smoke.sh

## Surfacing concern

`preserve_failed_work` commits a failed candidate with the operator's hooks active. If a hook refuses that commit, for example the staged contract gate judging a candidate that broke a frozen block, the work stays unpinned in the run worktree and the FAIL completes. The next requeue can lose the only copy. The frozen test reproduces this.

The same hooks are how a subscriber's leak guard runs, but its pattern files are git-ignored, so a run worktree does not have them and the guard passes there with nothing to look for. A worker cannot run it either. A candidate that leaks is therefore verified, paid for and only then met by the guard, if at all.

## Objective

A failed candidate is always pinned, and a candidate the subscriber's own leak guard refuses fails its attempt before a verifier is paid to read it.

## Decisions the operator made

The leak guard is the repo's own pre-commit check for private names, paths and phrases. Both rules below were put to the operator with a recommendation of yes. On 23 December 2026 the operator wrote "okay I'll take your recomednations please", which the yolo log `20261222T1300Z-autometta-batch`, entry 55, records as "yes to both leak-guard rules". The contract test freezes both.

1. **When the guard refuses a worker's change, the attempt fails before a verifier is started.** No verifier is paid to read work that cannot be committed as it stands. The work is kept and a fixer is asked to remove the text, which uses a fix round.
2. **When the guard also refuses the code the worker started from, the change goes on to the verifier with a log line.** A repo with an old finding keeps working. A new leak in the same change is not stopped at this point; it is only logged.

## Known trade-off

The pin made after a refusal bypasses every reason a pre-commit hook can give, not only the staged contract gate, so a local `wip/` ref can hold content the hook refused. It does not reach the base branch that way. A repaired candidate lands as one commit made on the dispatch base, with the pin left out of its ancestry; `reassessed-landing` in `scripts/landing-hygiene-contract-smoke.sh` freezes that. The tick pushes run branches, never `wip/` refs.

## Inputs (read these in your own context)

- `scripts/preserved-work-and-candidate-leaks-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: `operator_hooks_path`, `commit_stage_work`, `preserve_failed_work`, `stacked_worktree_tree`; the verifier dispatch block in `_process_repo_locked`; `write_contract_check_verdict`, `fail_attempt_on_contract_check` and `fix_loop_verifier_stopped` for how a refusal before the verifier is already settled.
- `scripts/git-hooks/pre-commit` and `scripts/publish-guard-strict-scan.sh`: the guard. It finds its patterns and its chained scripts from the top of the checkout it runs in.
- `scripts/sandbox-scope-smoke.sh`, case M8: the operator's hooks must keep running on a preservation commit, and hooks a worker edited must not.
- `docs/dispatch-contract.md`: the halt reasons, "At verification (primary)", and the paragraphs on preservation after a FAIL.

Find these by name, not by line. The tick's own commits carry `-c maintenance.auto=false`, which card 393 froze; keep it.

## Deliverables

1. `scripts/tick.sh`, preservation: offer the commit to the operator's hooks as today. If they refuse it, pin the same content without them.
2. `scripts/tick.sh`, leak guard: before each verifier start, run the subscriber's guard over the candidate and act on the table below.
3. `docs/dispatch-contract.md`: say that a hook refusal no longer leaves failed work unpinned and that a landing still obeys the hook; describe the leak guard, its outcomes, including the hold when it cannot judge, and where hook output is kept; and correct the `yq-missing` entry to card 362's rule, that the repo halts only when two fires in a row find no `yq`.

## Constraints

**Preservation.** The pin made after a refusal matches an accepted one: the whole candidate without `state/`, the worker as author, the same subject, `wip_branch` and `wip_commit` recorded, and the run branch and worktree standing on it. Its parent is the run branch's tip when preservation starts: the dispatch base on a first attempt, and the last committed round after a worker or fixer has committed. One tick-log line names the stage and says a hook refused. This applies only to preservation. A landing commit and a collected fixer round are still refused by the hook. A failure of git itself still leaves the work standing and logs as today.

**Hook output.** A hook that refuses can print what it found. Append both output streams of every commit the tick offers to the operator's hooks (preservation, a collected fixer round and a landing) to `state/logs/<stage-id>-leak-guard.log`, and nowhere else.

**Leak guard.** The guard is the operator's `pre-commit` hook, found by `operator_hooks_path`. It runs only when that hook is executable and the subscriber's checkout holds a `.publish-guard.local` or `.publish-guard-strict.local` file.

| Guard on the candidate | Guard on the dispatch base | Outcome |
|---|---|---|
| not configured | not run | no hook runs; the verifier starts as today |
| passes | not run | the verifier starts |
| refuses | passes | ordinary stage: the attempt fails; no verifier starts |
| refuses | passes | reassessed stage: the open fix loop closes as `fix-refused`; no verifier starts |
| refuses | refuses | the verifier starts; one tick-log line names the stage and says the guard refuses the base too |
| cannot judge | any | no verifier starts and no verdict is written; the stage and repo are held as below |

- **The candidate** is staged whole against `dispatch_base_tip`, so the hook sees every path it changes, committed or not.
- **The base** is staged as its own version of the paths the candidate changes: its index is the base tree, and its `HEAD` is the base without those paths. The hook judges personal patterns in staged paths only, so an index with nothing staged would always pass, and staging the whole base would let an old finding in an untouched file excuse a new leak. The strict scanner reads the whole base tree either way.
- **Cannot judge** means a pattern file that cannot be read, a pattern `grep -E` cannot compile, a `dispatch_base_tip` that is missing or does not resolve, or a checkout that cannot be built. Any result that is not a clean pass or the hook's own refusal counts as this, never as a pass. Check the patterns before running the hook, which reports a bad pattern as an ordinary refusal. Hold through `halt_dispatch_configuration_fault` with no attempt spent: the stage becomes `stalled` with `stall_marker: dispatch_configuration_fault:verifier`, except that a stage in an open fix loop keeps its status as that function already does; the repo halts as `dispatch-configuration-fault`; and `halt_reason` names the leak guard and which cause it was, never the pattern. The candidate is left as it was.
- A failed attempt spends no verifier attempt and sets no halt. The tick writes the stage's verdict: overall FAIL with one criterion, numbered one past the card's last, `failure_class` `implementation`, whose evidence names `state/logs/<stage-id>-leak-guard.log`. It then takes the ordinary FAIL path, so the candidate is pinned and the fix loop opens.
- The guard's output goes only to that log, appended. Neither the matched text nor the pattern may appear in the verdict, state, tick log, cost log, escalations or a commit message.
- Judge exactly the candidate, tracked and new files without `state/`, against the recorded `dispatch_base_tip`, on a detached checkout outside the run worktree and outside the operator's checkout. The operator's branch, its protection and its later commits must not affect the result. Remove the checkout on every exit.
- Use the subscriber's own pattern files. A pattern file in the candidate does not replace them.
- The hook chains `scripts/publish-guard-strict-scan.sh` and `scripts/check-secrets.sh`. Run the dispatch base's copies, never the candidate's. A copy the candidate changed or added is still scanned as content by both scans, for example under another name in the checkout.
- Do not change the text of `network_preflight_ok` or the pattern in `dispatch_configuration_fault_line`: `scripts/network-fault-smoke.sh` replaces both by exact text.
- Do not change the hooks, the scanner, `scripts/phat-controller.sh`, `scripts/worktree-readiness.sh` or any schema.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh controls
- green: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/landing-leaves-no-maintenance-lock-contract-smoke.sh
- green: bash scripts/ignored-build-output-is-not-a-deliverable-contract-smoke.sh
- green: bash scripts/limit-resume-contract-smoke.sh
- green: bash scripts/preserve-failed-work-smoke.sh
- green: bash scripts/preserve-stays-inside-smoke.sh
- green: bash scripts/sandbox-scope-smoke.sh
- green: bash scripts/landing-hygiene-contract-smoke.sh
- green: bash scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh
- green: bash scripts/contract-check-fails-attempt-contract-smoke.sh
- green: bash scripts/limit-refusal-keeps-work-smoke.sh
- red/green after 406-landing-smoke-finds-the-rebase: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/network-fault-smoke.sh

## Acceptance criteria

Both seats run every Check. The verifier judges each criterion from its own runs on the candidate.

1. P-20261130-8069: in `bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh`, `refused-preserve-is-pinned`, `refused-preserve-keeps-a-committed-round`, `accepted-preserve-keeps-the-hooks`, `refused-landing-does-not-land` and `refused-fixer-commit-stays-refused` print PASS. Base: red at `refused-preserve-is-pinned`.
2. P-20261211-7379: in the same run, `leak-fails-the-attempt`, `strict-scan-uses-the-base-scripts`, `reassessed-leak-stops-the-loop`, `guard-that-cannot-run-holds-the-stage`, `clean-candidate-is-verified` and `unconfigured-repo-runs-no-guard` print PASS. Base: red at `leak-fails-the-attempt`.
3. P-20261206-b83e: in the same run, `baseline-finding-is-not-the-candidates` and `personal-baseline-is-judged-on-changed-paths` print PASS. Base: red at the first.
4. That run exits 0 with thirteen PASS cases, and `scripts/check-contract-test-gate.sh print` on the file prints the digest below. The remaining Checks exit 0.
5. With the recorded dispatch base, `git diff <dispatch-base-sha> -- docs/dispatch-contract.md` states everything in deliverable 3. `git diff --name-only <dispatch-base-sha> HEAD` together with `git status --short`, new files included, lists only Scope paths and the card outside `state/`.

These named cases are the whole of criteria 1 to 3. Anything further goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/preserved-work-and-candidate-leaks-contract-smoke.sh`
- **Assertions digest:** `sha256:8de76497611b0bb6755a82bb4a79e8ec1f61bbefa2846ba6d4eaf389dd463801`
- **Oracle proof:** At `5994a536` the smoke exits 1. First failure: `refused-preserve-is-pinned: the hook refused the preservation commit and the work is unpinned (wip ref 'none', wip_commit 'none')`. All ten risk cases fail and the three controls pass. The landing and fixer cases are red only for the hook output that reaches the tick log. A scratch stand-in on that base passed all thirteen (`base-363.log`, `si-363.log`). Twenty-three mutants of it failed at the intended case: hooks skipped on every preserve, on a landing or on a fixer round; a guard that runs without patterns, has no base comparison, compares with the run branch's own tip, runs the candidate's scripts, judges the operator's checkout, leaves its checkout behind, quotes its output in the verdict, sends a reassessed stage down the ordinary path, leaves a worker-edited script out of the scan, stages nothing or everything for the base, treats a fault as a pass or as a refusal, puts the pin on the dispatch base instead of the committed round, or lets a hook's stderr reach the tick log (`mutants.log`, author scratch, not committed).
- **Residual risk:** A hook that refuses for a reason other than a leak, such as a linter that needs installed packages, also fails the attempt if it passes on the base. The fixer case makes the collector's own `commit_stage_work` call, not a whole collection. The reassessment case replaces that stage's integrity check, which card 217 covers. The guard has no time limit of its own. `scripts/limit-refusal-keeps-work-smoke.sh` prints a fixed `3:49 PM` reset, and the tick treats a reset that passed within the last 15 minutes as already open. Case (4) therefore fails from 15:49 to 16:04 local time on any revision. Rerun it after that before counting the failure.
- **Preparation receipt:** Harness card. Claims closed, base red, stand-in and mutants repeated on `5994a536`, which holds cards 360 to 362 and 388 to 405. Regression rehearsal: every other Check and seventeen further smokes give the same exit status on the base and on the stand-in (`reh1.log`, `reh2.log`). `scripts/reassessment-landing-smoke.sh` is red on this base; with card 406's repair, taken from its author's stand-in, it passes on both. `scripts/retry-after-reap-smoke.sh` and `scripts/verifier-host-access-contract-smoke.sh` are red on the base and unchanged by the stand-in, so they are not Checks. The logs are author scratch, not committed. `autometta card-test` at `5db5f727`: every row passed on the host and in the Codex sandbox except the check-14 host row, which fell in the clock window described under Residual risk; it passed in the rehearsal before and when rerun on the stand-in afterwards. Card 406's Check was skipped because the lane has no state file. On the stand-in, the frozen test passed on the host and in the sandbox. The parent records the final replay and usage.

## Out of scope

- Telling a leak the candidate added from one already in the base when the guard refuses both.
- Chained scripts a worker edited that run during the preservation commit in the run worktree, as they do today.
- Reporting guard configuration at worktree readiness.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run every command from the checkout root, in the foreground, one at a time. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. A missing result fails its criterion. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Both seats work on disposable subscribers in temporary homes with synthetic patterns. No seat needs a real pattern file, network or provider access.
