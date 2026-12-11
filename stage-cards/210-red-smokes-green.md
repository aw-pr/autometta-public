# Stage card 210: Four regression smokes that are red on dev exit 0 again

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/210-red-smokes-green
- **Proposal:** P-20261130-51de
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. Added a live-caller check for a failure inside the locked body, corrected the schema fixture and isolated both quota readers for regressions.

## Surfacing concern

Four regression smokes are red on a clean `dev`, so every card that lists one as a regression cannot pass as written. Card 199 and card 200 each recorded them as "unchanged from base" and moved on; card 202 and card 187 failed their verifier on a fifth, `state-schema-smoke`, for the same reason. The 1 December 2026 weekly review approved the repairs (operator, 1 December 2026: "Yes approve those and the policy ones").

Proposals folded into this card:

- **P-20261130-51de (primary).** `scripts/gate-smoke.sh` and `scripts/escalations-smoke.sh` are red on dev since `0263218` (Show which dispatch is waiting for a fresh quota reading); `escalations-smoke.sh` passed at `6454348`, `gate-smoke.sh` was already red there. The proposal blamed fixtures that supply no quota reading. The diagnosis below confirms that for `gate-smoke.sh` only.
- **P-20261130-2298.** `scripts/outlier-warning-smoke.sh` is red on dev and exits 143. Undiagnosed in the proposal; diagnosed below.
- **P-20261201-b89f, with P-20261126-c4d1 merged into it.** `scripts/state-schema-smoke.sh` validates the operator's live `state/state.yaml` and the `emergence-lab` checkout's, so it is red for reasons no candidate controls (card 187's verifier found four errors identically on HEAD and the candidate; card 202's verifier found four on its dispatch base).

Reproduced on 1 December 2026 at `d1a8545`, each run with no controller-home variable set, an empty `HOME`, an empty `AI_QUOTA_DIR` and the Claude live read switched off, from a clone (no `state/state.yaml`):

1. `gate-smoke.sh` exits 1. First failing line: `FAIL: the next eligible stage is dispatched (expected 62-next-eligible-stage, got null)`. Cause: its fixtures name a Codex worker, the card-policy Codex gate (`quota_gate_codex_reading`, `scripts/quota-window.sh`) holds a new card when no Codex reading exists, and the tick log says `quota card 62-next-eligible-stage (codex): Codex quota reading unavailable; no new card, active work may finish`. Passing the same smoke with `AUTOMETTA_CODEX_QUOTA_POLICY=reserve` makes it exit 0. Its tick also runs the real network preflight (`scripts/preflight-network.sh`), which a seat with no DNS fails, so a green run on a networked host proves nothing about the worker seat (`docs/experiments/2026-11-30-verifier-false-pass.md`, row 152). The smoke sets `PHAT_CONTROLLER_HOME` only, and `autometta_controller_home` (`scripts/resolve-root.sh`) prefers `AUTOMETTA_HOME`, so an exported `AUTOMETTA_HOME` also sends the tick to an empty subscriber directory.
2. `escalations-smoke.sh` exits 1. First failing line: `FAIL: 159-escalations-reach-the-operator: the scan changed process_repo's return code (got 0, expected 1)`. Cause: not quota. The smoke calls `process_repo` as `( ... ) || tick_rc=$?`, which suspends errexit inside the call. `0263218` added an `if [[ "$quota_state_due" == true ]]` after `_process_repo_locked` inside the subshell of `process_repo`; with errexit suspended the failing body no longer ends the subshell, the `if` with no branch taken ends it with status 0, and the body's status is lost. The real tick calls `( set -e; process_repo ... )`, so production is unaffected today; the function's result still depends on how it is called. An earlier diagnostic change to `_process_repo_locked "$repo_root" "$manifest_path" || exit $?` made the smoke pass but suppressed errexit inside the body. The live caller must still stop at the first failing command.
3. `outlier-warning-smoke.sh` exits 143. First failing line: `FAIL: warning fires during the live third dispatch (got missing)`. Cause: its fixture replays a 25.1x outlier and expects the warning-only behaviour of card 67; the kill landed later (`57f971c`, `c54e4a9`: `scripts/heartbeat.sh` kills at 15x uncached or 40x total unless `AUTOMETTA_OUTLIER_KILL_MULTIPLE` or `AUTOMETTA_OUTLIER_TOTAL_KILL_MULTIPLE` is 0), so heartbeat prints `KILLED`, the agent is gone, `wait "$agent_pid"` returns 143 and `set -e` ends the smoke. A second, independent drift: its check "tick routes heartbeat warning text through its existing logger" greps `heartbeat_output=.*heartbeat.sh` on one line of `scripts/tick.sh`, and the assignment now spans two lines (`run_heartbeat`). With both kill multiples set to 0 it fails that one check only.
4. `state-schema-smoke.sh` exits 1. First failing line: `FAIL: repo state/state.yaml validates clean (Traceback ... ModuleNotFoundError: No module named 'jsonschema')`. Three causes: checks 1 and 2 (card 102's frozen block) read the live `state/state.yaml` and `$HOME/repos/emergence-lab/state/state.yaml`, which are not fixtures; the default `python3` on this host has no `jsonschema` (the healthy-fixture check fails with it too), where `scripts/verdict-class-contract-smoke.sh` already searches `python3` and then the `jupyterlab` Python for one that has it; and in a clone there is no `state/state.yaml` at all.

Cost: each red smoke adds a known-red exception to every card that lists it, and the exception is paid again at the verifier. No tokens are spent by the smokes themselves.

## Objective

`gate-smoke.sh`, `escalations-smoke.sh`, `outlier-warning-smoke.sh` and `state-schema-smoke.sh` each exit 0 on a clean `dev` checkout from a worker seat, and `state-schema-smoke.sh` reads no file outside the fixtures it creates. Each fix goes to the cause above; none turns a check off.

Definitions this card fixes, so no seat has to infer them:

- **A worker seat.** A shell with `CODEX_SANDBOX_NETWORK_DISABLED=1`, no resolver that answers, a `HOME` that holds none of the operator's files, an empty `AI_QUOTA_DIR`, no live Claude read, and either no controller-home variable or one empty directory exported as both `AUTOMETTA_HOME` and `PHAT_CONTROLLER_HOME`. A run worktree's `state/state.yaml` may be a link to the operator's live file; no smoke here reads it.
- **Owns its quota and home.** A smoke that runs the tick sets, for itself, the controller home under both names, a quota directory it created and a fixture clock or policy, so the verdict does not depend on what the host holds. A fixture reading is preferred to a policy switch, because the default admission path is the one a real tick takes; either is acceptable if the smoke still exercises what it names.
- **The status of `process_repo`.** The exit status of `_process_repo_locked`, returned whether or not the caller has errexit suspended. Preserve the existing conditions for quota updates and escalation scanning, and release the lock on either outcome.
- **Reads no file outside its fixtures.** For `state-schema-smoke.sh`: validates only documents the smoke writes into its own temporary directory, plus the schema under test.

## Inputs (read these in your own context)

- `scripts/tick.sh` (`process_repo`, around the subshell that calls `_process_repo_locked`; `network_preflight_ok`)
- `scripts/escalations-smoke.sh` (lines 225 to 262, read only)
- `scripts/gate-smoke.sh` (`write_card`, `make_repo`, `run_tick`, the stub block at the top)
- `scripts/quota-window.sh` (`quota_gate_family_dispatch` and `quota_gate_codex_reading`, to see what a fixture reading must carry), `scripts/quota-window-smoke.sh` and `scripts/codex-card-quota-smoke.sh` (how existing smokes write a fixture reading)
- `scripts/preflight-network.sh` and `scripts/pipeline-pair-smoke.sh` (a stubbed resolver in a fixture's `PATH`)
- `scripts/outlier-warning-smoke.sh`, `scripts/heartbeat.sh` (the outlier block only) and `scripts/outlier-uncached-smoke.sh` (the kill case that stays covered)
- `scripts/state-schema-smoke.sh`, `scripts/verdict-class-contract-smoke.sh` (lines 15 to 19, the Python search to reuse)
- `scripts/red-smokes-green-contract-smoke.sh` (the frozen test)
- `stage-cards/102-the-state-schema-describes-the-state.md` (the Assertions digest line) and `stage-cards/121-the-gate-checks-only-what-a-card-can-name.md`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

All files listed here must be created or modified. Paths are relative to repo root.

1. `scripts/tick.sh`: `process_repo` returns the status of `_process_repo_locked` whether or not the caller has errexit suspended, preserving errexit for commands inside the body when the real tick invokes it. Nothing else in `process_repo` changes, and the real tick's call `( set -e; process_repo ... )` behaves as before. No change to `escalations-smoke.sh`, which is card 159's frozen contract and is red only because of this status.
2. `scripts/gate-smoke.sh`: the fixtures supply what the tick needs to dispatch without the host: a controller home under both `PHAT_CONTROLLER_HOME` and `AUTOMETTA_HOME`, a Codex quota reading (or the legacy policy, per the definition above), a quota directory it created, and a resolver stub in the fixture `PATH` so the real preflight is satisfied offline. Make the edits above the `AUTOMETTA-CONTRACT-BEGIN` line (line 356) where possible; if the frozen block must change, record the new digest on `stage-cards/121-the-gate-checks-only-what-a-card-can-name.md` (Deliverable 6).
3. `scripts/outlier-warning-smoke.sh`: the warning scenarios pin `AUTOMETTA_OUTLIER_KILL_MULTIPLE` and `AUTOMETTA_OUTLIER_TOTAL_KILL_MULTIPLE` to 0 for themselves, set both controller-home names, and the tick-routing check matches the current lines of `scripts/tick.sh`. The heartbeat defaults in `scripts/heartbeat.sh` do not change. The smoke does not abort when its fixture agent dies: if the agent is gone before the final `wait`, the smoke reports it as a failed check rather than exiting 143.
4. `scripts/state-schema-smoke.sh`: checks 1 and 2 (the live repo state and the `emergence-lab` state) are replaced by a fixture the smoke writes, using schema-supported stage fields, including `notes` and every allowed `integration` shape, so the schema is still exercised on realistic documents. Python is chosen as `scripts/verdict-class-contract-smoke.sh` does (`python3`, then the `jupyterlab` Python), with a named environment failure if none has `jsonschema` and `yaml`. The header comment is updated to match. The rejection cases (misspelled field, wrong type, missing id, extra top-level, stage and integration fields) stay as they are.
5. `stage-cards/102-the-state-schema-describes-the-state.md`: the `Assertions digest` line updated to the new digest of the frozen block of `scripts/state-schema-smoke.sh` (`bash scripts/check-contract-test-gate.sh print scripts/state-schema-smoke.sh`).
6. `stage-cards/121-the-gate-checks-only-what-a-card-can-name.md`: its `Assertions digest` line updated the same way, only if Deliverable 2 changed the frozen block of `scripts/gate-smoke.sh`; otherwise untouched.
7. `scripts/red-smokes-green-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

Claims closure, from a search of the tree on 1 December 2026: nothing else invokes these four smokes. `HANDOFF.md` and `docs/experiments/2026-11-30-verifier-false-pass.md` describe them as red and are history, not deliverables; the orchestrator updates the handoff after landing. `docs/tick-loop.md` mentions the state schema in prose and says nothing about the smoke's live check.

## Constraints

No check is deleted, weakened or made conditional on the host to turn a smoke green, except the two live-state checks of `state-schema-smoke.sh`, which Deliverable 4 replaces by a fixture. The product defaults do not change: `scripts/heartbeat.sh`, `scripts/quota-window.sh`, `scripts/quota-window.py`, `scripts/preflight-network.sh` and the network gate in `scripts/tick.sh` stay as they are (the preflight is unconditional by design: a fixture supplies a resolver, the gate never steps aside). `scripts/escalations-smoke.sh` is not edited. No smoke here writes under the operator's real quota directory, controller home or `HOME`. No new dependency. Prose in British English with no em dashes and none of the words `delve`, `leverage`, `seamless` or `robust`. Paths in committed material are repo-relative, and no committed text describes where or how any credential is stored.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run `bash scripts/red-smokes-green-contract-smoke.sh` and it exits 0. Baseline: red on 1 December 2026 at `d1a8545`, with six of nine cases failing for the card's reasons and three green on the base. The first failing line is `FAIL: 210-red-smokes-green: process-repo-status: with the locked body returning 1 and errexit suspended, process_repo returned 0`. Red: `process-repo-status`, `schema-fixtures-only` (`... first failing line:   FAIL: repo state/state.yaml validates clean (Traceback ...`), `gate-smoke` (`... first failing line:   FAIL: the next eligible stage is dispatched (expected 62-next-eligible-stage, got null)`), `escalations-smoke` (`... the scan changed process_repo's return code (got 0, expected 1)`), `outlier-warning-smoke` (`... exited 143 under the bare ambient`), `state-schema-smoke` (`... first failing line:   FAIL: repo state/state.yaml validates clean`). Green on the base, holding what must not move: `schema-rejections-kept`, `outlier-defaults-kept` and `freeze-gate` (green with the isolated matching fixture). The test asserts: (process-repo-status) `process_repo` returns the locked body's status, 0 and 1, with errexit suspended and live, and leaves no lock; (schema-fixtures-only) a copy of the smoke in a temporary tree whose live state files and `$HOME/repos/emergence-lab/state/state.yaml` are poisoned still exits 0, and exits 0 with none of them present; (schema-rejections-kept) the rejection fixtures are still in the smoke and the real schema still rejects an unknown top-level field with a Python that has `jsonschema`; (gate-smoke, escalations-smoke, outlier-warning-smoke, state-schema-smoke) the real smoke exits 0 under three ambients (no home variable with an empty quota directory; fresh Claude and Codex snapshots saying 99% used; one empty home exported under both names with the network-disabled marker), each with resolvers that never answer first on `PATH` and the Claude live read off; (outlier-defaults-kept) the heartbeat kill multiples keep their defaults of 15 and 40; (freeze-gate) `scripts/check-contract-test-gate.sh --worktree` accepts a changed frozen block with its matching card digest and refuses the same fixture with a stale digest. The whole test takes about two minutes.
2. Both seats run these regressions and each exits 0, in a disposable home with empty quota and transcript directories, `AUTOMETTA_CODEX_LIVE_READ=0`, `AUTOMETTA_CLAUDE_LIVE_READ=0` and no inherited controller-home variables: `bash scripts/landing-dispatch-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/outlier-uncached-smoke.sh`, `bash scripts/quota-unknown-hold-smoke.sh`, `bash scripts/codex-card-quota-smoke.sh`, `bash scripts/budget-cap-smoke.sh`, `bash scripts/state-branch-smoke.sh`, `bash scripts/idle-tick-smoke.sh`. Baseline: all eight exit 0 on 1 December 2026 at `d1a8545` under that environment (2, 12, 7, 19, 26, 3, 12 and 127 seconds). They run the tick, which Deliverable 1 touches.
3. Verifier judgement. Baseline: not applicable. The verifier checks each of these cases and fails the stage on any of them. (a) The diff to `scripts/tick.sh` is confined to preserving status and errexit in `process_repo`; the code after the body, the lock release and the return value on success are as before. (b) No assertion in the four smokes was deleted or weakened apart from the two live-state checks Deliverable 4 replaces, and the replacement fixture is a document the smoke writes, validated by the same function as the other fixtures. (c) `scripts/outlier-warning-smoke.sh` still checks that the warning fires, names the figure and multiple, leaves the agent alive and logs through the tick; it pins the kill multiples off for those checks and does not touch `scripts/heartbeat.sh`. (d) The gate-smoke fixtures take the quota gate and the network preflight through the default code path (a fixture reading and a resolver stub), or through the legacy policy switch with a one-line reason in the smoke; they do not disable either gate. (e) The diff edits no file outside Deliverables 1 to 6, and adds no em dash, banned word, absolute path or credential-location detail. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/red-smokes-green-contract-smoke.sh`
- **Assertions digest:** `sha256:084e777ff123445437214f51ff95ce3172e7d33f7bcd10eb5e78e8d4ae99e481`
- **Oracle proof:** Nine cases, each runnable alone with `bash scripts/red-smokes-green-contract-smoke.sh <case>`. Red on 1 December 2026 at `d1a8545` for the card's reasons: `process-repo-status`, `schema-fixtures-only`, `gate-smoke`, `escalations-smoke`, `outlier-warning-smoke` and `state-schema-smoke` fail on their own causes; `schema-rejections-kept` and `outlier-defaults-kept` are green on the base and hold what must not move, and `freeze-gate` uses its own repository and is independent of the caller’s working tree. The test pins the causes apart from the smokes: `process-repo-status` calls the real `process_repo` with a stubbed locked body, so it fails on the status alone, and its two errexit-live cases and the status-0 cases are green on the base, showing the fixture reaches the code. `schema-fixtures-only` runs a copy of the smoke in a tree with poisoned live files. Each smoke case then runs the real smoke under three hostile ambients, so no smoke can pass because this host happens to hold a quota reading, a controller home, a state file or working DNS. One named risk was retired with throwaway edits in a temporary copy of the tree, discarded afterwards, with nothing from them in the tree: that the failures have the causes claimed and nothing hides behind them. A one-line change in `process_repo` made `process-repo-status` and `escalations-smoke` pass; the two controller-home exports, a Codex policy switch and a stub `dig` made `gate-smoke` pass under all three ambients; the two kill multiples at 0, both home exports and a one-line grep edit made `outlier-warning-smoke` pass; and removing the two live checks with a Python search made `schema-fixtures-only` and `state-schema-smoke` pass. The Claude and Codex live reads are off in every ambient, so the test starts no agent.

## Out of scope

- The hermetic-smoke work: isolating every smoke's controller home, the shared smoke environment, the guard against a smoke changing the caller's git config, and `escalation-context-smoke.sh`'s headless dependence. Card 211 takes those and depends on this card.
- `scripts/state-branch-smoke.sh` and `scripts/budget-cap-smoke.sh` (P-20261130-03c4 and their `AUTOMETTA_HOME` dependence): they pass here with no controller-home variable set and belong to card 211.
- Any change to the heartbeat kill thresholds, the quota admission rules, the network preflight or the state schema itself (`schemas/state.yaml.json`); the live state files that disagree with the schema (an `auto_retry_policy` field and an `integration` shape) are a separate question for the operator.
- Wiring these four smokes into any suite or gate.

## Budget

- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 5M cache-inclusive tokens for one worker and verifier attempt: a one-line change in `tick.sh` and four smoke repairs whose causes are given, each checked by a smoke of a few seconds, plus eight regressions (about four minutes in all, two of them the idle-tick one). The verifier runs the frozen test (about two minutes) and the regressions. Preparation so far: diagnosis of the four smokes, the frozen test and three throwaway repairs, about 1.2M tokens in the orchestration chat, inside the 10% checkpoint.

## Dispatch envelope

Worker writes `state/envelopes/210-red-smokes-green.json`. Verifier writes `state/verifiers/210-red-smokes-green.json`. The worker cites the frozen test red before the change and green after it, and each regression in criterion 2 with its exit code. The verifier cites the frozen test and the regressions it ran in its own seat.

## Family-specific notes

Both Codex seats use workspace-write with the network off (`CODEX_SANDBOX_NETWORK_DISABLED=1`): the frozen test sets the same marker for its `seat` ambient and needs no network or GUI, and it starts no agent. A Codex seat cannot reach the DNS the real preflight asks for, which is why Deliverable 2 stubs the resolver. The test needs Python 3.9 or later, `jq` and `yq`, and a Python with `jsonschema` and `yaml` that `python3` or the `jupyterlab` Python provides.

## Orchestrator amendment for stage 240

P-20261206-c1a1. The prior gate check exited 2 on a clean checkout because it supplied no changed paths. A disposable Git fixture supplies a changed block and matching declaration, then changes the block to exercise the stale-digest refusal. The eight other cases retain their assertions.

Old digest `sha256:acd550d036be35adb50db136543009740458354acd8da904ff36fb917442a4a4`. New digest `sha256:084e777ff123445437214f51ff95ce3172e7d33f7bcd10eb5e78e8d4ae99e481`.
