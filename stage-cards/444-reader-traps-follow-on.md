# Stage card 444: The reader traps card 400 left behind are closed

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/444-reader-traps-follow-on
- **Source:** Weekly backlog, 23 December 2026. This follow-on to card 400 was on the list put to the operator, who answered on 23 December 2026: "yes to the ten frozen blocks and 391 and approced all you list".
- **Proposal:** P-20261222-4ae5, the places card 400 did not claim
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** docs/setup.md, docs/dependency-graph.md, skills/autometta-setup/SKILL.md, bin/autometta, scripts/reader-traps-follow-on-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 makes seven small edits against a frozen test. Opus 5.6 reads each against the script it describes, from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `b4b7b1bd`. It found that the card did not say it needs card 400's base, that the constraint on `.gitignore` was too broad because `init` already adds two entries, and that the Claude launch still used auth pairs resolved for Codex. All are folded in by the commit that adds this line.

## Surfacing concern

Card 400 corrected several instructions that did something their reader did not ask for, and listed the same faults in files it did not claim. All of these were still there at `23c9418b`.

| Place | What it says | What happens |
|---|---|---|
| `docs/setup.md`, "How it dispatches", the manual Claude launch | `claude -p "$prompt"` with no autonomy flag | The agent cannot act alone. Headless gotcha 7 in `CLAUDE.md` says so. The launch also uses the auth pairs that the block resolved for Codex. `CLAUDE.md` says to resolve them for the Claude family. |
| `docs/dependency-graph.md`, the row "Nothing dispatches at all" | `autometta tick --reset-halt` | It resets every enabled subscriber. |
| `skills/autometta-setup/SKILL.md`, the paragraph after Pass 2 step 7 | The same command "clears it" | The same. It also keeps the halt while a token cap is exhausted, and the sentence does not say so. |
| The same, "A drain is not a raised cap" | The same command | The same reset of every subscriber. |
| `bin/autometta`, what `autometta init` prints last | "Typical files: .gitignore, state/state.yaml, state/budget.json" to commit | The setup skill and its reference say that `state/` stays out of Git. |

Step 5 of the setup skill works round the last one: it says that `init` lists the two state files and that the reader should leave them out. Once `init` stops listing them, that sentence is untrue, so it changes too.

## Objective

A reader who follows any of these instructions gets the result the surrounding text promises, and nothing wider.

## Inputs (read these in your own context)

- `scripts/reader-traps-follow-on-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- The four files under Deliverables, at the places named.
- `scripts/reader-traps-truth-ups-contract-smoke.sh`, to read only: `state_stays_ignored` also reads step 5 of the setup skill.
- `scripts/budget.sh`: `budget_reset_halt`. `scripts/subscribe-repo.sh`: the `.gitignore` block.
- `MANUAL.md`: the two `tick --reset-halt` rows.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `docs/setup.md`: the manual Claude launch gains `--dangerously-skip-permissions` directly after `claude -p`. A line before it resolves `auth_pairs` again, for `claude`, in the form the block already uses for `codex`. Nothing else in the block changes.
2. `docs/dependency-graph.md`: that row's command becomes `autometta tick --reset-halt <repo-path>`. The rest of the row stays.
3. `skills/autometta-setup/SKILL.md`, the paragraph after Pass 2 step 7: the command names the target repo, and the text says that the halt stays while a token cap is still exhausted. The `add-stage` sentence stays.
4. The same file, "A drain is not a raised cap": the command names the target repo.
5. `bin/autometta`: after `init`, the printed text tells the reader to add `state/` to `.gitignore`, and to review and commit `.gitignore`, before running `autometta tick`. It names no file under `state/` to commit, and still says that `.autometta.local.yaml` stays gitignored. The three scripts that `init` runs, their arguments and the usage error stay as they are.
6. `skills/autometta-setup/SKILL.md`, Pass 2 step 5: the sentence about `init` says that it creates `state/state.yaml` and `state/budget.json`, and that they stay untracked. It no longer says that `init` lists them. Card 400's frozen test still passes, unamended.

## Constraints

- This card runs on a base that holds card 400 (`a0341ec9` on the build clone). It is not a declared dependency because it has already landed there.
- Prose, and the two printed lines in `bin/autometta`. No script does anything else differently. `init` keeps adding `state/logs/` and the local manifest to `.gitignore`, and does not start adding `state/`.
- Name no key, token, reference or place where one is kept.
- Change only the passages named.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/reader-traps-follow-on-contract-smoke.sh
- green: bash scripts/reader-traps-follow-on-contract-smoke.sh init_still_runs
- green: bash scripts/reader-traps-truth-ups-contract-smoke.sh
- green: bash scripts/spend-authority-dropped-smoke.sh
- green: bash scripts/small-truth-ups-contract-smoke.sh
- green: bash scripts/run-design-batch-preparation-contract-smoke.sh
- green: bash scripts/preparation-tiers-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh
- green: bash scripts/cap-and-hold-verbs-contract-smoke.sh
- green: bash scripts/cost-tolerance-resolver-contract-smoke.sh
- green: bash scripts/repo-halt-reset-contract-smoke.sh
- green: bash scripts/launchagent-fleet-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh docs-and-skills

## Acceptance criteria

Seat for criteria 1 and 2: worker and verifier, from the checkout root, one command at a time.

1. **Each instruction does what its reader expects (P-20261222-4ae5).** Check 1 exits 0. Cases: `claude_launch` and `each_family_resolves_its_own_pairs` for Deliverable 1, `graph_reset` for 2, `skill_halt` for 3, `skill_drain` for 4, `init_list` for 5, `skill_matches_init` for 6. Baseline: red, all seven.
2. **Nothing beside them is lost.** Every green Check exits 0. `init_still_runs` shows that `init` runs the same three scripts with the same arguments and refuses a second path.
3. **The new words are true.** The verifier quotes each changed sentence beside the line of `scripts/budget.sh`, `scripts/tick.sh`, `scripts/subscribe-repo.sh`, `scripts/auth-route.sh`, `bin/autometta`, `CLAUDE.md` or `MANUAL.md` that it rests on. A sentence that carries the words the test looks for and says something false fails.
4. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed. It then reads `git diff <dispatch-base-sha> -- docs/setup.md docs/dependency-graph.md skills/autometta-setup/SKILL.md bin/autometta`, which compares the base with the working tree, and confirms that only the passages under Deliverables differ.

Criteria 3 and 4 are the whole of the verifier's own judgement. Anything further goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/reader-traps-follow-on-contract-smoke.sh`
- **Assertions digest:** `sha256:319996635a5c2af31c3edbea1e84256b9fe7430978cefc77c8160e02620e3e42`
- **Oracle proof:** At `23c9418b`, which holds card 400, Check 1 exits 1. First failure: `claude_launch: docs/setup.md: the Claude launch cannot act without a person`. The other six cases under criterion 1 fail too, each at the instruction it names. `init_still_runs` is a control and passes. Both `init` cases run the real `bin/autometta` over stubs of the three scripts that touch the host. Positive control: all eight pass on two uncommitted stand-ins with different wording, and the first also passes in the Codex worker sandbox. Card 400's frozen test passes on both. Twenty-eight mutants of the first, at least two for each case under criterion 1 and two for the control, each turned red exactly the cases they should. Author scratch, not committed: `mut444.py`, `mut444.log`.
- **Regression list:** Twenty-nine existing smokes were run on the first stand-in, built on `23c9418b` (`st444.log`, `ctd.log`), author scratch, not committed. They read the claimed files, run `autometta init` or its subscribe step, scan every skill or smoke, or are carried by the last cards that landed on the claimed files. All exit 0. Twelve are Checks, which card-test also ran on the base. The other seventeen are left out to keep the list to the tests closest to the change, and were not run on the base, since none failed: `repoint-queued-stage-contract-smoke.sh`, `rolling-pipeline-chain-contract-smoke.sh`, `worker-exit-kicks-a-tick-contract-smoke.sh`, `tick-stops-leaving-loose-objects-contract-smoke.sh`, `card-test-replay-and-codex-rules-contract-smoke.sh`, `card-review-interview-guidance-contract-smoke.sh`, `honest-budget-limits-contract-smoke.sh`, `cap-resolution-smoke.sh`, `canonical-ledger-contract-smoke.sh`, `ledger-recurrence-event-contract-smoke.sh`, `preparation-receipt-contract-smoke.sh`, `ticker-build-revision-contract-smoke.sh`, `python-dependencies-contract-smoke.sh`, `credential-symlink-smoke.sh`, `no-operator-dotfiles-contract-smoke.sh`, `offline-smoke-discovery-contract-smoke.sh`, `negated-assertions-contract-smoke.sh`. The last five cards on each claimed file carry these further tests, which were not run. A search found none that runs `autometta init` or reads a changed passage: card 253, `action-wake-policy-contract-smoke.sh`, `fleet-slot-explicit-contract-smoke.sh`, `per-chat-wake-share-contract-smoke.sh`, `wakeups-smoke.sh`, `wake-lease-until-contract-smoke.sh`, `repair-role-exit-wake-contract-smoke.sh`; card 257, `cost-tolerance-design-contract-smoke.sh`, `prep-meter-passive-contract-smoke.sh`, `readiness-headroom-contract-smoke.sh`, `scoped-headroom-contract-smoke.sh`, `wake-lease-48-hours-contract-smoke.sh`; card 263, `attempt-ledger-contract-smoke.sh`, `effort-flags-smoke.sh`, `fix-collect-contract-smoke.sh`, `fix-loop-contract-smoke.sh`, `fixer-role-contract-smoke.sh`, `fixer-role-follow-ups-contract-smoke.sh`, `log-streams-smoke.sh`, `reassess-same-visit-contract-smoke.sh`, `reassessment-smoke.sh`, `referee-contract-smoke.sh`, `subscription-usage-smoke.sh`, `verifier-route-recovery-contract-smoke.sh`, `verifier-tick-wake-smoke.sh`, `auto-retry-smoke.sh`, `limit-refusal-reset-contract-smoke.sh`, `state-writable-smoke.sh`, `pipeline-pair-smoke.sh`, `stacked-start-contract-smoke.sh`, `enqueue-tick-smoke.sh`; card 269, `gate-smoke.sh`, `idle-tick-smoke.sh`, `landing-rebase-smoke.sh`, `preserve-failed-work-smoke.sh`, `preserve-stays-inside-smoke.sh`, `run-worktree-state-symlink-smoke.sh`, `small-dispatch-fixes-smoke.sh`, `state-branch-smoke.sh`, `tick-profile-smoke.sh`; card 282, `budget-cap-smoke.sh`; card 336, `lesson-lookup-and-ledger-guard-contract-smoke.sh`, `live-lesson-lookup-contract-smoke.sh`, `orchestration-lessons-contract-smoke.sh`, `proposals-smoke.sh`; card 338, `hook-group-order-contract-smoke.sh`, `reserve-default-smoke.sh`; card 340, `fix-loop-follow-ups-contract-smoke.sh`, `hermetic-smokes-contract-smoke.sh`, `landing-correctness-contract-smoke.sh`, `parallel-order-contract-smoke.sh`, `parallel-plan-contract-smoke.sh`, `ready-siblings-landing-contract-smoke.sh`, `serial-claims-contract-smoke.sh`, `tail-liveness-contract-smoke.sh`, `tail-rebase-stash-smoke.sh`, `tick-loop-signals-contract-smoke.sh`, `repo-hold-contract-smoke.sh`, `run-design-modes-contract-smoke.sh`; card 369, `yolo-park-card-defect-contract-smoke.sh`, `yolo-start-checks-contract-smoke.sh`; card 374, `oracle-and-card-review-guidance-contract-smoke.sh`, `skill-wording-truth-ups-contract-smoke.sh`, `tick-headroom-contract-smoke.sh`, `wake-owner-handoff-contract-smoke.sh`; card 376, `card-lint-checks-contract-smoke.sh`, `card-test-dependency-baselines-contract-smoke.sh`, `card-test-phase-and-tmux-gap-contract-smoke.sh`, `card-test-replay-contract-smoke.sh`, `card-test-replays-criterion-commands-contract-smoke.sh`, `card-test-unavailable-contract-smoke.sh`, `declared-seat-gaps-contract-smoke.sh`, `worktree-readiness-contract-smoke.sh`; card 395, `card-digest-at-queue-contract-smoke.sh`, `operator-accept-and-role-routes-contract-smoke.sh`, `phat-controller-smoke.sh`. Card 282 also carries `bash -n scripts/tick.sh`, left out because this card does not touch that file. This card gives no full-suite baseline.
- **Residual risk:** `init_still_runs` uses stubs, so it covers what `init` calls and not the host setup itself. The test finds elements and place, not meaning, so criterion 3 gives meaning to the verifier. A repo that already committed its state files keeps them until someone untracks them. Other documents still show the unscoped reset; they are listed under Out of scope.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, mutants, regression rehearsal, strict lint and card-test ran. This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- `docs/dispatch-contract.md`, which the other build clone owns. "An operator clears a halt with `autometta tick --reset-halt`" and "that stays `tick.sh --reset-halt`" both name the form that resets every subscriber.
- `docs/tick-loop.md`, `skills/autometta-requeue/SKILL.md` and `skills/autometta-escalations/SKILL.md`, which the other build clone also owns.
- `docs/plans/`, `docs/incidents/` and `docs/lessons.md`, which record what was true when they were written.
- Making `init` add `state/` to `.gitignore` itself, which would change what a script does.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker and verifier pair, from 1.5M measured for card 374 (skill wording, same pairing). First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, exit status and last output line for each. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside the Path claims fails acceptance.

## Family-specific notes

Everything runs offline. No Check needs the process table.
