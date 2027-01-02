# Stage card 509: A chat runs the commands a verifier's seat cannot measure, and leaves a receipt

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/509-chat-evidence-record
- **Source:** Harness reviews of 29 and 31 December 2026. The operator was told the verifier would no longer measure those timings itself, and answered "yes lets do all those". On the batch plan, 31 December 2026: "Yes to all please and take your recomednations".
- **Proposal:** P-20261230-03ac
- **Also closes:** the reassessment half of P-20261228-0ab4
- **Capabilities:** orchestration, browser-evidence
- **Dispatch:** serial
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** scripts/chat-evidence.sh, scripts/lib/chat_evidence.py, scripts/lib/reassessment.py, scripts/verify-sdk.py, bin/autometta, MANUAL.md, docs/chat-evidence.md, skills/autometta-escalations/SKILL.md, scripts/chat-evidence-record-contract-smoke.sh
- **Pairing rationale:** Astra because what this records decides whether a timing criterion passes, so a receipt that holds for the wrong candidate lands unmeasured work. Opus 5.6 judges it from the other family. No Check needs a socket, the process table or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026, on `7357a959`: no blockers, five gaps and two wording points, all closed.

## Surfacing concern

- **P-20261230-03ac.** Frame times measured in a seat that launchd started are wrong whatever its priority: 7.9 to 10.6 ms there against 5.2 ms from a terminal chat, same code and hour. Card 235 failed two full verifications, about 33M tokens each, with no fault in the app.
- **P-20261228-0ab4.** A Codex verifier could not launch Playwright Firefox. The stage parked on an environment FAIL, and the run made elsewhere had to be handed over by hand. `reassess` accepts any evidence file of the stage. What is missing is a receipt tied to the candidate, and an instruction to judge from it.

## Objective

A card names commands for an orchestration chat to run. The chat runs exactly those against the stage's candidate, and a receipt binds the result to that candidate. The verifier judges the named criteria from a valid receipt, and from no other. The same receipt can answer an environment FAIL.

This card is the record. The tick does not wait for a receipt until card 510.

## Inputs (read these in your own context)

- `scripts/chat-evidence-record-contract-smoke.sh` (frozen). Read it first.
- `scripts/lib/reassessment.py`: `read_episode`, `validate_decision`, `checked_evidence`, `evidence_files`.
- `scripts/lib/repair_activity.py`: `live_pid`.
- `scripts/run-checks.sh`: how it runs a command, ends its process group and locks the checkout.
- `scripts/verify-sdk.py`: `contract_check_context`. Every verifier route carries its text in the per-dispatch block.
- `scripts/tick.sh`: `stage_card_for_id`, `worktree_path_for_stage`, `worker_envelope_path`.
- `skills/autometta-escalations/SKILL.md`: the `environment-reverify` paragraph.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/lib/chat_evidence.py`: the field's parser, the receipt, its check and the verifier's text. Card 510 reuses the parser and the check.
2. `scripts/chat-evidence.sh` and the `bin/autometta` verb `chat-evidence`, with its usage lines: `run REPO STAGE [--check N --criterion C] [--again REASON] [--timeout SECS]` and `check REPO STAGE`.
3. `scripts/verify-sdk.py`, `contract_check_context`: append the verifier's text. Two older smokes load this file from another folder, so an import from `lib` there needs the scripts folder on `sys.path`.
4. `scripts/lib/reassessment.py`: `reassess` refuses a decision whose evidence is a chat receipt that is not the newest of its kind and valid for the decision's candidate. A chat's receipts are not among the evidence files a fixer changed.
5. `MANUAL.md`: a row for each verb that names `docs/chat-evidence.md`. That new page gives the grammar with an example, both verbs, what makes a receipt valid, and what one does not prove. `skills/autometta-escalations/SKILL.md`, `environment-reverify`: when the seat could not run a Check, run it from the chat with `--check` and `--criterion`, then reassess with the round's decision unchanged.

### The field

| Question | Rule |
| --- | --- |
| Section | `## Metadata` only. A line inside a fenced block or an HTML comment, or in another section, is not a declaration |
| Accepted forms | `- **Chat evidence:** criterion N: COMMAND` or `- **Chat evidence:** criteria N, M: COMMAND`. `criterion` takes one number, `criteria` two or more. Lower case. Numbers start at 1 |
| Several | One line for each command, run in card order. Two commands may serve one criterion |
| Command | The rest of the line after that colon, on one line, not wrapped in backticks and with no `<<placeholder>>` |
| Whitespace | Trimmed at both ends of the value and round the colon and commas. Kept inside the command |
| Duplicates | The same command twice, or a criterion twice on one line, is malformed |
| Missing | The card declares none. Its dispatch is as before |
| Any other line that opens with the field's name | Malformed, even beside a good line. The reason shows the line |

### `run`

| Situation | Result |
| --- | --- |
| The stage is `in_progress`, `verifier_failed` or `stalled`, has a returned worker envelope (`pass` or `partial`) and a run worktree, and no worker, verifier, fixer or referee of it is live | Runs each declared command once, in order, with `bash -c` from the run worktree's root. Later commands run after an earlier one fails |
| Any of those is untrue, or the card declares none, or the field is malformed | Exit 2 with the reason. Nothing runs and nothing is recorded |
| A command exits non-zero | Recorded. Exit 1. The receipt is valid evidence of a miss |
| A command outlasts `--timeout` (default 1800 seconds each) | Ended with its process group and recorded as exit 124 |
| Every command exits 0 | Exit 0 |
| The commands changed the candidate, or the attempt changed meanwhile | Exit 2. No receipt. The reason names the changed files |
| Another run is live in that worktree | Exit 2 with the reason |
| The run is stopped | No receipt, and its command is ended with its process group |
| A valid receipt for this already stands | Nothing runs. Exit as that receipt's result. `--again REASON` measures again, keeps every earlier receipt and records the reason |
| `--check N --criterion C` | Runs the card's Check N instead. Needs status `verifier_failed` and a report in which criterion C is a FAIL classed `environment` |

### `check`

Prints one JSON object with `status`, `reason`, `receipt`, `candidate_tree` and `supplied`, and writes nothing anywhere. `receipt` is null for `malformed`, `none` and `absent`. `supplied` lists the newest `--check` receipt of each Check, if valid, with `check`, `criterion` and `receipt`. The newest receipt for the declared commands, the one with the highest `<n>`, decides alone. One that is damaged or edited counts as the newest of every kind, since its kind may be what changed. The first row that applies wins.

| `status` | Exit | When |
| --- | --- | --- |
| `malformed` | 2 | The field breaks its grammar |
| `none` | 3 | The card declares none |
| `absent` | 1 | No receipt |
| `altered` | 1 | The receipt is unreadable or cut short, or it or an output was edited after it was written |
| `stale` | 1 | It belongs to another stage, run or worker start, or the candidate has changed |
| `partial` | 1 | It does not hold exactly the commands and criteria the card declares, in order |
| `valid` | 0 | None of these. A recorded miss is valid |

### What the verifier is told

| Situation | Text in the per-dispatch block |
| --- | --- |
| A valid receipt, declared or supplied | Its path, each command with its criterion, exit, time and output, any `--again` reason and the stage's other receipts. Judge the named criteria from it and do not run the commands again. A non-zero exit or a figure over the limit is a FAIL classed `implementation`, not missing evidence. Judge every other criterion yourself |
| Declared, and no valid receipt | There is no valid receipt, with the status and reason. FAIL the named criteria, classed `environment` |
| A malformed field | The reason. FAIL each criterion number that can be read after `criterion` or `criteria` on any of the field's lines, classed `card`. A line with no such number, `0` and `two` included, earns one extra FAIL entry instead, numbered after the card's last criterion as item 9 of the verifier prompt has it, classed `card`, with the line quoted in `breaks` |
| None declared and none supplied | Nothing |

## Constraints

- A receipt is `state/uat/<stage>/chat-evidence/<n>/receipt.json`, n rising from 1, with each output beside it in full. It appears whole or not at all: everything is written in a folder beside it whose name is not a number, then one rename publishes it.
- It holds at least `stage`, `run_id`, `worker_started_at`, `candidate_tree`, `check` (null for the declared commands), `timeout_seconds`, `recorded_at`, `recorded_by` (`AUTOMETTA_ACTOR`, else `unknown`) and `commands`, each with `criteria`, `command`, `exit`, `started_at`, `seconds`, `output` and `output_sha256`. Times are UTC, as in `2026-12-31T12:00:00Z`.
- `candidate_tree` is the Git tree of the candidate without `state/`, untracked files included and ignored files left out. It is the same for the dirty tree and for the commit that later preserves it, whether or not `state/` is tracked.
- The documentation says plainly what a receipt does not prove. It binds a result to a candidate and shows careless edits. Any process of this user could write one. It does not cover ignored files such as `node_modules`, or show that the host was idle. Refusing while a role of the stage is live keeps that stage's own worker and verifier from writing one through the verb; nothing stops a process that writes the file itself.
- Leave `docs/dispatch-contract.md` alone. Other cards in this batch change it.
- Do not touch `templates/verifier-prompt.md`, `templates/worker-prompt.md`, `scripts/tick.sh` or `scripts/card-lint.sh`. Both prompts are close to their frozen size, and card 511 edits them.
- No state field, schema, setting or environment variable is added.
- A removal that the worker or the verifier runs is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script. Claude Code prompts for a removal it cannot inspect, and no rule can allow it. This governs the commands they run, not code inside the frozen test.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/chat-evidence-record-contract-smoke.sh
- green: bash scripts/chat-evidence-record-contract-smoke.sh unchanged_without_the_field
- green: bash scripts/landing-carries-the-accepted-card-contract-smoke.sh
- green: bash scripts/reassessment-waits-for-idle-contract-smoke.sh
- green: bash scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh
- green: bash scripts/approved-parked-amendment-contract-smoke.sh
- green: bash scripts/evidence-only-repair-contract-smoke.sh
- green: bash scripts/verifier-facts-contract-smoke.sh
- green: bash scripts/verifier-evidence-writes-contract-smoke.sh
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/contract-gate-reliable-contract-smoke.sh
- green: bash scripts/contract-check-fails-attempt-contract-smoke.sh
- green: bash scripts/reader-traps-follow-on-contract-smoke.sh
- green: bash scripts/schedule-a-start-contract-smoke.sh
- green: bash scripts/paused-tick-is-announced-contract-smoke.sh
- green: bash scripts/cap-and-hold-verbs-contract-smoke.sh
- green: bash scripts/small-truth-ups-contract-smoke.sh
- green: bash scripts/review-due-notice-contract-smoke.sh
- green: bash scripts/ledger-recurrence-event-contract-smoke.sh
- green: bash scripts/verifier-route-matrix-smoke.sh
- green: bash scripts/owed-prose-truth-ups-contract-smoke.sh
- green: bash scripts/operator-accept-and-role-routes-contract-smoke.sh
- green: bash scripts/repeated-fixer-refusals-contract-smoke.sh
- green: bash scripts/no-operator-dotfiles-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The field.** `grammar`: one case for each row of its table.
2. **The run.** `record`, `recorded_by`, `missed`, `refused`, `candidate_kept`, `interrupted` and `again`. Verifier probe, because no test can hit the moment reliably: read the publishing step. The receipt and every output are complete in the temporary folder before one rename puts it at `<n>`, and nothing is written under `<n>` afterwards.
3. **The receipt holds for one candidate.** `invalid`, `precedence`, `another_stage`, `same_candidate_once_preserved` and `read_only`.
4. **The verifier.** `verifier_told`, `verifier_told_malformed`, `unchanged_without_the_field` and `field_removed`. The verifier reads the text against its table.
5. **An environment FAIL can be answered (P-20261228-0ab4).** `supplied`, `supplied_newest`, `reassess_changed_candidate` and `fixer_evidence`.
6. **Documents.** `documented`. The verifier reads the new page against the tables and the constraint on what a receipt does not prove.
7. **Nothing else moves.** Checks 2 onwards are green, and the verifier confirms the constraint on untouched files from the diff.
8. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed. This list is the whole of the criterion.

The listed cases are the whole of each criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/chat-evidence-record-contract-smoke.sh`
- **Assertions digest:** `sha256:026b2ba3b17e63f5bae1e8aa576bddf20341b1b8100d3492c18cc9b835d1d8eb`
- **Oracle proof:** Red on `a0b780d3`: exit 1, first failure `grammar`, because the verb is absent. `unchanged_without_the_field` passes there as the control. A stand-in passes all 22 cases. Before the cold read, each of 50 altered stand-ins failed the case meant for it.
- **Preparation receipt:** The parent holds the neighbour sweep and the `card-test` receipt. Left out of Checks: `scripts/reassessment-smoke.sh`, `scripts/panel-run-tree-smoke.sh`, `scripts/verifier-prompt-wording-contract-smoke.sh` and `scripts/fixer-role-follow-ups-contract-smoke.sh`, rehearsed only, to keep the list short. `scripts/sdk-cache-smoke.sh` needs an API key and was not proved. The other neighbours the lint names read files this card changes without exercising the changed lines.

## Out of scope

- Holding the verifier until a receipt exists, linting the field and adding it to the card template (card 510).
- Deciding whether the host is idle. A chat with a reason to doubt a reading uses `--again`.
- Launching a browser from a seat, and the card-review rule on probing one (the other half of P-20261228-0ab4).

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 5M cache-inclusive tokens per worker/verifier pair. 494-review-due-notice, a new verb with guidance in several files, took 4.5M. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. Git refuses `git add` with an exclude pathspec that names an ignored path, and `state` is ignored in most subscribers. Homes and repositories are disposable stand-ins. Never run the verb against a live subscriber.

## Referee ruling

Round 1 (correct).
Criteria: 4, 7, 9, 10
Reason: The frozen helper `silent` searched the whole rendered dispatch for the phrase, so it also read the checkout's own path on the existing `- Command:` line. The tick names the run worktree after the stage id, which holds `chat-evidence`, so `unchanged_without_the_field` and `field_removed` failed there on the candidate and on the unmodified base alike. The correction removes the two folders the host chooses, the checkout root and the fixture's temporary folder, from the text before the same two phrases are searched for. Meaning, cases and coverage are unchanged.
Previous digest: sha256:a7c4fa69b7445ca8f6725b920b9c67d84e2c408b61865e4979c3ff6eeccf122a
Current digest: sha256:026b2ba3b17e63f5bae1e8aa576bddf20341b1b8100d3492c18cc9b835d1d8eb
Ruling: state/uat/509-chat-evidence-record/referee/1/ruling.json
