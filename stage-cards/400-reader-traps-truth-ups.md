# Stage card 400: Five documents stop telling a reader to do the wrong thing

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/400-reader-traps-truth-ups
- **Source:** Weekly backlog, 23 December 2026. Operator approval, 22 December 2026: "Approve non-policy, report after".
- **Proposal:** P-20261222-4ae5
- **Capabilities:** orchestration
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Path claims:** CLAUDE.md, docs/runbook.md, skills/autometta-setup/SKILL.md, skills/autometta-setup/REFERENCE.md, scripts/check-deps.sh, scripts/reader-traps-truth-ups-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 makes about a dozen small prose edits against a frozen test. Opus 5.6 reads each against the script it describes, from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `8d48a931`. It found one untrue sentence (a requeue does not always clear the halt), one gap (nothing in the reference ignores `state/`) and two explanations with no case. All are folded in by the commit that adds this line.

## Surfacing concern

Each of these instructions, followed as written, does something its reader did not ask for. All were checked against the code at `7c1cc006`.

| Place | What it says | What happens |
|---|---|---|
| `CLAUDE.md`, "Manual orchestrator dispatch pattern", the Claude launch line | `claude -p "$prompt"` with no autonomy flag | The agent cannot act alone. Headless gotcha 7 in the same file says so. |
| `docs/runbook.md`, "Read a halt before clearing it" | `autometta tick --reset-halt` | It resets every enabled subscriber. `MANUAL.md` gives the form for one repo. |
| `docs/runbook.md`, "After a verifier FAIL" | `requeue-stage.sh` with no flag | Unless a spend cap is still exhausted, it also clears the repo's halt and its consecutive failure count, and the step does not say so. |
| `skills/autometta-setup/SKILL.md`, Pass 2 step 5 | Commit `state/state.yaml` and `state/budget.json` | The same skill says later that `state/` must be gitignored. |
| The same, opening paragraph and steps 6 and 7 | Install a cron or launchd entry | On macOS `autometta init` has already installed the fleet LaunchAgent (`scripts/subscribe-repo.sh`), so a cron entry schedules the fleet twice. |
| The same, Step 4 item 4 | Bare `codex exec` and `claude -p` commands | They run outside `op-fetch`, against the rule that every dispatch goes through it. |
| `scripts/check-deps.sh`, the comment above the `agent-whoami` check | `tick.sh` attributes commits through it | `tick.sh` names it only in comments that say why it is not used. `scripts/spawn-verifier-panel.sh` does call it. |

`skills/autometta-setup/REFERENCE.md` repeats two of these: the commit of the state files (twice) and the bare `codex exec` launch. Correcting only the skill would leave it contradicting its own reference.

## Objective

A reader who follows any of these instructions gets the result the surrounding text promises, and nothing wider.

## Inputs (read these in your own context)

- `scripts/reader-traps-truth-ups-contract-smoke.sh`, the frozen test. Read it, do not edit it.
- The five files under Deliverables, at the places named.
- `MANUAL.md`: the two `tick --reset-halt` rows. `docs/setup.md`: section 4.
- `scripts/subscribe-repo.sh`: the `.gitignore` block and its last twenty lines. `scripts/requeue-stage.sh`: the usage line, and the block that begins "Clear this repo's halt".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `CLAUDE.md`: the Claude launch line in "Manual orchestrator dispatch pattern" gains `--dangerously-skip-permissions` directly after `claude -p`. Nothing else in the line changes. `AGENTS.md` is a symlink to this file and stays one.
2. `docs/runbook.md`, the halt step: `autometta tick --reset-halt <repo-path>`, and a few words that the form with no path covers every enabled subscriber.
3. `docs/runbook.md`, the requeue step: `scripts/requeue-stage.sh --keep-budget <repo-path> <stage-id>`, and a sentence or two that without the flag the requeue also clears the repo's halt and its consecutive failure count, unless a spend cap is still exhausted, when it resets the stage, keeps the halt and exits 3. That condition stands in the same sentence as the claim or in the next.
4. `skills/autometta-setup/SKILL.md`:
   - Pass 2 opening: no instruction to install a cron entry.
   - Pass 2 step 5: add `state/` to `.gitignore` and commit `.gitignore`. Say that `autometta init` lists `state/state.yaml` and `state/budget.json` as typical files to commit, and that they stay out. The `token_cap_total` advice in that step stays.
   - Pass 2 step 6: on macOS `init` has already installed the fleet LaunchAgent, so no cron entry. Other hosts add the cron entry in `docs/setup.md` section 4.
   - Pass 2 step 7: still fire `autometta tick` once by hand, with no mention of cron.
   - Step 4 item 4: both fallback commands start with `op-fetch -- ` and are otherwise unchanged. Say that this is the subscription form, and send api mode to "Manual orchestrator dispatch pattern" in Autometta's `CLAUDE.md`.
5. `skills/autometta-setup/REFERENCE.md`: the `codex exec` launch starts with `op-fetch -- `. Between `autometta init` and the `git add`, add `state/` to the target's `.gitignore`, because `init` ignores only `state/logs/` there. The `git add` names no path under `state/`. The troubleshooting entry on `state/` logs no longer says the repo should track the state files; it says that under `state/` `init` ignores only `state/logs/`, and that the reader adds `state/`.
6. `scripts/check-deps.sh`: the comment above the `agent-whoami` check names a script that calls it. No other line changes.

## Constraints

- Prose and one comment only. No script behaves differently.
- Name no key, token, reference or place where one is kept. "Through `op-fetch`" is enough.
- Change only the passages named. The same faults elsewhere are listed under Out of scope.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/reader-traps-truth-ups-contract-smoke.sh
- green: bash scripts/reader-traps-truth-ups-contract-smoke.sh deps_still_required
- green: bash scripts/python-dependencies-contract-smoke.sh
- green: bash scripts/credential-symlink-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh
- green: bash scripts/yolo-amend-and-upgrade-docs-contract-smoke.sh
- green: bash scripts/spend-authority-dropped-smoke.sh
- green: bash scripts/preparation-tiers-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh docs-and-skills
- green: bash scripts/offline-smoke-discovery-contract-smoke.sh

## Acceptance criteria

Seat for criteria 1 and 2: worker and verifier, from the checkout root, one command at a time.

1. **Each instruction does what its reader expects (P-20261222-4ae5).** Check 1 exits 0. Cases: `claude_dispatch` for Deliverable 1, `one_repo_halt` for 2, `requeue_keeps_budget` for 3, `state_stays_ignored`, `schedule_already_installed` and `fallback_through_op_fetch` for 4 and 5, `deps_comment` for 6. Baseline: red, all seven.
2. **Nothing beside them is lost.** Every green Check exits 0. `deps_still_required` shows that `agent-whoami` is still a required dependency: present passes, absent is named and fails.
3. **The new words are true.** The verifier quotes each changed sentence beside the line of `scripts/subscribe-repo.sh`, `scripts/requeue-stage.sh`, `scripts/tick.sh`, `bin/autometta`, `scripts/check-deps.sh` or `docs/setup.md` that it rests on. A sentence that carries the words the test looks for and says something false fails.
4. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, together with `git status --short`, new files included. Only files under Path claims changed, and the change to `scripts/check-deps.sh` is in comment lines only.

Criteria 3 and 4 are the whole of the verifier's own judgement. Anything further goes in `additional_findings`.

## Contract test

- **Test file:** `scripts/reader-traps-truth-ups-contract-smoke.sh`
- **Assertions digest:** `sha256:6b627e793e78244960d26be3fb019fc7325c5a1377275146adfff8d10c2081c5`
- **Oracle proof:** At `7c1cc006`, Check 1 exits 1. First failure: `claude_dispatch: CLAUDE.md, Manual orchestrator dispatch pattern: the Claude launch cannot act without a person`. The other six cases under criterion 1 fail too, each at the instruction it names. `deps_still_required` is a control and passes on the base. All eight pass on an uncommitted stand-in, on the host and in the Codex worker sandbox, and on a second one that words the requeue, halt and reference passages differently. Thirty-five mutants of the first, at least two for each case, each turned red exactly the case they should. Seven of them drop or reverse what the cold read asked for. Author scratch, not committed: `standin400.py`, `mut400.py`, `mut400.log`.
- **Regression list:** Sixteen existing smokes read, copy or scan the claimed files, the skills tree or every smoke. Fifteen exited 0 on the base (`base400.log`) and 0 on the stand-in (`si400.log`), both author scratch, not committed: the eight green Checks from `python-dependencies` to `offline-smoke-discovery`, and `ledger-recurrence-event`, `lesson-lookup-and-ledger-guard`, `model-window`, `smokes-read-a-fixture-ledger`, `tick-headroom`, `negated-assertions` and `no-operator-dotfiles`. Every other frozen smoke is excluded because a search found no read of these files in it, so this card gives no full-suite baseline.
- **Excluded from the green gate:** `scripts/budget-fail-closed-smoke.sh` exits 1 on the base and on the stand-in at the same case, `h2`. It replaces `check-deps.sh` with a stub, so this change cannot reach it.
- **Residual risk:** The test finds elements and place, not meaning, so criterion 3 gives meaning to the verifier. A repo that already tracks its state files must also untrack them once. The reference says how for `state/logs/` only, as now.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, mutants, regression rehearsal, strict lint and card-test ran. This card amends no frozen test. The parent records the cold read and usage.

## Out of scope

- The same faults in files this card does not claim: the Claude launch line in `docs/setup.md`, the unscoped reset in `docs/dependency-graph.md` and in two other places in `skills/autometta-setup/SKILL.md` (the paragraph after Pass 2 step 7, and "A drain is not a raised cap"), and the file list that `autometta init` prints. The approved proposal does not name them.
- `skills/autometta-requeue/SKILL.md` and `skills/autometta-escalations/SKILL.md`. The other build clone owns them.
- `scripts/proposals.sh` and `scripts/verify-sdk.py`.

## Budget

- **Preparation allowance:** Measured separately in the shared preparation receipt.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker and verifier pair, from 1.5M measured for card 374 (skill wording, same pairing). First attempt and up to nine diagnosed repairs under existing limits. Default fix rounds and allowance.

## Dispatch envelope

Both seats run all Checks from the checkout root. Colours describe the base. Require exit 0 on the candidate. Record revision, command, exit status and last output line for each. The verifier checks the frozen digest and reviews the full diff against the recorded dispatch base. Missing evidence, a changed frozen block or a change outside the Path claims fails acceptance.

## Family-specific notes

Everything runs offline. No Check needs the process table.
