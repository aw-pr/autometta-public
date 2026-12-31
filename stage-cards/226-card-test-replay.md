# Stage card 226: The card-test replay runs in a short TMPDIR, with the card's dependencies, and does not run a test it cannot run

## Metadata

- **Authored:** 2026-12-03
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Original draft:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/226-card-test-replay
- **Proposal:** P-20261202-b935
- **Also closes:** P-20261202-d87a
- **Depends on:** 225-card-lint-gaps
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 3 December 2026 ("why dont we split model families like normal?"): cross-family pairing, Codex worker on the OpenAI subscription and Claude verifier, run from the autometta-batch clone. GPT-6.2 Sol is enough because the dependency copy already exists as a tested shell helper that this card reuses and does not rewrite, and every other rule is a short table below; it needs high effort because the change sits in one Python heredoc that runs real clones and a sandbox. Claude Opus 5.5 verifies because this card changes harness scripts, where the run-design default is a premium Claude verifier: a cheap tier that games a harness smoke games every later run.
- **Open decisions:** none
- **Cold read:** Claude Sonnet 5.5, medium, read-only shared review on 3 December 2026.

## Surfacing concern

`scripts/card-test.sh` replays a card's frozen test and Checks in a disposable clone. Three things in that replay report a failure that belongs to the replay, not to the card, each approved by the operator on 3 December 2026 ("okay ill take your recomendations card it up", weekly review card B7).

**A long TMPDIR breaks tmux sockets (P-20261202-d87a).** The replay sets `TMPDIR` to its work directory, which lives under `tempfile.gettempdir()`; on macOS that is a path under `/private/var/folders/...` of about 50 bytes before the replay adds `autometta-card-test-<8 characters>/`. On cat-herdr cards 16 to 19, `tests/test_als_watch.py` built a tmux socket under `TMPDIR` and the path came to exactly 104 bytes, the macOS `sun_path` limit, so `tmux new-session` exited 1 and check-3 (the whole unittest suite, green in the repo with 84 tests) reported a false FAIL for all four cards. Cost: an investigation pass and a FAIL receipt that queue insertion warns on.

**The replay clone has no `node_modules` (P-20261202-b935).** The clone is made with `clone --no-local --no-checkout`, so it holds tracked files only. On promo-flow card 85 (a Next.js subscriber) check-2 failed in the host seat with `MODULE_NOT_FOUND` for `playwright` (the clone's `npx` resolved a cached copy that could not find its own dependencies) and in the Codex seat with `ENOTFOUND registry.npmjs.org`, because `npx` went to the network for a package the real run worktree would have had locally. The tick gives a card that declares `- **Worktree dependencies:** local-copy` a private copy of the subscriber's `node_modules` in its run worktree (`provision_worktree_dependencies` in `scripts/worktree-readiness.sh`, called from `ensure_run_worktree`, `scripts/tick.sh` around line 3074); the replay gives the clone nothing, so it is a different environment from the one the stage runs in.

**The frozen test fails with `[Errno 13]`, and the cause is not readability (also P-20261202-b935).** The same log reads `FAIL frozen-test [Errno 13] Permission denied: '.../repo/tests/e2e/graph-search-draft.contract.spec.ts'`. The proposal's wording is "make the frozen test readable in the replay copy". The file is readable: `replay()` runs a frozen test through `bash` when it ends `.sh`, through `python3` when it ends `.py`, and for any other suffix runs the path itself (`argv = [str(path)]`), which `Popen` cannot do to a TypeScript spec without an execute bit, so it raises `PermissionError` and `replay()` records the exception text as a FAIL. This card fixes the cause, not the wording: a frozen test with no runner is reported honestly and does not fail the receipt (rows R4 and R5 below). This departs from the proposal's wording and is recorded here so the operator can see it.

Evidence for all three: `cardtest-85.log` in the operator's `.autometta/yolo/20261202T2040Z-promo-flow-pending` directory (promo-flow, card 85), and cat-herdr `stage-cards/16-live-run-visibility.md` check-3 with `tests/test_als_watch.py:34`.

The operator accepted this reading on 3 December 2026 (took the recommendation): a frozen test with no replay runner is reported as WARN `no replay runner`; replaying a Playwright frozen test needs a per-card runner line, which is a later proposal.

## Objective

A card-test replay runs every command in a clone that has a short `TMPDIR`, gets the same dependency copy a run worktree gets when the card declares `Worktree dependencies: local-copy`, and reports a frozen test it has no way to run as a WARN instead of a FAIL.

Definitions this card fixes, so no seat has to infer them:

- **Disposable checkout.** One use of `checkout()` in `scripts/card-test.sh`: one clone, one set of environment variables, one command run. Lint, the contract gate, every `replay()` (frozen test, `check-N`, `sandbox-check-N`) and `check_inputs` each take their own.
- **Replay checkout.** A disposable checkout made by `replay()`: the frozen test, `check-N` and `sandbox-check-N`.

### Short TMPDIR

| Row | Rule |
|---|---|
| T1 | In every disposable checkout the `TMPDIR` handed to the command is a fresh directory made by `tempfile.mkdtemp(prefix="ac-", dir="/tmp")`: the literal string `/tmp` (not its resolved form, which is `/private/tmp` on macOS), so the path is `/tmp/ac-` plus eight random characters, 16 bytes, and never longer than 24 bytes. |
| T2 | The directory is created with mode 0700 (the `mkdtemp` default), is not inside the repository or the controller homes (the same exclusion the work directory already has), and is removed when the checkout ends, whether the command passed, failed, timed out or raised. |
| T3 | If no such directory can be made (`/tmp` missing or not writable), or it falls inside a protected path, the checkout raises `ReplayError("no short temporary directory outside the repository and controller homes")` and the check is recorded as FAIL with that text. The replay does not fall back to a longer path. |
| T4 | Nothing else moves: the clone stays where it is today (a fresh directory under `tempfile.gettempdir()`, outside the protected paths), `HOME`, `XDG_CONFIG_HOME`, `AUTOMETTA_HOME`, `PHAT_CONTROLLER_HOME` and `AI_QUOTA_DIR` still point into that work directory, and the sandbox seat is told the same `TMPDIR`. |

### Dependencies for a local-copy card

The rule is read and applied by the helpers in `scripts/worktree-readiness.sh`, sourced from `bash`; card-test does not reimplement any of them.

| Row | Card declares | Replay checkout |
|---|---|---|
| D1 | No `Worktree dependencies` line (`worktree_dependency_mode` prints nothing) | No `node_modules` is provided, as today. |
| D2 | `- **Worktree dependencies:** local-copy` once, and `worktree_dependency_source <repo>` finds a readable `<repo>/node_modules` | After the clone is made, `provision_worktree_dependencies <source> <clone>` runs: the clone has a real `node_modules` directory (not a symlink) with the source's content, `/node_modules` is excluded in the clone's `info/exclude`, `git status --porcelain` in the clone does not list it, and the source is not changed. |
| D3 | `local-copy`, and no readable `node_modules` in the repository | The replay checkout raises `ReplayError` carrying the helper's own message (`Restore a readable node_modules directory at ... before dispatch.`) and the check is recorded as FAIL. |
| D4 | A `Worktree dependencies` line that is not exactly `local-copy` (the helper exits 2) | The replay checkout raises `ReplayError` carrying the helper's message, and the check is recorded as FAIL. |
| D5 | `local-copy`, and `provision_worktree_dependencies` fails (an unsafe symlink, a copy error, a tracked `node_modules`) | The replay checkout raises `ReplayError` carrying the helper's message, and the check is recorded as FAIL. |
| D6 | Any card, in a checkout that is not a replay checkout (lint, contract gate, `check_inputs`) | No dependency copy is made. |

The copy runs once per replay checkout, inside the same `--timeout` as the command; exceeding it is a `ReplayError` as for any other step. One consequence to accept: a card with several checks makes several copies. On macOS the helper clones with `cp -c` (copy-on-write on APFS), so the cost is small there.

### The frozen test that has no runner

| Row | Frozen test path | Replay |
|---|---|---|
| R1 | Ends `.sh` | `bash -n`, then `bash <path>` (unchanged). |
| R2 | Ends `.py` | `compile`, then `python3 <path>` (unchanged). |
| R3 | Any other suffix, and the file in the clone has an execute bit (`os.access(path, os.X_OK)`) | Run the path itself (unchanged). |
| R4 | Any other suffix, and no execute bit | Not run. Recorded as `WARN frozen-test <path> has no replay runner (only .sh, .py or an executable file are run); its red proof rests on the card's red Checks`. No exception, no FAIL. |
| R5 | A path that is absolute, outside the clone or not a file | `FAIL frozen-test invalid frozen test path: <path>` (unchanged). |

A WARN is accepted by `scripts/add-stage.sh` (`fresh_card_test` allows PASS and WARN). The R4 WARN does not weaken any gate: the contract gate still checks the digest, and the card's own red and green Checks still run.

## Inputs (read these in your own context)

- `scripts/card-test.sh` (`checkout`, `run`, `tool_result`, `replay`, `check_inputs`, `check_card`; the `record` and receipt code)
- `scripts/worktree-readiness.sh` (`worktree_dependency_mode`, `worktree_dependency_source`, `worktree_exclude`, `provision_worktree_dependencies`; read only, it is not changed)
- `scripts/tick.sh` (`ensure_run_worktree`, about lines 2990 to 3085, to see how the tick calls the helpers; read only)
- `docs/setup.md` (the Worktree dependencies section, from the heading `### Worktree dependencies`)
- `docs/dispatch-contract.md` (the card-test paragraph, about lines 313 to 325)
- `scripts/card-test-contract-smoke.sh`, `scripts/card-test-replay-smoke.sh`, `scripts/worktree-readiness-contract-smoke.sh` (existing regressions; read for fixture style, including how the Codex binary is stubbed)
- `scripts/card-test-replay-contract-smoke.sh` (the frozen test)

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/card-test.sh`: rows T1 to T4 in `checkout()`; rows D1 to D6 (a `dependencies` choice on `checkout()`, set only by `replay()`, calling the helpers through `bash -c 'source "$1"; ...'` as `codex_seat` already does for `models.sh`); rows R3 to R5 in `replay()`. No other check, message, status word or receipt field changes.
2. `docs/dispatch-contract.md`: in the card-test paragraph, one sentence for each of: the short `TMPDIR`, the local-copy dependency copy, and the WARN for a frozen test with no runner.
3. `docs/setup.md`: one sentence in the Worktree dependencies section saying `autometta card-test` gives its replay clone the same copy.
4. `scripts/card-test-replay-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

No new dependency; Python standard library and the existing helpers only. `scripts/worktree-readiness.sh` and `scripts/tick.sh` are not edited, and the helper's behaviour is not copied: if a helper cannot be called as it stands, the worker records why in its envelope and stops. The replay stays offline and runs no network command of its own. Existing check names, statuses (`PASS`, `FAIL`, `WARN`), receipt fields, exit codes and the 600-second default timeout are unchanged. A replay checkout still never writes to the subscriber (the dependency source is read, never changed). Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative.

## Checks

- red: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-replay-smoke.sh
- green: bash scripts/worktree-readiness-contract-smoke.sh

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/card-test-replay-contract-smoke.sh` and it exits 0. Baseline: red on the dispatch base (to be recorded at oracle authoring; expected: every T, D and R4 case fails, with T4, D1, D6, R1, R2, R3 and R5 green as controls). The test runs the real `scripts/card-test.sh` against fixture subscribers that are temporary Git repositories, with a stub Codex binary and no network, and asserts one case per table row: (short-tmpdir) T1 to T4, from a check that prints `$TMPDIR`, its byte length, its mode and whether it exists, and from the absence of the directory after the run, after a failing check and after a timed-out check; T3 with a protected short path and a fixture-injected failure to create the short directory; (deps) D1 to D6, from checks that print whether `node_modules` is a directory or a link, list its files, run `git status --porcelain`, and from the receipt statuses and messages, with D5 using a symlink in the source that leaves the copy; (runner) R1 to R5, each with a fixture frozen test of that kind and the receipt's `frozen-test` status and reason. The list is the whole of this criterion.
2. Both seats run each listed regression offline and require exit 0: `bash scripts/card-test-contract-smoke.sh`, `bash scripts/card-test-replay-smoke.sh`, `bash scripts/worktree-readiness-contract-smoke.sh`, `bash scripts/card-check-contract-smoke.sh`, `bash scripts/card-lint-smoke.sh`, `bash scripts/shared-preflight-contract-smoke.sh`. Where a name in this list does not exist on the dispatch base the worker says so in its envelope and the verifier accepts the absence. For each command, use a fresh temporary user home and controller directory, set `PHAT_CONTROLLER_HOME` to that directory, unset `AUTOMETTA_HOME`, and set `AUTOMETTA_CLAUDE_LIVE_READ=0` and `AUTOMETTA_CODEX_LIVE_READ=0`. Keep fixture temporary directories outside the checkout. Preparation baseline on `584e397` in the offline Codex workspace-write seat: four green (card-test-contract, card-test-replay, worktree-readiness-contract and card-lint). Two red: card-check-contract, case `11-prefixed`, strict lint accepted the prefixed declaration; shared-preflight-contract, lint accepted a Gate/Depends on combination. Repeat on the actual dispatch base after 224 and 225 land. A regression already red there is judged only on its exit being no worse.
3. Verifier judgement, from the Claude verifier seat. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) Reading the diff: the dependency copy is made by calling `worktree_dependency_mode`, `worktree_dependency_source` and `provision_worktree_dependencies` and none of their logic is copied into `card-test.sh`; `scripts/worktree-readiness.sh` and `scripts/tick.sh` are unchanged. (b) Only `replay()` asks for dependencies, and the `TMPDIR` directory is removed in a `finally` path that also covers a timeout. (c) The sentences in `docs/dispatch-contract.md` and `docs/setup.md` say what rows T1, D2 and R4 say and no more. (d) The worker's envelope states, for the diagnosis in the third paragraph of the Surfacing concern, the one command it ran to show that the `.ts` fixture fails with `Errno 13` on the base through `Popen` and reads fine. (e) The diff edits no file outside Deliverables 1 to 4 and adds no em dash, banned word or absolute path. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/card-test-replay-contract-smoke.sh`
- **Assertions digest:** `sha256:67691751b3818fe6c5a671663ff0f3998015cb4c23a8f4804e1acff7ff99e4cf`
- **Oracle proof:** Base `584e397` returned exit 1. T1 yielded a long TMPDIR in both seats. D2 omitted the copy, D3 to D5 lacked the required refusal and R4 raised an execute-permission error. The unchanged runner and invalid-path controls passed.

**Cold-read disposition.** T3 covers both protected storage and an injected PermissionError from creating the short directory. The outer offline Codex sandbox ran the real fixture in both seats. Worker and verifier must confirm actual creation permissions and cleanup in their own seats.

## Out of scope

- A card that declares no `Worktree dependencies` line but whose tick run worktree gets a symlink to the subscriber's `node_modules` (the older setup in `ensure_run_worktree`); the replay gives such a card nothing, as today (row D1).
- Making a Playwright spec, or any other non-script frozen test, replayable: R4 reports that it has no runner. Running one is a separate card.
- Sharing one dependency copy between the checks of one card.
- Any change to `scripts/worktree-readiness.sh`, `scripts/tick.sh`, `scripts/add-stage.sh` or the receipt format.
- A short `HOME` or `XDG_CONFIG_HOME`; only `TMPDIR` moves.

## Budget

- **Preparation allowance:** 10% of the combined one-attempt estimate, including the shared cold read.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4M cache-inclusive tokens for one worker and verifier attempt: one context manager and one function changed in a 330-line Python heredoc, two doc sentences; the verifier runs the frozen test, up to six regressions and reads the diff against three tables.

## Dispatch envelope

Worker writes `state/envelopes/226-card-test-replay.json`. Verifier writes `state/verifiers/226-card-test-replay.json`. The worker cites the frozen test red before the change and green after it, each regression in criterion 2, and the command for criterion 3 (d). The verifier cites the lines of the three helper calls and of the cleanup it read.

## Family-specific notes

The Sol worker uses Codex workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`); the Claude verifier runs through `claude -p` outside the worker sandbox, and judges with the same offline commands. The frozen test runs offline without a GUI: temporary directories and fixture Git repositories only, a stub in place of the Codex binary (`AUTOMETTA_CODEX_BIN`), and a fixture `node_modules` of a few files. `/tmp` must be writable by the seat for rows T1 and T3; if the workspace-write sandbox denies it, the worker records that as an environment gap and the verifier judges row T1 from the host seat.

## Amendment, 31 December 2026

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. A green that does not pass there runs in the sandbox, on the host and in the sandbox again. In `scripts/card-test-replay-contract-smoke.sh` these expectations move:

- `host-and-seat`: 6 runs of the probe for a pass, a fail and a timeout; now 7 (one, three and three).
- `T1-fresh`: 6 distinct temporary directories; now 7, one for each run.
- `T2-outcomes`: host rows PASS, FAIL, FAIL; now no `check-1` row, then FAIL, FAIL. The sandbox rows are unchanged.
- `D2-receipt`: `check-1` and `sandbox-check-1` both PASS; now `sandbox-check-1` PASS and no `check-1` row.
- `D2-copy`: 2 observations of the private dependency copy; now 1.

The assertions digest moves from `sha256:0f2f8920ba303779451b806488df3d4fed07f477bd72884b879a97ff3e9b5baf` to `sha256:67691751b3818fe6c5a671663ff0f3998015cb4c23a8f4804e1acff7ff99e4cf`.
