# Stage card 257: One command shows the cost tolerance and what each value would be

## Metadata

- **Authored:** 2026-12-10
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Base branch:** dev
- **Run branch:** autometta/257-cost-tolerance-resolver
- **Proposal:** P-20261210-6120
- **Capabilities:** orchestration
- **Depends on:** 255-prep-meter-passive, 256-wake-lease-48-hours
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Same pairing as batch 245 to 254, which landed ten of ten: a Codex worker and a Claude verifier, cross-family. A new script with an exact table and exact precedence needs no frontier tier. Worker effort is high because the card is a fresh design of a small interface.
- **Open decisions:** none
- **Cold read:** GPT-6.2 Sol (Codex, medium effort, read-only), pooled read of cards 255, 256 and 257 on 10 December 2026. Two material findings on this card (resolve the cap and its source in one call; strip only outer quotes and a trailing comment when reading the setting) and two minor ones (an unreadable budget file; refusal through the launcher) were folded in before queueing.

## Surfacing concern

The operator asked for one Low, Medium or High cost tolerance so that expensive carding and expensive runs stop asking for decisions. The design landed as a paper in stage 239 (`docs/reviews/global-cost-tolerance.md`, proposal P-20261204-03c0) and nothing reads it. On 10 December the operator approved building it with High as the default (P-20261210-6120).

The paper modelled a host on the 20M token floor. The live host declares 2,000M tokens a day in its controller configuration, and repos carry tick caps from 100 to 6,000. So the paper's High figures are tighter than some values in force today, and looser than others. Before any gate reads the setting, the operator needs to see both columns side by side. This card builds that view and changes no gate.

## Objective

`autometta cost-tolerance show [REPO]` prints the selected setting, where the selection came from, and for each value the profile figure beside the figure in force today and its source. High is the default. A malformed setting is refused with the field named. The command reads and never writes.

## Inputs (read these in your own context)

- `docs/reviews/global-cost-tolerance.md`, sections "Three settings" and "Migration" (the design; step 1 of Migration is this card)
- `scripts/budget.sh` lines 78 to 300: `_budget_host_cap_declared`, `budget_effective_token_cap`, `budget_cap_source`, `budget_drain_active` and its `--read-only` mode
- `scripts/resolve-root.sh`: `autometta_controller_home`
- `scripts/readiness-headroom.sh` (an existing read-only caller of the cap resolver; copy its sourcing pattern)
- `bin/autometta`: `usage()` and the `run_script` verb arms such as `attempts` and `drain`
- `scripts/cost-tolerance-resolver-contract-smoke.sh` (this card's frozen oracle)

## Deliverables

1. `scripts/lib/cost-tolerance-profiles.json`: `"version": 1` and the profile table below, one entry per key with its `low`, `medium` and `high` value. Either nesting is accepted: settings holding keys, or keys holding settings.
2. `scripts/cost-tolerance.sh` (executable), verb `show [REPO] [--json]`:
   - Setting: the `cost_tolerance:` scalar in the controller home's `config.yaml`, read from the first uncommented `cost_tolerance:` line. Strip a trailing ` #` comment, surrounding whitespace and one pair of outer quotes, and nothing else. `_budget_host_cap_declared` is the model for locating the line, but do not copy its removal of every space and quote: `"h igh"` must be refused, not read as `high`. A non-empty `AUTOMETTA_COST_TOLERANCE` wins over the file. With neither, `high`. `setting_source` is `env`, `config` or `default`.
   - Any value other than exactly `low`, `medium` or `high` exits 2, prints nothing on stdout and names on stderr the field (`cost_tolerance` or `AUTOMETTA_COST_TOLERANCE`) and the offending value.
   - `--json` prints `{"version":1,"setting":...,"setting_source":...,"values":{KEY:{"profile":V,"in_force":X,"in_force_source":S,"wired":false}}}` with exactly the sixteen keys.
   - Without `--json`, a table: the setting and its source, then one line per key with the key name, profile value, value in force and its source.
   - In force, with REPO given: `token_cap_total` and its source come from one call to `_budget_resolve_token_cap REPO --read-only`, which prints both (the same pair `budget_effective_token_cap` and `budget_cap_source` return; two calls could straddle a drain expiry and pair one cap with the other source); `clock_tick_cap` and `consecutive_failure_cap` are REPO's `state/budget.json` fields with source `repo`. Every other key, and those three with REPO omitted, show `null` for both.
   - `wired` is `false` for every key. No gate reads the profile in this card.
   - A REPO whose `state/budget.json` exists and is not valid JSON exits 1 with the file named on stderr and nothing on stdout. A REPO with no budget file shows `null` for the three in-force values that come from it, and the token cap as the resolver gives it.
   - Details the oracle pins: an empty `AUTOMETTA_COST_TOLERANCE` falls through to the file; a commented-out `# cost_tolerance:` line counts as absent; a malformed override is refused even when the file is valid; the refusal is the same in table form and through the launcher; an active drain shows as source `drain` and an undeclared host as source `floor`. In table form each key has exactly one line, and that line carries the profile value as a whole word.
3. `bin/autometta`: a `cost-tolerance` verb that passes its arguments to the script, and a usage line.
4. `docs/tick-loop.md`: a short section naming the `cost_tolerance` key, the environment override, the default, `autometta cost-tolerance show`, and the fact that the setting is displayed and not yet enforced.
5. `MANUAL.md`: one command-table row for `autometta cost-tolerance show`.

Profile table (key: low, medium, high):

| Key | Low | Medium | High |
|---|---|---|---|
| `token_cap_total` | 20000000 | 40000000 | 90000000 |
| `clock_tick_cap` | 200 | 400 | 800 |
| `consecutive_failure_cap` | 2 | 3 | 5 |
| `worker_attempts` | 2 | 4 | 10 |
| `verifier_attempt_cap` | 2 | 3 | 3 |
| `fix_rounds` | 1 | 2 | 4 |
| `loop_allowance_multiple` | 1 | 2 | 3 |
| `referee_auto_starts` | 0 | 1 | 2 |
| `worker_wall_minutes` | 20 | 35 | 60 |
| `verifier_wall_minutes` | 15 | 25 | 45 |
| `referee_wall_minutes` | 20 | 30 | 45 |
| `claude_reserve_percent` | 25 | 20 | 5 |
| `codex_admit_percent` | 85 | 100 | 100 |
| `pace_action` | `hold` | `hold` | `observe` |
| `unattended_hours` | 2 | 6 | 12 |
| `metered_topup_auto_usd` | 0 | 0 | 0 |

## Constraints

Path claims: `scripts/cost-tolerance.sh`, `scripts/lib/cost-tolerance-profiles.json`, `bin/autometta`, `docs/tick-loop.md`, `MANUAL.md`.

- Read-only. `show` must not change REPO's `state/budget.json` or the controller's `config.yaml`, must not retire an expired `drain.json`, and must leave no lock file. Use the `--read-only` mode of the cap resolver.
- Do not edit `scripts/budget.sh`, `scripts/tick.sh`, any spawn script, the mandate template or `scripts/init-host.sh`. No gate, cap, reserve or default changes in this card.
- Do not edit `docs/reviews/global-cost-tolerance.md`. It is a dated record, and `scripts/cost-tolerance-design-contract-smoke.sh` pins its headings.
- The paper's preparation checkpoint row and its drain maximum row are deliberately absent from the table. The first is removed by card 255. The second would tighten today's practice and waits for a separate decision.
- This card edits three files that the oracles of cards 255 and 256 read (`bin/autometta`, `MANUAL.md`, `docs/tick-loop.md`). Keep their phrases intact: no `50%` in the launcher help, the three 48-hour lease sentences unchanged, and no "standard 12 hours" or "Standard lease of 12 hours" anywhere in `docs/tick-loop.md`. When the new section mentions the High `unattended_hours` value, write it so that neither phrase appears.
- Paid top-up is never automatic: `metered_topup_auto_usd` is 0 at every setting.
- Reuse the helpers in `scripts/budget.sh` and `scripts/resolve-root.sh`. Do not write a second cap resolver or a second controller-home lookup.
- British English, no em dashes, none of the repo's banned words, repo-relative paths only.
- Baseline: fourteen frozen contracts were red on 8 December and are excluded from the regression gate as unchanged from base (`docs/reviews/2026-12-08-batch-245-254-baseline.md`). None reads this card's new files. `budget-fail-closed-smoke.sh` is one of the fourteen and is not a Check here. `cap-resolution-smoke.sh` is not a Check either: it isolates only the deprecated `PHAT_CONTROLLER_HOME`, so it reads the real controller home and fails wherever `AUTOMETTA_HOME` is exported, as it is under `card-test`. The two headroom contracts cover the same cap precedence in an isolated home.

## Checks

- red: bash scripts/cost-tolerance-resolver-contract-smoke.sh
- red/green after 255-prep-meter-passive: bash scripts/prep-meter-passive-contract-smoke.sh
- red/green after 256-wake-lease-48-hours: bash scripts/wake-lease-48-hours-contract-smoke.sh
- red/green after 256-wake-lease-48-hours: bash scripts/wake-lease-until-contract-smoke.sh
- green: bash scripts/readiness-headroom-contract-smoke.sh
- green: bash scripts/scoped-headroom-contract-smoke.sh
- green: bash scripts/cost-tolerance-design-contract-smoke.sh
- green: bash scripts/honest-budget-limits-contract-smoke.sh

## Acceptance criteria

1. Both seats run every Check and require exit 0. The frozen oracle's ten cases are the whole of its coverage.
   - `default_high`: no key and no override selects `high`, source `default`.
   - `config_selects`: the configuration key selects the setting, quoted or commented.
   - `env_wins`: the environment override beats the file.
   - `malformed_refused`: any other value exits 2 with the field and value named and nothing on stdout.
   - `profile_table`: all three settings carry exactly the sixteen keys and values above, and the profiles file agrees.
   - `in_force_shown`: the value in force and its source appear for the token cap, tick cap and failure cap of a named repo, are null elsewhere, and every key is `wired: false`.
   - `read_only`: budget file, configuration and an expired drain are byte-identical after `show`, with no lock left.
   - `topup_stays_manual`: automatic top-up is 0 at every setting.
   - `launcher_and_table`: the launcher verb matches the script, the table form names every key, and the help text lists the verb.
   - `docs`: `docs/tick-loop.md` and `MANUAL.md` name the key and the command.
2. The independent verifier confirms from the diff that no file outside the Path claims changed, measured against the recorded dispatch base, and that `scripts/cost-tolerance.sh` calls the existing cap resolver in its read-only mode. It reads deliverable 4 and fails the stage if the text says or implies that any gate enforces the setting. It runs three commands of its own in a temporary controller home and repo: a malformed override through `bin/autometta cost-tolerance show`, expecting exit 2, empty stdout and the field and value on stderr; `cost_tolerance: "h igh"` in the file, expecting the same refusal; and a REPO whose budget file is not valid JSON, expecting exit 1 with the file named. These are the complete cases. Anything further goes in `additional_findings` as a proposed follow-up with its reproduction, and fails the stage only when it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/cost-tolerance-resolver-contract-smoke.sh`
- **Assertions digest:** `sha256:a7e764f0247e01436161dfb4024b95664ac9bbf1fca1a68a68176e6cc5d0bb8a`
- **Oracle proof:** On dev `cef5b73`, each case run alone exits 1. Nine cases stop at "scripts/cost-tolerance.sh is missing or not executable" and `docs` at "docs/tick-loop.md must mention cost_tolerance". Positive control: a throwaway implementation in a scratch copy outside the repo passed all ten cases. Against it, eleven mutants each turned the named case red, among them a medium default (`default_high`), an ignored override (`env_wins`), an accepted malformed value (`malformed_refused`), one wrong profile number (`profile_table`), a `show` that retires the expired drain (`read_only`), `wired` true and a hard-coded cap source (`in_force_shown`), an unhandled trailing comment (`config_selects`) and a non-zero top-up (`topup_stays_manual`).

## Out of scope

Making any gate read the setting: the daily token cap, tick and failure caps, attempts, fix rounds, wall clocks, reserve, pace and unattended time all behave as before. Seeding `cost_tolerance` from `scripts/init-host.sh`. Retiring `--lift`, the legacy Codex reserve switch or any existing override. Each reader is a later card, decided after the operator has seen this command's output on the live host.

## Budget

- **Preparation allowance:** none set. The operator removed the preparation checkpoint on 10 December (P-20261208-2a9b); the admission receipt records what preparation cost.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 4.3M cache-inclusive tokens for one worker and verifier attempt combined (batch clone medians). Recovery is initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Both seats record each Check's command, revision, exit status and observed result. The verifier records the frozen digest and the diff scope against the recorded dispatch base.

## Family-specific notes

Checks are offline. They build a temporary controller home and temporary repos, and read no live state. `jq` is needed, as for the existing cap smokes.
