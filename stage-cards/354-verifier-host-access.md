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
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** scripts/models.sh, scripts/spawn-verifier.sh, scripts/card-lint.sh, scripts/card-test.sh, docs/dispatch-contract.md, templates/stage-card.md, scripts/verifier-host-access-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 implements a small change to the sandbox resolver and its two readers. Opus 5.6 verifies from the other family, because a Codex verifier should not judge a change that widens its own sandbox. Its host seat can start the real Codex launcher for criterion 3. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

Cat Herdr's test suite reads the process table through `/bin/ps`, and the Codex sandbox denies that program. Its verifiers on stages 85 and 87 failed two ancestry tests that pass on the host, and no worker could repair them. Card 353 now reports such a denial before queueing, but the author has no narrow answer to it.

Measured with codex-cli 0.179.0 on macOS 27.4: `/bin/ps` and `pgrep` are denied under `codex sandbox -P :workspace` and under `codex exec --sandbox workspace-write`, and both work with `danger-full-access`. No Codex permission key for process information was found. `Requires GUI: true` already lifts the sandbox, but for the worker, the fixer and the panel as well.

On 22 December 2026 the operator approved full host access for the Codex verifier only, bound to one stage and one role.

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
4. `docs/dispatch-contract.md`: a metadata table row for the two lines, the precedence, the roles not reached, and corrected text on criterion command replay. Say that a sandboxed Codex role cannot read the process table, that this line is the only way to allow it for one stage's verifier alone, and that `Requires GUI` also lifts the sandbox but for other roles too. Say that the sandbox stays the role boundary for workers.
5. `templates/stage-card.md`: the two optional lines beside `Requires GUI`, with a `<<...>>` placeholder in each, naming the process table as the use.

`scripts/verifier-host-access-contract-smoke.sh` is the frozen contract test. It is in Path claims only so that it lands with the card. Do not edit it.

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
| 2 | `AUTOMETTA_CODEX_SANDBOX` is set | Its value, as now. An invalid value gives `workspace-write` with the present warning. |
| 3 | `codex.sandbox` is set in the repository's `.autometta.local.yaml` | Its value, on the same terms |
| 4 | The manifest exists but cannot be read | `workspace-write`, because it may hold a restriction |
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
| A Claude verifier | None. Its flags do not change and its log does not mention the line. |
| The next stage | None. Nothing is stored outside the card. |

### Lint

Under `--strict`, a card with a line starting `- **Requires host access:**` earns exactly one `host-access` ERROR, and a non-zero exit, unless all of these hold: that line is exactly the accepted one; it is the only such line in the file, fenced blocks and comments included, because dispatch does not skip those; it is under Metadata; and Metadata has a `Host access reason` that is not blank. A valid pair earns nothing, whatever the verifier's family.

### Card-test replay

| Card | Rows |
|---|---|
| No line, or a line that rows 2 to 4 overrule | As now, under `:workspace` |
| Line in effect, Codex verifier: criterion commands | Replayed with `codex sandbox -P :danger-full-access`. The reason names `danger-full-access`, and a FAIL does not say `does not grant`. |
| Line in effect, Codex verifier, Claude worker: `sandbox-check-N` | The same profile, because the verifier is the only Codex seat |
| Line in effect, Codex worker: `sandbox-check-N` | As now, under `:workspace`, because the worker runs the Checks there |
| `Requires GUI` is on | As now: one `criterion-commands` WARN and no replay |
| Claude verifier | As now |

Use the resolver that dispatch uses; do not write the precedence twice. Card 353 kept criterion commands off the host because prose is not consent to a host run. The line and its reason are that consent, so this card changes the rule for a card that carries them and for no other.

These stay as they are: `Requires GUI`, `Requires network` and `Requires agent home`; every existing receipt row and lint finding; and `scripts/tick.sh` and `scripts/lib/`. Do not change CLI flags other than the sandbox mode. Only the Path claims may change.

## Checks

- red: bash scripts/verifier-host-access-contract-smoke.sh
- green: bash scripts/sandbox-grants-smoke.sh
- green: bash scripts/sandbox-scope-smoke.sh
- green: bash scripts/fixer-role-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/panel-run-tree-smoke.sh
- green: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-lint-smoke.sh
- green: bash scripts/card-template-fields-smoke.sh

## Acceptance criteria

The verifier checks each criterion. Failure of any criterion is a failure of the stage.

1. Both seats run Check 1 and observe exit 0 and `PASS: 354-verifier-host-access` on the candidate (red on the base). Its thirteen cases are the whole of this criterion:
   - `verifier`: the real `spawn-verifier.sh` starts Codex with `danger-full-access` and logs the cause.
   - `next_stage`: a stage without the line, dispatched next, stays in `workspace-write`.
   - `other_values`: `true`, `worker`, `Verifier`, a trailing space and a list grant nothing.
   - `worker`, `fixer`, `referee`, `classify`, `panel` and `claude`: the reach table.
   - `precedence`: seventeen combinations of card, environment and manifest.
   - `lint`: one accepted pair and thirteen refused cards.
   - `card_test`: each row of the replay table.
   - `docs`: both files name the two lines and the process table, and neither holds a live grant.
2. Both seats run the remaining Checks and observe exit 0 on each (all exit 0 on the base).
3. The verifier, on its host seat with the real Codex launcher, builds a disposable Git subscriber holding `parent.sh` with the one line `/bin/ps -p $$ -o ppid=`, and two cards. Each has a Claude worker, a GPT-6.1 Sol verifier, no frozen test, the one Check `- green: true` and the one criterion "Run `bash parent.sh`." The second also has the two host access lines. It runs `scripts/card-test.sh SUBSCRIBER CARD` from the candidate on each and records the codex-cli and macOS versions. Expect `criterion-1-command-1` FAIL carrying `Operation not permitted` on the first, and PASS naming `danger-full-access` on the second. A launcher that cannot start is an environment gap and does not earn PASS.
4. The verifier reads `git diff <dispatch-base-sha> --` for the Path claims with the recorded SHA and confirms: one resolver serves dispatch and card-test; the worker, fixer, referee, panel and classifier calls cannot pass the grant; all three `codex exec` routes in `spawn-verifier.sh` use the resolved mode; and deliverables 4 and 5 say what they are asked to say, with no claim that the line is the only way out of the sandbox. It rejects any other change to a sandbox mode or CLI flag, and any change outside the Path claims. Anything else the verifier finds goes in `additional_findings` and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/verifier-host-access-contract-smoke.sh`
- **Assertions digest:** `sha256:402a26d60aae125549dc0f80ab8a911653890cf67ad9ad7ceae5b727b430dc91`
- **Oracle proof:** At `b7153139` the smoke exits 1 at `FAIL: 354-verifier-host-access: verifier: a Codex verifier with the line got workspace-write, not danger-full-access`. Run alone, `next_stage`, `precedence`, `lint`, `card_test` and `docs` are also red, each at its first missing piece. `other_values`, `worker`, `fixer`, `referee`, `classify`, `panel` and `claude` are controls: they pass on the base because nothing grants access there, and a mutant that leaks the grant to that role or value turns each one red.
- **Residual risk:** This weakens the sandbox for one role. A Codex verifier with the line has full host access: it can read and write anything the operator's account can, reach the network, and change the tree it judges. The tick's existing tree check still applies, but nothing confines the process. The sandbox stays the role boundary for workers: a Codex worker, fixer or referee cannot get this access from the line, so a worker still cannot verify itself. Card-test also runs such a card's criterion commands unconfined on the machine that prepares it. That replay is true only when card-test itself runs on the host, because an outer sandbox still denies `ps`. The frozen cases use a stand-in agent and launcher, so criterion 3 is the only live evidence. The Codex SDK transport starts no Codex sandbox, so the line should do nothing there; that comes from reading the code and is not tested. A repository that sets `codex.sandbox: workspace-write` overrules the line until that setting goes. `seat-probe.sh` still probes the narrower sandbox.
- **Preparation receipt:** Harness card. A scratch stand-in (not committed) passed the smoke on the host and under `codex sandbox -P :workspace`. Of 57 mutants of it, 56 failed the smoke; the other gives a Claude verifier's card a replay profile that no replay uses, so it changes nothing. Criterion 3 was rehearsed on the stand-in with codex-cli 0.179.0 on macOS 27.4 and gave the expected FAIL and PASS. Of 55 dispatch, panel, card-test and card-lint smokes run on the stand-in, `card-check-contract-smoke.sh`, `shared-preflight-contract-smoke.sh` and `panel-receipts-contract-smoke.sh` exit 1; they do so on the base too and are not Checks. The card-test smokes also fail at random on both trees when the machine is heavily loaded, with `[Errno 1] Operation not permitted` in a replay phase: `card-test.sh` does not expect the `PermissionError` that macOS sometimes returns from `killpg` for a group that has just gone. This smoke's `card_test` case can meet it too. Re-run such a failure alone. No preparation usage meter ran.

## Out of scope

A narrower permission for process information, which Codex does not offer. Access for any other role. Replaying cards with a repository-wide `danger-full-access` setting in that mode. The `Requires GUI` log text when another setting lifted the sandbox. `scripts/seat-probe.sh`. Adding the line to any existing card. Card-time checks in `skills/`. The `killpg` fault named in the preparation receipt.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 4.3M cache-inclusive tokens per worker/verifier pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run every Check from the checkout root and record revision, command, exit and the last output line. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, skipped criteria, an altered frozen block or changes outside Path claims fail acceptance. Record unrelated findings in `additional_findings`.

## Family-specific notes

The Codex worker runs the Checks under workspace-write. The frozen test runs the real spawn scripts against a stand-in agent in a disposable home, and needs no network, tmux or process table. Only the Claude verifier runs the real Codex launcher, for criterion 3.
