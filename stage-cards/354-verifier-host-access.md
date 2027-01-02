# Stage card 354: A card can give its Codex verifier full host access

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/354-verifier-host-access
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261222-0f4c
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 380-card-test-group-teardown
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Scope:** scripts/models.sh, scripts/spawn-verifier.sh, scripts/card-lint.sh, scripts/card-test.sh, docs/dispatch-contract.md, templates/stage-card.md, scripts/verifier-host-access-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 implements a small change to the sandbox resolver and its two readers. Opus 5.6 verifies from the other family, because a Codex verifier should not judge a change that widens its own sandbox. Its host seat can start the real Codex launcher for criterion 3. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 93d9769; findings folded in at 496ae8ee: empty and unreadable settings defined and frozen, panel and SDK routes excluded from the replay grant, the network and agent-home consequence allowed by name, consent for Checks stated, and the documentation phrase made the same in both places. Second read GPT-6.1 Sol, 22 December 2026, at 5a1aebc; folded in at 9ac74ddf: the base for the remaining Checks named as the one with card 380's repair, the SDK route's own sandbox described correctly and the transport pin advised, and the API, local, SDK and missing `yq` cases frozen.

## Surfacing concern

Cat Herdr's test suite reads the process table through `/bin/ps`, and the Codex sandbox denies that program. Its verifiers on stages 85 and 87 failed two ancestry tests that pass on the host, and no worker could repair them. Card 353 now reports such a denial before queueing, but the author has no narrow answer to it.

Measured with codex-cli 0.179.0 on macOS 27.4: `/bin/ps` and `pgrep` are denied under `codex sandbox -P :workspace` and under `codex exec --sandbox workspace-write`, and both work with `danger-full-access`. No Codex permission key for process information was found. `Requires GUI: true` already lifts the sandbox, but for the worker, the fixer and the panel as well.

The approval is P-20261222-0f4c. Its recurrence note of 22 December 2026 (15:16 UTC) records the operator's words, "okay gow with your recomednations and can yuo please fix all the issues", and the scope agreed: full host access for the Codex verifier only, bound to one stage and role, granted by a card line. It is not process-table access by default.

This card waits for card 380 because both change `scripts/card-test.sh`, and 380 repairs a fault that makes card-test's smokes fail at random.

## Objective

A card line, with a stated reason, makes the Codex verifier of that stage run its acceptance dispatch with `danger-full-access`. No other role and no other stage is affected.

## Inputs (read these in your own context)

- `scripts/models.sh` (`resolve_codex_sandbox_for_card`, `resolve_codex_sandbox`)
- `scripts/spawn-verifier.sh` (`main`, `classify_verifier_failure`)
- `scripts/card-lint.sh` (`requires_fields`, `declared_seat_gaps`, `lint_card`)
- `scripts/card-test.sh` (`replay`, `run_checks`, `run_criterion_commands`, `check_card`)
- `scripts/verifier-host-access-contract-smoke.sh`
- `docs/dispatch-contract.md` (the metadata table, "Test the card before dispatch", steps 3 and 4)
- `templates/stage-card.md` (Metadata)

Read only: `scripts/spawn-worker.sh` and `scripts/spawn-verifier-panel.sh` call the same resolver and must keep their behaviour. Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/models.sh`, `scripts/spawn-verifier.sh`: the grant, per the precedence and reach tables.
2. `scripts/card-lint.sh`: the `host-access` finding, per the lint table.
3. `scripts/card-test.sh`: replay in the sandbox the verifier will get, per the replay table.
4. `docs/dispatch-contract.md`: a metadata table row for the two lines, the precedence, the roles not reached, and corrected text on criterion command replay. Say that a sandboxed Codex role cannot read the process table, that this line is the only way for one stage's verifier alone, and that `Requires GUI` also lifts the sandbox but for other roles too. Say that the sandbox stays the role boundary for workers.
5. `templates/stage-card.md`: the two optional lines beside `Requires GUI`, with a `<<...>>` placeholder in each, naming the process table as the use.

`scripts/verifier-host-access-contract-smoke.sh` is the frozen contract test. It is in Scope only so that it lands with the card. Do not edit it.

## Constraints

### The lines

    - **Requires host access:** verifier
    - **Host access reason:** The suite reads the process table through ps.

`verifier` is the only accepted value. Dispatch reads the text after the label and one space, untrimmed, on the first line of the file that starts with the label, as it reads `Requires GUI`. Any other value grants nothing. Dispatch does not check the reason; strict lint does.

### Precedence for the Codex verifier's acceptance dispatch

The first row that applies decides.

| Order | Source | Result |
|---|---|---|
| 1 | `Requires GUI` is on | `danger-full-access`, as now |
| 2 | `AUTOMETTA_CODEX_SANDBOX` is set and not empty | Its value, as now. An invalid value gives `workspace-write` with the present warning. An empty value counts as absent, as now, and does not beat the line. |
| 3 | `codex.sandbox` is set and not empty in the repository's `.autometta.local.yaml` | Its value, on the same terms |
| 4 | That manifest is a file but gives no answer: no read permission, invalid YAML, or no `yq` on `PATH` | `workspace-write`, as now. It beats the line, because the file may hold a restriction. |
| 5 | `Requires host access: verifier` | `danger-full-access` |
| 6 | None of these | `workspace-write`, as now |

An explicit machine or repository setting beats the card, so an operator can forbid the grant. Without the line, every result stays as it is today. When the line takes effect the spawn logs `verifier runs codex unsandboxed: card declares Requires host access (<stage-id>)` and does not mention `Requires GUI`. When rows 2 to 4 give a narrower mode, it logs a line containing `Requires host access has no effect` instead.

### Reach

| Dispatch | Effect of the line |
|---|---|
| The single Codex verifier's acceptance dispatch, on any `codex exec` route | The grant |
| Worker, fixer, referee | None |
| Verifier panel, Codex member included | None. A panel vote is one of three, and the operator approved one role. |
| `spawn-verifier.sh --classify` | None. It reads a report and a log and runs no acceptance command. |
| The Codex SDK route | None. That route bypasses the CLI sandbox resolver and selects its own sandbox, `Sandbox.read_only` in `scripts/verify-sdk-openai.py`. The spawn log on that route is not judged. |
| A Claude verifier | None. Its flags do not change and its log does not mention the line. |
| The next stage | None. Nothing is stored outside the card. |

### Lint

Under `--strict`, a card with a line starting `- **Requires host access:**` earns exactly one `host-access` ERROR, and a non-zero exit, unless all of these hold: that line is exactly the accepted one; it is the only such line in the file, fenced blocks and comments included, because dispatch does not skip those; it is under Metadata; and Metadata has a `Host access reason` that is not blank. A valid pair earns nothing, whatever the verifier's family.

### Card-test replay

The line is in effect for card-test exactly when it would be at dispatch: a single Codex verifier on a `codex exec` route, `Requires GUI` off, and row 5 of the precedence table reached.

| Card | Rows |
|---|---|
| No line, or a line that rows 2 to 4 overrule | As now, under `:workspace` |
| Line on a panel card, or with `AUTOMETTA_VERIFIER_PANEL=1` | As now, under `:workspace`. No grant. |
| Line, but the verifier's route is the Codex SDK | As now, under `:workspace`. No grant. |
| Line in effect: criterion commands | Replayed with `codex sandbox -P :danger-full-access`. The reason names `danger-full-access`, and a FAIL does not say `does not grant`. |
| Line in effect, Claude worker: `sandbox-check-N` | The same profile, with the same name in the reason |
| Line in effect, Codex worker: `sandbox-check-N` | As now, under `:workspace` |
| `Requires GUI` is on | As now: one `criterion-commands` WARN and no replay |
| Claude verifier | As now |

Use the decisions that dispatch uses for the sandbox, the panel and the transport; do not write them twice. Read the caller's environment for them: card-test's `env` for replayed commands drops every `AUTOMETTA_` variable.

This changes two rules from card 353, for a card whose line is in effect and for no other. First, 353 kept criterion commands off the host because prose is not consent to a host run. The line and its reason are that consent. Second, 353 left every `sandbox-check-N` row under `:workspace`. When the worker is Claude, the Codex verifier is the only seat those rows stand for, so card-test runs the Checks unsandboxed there too. A `:workspace` row would report a denial that no seat will meet. The author already consents to a host run of each Check by listing it. When the worker is Codex, the rows stand for its sandbox and do not change.

These stay as they are: `Requires GUI`, `Requires network` and `Requires agent home`; every existing receipt row and lint finding; and `scripts/tick.sh` and `scripts/lib/`. Do not change a CLI flag other than the sandbox mode, with one existing consequence: `codex_network_argv_for_card` and `codex_agent_home_argv_for_card` in `scripts/models.sh` already emit nothing unless the mode is `workspace-write`, so a card that also has `Requires network` or `Requires agent home` loses those arguments when the line takes effect. Leave both helpers as they are. Only the files in Scope may change.

## Checks

- red: bash scripts/verifier-host-access-contract-smoke.sh
- green: bash scripts/sandbox-grants-smoke.sh
- green: bash scripts/sandbox-scope-smoke.sh
- green: bash scripts/fixer-role-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/panel-run-tree-smoke.sh
- green/green after 380-card-test-group-teardown: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh
- green/green after 380-card-test-group-teardown: bash scripts/declared-seat-gaps-contract-smoke.sh
- green/green after 380-card-test-group-teardown: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh

## Acceptance criteria

The verifier checks each criterion. Failure of any criterion is a failure of the stage.

1. Both seats run Check 1 and observe exit 0 and `PASS: 354-verifier-host-access` on the candidate (red on the base). Its fourteen cases are the whole of this criterion:
   - `verifier`: the real `spawn-verifier.sh` starts Codex with `danger-full-access` and logs the cause.
   - `next_stage`: a stage without the line, dispatched next, stays in `workspace-write`.
   - `other_values`: `true`, `worker`, `Verifier`, a trailing space and a list grant nothing.
   - `worker`, `fixer`, `referee`, `classify`, `panel` and `claude`: the reach table.
   - `routes`: the API and local `codex exec` routes get the grant, and the SDK route's arguments do not carry it.
   - `precedence`: twenty-one combinations of card, environment and manifest, with an empty variable, invalid YAML and a manifest without read permission among them.
   - `lint`: one accepted pair and thirteen refused cards.
   - `card_test`: a card for every row of the replay table. The overruled row is tested with the environment, a manifest value, invalid YAML, a manifest without read permission and a `PATH` without `yq`. The SDK row is tested with the transport chosen by the environment, by the manifest and automatically; a manifest `cli` and an automatic fallback to `codex exec` keep the grant.
   - `docs`: both files name the two lines and the process table, and neither holds a live grant.
2. Both seats run the remaining Checks and observe exit 0 on each (all exit 0 on the dispatch base, which includes card 380's repair). Before 380 lands, the three rows marked `after 380-card-test-group-teardown` also pass on a quiet machine, but fail at random on a busy one.
3. The verifier, on its host seat with the real Codex launcher, builds a disposable Git subscriber holding `parent.sh` with the one line `/bin/ps -p $$ -o ppid=`, and two cards. Each has a Claude worker, a GPT-6.1 Sol verifier, no frozen test, the one Check `- green: true` and the one criterion "Run `bash parent.sh`." The second also has the two host access lines. With `AUTOMETTA_CODEX_TRANSPORT=cli` set, it runs `scripts/card-test.sh SUBSCRIBER CARD` from the candidate on each and records the codex-cli and macOS versions. Expect `criterion-1-command-1` FAIL carrying `Operation not permitted` on the first, and PASS naming `danger-full-access` on the second. A launcher that cannot start is an environment gap and does not earn PASS.
4. The verifier reads `git diff <dispatch-base-sha> --` for the files in Scope with the recorded SHA and confirms: dispatch and card-test share the sandbox, panel and transport decisions; a dispatch with a manifest and no `yq` on `PATH` resolves to `workspace-write` (the frozen test covers that only through card-test); the worker, fixer, referee, panel and classifier calls cannot pass the grant; all three `codex exec` routes in `spawn-verifier.sh` use the resolved mode; and deliverables 4 and 5 say what they are asked to say, and call the line "the only way for one stage's verifier alone", not the only way out of the sandbox. It rejects any other change to a sandbox mode or CLI flag, and any change outside Scope. The network and agent-home arguments that `codex_network_argv_for_card` and `codex_agent_home_argv_for_card` already drop under `danger-full-access` are the one allowed consequence. Anything else the verifier finds goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/verifier-host-access-contract-smoke.sh`
- **Assertions digest:** `sha256:491aeabd4324474407e4fd98f831230ee0c31e5148794e864f7b56d0e118cec6`
- **Oracle proof:** At `6d9fa90d` the smoke exits 1 at `FAIL: 354-verifier-host-access: verifier: a Codex verifier with the line got workspace-write, not danger-full-access`. Run alone, `next_stage`, `routes`, `precedence`, `lint`, `card_test` and `docs` are also red, each at its first missing piece. `other_values`, `worker`, `fixer`, `referee`, `classify`, `panel` and `claude` are controls: they pass on the base because nothing grants access there, and a mutant that leaks the grant to that role or value turns each one red.
- **Residual risk:** This weakens the sandbox for one role. A Codex verifier with the line has full host access: it can read and write anything the operator's account can, reach the network, and change the tree it judges. The tick's existing tree check still applies, but nothing confines the process. The sandbox stays the role boundary for workers: a Codex worker, fixer or referee cannot get this access from the line, so a worker still cannot verify itself. Card-test also runs such a card's criterion commands, and its Checks when the worker is Claude, unconfined on the machine that prepares it. It decides from the author's environment, which can differ from the tick's. That replay is true only when card-test itself runs on the host, because an outer sandbox still denies `ps`. The frozen cases use a stand-in agent and launcher, so criterion 3 is the only live evidence, and it covers the subscription route only. The Codex SDK route bypasses the CLI sandbox resolver and selects its own sandbox; the line has no effect there. With no transport set, the harness prefers the SDK where its Python packages and sign-in are present. They are not on this machine, so Cat Herdr falls back to `codex exec`. A repository that wants the line should pin `verifier.codex.transport: cli`. A repository that sets `codex.sandbox: workspace-write` overrules the line until that setting goes. `seat-probe.sh` still probes the narrower sandbox.
- **Preparation receipt:** Harness card. The files named here are author scratch, not committed. A stand-in of this card on top of a stand-in of card 380 passed the smoke on the host and under `codex sandbox -P :workspace` (`sb354c.log`). Each of 73 mutants of it failed the case that covers it (`mut354d.log`), and the base results are in `red354c.log`. Criterion 3 was rehearsed on the stand-in with codex-cli 0.179.0 on macOS 27.4 and gave the expected FAIL and PASS (`live354.log`). The first version of the stand-in, on `b7153139`, ran 55 dispatch, panel, card-test and card-lint smokes (`reg-s.log`, base in `reg-b.log`). `card-check-contract-smoke.sh`, `shared-preflight-contract-smoke.sh` and `panel-receipts-contract-smoke.sh` exit 1 there and on the base, and are not Checks. The other 52 passed on the stand-in; on the base, five card-test smokes also failed from the fault that card 380 repairs. The Checks that touch the changed files ran again on the final stand-in (`reg354c.log`). No preparation usage meter ran.

## Out of scope

A narrower permission for process information, which Codex does not offer. Access for any other role. Replaying cards with a repository-wide `danger-full-access` setting in that mode. The `Requires GUI` log text when another setting lifted the sandbox. `scripts/seat-probe.sh`. Adding the line to any existing card. Card-time checks in `skills/`. The process-group fault that card 380 repairs.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit and the last output line. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, skipped criteria, an altered frozen block or changes outside Scope fail acceptance. Record unrelated findings in `additional_findings`.

## Family-specific notes

The Codex worker runs the Checks under workspace-write. The frozen test runs the real spawn scripts against a stand-in agent in a disposable home, and needs no network, tmux or process table. Only the Claude verifier runs the real Codex launcher, for criterion 3.

## Amendment, 23 December 2026

Card 413 (P-20261223-c0c0), which records the operator's approval. In `case_panel` the fixture now writes `17-panel` into its `state/state.yaml` before it calls `spawn-verifier.sh`. The case used to send a panel at a stage the state file did not hold. Card 394 landed beside this card and starts no panellist until the stage record names the panel, so the case found 0 agents, not 3. Nothing else in the block changes. The case still proves that a panel starts three agents and that its Codex member stays in `workspace-write` when the card has the host access lines.

Digest before: `sha256:eb40025ed74fce125671ffb21d91c920989faf04e12fd05d617d14e0ce860d85`. Digest after: `sha256:e8c2d5494431c57cd3e4259d9223602f55a01b8ddced8d88c9e6559a1d0ba195`.

## Amendment, 31 December 2026

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. A green that does not pass there runs in the sandbox, on the host and in the sandbox again. In `scripts/verifier-host-access-contract-smoke.sh` these expectations move:

- `card_test`, `52-two-codex`: sandbox launches `:workspace`, `:danger-full-access`, `:danger-full-access`; now `:workspace` twice, because the Check fails there before and after its host run, then `:danger-full-access` twice.

The assertions digest moves from `sha256:e8c2d5494431c57cd3e4259d9223602f55a01b8ddced8d88c9e6559a1d0ba195` to `sha256:491aeabd4324474407e4fd98f831230ee0c31e5148794e864f7b56d0e118cec6`.
