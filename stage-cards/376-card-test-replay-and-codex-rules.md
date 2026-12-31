# Stage card 376: Card-test keeps what a check printed, copies workspace links and matches the seat's rules

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/376-card-test-replay-and-codex-rules
- **Source:** Weekly backlog, 23 December 2026. The operator approved all three proposals on 22 December 2026: "Approve non-policy, report after".
- **Proposal:** P-20261222-9a34
- **Also closes:** P-20261220-2a0a, P-20261218-a8ac
- **Capabilities:** orchestration, card-authoring
- **Dispatch:** serial
- **Depends on:** 375-card-lint-checks
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Scope:** scripts/models.sh, scripts/card-test.sh, scripts/worktree-readiness.sh, docs/setup.md, scripts/card-test-replay-and-codex-rules-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 for three small changes whose hard part is the link rule. Opus 5.6 verifies from the other family, because a Codex verifier should not judge a change to its own launch flags.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at c9ffbffa; findings folded in at the commit titled "card(376): fold in the cold read".

## Surfacing concern

A card-test result should tell the author what the run will do. Three gaps remain:

- A Codex launch loads the operator's personal rules file, so some top-level commands run outside the sandbox. The same command in a script is denied, and the card-test replay, which loads no such file, denies both. What a seat can do then depends on the host.
- A matched red leaves only `expected red, exit 1` in the receipt. The author of emergence-lab 215 could not tell three failing assertions from an environment error, and ran an eight-minute suite again by hand.
- In an npm workspaces repository, `node_modules/@scope/name` links to `../../packages/name`. The private dependency copy refuses that link. The author of aegis 01 to 03 dropped `local-copy` and the typecheck criterion because of it. Reproduced on the base: `Unsafe node_modules symlink @app/lib (target leaves the private copy)`.

## Objective

Every `codex exec` that the three spawn scripts start ignores personal and project rules files, a card-test receipt keeps the last lines each command printed, and a private dependency copy accepts workspace links that reach the checkout's own packages.

## Inputs (read these in your own context)

- `scripts/card-test-replay-and-codex-rules-contract-smoke.sh` (frozen). Read it first.
- `scripts/models.sh` (`codex_approval_argv`)
- `scripts/card-test.sh` (`run`, `replay`, `run_criterion_commands`, the receipt at the end)
- `scripts/worktree-readiness.sh` (`provision_worktree_dependencies`)
- `docs/setup.md`, the section "Worktree dependencies"

Read only: `scripts/spawn-worker.sh`, `scripts/spawn-verifier.sh` and `scripts/spawn-verifier-panel.sh` all call `codex_approval_argv` and pass its array to every `codex exec`.

## Deliverables

1. `scripts/models.sh`: `codex_approval_argv` always adds `--ignore-rules`, also when `AUTOMETTA_CODEX_APPROVAL_POLICY` is empty. No spawn script changes. Say why in the comment above it.
2. `scripts/card-test.sh`: the receipt gains a top-level `outputs` object, per the receipt table.
3. `scripts/worktree-readiness.sh`: accept workspace links, per the link table. The refusal text names the third accepted form.
4. `docs/setup.md`: in "Worktree dependencies", replace the two statements that every link must stay inside `node_modules`. Say that a relative link may stay inside the copy or be a workspace link to a directory of the checkout that holds `package.json`, that a workspace link reaches the run worktree's own package, and that an unsafe link is restored in one of those forms or as a file.

## Constraints

Receipt:

| Case | `outputs` |
| --- | --- |
| The shell that card-test starts for a command ran to an exit status and something was printed: a Check on either seat, the frozen test, a criterion command | An entry under its check name, whether the row is PASS, FAIL or GAP. A missing executable counts, since its shell ran and printed a diagnostic. The entry is the text `run` returns today: the last 1,000 bytes of both streams, with a replacement character for an invalid or cut one and no white space at either end. The limit is on bytes read, before decoding. Card-test's own marker lines are left out. |
| It printed nothing or only white space, was skipped, timed out, or its shell never started (a syntax error, a refused sandbox, dependencies that could not be prepared) | No entry |
| The check has no row in `results` | No entry |

- A row in `results` keeps exactly `check`, `status` and `reason`, with the same text as now. `scripts/add-stage.sh` and earlier frozen tests read them.
- Terminal output does not change.

Links in a private copy. The first matching row decides.

| Link | Result |
| --- | --- |
| Absolute target | Refused, as now |
| An entry `node_modules/NAME` or `node_modules/@SCOPE/NAME` whose relative target is a directory of the checkout, outside `node_modules`, that holds `package.json`, with no other link on the way | Accepted |
| Any link that passes through an accepted entry and stays inside the checkout at every step, such as `.bin/tool -> ../@scope/name/cli.js` | Accepted |
| Stays inside `node_modules` at every step | Accepted, as now |
| Anything else, including a link to a file of the checkout, to a directory with no `package.json`, or to a package that the run worktree does not have | Refused, as now, with the entry named |

- The check runs against the run worktree, so an untracked package in the subscriber does not count.
- A refusal leaves no `node_modules` and no staging directory in the worktree.
- `codex sandbox`, which card-test uses, loads no rules file. It needs no change.

## Checks

- red: bash scripts/card-test-replay-and-codex-rules-contract-smoke.sh
- green: bash scripts/card-test-replay-and-codex-rules-contract-smoke.sh rules_claude
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-test-dependency-baselines-contract-smoke.sh
- green: bash scripts/card-test-phase-and-tmux-gap-contract-smoke.sh
- green: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh
- green: bash scripts/card-test-unavailable-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/worktree-readiness-contract-smoke.sh
- red/green after 375-card-lint-checks: bash scripts/card-lint-checks-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **Every Codex launch from the spawn scripts ignores rules files (P-20261222-9a34).** `rules_worker`, `rules_verifier`, `rules_panel` and `rules_without_policy` cover the worker, fixer, referee, verifier, failure classifier and panel member, over the subscription, API and local routes where they differ. `rules_claude`: a Claude launch gets no Codex flag.
2. **The receipt keeps what was printed (P-20261220-2a0a).** `outputs`, `outputs_fail_and_gap`, `outputs_edges` and `outputs_frozen_test`.
3. **Workspace links are copied, others refused (P-20261218-a8ac).** `workspace_links`, `workspace_worktree`, `links_still_refused` and `docs`.
4. **Other replays and launches are unchanged.** Every Check after the first exits 0.
5. **Scope.** The verifier runs `git diff --name-only HEAD` and `git status --short --untracked-files=all` in the run worktree, and `git diff --name-only <dispatch-base-sha> HEAD` for anything already committed. Only the files in Scope changed. It reads `docs/setup.md` against deliverable 4 and the content of `git diff HEAD` for the timed-out row of the receipt table, which no case covers, and confirms that both Codex launches in `scripts/spawn-verifier-panel.sh` still take the shared array, since the case runs the subscription one only. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/card-test-replay-and-codex-rules-contract-smoke.sh`
- **Assertions digest:** `sha256:eadcd439a1f63ed197a120165f39f8c376e3d6f7b01786d4a60d12eb15b63a58`
- **Oracle proof:** Red was proved at `7c1cc006`, the base without prerequisite 375; the parent proves it again at admission. Check 1 exits 1 there. First failure, `rules_worker: worker, subscription route: the launch does not pass --ignore-rules once`. Every other case is red too, each at its first missing piece, except `rules_claude`, a control that passes on the base. All thirteen pass on a disposable stand-in on top of a stand-in of card 375, on the host and in the Codex sandbox. Forty-five altered stand-ins each turned their named case red (`mut376.log`). Regression rehearsal on that stand-in: 73 existing smokes that launch a role, run card-test, copy dependencies or read `docs/setup.md` (`reg376.tsv`, `reg376b.tsv`, `reg376c.tsv`). 68 exit 0. `local-route-smoke.sh` and `local-worktree-write-smoke.sh` are among them: each failed once under host load and then passed twice when run alone, on the base as well. The second starts the real Codex CLI on local weights, so the flag is accepted on a live launch. That it suppresses rules was proved apart: codex-cli 0.180.0 on local weights, with a disposable Codex home whose only rule allows `ps`, ran `ps -p 1` under `workspace-write` without the flag and denied it with the flag. Four exit 1 on the base too, with the same first failure: `budget-fail-closed`, `dependency-graph`, `panel-receipts-contract` and `verifier-host-access-contract`. `sdk-cache-smoke.sh` needs an API key and did not run. Not rehearsed, for time on a loaded host: `limit-resume-contract` and `stacked-start-contract`, which start workers through stand-ins. After the cold read changed only the wording of the stand-in's `docs/setup.md`, the six existing smokes that read that file or the dependency copy ran again and exit 0 (`reg376d.tsv`). The logs are author scratch, not committed.
- **Residual risk:** A command that worked only because the operator's rules let it out of the sandbox is now denied. Card-test already reports such a command, and `Requires host access` or `Requires GUI` is the declared way to allow it. The flag was proved with codex-cli 0.180.0; a release without it would refuse every Codex launch. `scripts/card-cold-read.sh` starts Codex by itself and still loads rules files. A workspace package's own nested `node_modules` is not copied.
- **Preparation receipt:** Harness card. Seats checked, every caller of the three changed functions and every reader of the receipt searched for. Base red, stand-in green, altered stand-ins and existing smokes recorded above. Usage recorded by the parent.

## Out of scope

The spawn scripts, `scripts/card-cold-read.sh` and the wording of the "no replay runner" warning, which card 226 froze. A harness-owned rules file. `docs/dispatch-contract.md`, which a card in the other build clone owns.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4M cache-inclusive tokens per worker/verifier pair, for three small changes and a longer list of Checks. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. Agents, the sandbox launcher, homes and repositories are disposable stand-ins. No network or live credentials.

## Amendment, 31 December 2026

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. A green that does not pass there runs in the sandbox, on the host and in the sandbox again. In `scripts/card-test-replay-and-codex-rules-contract-smoke.sh` these expectations move:

- `outputs`, checks 2 to 4: the same kept output (or none, for the silent command) on both seats; now that of the sandbox run, with no `check-N` row and no `check-N` output. Check 1, a red, keeps both.
- `outputs_edges`, checks 1 to 3: the same; checks 4 and 5, which fail, keep both rows.
- `workspace_links`: `check-1` and `sandbox-check-1` both PASS; now `sandbox-check-1` PASS and no `check-1` row.

The assertions digest moves from `sha256:d6a27bcbaca0be2db9392bc5e4ac5b583839f3cbbf9d302decfb8a6a371a9f74` to `sha256:eadcd439a1f63ed197a120165f39f8c376e3d6f7b01786d4a60d12eb15b63a58`.
