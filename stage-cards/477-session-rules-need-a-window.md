# Stage card 477: The session rules apply only when the plan reports a 5-hour window

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/477-session-rules-need-a-window
- **Source:** Weekly review, 27 December 2026.
- **Proposal:** P-20261222-d2a5
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Path claims:** skills/yolo/SKILL.md, templates/phat-controller-mandate.yaml.tpl, scripts/session-rules-need-a-window-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Bounded wording against a frozen test, read for meaning by the other family. A cheaper coding tier would do the edit; the operator asked for the stronger models while quota is plentiful (P-20261222-7aa8) and approved this pairing, which answers the frontier-tier note.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at a5e2764e; findings folded in

## Surfacing concern

The yolo skill always asks for a Claude session ceiling and whether to carry on into the next session window, and arms a hold when nobody answers. A plan can report weekly windows alone: on 27 December 2026 the host's Claude reading listed `Weekly` and `Weekly (Fable)` and no `5-hour`. The questions then ask about a window that does not exist, and `claude_window: 5-hour` matches nothing, so the reserve holds no card (`quota_gate_reading` in `scripts/quota-window.sh` filters windows by that label). The operator approved on 27 December: skip the 5-hour session rules when the plan reports no such window; they return by themselves.

## Objective

An attending chat applies the 5-hour session questions and holds only when the Claude quota reading lists a `5-hour` window, or is unknown or stale.

## Inputs (read these in your own context)

- `skills/yolo/SKILL.md`: Before the operator leaves (steps 2 and 3), Run yolo, I'm off, and Session holds
- `templates/phat-controller-mandate.yaml.tpl`: the `window_reserve` comments
- `scripts/quota-window.sh`: `quota_gate_reading`, read only
- `scripts/session-rules-need-a-window-contract-smoke.sh`: the frozen test. Read it, do not edit it.

## Deliverables

1. `skills/yolo/SKILL.md`, step 2, at or before the Claude session ceiling question: the session questions and Session holds apply only when a known and fresh Claude reading (`python3 scripts/quota-window.py claude`) lists a `5-hour` window. An unknown, stale or empty reading settles nothing: keep them. With no 5-hour window, skip the ceiling and carry-over questions, leave the reserve unchanged and say so in the start report.
2. The same file, step 2: with no 5-hour window and a mandate that has `claude_window: 5-hour` under a hold reserve, say at the start prompt that the Claude reserve holds nothing and offer to empty the field while the operator is present, as a host-wide change. Never report that ceiling as in force.
3. The same file, step 3: with no 5-hour window, never set `claude_window: 5-hour`.
4. The same file, Run yolo, I'm off: with no 5-hour window, arm no `--on-next-pause` hold. With no 5-hour window and `claude_window: 5-hour` set, change nothing and report that the reserve holds nothing.
5. The same file, the start of Session holds (its first two passages):
   - The session rules apply only with a 5-hour window. A weekly or model-scoped limit still ends the run when its reset is days away.
   - The 30-minute stop on a stale or unknown quota reading applies whether or not a 5-hour window exists.
   - If a 5-hour window appears after the operator left, use the Run yolo, I'm off values (the ceiling in force, carry-over no, the `--on-next-pause` hold armed) and log it.
6. `templates/phat-controller-mandate.yaml.tpl`, comments: on a known reading with no 5-hour window, `claude_window: 5-hour` matches nothing and the Claude reserve holds nothing, while an unknown Claude reading still holds. A label starting `5-hour (` matches too. Leave the field empty on such a plan.

## Constraints

- Change only the two files above. No script, setting value or mandate copy changes.
- Keep the existing session guidance in place and word for word where the frozen test pins it. It must apply again, with no edit, as soon as a reading lists a 5-hour window.
- A limit, a reserve or a push rule is never loosened: weekly and model windows are treated as before. The only mandate edit the skill may newly offer is emptying `claude_window`, with the operator present.
- Add at most 30 lines across both files. Do not name proposal ids, card numbers or plan names in the added prose.
- Prose in British English, with no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/session-rules-need-a-window-contract-smoke.sh
- green: bash scripts/yolo-start-checks-contract-smoke.sh
- green: bash scripts/yolo-park-card-defect-contract-smoke.sh
- green: bash scripts/yolo-stale-quota-contract-smoke.sh
- green: bash scripts/routine-landing-conflicts-contract-smoke.sh
- green: bash scripts/questions-go-up-to-the-fleet-chat-contract-smoke.sh
- green: bash scripts/skill-wording-truth-ups-contract-smoke.sh
- green: bash scripts/reserve-default-smoke.sh

## Acceptance criteria

The verifier judges each; both seats run the named commands and every Check, and observe exit 0 on the candidate.

1. `bash scripts/session-rules-need-a-window-contract-smoke.sh start_gate` and `unknown_reading`. Read the diff: the rule is met before the first session question, and nothing in it treats an unknown, stale or empty reading as a plan without the window.
2. Cases `questions_skipped`, `existing_setting`, `setting_not_added`, `existing_setting_after_leaving` and `no_arm_when_absent`. Read each against deliverables 1 to 4.
3. Cases `session_holds_gated`, `stale_stop_always` and `window_appears_later`. Read them against deliverable 5.
4. Case `template_says`. Confirm the statement against `quota_gate_reading` and cite the lines.
5. Case `kept`. Read the diff: with a 5-hour window reported, every step an attending chat took before this change is taken still.
6. The verifier confirms the Constraints. The candidate's changes are the working tree against the commit the run worktree sits on, new files included (`git diff --name-only HEAD` with `git status --short --untracked-files=all`), and name only the two files in Deliverables 1 to 6.

## Contract test

- **Test file:** `scripts/session-rules-need-a-window-contract-smoke.sh`
- **Assertions digest:** `sha256:70adedb7a428cece0263dd558b576b93f20dbac4835c59a34b955e2c073d8d62`
- **Oracle proof:** At base `8aa16f45` the test exits 1. The first failing assertion is `start_gate`; all eleven rule cases fail at their own assertion, and `kept` passes there as the control. A scratch stand-in passes all twelve. Sixteen mutants, each removing one rule or element from the stand-in, turn only the matching case red; two of them flip the carry-over default and fill the template's `claude_window`, and turn only `kept` red. Author scratch, not committed: `apply477b.py`, `mutants477.py`.
- **Neighbour checks left out:** every smoke that reads either changed file ran in the regression rehearsal on a stand-in with the same result as on the base, so those not in Checks are left out. The other smokes lint lists for this file read neither.
- **Residual risk:** The test finds elements, not meaning, so each criterion also asks the verifier to read the diff.
- **Preparation receipt:** Harness card. Proposal and approval read, claim checked against the gate code, base red, stand-in, mutants, regression rehearsal, strict lint and card-test.

## Out of scope

- `scripts/quota-window.sh`, `scripts/quota-window.py`, the tick and any mandate copy on a host.
- The wake, stop-time and hand-back guidance, and the watch-the-watchers skill.

## Budget

- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 2M cache-inclusive tokens per worker/verifier pair. The nearest landed wording card, 459, took 1.3M for its pair. First attempt and up to nine diagnosed repairs within existing caps. Default fix rounds and loop allowance apply.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD` from the checkout root, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3, with FILE outside the deliverables. Colours describe the base; require exit 0 on the candidate. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence, a changed frozen block or a change outside Path claims fails acceptance.

## Family-specific notes

None. The test reads repository files. It needs no network, provider or process table.
