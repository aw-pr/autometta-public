# Stage card 211: Hermetic smoke fixtures for tick, Git and headless seats

## Metadata

- **Authored:** 2026-12-01
- **Orchestrator:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Worker:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Verifier:** GPT-6.1 Sol <gpt-6-1-sol@local>
- **Base branch:** dev
- **Run branch:** autometta/211-hermetic-smokes
- **Proposal:** P-20261126-a2e5
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Operator decision, 1 December 2026: this batch runs on the OpenAI subscription in a separate clone of the repo while the Claude session is short, so this is a same-family pairing. GPT-6.2 Astra is the frontier coding worker that card 205's tier check asks for on harness-core work. GPT-6.1 Sol verifies, because GPT-6.2 Sol verdicts ran 27 FAIL to 1 PASS in this repo (P-20261130-4abc). The cost is a verifier that shares the worker's blind spots; the compensating control is one Claude Opus review of the whole batch diff before the clone's dev is merged into the main checkout.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, independent read-only session on 1 December 2026. Criterion 3 directly requires disposable inherited-Git tests for each of the three suspect fixtures and before/after config hashes.
- **Path claims:** scripts, skills/autometta-card-review/SKILL.md

## Surfacing concern

On 1 December 2026 the operator approved A2: "Yes approve those and the policy ones". The primary evidence comes from Claude Opus 5.5, GPT-6.1 Sol and Claude Fable 5.2 in the proposals ledger.

- P-20261126-a2e5: 571 lifecycle events from fixture repositories reached the operator's store. P-20261118-9749 records an attempted controller log write. P-20261130-03c4 records a missing stall and absent state snapshot. The latter reproduced here when the smoke inherited an empty modern home while registering its subscriber under the legacy name.
- P-20261201-c932: during a 151-smoke run from linked worktrees, the common Git config acquired `core.bare=true`. The operator had to repair it. The ledger names three suspects. The historical writer is unknown.
- P-20261130-7734: nine of 21 escalation-hook checks lost delivery under headless ancestry. P-20261115-14cc and its child P-20261118-07eb record reactor fixtures consulting DNS. P-20261118-089b records process and socket restrictions. P-20261111-71c5 and its child P-20261111-9c32 record repeated verifier failures on local socket binds in contract-crawler stages 06 and 08. Each stranded a dispatch after unrelated checks passed. No measured token cost is available.

## Objective

A smoke running directly in a headless offline seat or through the offline suite confines mutable state to its fixture. Existing reactor, hook, state-snapshot and Git assertions still exercise the behaviour they name.

Definitions this card fixes:

- **Fixture controller home.** Before sourcing tick or budget code, or invoking a child tick, the smoke exports its own temporary controller directory under both home names. This also applies when the caller supplies two different paths. The suite gives each executable its own temporary home so an unisolated subscriber smoke cannot write into the operator's store.
- **Caller config.** The repository-local config shared by the tested checkout and its linked worktrees. Detect changes to any key after each smoke, including a smoke that exits zero. Name the smoke and config fault in its log and return failure. A bare repository created inside a fixture is valid.
- **Offline delivery.** The real hook parses the payload, selects notices, writes delivery state and renders output. Positive delivery cases supply interactive ancestry solely at the test boundary. Retain a separate suppression case exercising the actual headless guard.

## Inputs (read these in your own context)

- `scripts/resolve-root.sh` (autometta_controller_home), `scripts/tick.sh` (source-time controller paths, network_preflight_ok), `scripts/phat-controller.sh` (pc_run_offline_smokes).
- `scripts/pipeline-pair-smoke.sh`, `scripts/envelope-migration-smoke.sh`, `scripts/budget-cap-smoke.sh`, `scripts/idle-tick-smoke.sh`, `scripts/landing-dispatch-smoke.sh`, `scripts/state-branch-smoke.sh`, `scripts/network-fault-smoke.sh` (home setup and full-reactor assertions).
- `scripts/phat-controller-smoke.sh`, `scripts/run-history-smoke.sh`, `scripts/small-dispatch-fixes-smoke.sh` (fixture init, config and bare destinations).
- `scripts/lib/test-escalation-context.py` (invoke and suppression), `scripts/escalation-context-smoke.sh` (public entry), `scripts/lib/test_wakeups.py` (socket fixture), `scripts/lib/session_context.py` and `scripts/orchestration-lessons-contract-smoke.sh` (ancestry seam).
- `skills/autometta-card-review/SKILL.md` (seat per criterion), `scripts/hermetic-smokes-contract-smoke.sh` (frozen test).

## Deliverables

1. `scripts/pipeline-pair-smoke.sh`, `scripts/envelope-migration-smoke.sh`, `scripts/budget-cap-smoke.sh`, `scripts/idle-tick-smoke.sh`, `scripts/state-branch-smoke.sh` and `scripts/landing-dispatch-smoke.sh`: isolate both homes at first load and throughout each fixture. Pipeline-pair already stubs preflight. Make both reactors complete with ambient resolvers refusing. Preserve actual landing, envelope selection and snapshot assertions.
2. `scripts/network-fault-smoke.sh`: isolate its registry, quota and dispatch fixtures as necessary for its original real preflight rejection and admission cases to pass offline under exported homes. Keep its independent negative controls. Apply the same home correction outside frozen blocks of other direct tick-driving smoke scripts where an audit shows inherited homes can escape. The source and invocation search also found legacy-only or late setup in `scripts/local-route-smoke.sh`, `scripts/superseded-status-smoke.sh`, `scripts/usage-error-smoke.sh`, `scripts/landing-rebase-smoke.sh`, `scripts/refresh-smoke.sh`, `scripts/stall-kill-smoke.sh`, `scripts/preserve-stays-inside-smoke.sh`, `scripts/recovery-policy-smoke.sh`, `scripts/sandbox-scope-smoke.sh`, `scripts/preserve-failed-work-smoke.sh`, `scripts/tick-profile-smoke.sh`, `scripts/verifier-attempt-cap-smoke.sh`, `scripts/run-worktree-state-symlink-smoke.sh`, `scripts/tick-cost-smoke.sh`, `scripts/tail-rebase-stash-smoke.sh`, `scripts/silence-kill-smoke.sh`, `scripts/panel-run-tree-smoke.sh`. Check each actual execution path against the dispatch base, including subshells. Record affected paths and the associated source or invocation in the envelope.
3. `scripts/phat-controller.sh`: isolate each pc_run_offline_smokes child and guard caller config per executable, including linked checkouts. Retain individual exit failures, logging and the metered-smoke exclusion. Audit fixture Git writes in `scripts/phat-controller-smoke.sh`, `scripts/run-history-smoke.sh` and `scripts/small-dispatch-fixes-smoke.sh` for inherited Git directory or worktree overrides and unqualified writes. Confine mutating commands to explicitly identified disposable repositories. Correct unsafe setup outside existing frozen blocks.
4. `scripts/lib/test-escalation-context.py`: run delivery with a test-only wrapper that replaces only session_context.headless_ancestor. Keep command recognition and real headless suppression exercised. The shell entry continues to run the complete suite.
5. `skills/autometta-card-review/SKILL.md`: baseline regression commands in each distinct declared seat, including offline Codex workspace-write. Identify real socket requirements (including localhost) and document the required seat or fixture. The existing wakeup fixture handles denied AF_UNIX bind and retains real transport argument and socket validation checks.
6. `scripts/hermetic-smokes-contract-smoke.sh`: the frozen test, authored by the orchestrator and committed with this card before dispatch. It is a deliverable because it must pass; the worker leaves the file unchanged.

## Constraints

Keep historical frozen blocks and their recorded digests intact. Keep production hook suppression, real network admission, controller resolution and tick policy unchanged. Use disposable homes, local Git fixtures, stand-in dispatches and a bounded negative resolver. No live provider, hook installation, suite-wide execution or external socket is needed for acceptance.

## Acceptance criteria

1. Both seats run `bash scripts/hermetic-smokes-contract-smoke.sh` from the checkout and require exit 0. The six home cases observe the exported values in a child at first library load. Two cases run the real reactor smokes with rejecting resolvers and check completion. A headless process-table fixture requires real delivery for both families, command recognition and suppression. Five cases exercise the offline suite with synthetic executables in a disposable linked worktree: detect both core.bare and another config mutation, supply private homes, accept fixture-local bare init, propagate an ordinary smoke failure. Base and first failing line below.
2. Both seats run `bash scripts/NAME-smoke.sh` separately for NAME = budget-cap, state-branch, idle-tick, network-fault, escalation-context, landing-dispatch and run-history. Require exit 0 for each. Run `python3 scripts/lib/test_wakeups.py WakeupTests.test_scope_registration_is_exclusive_and_requires_a_real_socket WakeupTests.test_native_queue_targets_owning_socket_and_preserves_model_and_permissions` and require two passing tests. Use a fresh temporary HOME, export AUTOMETTA_HOME and PHAT_CONTROLLER_HOME to the same empty temporary directory before each command, set CODEX_SANDBOX_NETWORK_DISABLED=1, and use a short temporary path for the Unix socket fixture.
3. Verifier judgement, from the offline verifier seat. (a) Inspect the diff and search tick.sh invocations in smoke fixtures: each direct driver confines controller writes before paths are cached, including subprocesses. Check the three bare-init suspects' write targets and run the setup and bare-init path of each of the three suspects with GIT_DIR and GIT_WORK_TREE set to a disposable caller. For each record its name, command, exit and caller-config hash before and after. A changed config or missing fixture evidence fails this criterion. (b) Read the hook fixture and production diff. Positive delivery replaces only the ancestry predicate. The genuine suppression case, socket validation and independent DNS admission/rejection assertions remain exercised. (c) Read the card-review seat guidance and confirm that it covers the localhost-bind recurrence and records a capability gap separately from an assertion failure. (d) Inspect the diff for claims closure and run the contract gate against the dispatch base. No existing frozen block changes and no assertion is dropped or skipped. The cases above are the whole of this criterion. Anything further the verifier finds is recorded in `additional_findings` on a `FOLLOW-UP:` line with its reproduction and does not fail the stage, unless it breaks one of these cases or another criterion.

## Contract test

- **Test file:** `scripts/hermetic-smokes-contract-smoke.sh`
- **Assertions digest:** `sha256:511dcabe7172a2682b1620e427563de7156abeb10569d621aac82a578f94525d`
- **Oracle proof:** Scratch dev 9e5166a, 1 December 2026, Codex workspace-write, network disabled. First failure (exit 1): `FAIL: 211-hermetic-smokes: home-pipeline-pair inherited a controller home at library load`. Each named case also runs alone. The six home probes, both config-mutation probes, suite home probe, hook-delivery probe and envelope DNS probe are red. The clean bare init, ordinary child failure and pipeline reactor exited 0. The other eleven cases exited 1. No reference implementation was built. The real driver, negative inputs and base-positive controls supply the bounded proof. Green for the full contract is the worker and verifier's evidence obligation.
- **Regression baselines:** budget-cap 1 (completed-worker exemption log absent), state-branch 1 (expected stalled, got in_progress, snapshot absent), idle-tick 1 (last_tick_at unchanged), network-fault 1 (stops in section a before the expected controller log is available), escalation-context 1 (21 tests, eight failures and one error), landing-dispatch 0, run-history 0, two named wakeup tests 0. The first five are repair targets. The archived verifier envelopes named by the ledger are absent in this clone. The observations here come from local runs.

## Out of scope

Historical attribution of the core.bare write, changing production registry admission, recovery or networking policy, rebuilding lost run worktrees, and the separate outlier-warning repair on card 210.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** Estimate 4M worker and 2M verifier cache-inclusive tokens for one attempt, covering fixture inventory, targeted repairs and independent regression replay. Preparation checkpoint 0.6M on the same basis. Preparation usage unmetered here.

## Dispatch envelope

The worker writes `state/envelopes/211-hermetic-smokes.json` with changed fixtures, red and green case results and regression exits. The verifier writes `state/verifiers/211-hermetic-smokes.json` with its own replay and the config comparison.

## Family-specific notes

GPT-6.2 Astra works at medium effort under Codex workspace-write. GPT-6.1 Sol verifies at high effort. Both seats use temporary homes and CODEX_SANDBOX_NETWORK_DISABLED=1. The tests need neither a GUI nor real DNS, an interactive ancestor, a provider CLI or an operator registry. Never dispatch a real agent to reproduce ancestry.
