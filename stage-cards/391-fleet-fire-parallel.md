# Stage card 391: A slow repo does not hold up the rest of a fleet fire

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/391-fleet-fire-parallel
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261127-ee53
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 389-verifier-evidence-per-dispatch
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 makes a small change to load-bearing shell. Opus 5.6 verifies it from the other family. Both use subscription routes.
- **Open decisions:** Is a shorter wait inside one fire worth having alone? This card gives that and little more: see "What it buys". The alternative lets a fire end while a slow repo is still working, so the other repos keep their five-minute rhythm. It costs a second card: the repo lock and the budget drain lock record each repo's own process, wake-ups flush when each repo ends, and the limit on repos at once must hold across fires. It needs everything on this card first. Recommended: approve both, or neither.
- **Cold read:** pending, parent
- **Scope:** scripts/tick.sh, scripts/quota-window.py, docs/tick-loop.md, scripts/fleet-fire-parallel-contract-smoke.sh

## Surfacing concern

A fleet fire works through its subscribers one after another, so each waits for all those before it. In the controller's tick logs for 8 to 23 December 2026, the median of 3,507 fires took 67 seconds, one in ten took over 249, and 200 took over 300. On 8 and 9 December one subscriber, `emergence-viewer`, accounted for most of a five-minute fire, again and again, while every other repo waited behind it.

**What it buys.** The same logs, replayed with four repos at once, give this estimate. Each gap in the log is charged to the repo named next to it, so treat it as rough.

| Fires | Length now | With this card |
|---|---|---|
| Median of all | 67 seconds | 47 seconds |
| Slowest tenth start at | 249 seconds | 226 seconds |
| Median of the 139 slow fires where one repo took over half | 328 seconds | 310 seconds |

The next fire starts about 300 seconds after the last one ends. After such a slow fire, each other repo is therefore visited about every 610 seconds instead of every 628.

## Objective

One fire works on up to four subscribers at once, so a slow one delays only itself within that fire.

## Settled decisions

1. **Several subscribers at once inside one fire.** The approved proposal allows this or a launchd job per repo. A job per repo contradicts card 165, whose frozen test requires exactly one tick LaunchAgent, and would read provider quota once per repo instead of once per fire. `templates/launchagent.plist.tpl` therefore does not change.
2. **The fire still ends after its last subscriber.** The repo lock records the fire's process id, so a subscriber left running after the fire exited would look dead and the next fire would take its lock. The cost: launchd starts the next fire only when this one ends, so a slow subscriber still delays the next fire. That is the limit of this card, and the open decision above.
3. **The vendored-file comparison stays in every fire.** The proposal also asked to remove it. It measured 0.17 seconds for one repo, and card 136 freezes what it prints.

## Inputs (read these in your own context)

- `scripts/fleet-fire-parallel-contract-smoke.sh`, the frozen contract. Read it first.
- `scripts/tick.sh`: the subscriber loop at the end of `main`, `process_repo`, `log`, `profile_lap`, `refresh_heartbeat_build_check`.
- `scripts/quota-window.py`: `pace_slot_base`, and `observe_claude_reset` for the lock to copy.
- `scripts/subscribers.sh`: `sort_subscribers`, `acquire_repo_lock`.
- `docs/tick-loop.md`, "The effective period" and section (f).

Earlier cards change `scripts/tick.sh` before this one. Find these by name, not by line.

## Deliverables

1. `scripts/tick.sh`: `main` runs up to `AUTOMETTA_FIRE_PARALLEL` subscribers at once. A place is filled as soon as one finishes.
2. `scripts/tick.sh`: every tick-log line written while working on a subscriber ends with ` (repo: NAME)`, NAME being the last part of its path. Lines from different repos now interleave, and many name only a stage.
3. `scripts/quota-window.py`: hold an exclusive lock while `pace_slot_base` reads and rewrites `quota-pace.json`, so two repos cannot lose each other's entry.
4. `scripts/tick.sh`: two subscribers that are worktrees of one Git repository (`git rev-parse --git-common-dir`) are never worked on at once. The later one waits for the earlier, and no other subscriber waits for either. `promo-flow` and `promo-flow-review` are registered that way today.
5. `docs/tick-loop.md`: name the setting, and correct the text that says a fire takes one repo at a time.

## Constraints

| `AUTOMETTA_FIRE_PARALLEL` | Subscribers at once |
|---|---|
| unset or empty | 4 |
| a whole number from 1 to 99 | that number |
| anything else | 4 |
| any value, with `AUTOMETTA_TICK_PROFILE=1` | 1, so the phases still add up to the fire's time |

What must not change:

| Rule | Today, and after |
|---|---|
| Order | subscribers start in the order `sort_subscribers` gives; at 1 they run strictly in that order |
| Repo lock | `process_repo` takes and releases it; a repo another fire holds is skipped and logged |
| One transition | each subscriber gets one `process_repo` call per fire, with `errexit` live inside it (see the comment there) |
| Failure | one subscriber's failure is logged with its path and `rc=`, and stops no other |
| Quota | read once per fire, before any subscriber starts; every subscriber gates on that reading |
| Build check | runs once per fire, whichever subscriber needs it |
| Wake-ups | flushed once, after every subscriber has finished |
| Budget | an idle subscriber is charged one idle tick |

- The tick runs under macOS `/bin/bash` 3.2: no `wait -n` and no `BASHPID`.
- Call `process_repo` as a function in a subshell. `scripts/enqueue-tick-smoke.sh` replaces it and then calls `main`, so a separate `tick.sh` process per repo would miss the replacement.
- Do not change `scripts/subscribers.sh`, `scripts/budget.sh`, any template, any schema or any existing smoke.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/fleet-fire-parallel-contract-smoke.sh
- green: bash scripts/fleet-fire-parallel-contract-smoke.sh controls
- green: bash scripts/tick-profile-smoke.sh
- green: bash scripts/enqueue-tick-smoke.sh
- green: bash scripts/launchagent-fleet-smoke.sh
- green: bash scripts/quota-window-smoke.sh
- green: bash scripts/quota-pace-smoke.sh
- green: bash scripts/vendor-staleness-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh

## Acceptance criteria

Both seats run every Check. The verifier judges each criterion from its own runs on the candidate.

1. P-20261127-ee53: in `bash scripts/fleet-fire-parallel-contract-smoke.sh`, all six risk cases print PASS: `a-slow-repo-holds-nobody`, `width-is-bounded`, `lines-name-their-repo`, `pace-record-keeps-both-families`, `docs-name-the-setting` and `shared-git-repo-holds-nobody`. Base: red at `a-slow-repo-holds-nobody`.
2. In the same run the controls `one-at-a-time-keeps-weight-order`, `the-fire-ends-last`, `a-held-repo-is-skipped`, `one-git-repo-is-worked-on-once` and `one-failure-stops-nobody` print PASS, the run exits 0 with eleven PASS cases, and `scripts/check-contract-test-gate.sh print` on the file prints the digest below. The remaining Checks exit 0.
3. `git diff --name-only <dispatch-base-sha>`, with the recorded SHA, lists only Scope paths and the card outside `state/`. From the diff, cite the line that keeps each row of the second table. No case covers live `errexit`, the start order above 1, or the single quota read: judge those by reading, and fail this criterion if the code contradicts the card.

These named cases are the whole of criteria 1 and 2. Anything further goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/fleet-fire-parallel-contract-smoke.sh`
- **Assertions digest:** `sha256:7cb9a4b59ff73a1bd4d24651dde713027a6a531ca7a658acdd665d58b4ff86b2`
- **Oracle proof:** At `dd62d7bc` the smoke exits 1: all six risk cases fail and the five controls pass. First failure: `a-slow-repo-holds-nobody: subscriber c waited for the slow one to finish`. An uncommitted scratch stand-in passed all eleven on the host and in the Codex sandbox. Nineteen mutants each failed at the intended case: no limit, fixed batches, unchecked or wrong default, a width of 1 ignored, profiling in parallel, name order, no final wait, a build check per repo, no repo lock, no or misplaced repo suffix, no pace lock, no setting in the docs, shared Git repositories run together, compared by worktree instead of repository, or holding up everyone, a failure that ends the fire, and a failure not logged. Receipts `mut391.log` and `reg391.tsv` are author scratch, not committed.
- **Residual risk:** `heartbeat.sh` is a stand-in, so no case runs a real heartbeat, dispatch or landing beside another. `scripts/tick-cost-smoke.sh` (over its 6 second limit on a loaded host) and `scripts/budget-fail-closed-smoke.sh` (case h2) are red on the base, so neither is a Check. A run costs about two minutes.
- **Preparation receipt:** Harness card. Claims closed, base red, stand-in, mutants and regression rehearsal done. Replay `autometta card-test` on the build clone once card 389 has landed there. The parent records the final replay and usage.

## Out of scope

- Letting a fire end while a slow subscriber is still working. It needs the repo lock to record each subscriber's own process, and is the open decision above.
- The fixed work before the first subscriber, mostly the installed-build check. It is about half of a median fire.
- The launchd interval, `max_per_fire`, and any quota, pace or budget rule.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run every command from the checkout root, in the foreground, one at a time. Record each command, its exit status, the revision and the final line. Colours in Checks describe the base; the candidate must exit 0 on all of them. Do not edit the frozen block, commit, or land your own branch. A missing result fails its criterion. Put unrelated findings in `additional_findings`.

## Family-specific notes

None. Both seats work on throwaway fleets in temporary homes. Stubs stand in for the provider CLIs, `tmux`, `launchctl` and `op-fetch`. No network or provider access is needed.
