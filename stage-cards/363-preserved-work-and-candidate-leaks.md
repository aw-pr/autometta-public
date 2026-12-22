# Stage card 363: Refused work is still pinned and a leaking candidate is not verified

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/363-preserved-work-and-candidate-leaks
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261130-8069
- **Also closes:** P-20261211-7379, P-20261206-b83e
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 362-halt-guards
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a bounded change to load-bearing shell. Opus 5.6 verifies it from the other family. Both use subscription routes.
- **Open decisions:** 1. Does a candidate the leak guard refuses fail its attempt before a verifier starts, and does a guard that also refuses the dispatch base let the candidate through with a log line? Recommended answer: yes to both. The second leaves a real leak unblocked at this point in a repo whose base already has a finding; failing there would fail every candidate in that repo for text it did not write. 2. Does the operator accept the known trade-off below, that refused content can enter the base branch's history beneath a repaired candidate? Recommended answer: yes for a private working line, because the work is otherwise lost; a landing that drops such commits is a separate card.
- **Cold read:** pending, parent
- **Scope:** scripts/tick.sh, docs/dispatch-contract.md, scripts/preserved-work-and-candidate-leaks-contract-smoke.sh

## Surfacing concern

`preserve_failed_work` commits a failed candidate with the operator's hooks active. If a hook refuses that commit, for example the staged contract gate judging a candidate that broke a frozen block, the work stays unpinned in the run worktree and the FAIL completes. The next requeue can lose the only copy. The frozen test reproduces this.

The same hooks are how a subscriber's leak guard runs, but its pattern files are git-ignored, so a run worktree does not have them and the guard passes there with nothing to look for. A worker cannot run it either. A candidate that leaks is therefore verified, paid for and only then met by the guard, if at all.

## Objective

A failed candidate is always pinned, and a candidate the subscriber's own leak guard refuses fails its attempt before a verifier is paid to read it.

## Known trade-off

The pin made after a refusal bypasses every reason a pre-commit hook can give, not only the staged contract gate. A fixer builds on that pin and a landing fast-forwards the run branch, so once a repaired candidate passes, the refused version is in the base branch's history although not in its files. That includes text the leak guard refused. It can happen today as well, because the guard has no patterns in a run worktree and lets the pin through. The hook still judges the landing commit, and nothing here changes what guards a push.

## Inputs (read these in your own context)

- `scripts/preserved-work-and-candidate-leaks-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: `operator_hooks_path`, `commit_stage_work`, `preserve_failed_work`, `stacked_worktree_tree`; the verifier dispatch block in `_process_repo_locked`; `write_contract_check_verdict`, `fail_attempt_on_contract_check` and `fix_loop_verifier_stopped` for how a refusal before the verifier is already settled.
- `scripts/git-hooks/pre-commit` and `scripts/publish-guard-strict-scan.sh`: the guard. It finds its patterns and its chained scripts from the top of the checkout it runs in.
- `scripts/sandbox-scope-smoke.sh`, case M8: the operator's hooks must keep running on a preservation commit, and hooks a worker edited must not.
- `docs/dispatch-contract.md`: the halt reasons, "At verification (primary)", and the paragraphs on preservation after a FAIL.

Earlier cards change `scripts/tick.sh` before this one. Find these by name, not by line.

## Deliverables

1. `scripts/tick.sh`, preservation: offer the commit to the operator's hooks as today. If they refuse it, pin the same content without them.
2. `scripts/tick.sh`, leak guard: before each verifier start, run the subscriber's guard over the candidate and act on the table below.
3. `docs/dispatch-contract.md`: say that a hook refusal no longer leaves failed work unpinned and that a landing still obeys the hook; describe the leak guard, its outcomes and where its output is kept; and correct the `yq-missing` entry to card 362's rule, that the repo halts only when two fires in a row find no `yq`.

## Constraints

**Preservation.** The pin made after a refusal matches an accepted one: the whole candidate without `state/`, the worker as author, the same subject, the dispatch parent, `wip_branch` and `wip_commit` recorded, and the run branch and worktree standing on it. One tick-log line names the stage and says a hook refused. This applies only to preservation. A landing commit and a collected fixer round are still refused by the hook. A failure of git itself still leaves the work standing and logs as today.

**Leak guard.** The guard is the operator's `pre-commit` hook, found by `operator_hooks_path`. It runs only when that hook is executable and the subscriber's checkout holds a `.publish-guard.local` or `.publish-guard-strict.local` file.

| Guard on the candidate | Guard on the dispatch base | Outcome |
|---|---|---|
| not configured | not run | no hook runs; the verifier starts as today |
| passes | not run | the verifier starts |
| refuses | passes | ordinary stage: the attempt fails; no verifier starts |
| refuses | passes | reassessed stage: the open fix loop closes as `fix-refused`; no verifier starts |
| refuses | refuses | the verifier starts; one tick-log line names the stage and says the guard refuses the base too |

- A failed attempt spends no verifier attempt and sets no halt. The tick writes the stage's verdict: overall FAIL with one criterion, numbered one past the card's last, `failure_class` `implementation`, whose evidence names `state/logs/<stage-id>-leak-guard.log`. It then takes the ordinary FAIL path, so the candidate is pinned and the fix loop opens.
- The guard's output goes only to that log. Neither the matched text nor the pattern may appear in the verdict, state, tick log, cost log, escalations or a commit message.
- Judge exactly the candidate, tracked and new files without `state/`, against the recorded `dispatch_base_tip`, on a detached checkout outside the run worktree and outside the operator's checkout. The operator's branch, its protection and its later commits must not affect the result. Remove the checkout on every exit.
- Use the subscriber's own pattern files. A pattern file in the candidate does not replace them.
- The hook chains `scripts/publish-guard-strict-scan.sh` and `scripts/check-secrets.sh`. Run the dispatch base's copies, never the candidate's, and still scan the candidate's copies as content.
- Do not change the text of `network_preflight_ok` or the pattern in `dispatch_configuration_fault_line`: `scripts/network-fault-smoke.sh` replaces both by exact text.
- Do not change the hooks, the scanner, `scripts/phat-controller.sh`, `scripts/worktree-readiness.sh` or any schema.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh
- green: bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh controls
- red/green after 362-halt-guards: bash scripts/halt-guards-contract-smoke.sh
- green: bash scripts/preserve-failed-work-smoke.sh
- green: bash scripts/preserve-stays-inside-smoke.sh
- green: bash scripts/sandbox-scope-smoke.sh
- green: bash scripts/landing-hygiene-contract-smoke.sh
- green: bash scripts/failed-add-does-not-complete-a-stage-contract-smoke.sh
- green: bash scripts/fix-collect-contract-smoke.sh
- green: bash scripts/contract-check-fails-attempt-contract-smoke.sh
- green: bash scripts/limit-refusal-keeps-work-smoke.sh
- green: bash scripts/reassessment-landing-smoke.sh
- green: bash scripts/network-fault-smoke.sh

## Acceptance criteria

Both seats run every Check. The verifier judges each criterion from its own runs on the candidate.

1. P-20261130-8069: in `bash scripts/preserved-work-and-candidate-leaks-contract-smoke.sh`, `refused-preserve-is-pinned`, `accepted-preserve-keeps-the-hooks`, `refused-landing-does-not-land` and `refused-fixer-commit-stays-refused` print PASS. Base: red at `refused-preserve-is-pinned`.
2. P-20261211-7379: in the same run, `leak-fails-the-attempt`, `strict-scan-uses-the-base-scripts`, `reassessed-leak-stops-the-loop`, `clean-candidate-is-verified` and `unconfigured-repo-runs-no-guard` print PASS. Base: red at `leak-fails-the-attempt`.
3. P-20261206-b83e: in the same run, `baseline-finding-is-not-the-candidates` prints PASS. Base: red there.
4. That run exits 0 with ten PASS cases, and `scripts/check-contract-test-gate.sh print` on the file prints the digest below. The remaining Checks exit 0, with card 362's smoke green once that card has landed.
5. `git diff <dispatch-base-sha> -- docs/dispatch-contract.md`, with the recorded SHA, states everything in deliverable 3, and `git diff --name-only <dispatch-base-sha>` lists only Scope paths and the card outside `state/`.

These named cases are the whole of criteria 1 to 3. Anything further goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/preserved-work-and-candidate-leaks-contract-smoke.sh`
- **Assertions digest:** `sha256:735d43fcc25b5ce7d70e1d81d14e4925c120b5d1c28bf2719342d7f43850198b`
- **Oracle proof:** At `bd5202ad` the smoke exits 1. First failure: `refused-preserve-is-pinned: the hook refused the preservation commit and the work is unpinned (wip ref 'none', wip_commit 'none')`. All five risk cases fail and the five controls pass. A scratch stand-in passed all ten. Mutants failed at the intended case: hooks skipped on every preserve, on a landing or on a fixer round; a guard that runs without patterns, has no base comparison, compares with the run branch's own tip, runs the candidate's scripts, judges the operator's checkout, leaves its checkout behind, quotes its output in the verdict or sends a reassessed stage down the ordinary path.
- **Residual risk:** A hook that refuses for a reason other than a leak, such as a linter that needs installed packages, also fails the attempt if it passes on the base. The fixer case makes the collector's own `commit_stage_work` call, not a whole collection. The reassessment case replaces that stage's integrity check, which card 217 covers. The guard has no time limit of its own.
- **Preparation receipt:** Harness card. Claims closed, base red, stand-in, mutants and regression rehearsal done. The parent records the final replay and usage.

## Out of scope

- Telling a leak the candidate added from one already in the base when the guard refuses both.
- Chained scripts a worker edited that run during the preservation commit in the run worktree, as they do today.
- Reporting guard configuration at worktree readiness.
- Removing refused content from the history beneath a repaired candidate.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run every command from the checkout root, in the foreground, one at a time. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. A missing result fails its criterion. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Both seats work on disposable subscribers in temporary homes with synthetic patterns. No seat needs a real pattern file, network or provider access.
