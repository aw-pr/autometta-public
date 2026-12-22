# Stage card 387: Fleet spin-up knows a run's chat and a trust prompt

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/387-fleet-spinup-trust-and-run-chats
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261218-e2c4
- **Also closes:** P-20261222-c241 (the fleet spin-up half only; registering a run's chat from `scripts/add-stage.sh` stays open)
- **Capabilities:** orchestration
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** One Python script and three skill passages, with every rule settled below, so Sol 6.2 works at high effort and Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** pending, parent
- **Path claims:** scripts/lib/fleet_spinup.py, skills/autometta-fleet-run/SKILL.md, scripts/fleet-spinup-trust-and-run-chats-contract-smoke.sh

## Surfacing concern

`scripts/fleet-spinup.sh` misreports whether a repo has a chat at work, in two ways.

On 18 December 2026 `--launch` printed `started` for market-emergence. The new Claude Code chat was sitting at its workspace trust prompt, because that repo had never been opened, so it never read its brief or registered. The run had no live owner until the operator attached (P-20261218-e2c4). At `d640c2e4` the script checks only that the tmux session exists.

Card 379 let a chat register for one run, in a wake slot beside the repo's own, and taught the fleet picture to count it. `plan` in `scripts/lib/fleet_spinup.py` still reads the repo's slot alone. It prints `none ... launch` for a repo whose only run has its own live chat, and `--launch` would start a second chat there (P-20261222-c241).

## Objective

`scripts/fleet-spinup.sh` leaves alone a repo that run chats already attend, by the fleet picture's own rule, and names each chat it started that is waiting at a trust prompt.

## Inputs (read these in your own context)

- `scripts/lib/fleet_spinup.py` (`scripts/fleet-spinup.sh` only calls it)
- `scripts/fleet-spinup-trust-and-run-chats-contract-smoke.sh`, the frozen test
- `scripts/fleet-spinup-smoke.sh`, the existing regression suite
- `scripts/lib/fleet_watch.py`, only `repo_row` and `escalations`
- `scripts/lib/wakeups.py`, only `live` and `run_slots`
- `skills/autometta-fleet-run/SKILL.md`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/lib/fleet_spinup.py`, the plan. A run chat is the owner of a run slot of this repo (its resolved path, `#`, the run id) that is neither closed nor lapsed.

| Element | Rule |
| --- | --- |
| Owner column | Adds ` +N run` when the repo has N live run chats, as the fleet picture does: `none +1 run` |
| Run chats attend the repo | It has at least one live run chat, and the fleet picture would not raise `no-live-owner` for it. That covers a repo with no work left and one whose queue cannot be read |
| Action for such a repo | `keep`, with `live run chat; pass --replace to start a chat for the repo` |
| Order | `park`, `exists`, `keep` for the repo's own live owner with its present text, then `keep` for run chats, then `launch`. Only the repo slot's outstanding wake parks a row; a run chat's never does |
| `--replace NAME` | Starts a chat for that repo in spite of its run chats. The script does not touch their slots |
| Live run chats that leave some work unattended | `launch`, with no added text |

2. `scripts/lib/fleet_spinup.py`, the launch. After the settle time, a started row whose session is still there has its pane read once.

| Element | Rule |
| --- | --- |
| The read | `tmux capture-pane -p -t =SESSION:`, with the session name the launcher printed. Use exactly this form, colon included |
| Trust prompt | The pane holds both marks of one pair, ignoring case and with each run of whitespace read as one space. Claude Code: `one you trust?` and `Yes, I trust this folder`. Codex: `Trust this folder?` and `Codex can read, edit, and run files here`. One mark alone is a chat quoting it |
| Outcome | On standard output, in place of the `started` line and separated by tabs: `waiting for trust`, the name, the session, `tmux attach -t SESSION`, `brief PATH` |
| Exit code | 1 when any chat waits for trust, as for `failed` and `died` |
| A pane that is empty, or a read that fails or times out | `started`, as now. A byte that is not UTF-8 does not end the script |

3. `skills/autometta-fleet-run/SKILL.md`, three passages and nothing else. "Establish scope" says what `+N run` in the owner column counts. The `keep` row of "Read the plan" covers a repo whose runs' chats attend all its work, and says that `--replace` then starts a repo chat beside them. The paragraph on outcomes in "Start the chats" explains `waiting for trust`: a first launch in a repo new to that agent needs the operator's keypress, the watcher passes on the attach command and never answers the prompt, and the repo is unattended until the chat registers.
4. `scripts/fleet-spinup-trust-and-run-chats-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- Only the Path claims may change. `scripts/fleet-spinup-smoke.sh` stays unedited and green.
- Take the `no-live-owner` rule from `scripts/lib/fleet_watch.py` by calling it. Do not write a second copy of it, and do not edit that file.
- For a repo with no live run chat, a closed or lapsed one included, the plan prints exactly what it does now and reads no queue.
- A plan writes nothing. The script never types into a pane, and reads no pane but those it has just started.
- Never run `scripts/fleet-spinup.sh --launch` or `scripts/wakeups.sh` outside the smokes. They supply stub launchers, a stub `tmux` and a temporary `AUTOMETTA_HOME`.
- Prose is British English with no em dashes and none of the words the repo bans.

## Checks

- red: bash scripts/fleet-spinup-trust-and-run-chats-contract-smoke.sh
- green: bash scripts/fleet-spinup-smoke.sh

## Acceptance criteria

1. (P-20261222-c241, spin-up half) Both seats run `bash scripts/fleet-spinup-trust-and-run-chats-contract-smoke.sh run-chat` and it exits 0. Baseline: red.
2. (P-20261218-e2c4) Both seats run the same script with `trust`, then with `skill`, and each exits 0. Baseline: both red.
3. Both seats run the two Checks and each exits 0. The first includes the case `no-run-chat`, which is green on the base and guards the plan as it stands.
4. The verifier reads `git diff <dispatch-base-sha> -- scripts/lib/fleet_spinup.py` with the recorded SHA and confirms these cases, which are the whole of the criterion: (a) the pane read has a timeout, and a timeout or a missing `tmux` gives `started`; (b) whether work is unattended is decided by calling `scripts/lib/fleet_watch.py`, not by a copy of its rule.
5. The verifier reads the diff of the skill against deliverable 3. The frozen case checks only that each passage mentions its subject in the right place. Reject wording that lets the watcher answer the prompt, or that calls a repo attended while its chat waits for trust.
6. The verifier runs `git diff --name-only <dispatch-base-sha>` and `git status --short --untracked-files=all` and finds only Path claims.

Anything else the verifier finds goes in `additional_findings` with its reproduction and fails the stage only if it breaks a listed case or another criterion.

## Contract test

- **Test file:** `scripts/fleet-spinup-trust-and-run-chats-contract-smoke.sh`
- **Assertions digest:** `sha256:ee409ee13e82c38f3a6d2c71d711e2c5d823264dfaf3bc82eeb9fd21883574b9`
- **Oracle proof:** At `d640c2e4` the smoke exits 1 at `run-chat`: the row for a repo whose only queued run has its own live chat reads `none ... launch`, not `none +1 run ... keep`. Before that assertion the case checks the real fleet picture on the same fixture, so its owners are as stated. Run alone, `trust` is red because a chat showing the pane of 18 December is reported as `started`, and `skill` because nothing explains `+N run`. `no-run-chat` is a control and is green. On a stand-in all four pass, on the host and in the Codex sandbox. Fifty-three single changes to the stand-in each turned their case red (`mutants.py`, `mutants.log`: author scratch, not committed).
- **Residual risk:** The marks are the agents' own wording and will drift; a missed prompt reads `started`, as now. The Claude Code pane was captured on 18 December. The later Claude Code wording and the Codex marks were read from the installed programs (2.1.356 and 0.179.0), not seen on a screen. The prompt must be up within the settle time (8 seconds by default). The `=SESSION:` target read a real pane on this machine on 18 December; the frozen test's `tmux` is a stub.
- **Preparation receipt:** Harness card. Seat check, claims closure, base red, negative-case cross-check, stand-in, mutants and regression rehearsal ran at `d640c2e4`. The parent records usage.

## Out of scope

- `scripts/add-stage.sh`, and registering a run's chat when a run is queued.
- `scripts/lib/fleet_watch.py`, `scripts/lib/wakeups.py` and `docs/setup.md`.
- The text of the brief, and the Codex prompt that asks to review hooks.
- Answering a trust prompt, or marking a folder as trusted.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker and verifier pair: about 40 lines in one Python file, three skill passages and Checks that take seconds. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Both seats run both Checks from the checkout root. Colours describe the base; require exit 0 on the candidate. Record revision, command, exit status and observations. The verifier also confirms the frozen digest. Missing evidence, an altered frozen block or a change outside the Path claims fails acceptance.

## Family-specific notes

None. Every launcher and `tmux` in the frozen test is a stub, so it runs the same way under `codex exec` and `claude -p`. In the run worktree `state` is a symlink to the subscriber's state; leave it alone.
