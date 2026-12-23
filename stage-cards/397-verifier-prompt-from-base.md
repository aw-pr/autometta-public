# Stage card 397: A verifier prompt is rendered from the dispatch base

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/397-verifier-prompt-from-base
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261219-d76e
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 389-verifier-evidence-per-dispatch
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Scope:** scripts/spawn-verifier.sh, scripts/verifier-prompt-from-base-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 for one template choice in the launcher. Opus 5.6 independently checks that no candidate text reaches the instructions and that other dispatches render as before.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

`scripts/spawn-verifier.sh` renders the verifier prompt from `templates/verifier-prompt.md` in the run worktree when that file is there. In a stage that edits the template, the candidate's own text becomes the verifier's instructions: what is judged and the rules for judging it are the same bytes. It happened on stage 333, whose dispatch prompt already held both paragraphs that the stage added. That wording tightened the verifier and did no harm. A loosened rule would reach it the same way. `check_verifier_template` guards the fields of the template, not its wording. At `dd62d7bc` the defect stands.

## Objective

The prompt of a single CLI verifier comes from the template as it was when the stage was dispatched, whatever the candidate did to the file.

## Inputs (read these in your own context)

- `scripts/verifier-prompt-from-base-contract-smoke.sh` (frozen). Read it first.
- `scripts/spawn-verifier.sh`: `dispatch_base_tip_for_stage`, `check_verifier_template`, and `main` from `base_tip` to `render_prompt`.

## Deliverables

1. `scripts/spawn-verifier.sh`: on the single-verifier path, choose the template by this table. The dispatch base is the stage's `dispatch_base_tip`, which `main` already reads.

| Dispatch base | Template | Rendered from |
| --- | --- | --- |
| Recorded | The base has `templates/verifier-prompt.md` | The base's version, whether the run worktree's is the same, edited, committed or deleted |
| Recorded | The base has none | The harness's own `templates/verifier-prompt.md`, even if the candidate added one |
| Recorded, but git cannot read that commit | Any | Nothing. Exit 1 with one line that names the commit and the template, and start no verifier |
| None recorded, as in a manual dispatch | Any | As now: the run worktree's, else the harness's own |

2. When a base is recorded and the run worktree's template is not the text the base gives (edited, deleted or added), log one line that starts `verifier prompt rendered from the dispatch base` and names the stage, the first eight or more characters of the commit and `templates/verifier-prompt.md`. Otherwise log nothing new.

## Constraints

- `check_verifier_template` runs on the text that is rendered. A candidate whose template holds an unknown field is therefore judged by its verifier, where before it stopped the launch.
- The base is the recorded commit, not the tip of the base branch, which may have moved.
- Refusal statuses 65 and 78 keep their meaning, and a refusal prints no prompt and no PID.
- `--classify`, `--check-template`, the panel hand-over and the SDK scripts do not change.

## Checks

- red: bash scripts/verifier-prompt-from-base-contract-smoke.sh
- green: bash scripts/verifier-prompt-from-base-contract-smoke.sh unchanged no_base
- green: bash scripts/verifier-template-skew-contract-smoke.sh
- green: bash scripts/verifier-evidence-writes-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/verifier-host-access-contract-smoke.sh
- green: bash scripts/contract-check-fails-attempt-contract-smoke.sh
- green: bash scripts/verdict-class-contract-smoke.sh
- red/green after 389-verifier-evidence-per-dispatch: bash scripts/verifier-evidence-per-dispatch-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all nine Checks from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The candidate does not write its verifier's rules (P-20261219-d76e).** `edited`, `committed`, `deleted` and `added`: an uncommitted edit, a commit, a reassessed commit, a deletion and an addition each render without the candidate's text, in a dry run and in the prompt that an agent receives, and the log says so. `unusable`: an edit with an unknown field does not stop the launch.
2. **An unreadable base is refused.** `missing_base` exits 1, prints no prompt and names the commit.
3. **Other dispatches render as before.** Check 2, `unchanged` and `no_base`. Checks 3 to 9 are green.
4. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work. Only the files in Scope changed. It reads the diff and confirms that the panel, `--classify` and SDK calls are untouched. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/verifier-prompt-from-base-contract-smoke.sh`
- **Assertions digest:** `sha256:3535b29085de9fe1b62f5c608ce457dbdd17237ab2151ea93bd988b29f2fc236`
- **Oracle proof:** At `dd62d7bc` Check 1 exits 1. First failure, `edited: an uncommitted edit: the prompt carries the candidate's own rule`. `committed`, `unusable`, `deleted`, `added` and `missing_base` are red too, each at its first missing piece. `unchanged` and `no_base` are controls and pass on the base. All eight pass on a disposable stand-in on top of stand-ins of cards 388 and 389, on the host and in the Codex sandbox (`sb389.log`). Sixteen altered stand-ins each turned their named case red (`mut397.log`). On the same stand-in 88 existing smokes that dispatch a verifier or settle a verdict exit 0 (`regU.log`, `regV.log`, `regW.log`); the five that exit 1 there do so on the base with the same first failure (`regbase.log`), and are not Checks. The logs are author scratch, not committed.
- **Residual risk:** Four renderers keep the defect, because the approved change names this script only: `scripts/spawn-verifier-panel.sh` (`render_panel_prompt`), `scripts/verify-sdk.py` with the two scripts that share its builders, and `scripts/spawn-worker.sh` for workers and fixers. A stage that repairs a template whose version on the base has an unknown field cannot be verified on this path; the operator repairs the base by hand. A stage that adds a rule is judged without it, and the rule applies from the next dispatch.
- **Preparation receipt:** Harness card. Seats checked, every reader of the template searched for, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

The panel, SDK, worker and fixer renderers. The referee prompt and `scripts/spawn-verifier.sh --classify`, which already read the harness's own copy. The wording of the template. Scripts that a self-hosted candidate edits and its verifier runs.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for one template choice and one log line. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. Homes, repositories and agents are disposable stand-ins. No network or live credentials.
