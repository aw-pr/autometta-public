# Stage card 510: The verifier waits until a chat has recorded the evidence its card names

## Metadata

- **Authored:** 2026-12-31
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/510-verifier-waits-for-evidence
- **Source:** Harness reviews of 29 and 31 December 2026, and the operator's decision on the batch plan of 31 December 2026: with no chat present the stage waits, one escalation is raised, the queue behind stays held and no attempt or failure is recorded. In the operator's words: "Yes to all please and take your recomednations".
- **Proposal:** P-20261230-03ac
- **Capabilities:** orchestration, browser-evidence
- **Depends on:** 507-amended-contracts-must-have-run, 509-chat-evidence-record
- **Dispatch:** serial
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Scope:** scripts/tick.sh, scripts/card-lint.sh, scripts/lib/lifecycle_events.py, scripts/lib/wakeups.py, schemas/state.yaml.json, templates/stage-card.md, docs/tick-loop.md, docs/chat-evidence.md, skills/autometta-escalations/SKILL.md, scripts/verifier-waits-for-evidence-contract-smoke.sh
- **Pairing rationale:** Astra at high effort because this adds a wait to the tick, where a mistake stops a queue or starts a verifier early. Opus 5.6 judges it from the other family. No Check needs a socket, the process table or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 31 December 2026: no blockers and four missing assertions, all added.

## Surfacing concern

- **P-20261230-03ac.** A verifier's seat cannot measure frame times: 7.9 to 10.6 ms there against 5.2 ms from a terminal chat. Card 235 failed two full verifications, about 33M tokens each, with no fault in the app. Card 509 lets a chat record the figures. Today the tick still starts the verifier the moment the worker passes, before any chat can.

## Objective

When a card declares Chat evidence, the tick starts its verifier only once a valid receipt stands for the candidate. Until then the stage waits, at no cost, and says so once.

## Inputs (read these in your own context)

- `scripts/verifier-waits-for-evidence-contract-smoke.sh` (frozen). Read it first.
- What card 509 added: `chat-evidence.sh` in scripts, `chat_evidence.py` in its lib folder and `chat-evidence.md` in docs. You use the `check` verb and the field's parser.
- `scripts/tick.sh`: `gui_battery_dispatch_gate` and its call before the verifier's start, `charge_held_start`, `state_apply_json` (the `lifecycle` helper names the fields whose change publishes notices), the start of `_process_repo_locked`.
- `scripts/escalations.sh`: `escalation_write`, and `ack` in `escalations_main`.
- `scripts/lib/lifecycle_events.py`: `stage_wake_episode`, `stage_changes`. `scripts/lib/wakeups.py`: `KINDS`, `ACTION_KINDS`, `decision_episode`.
- `scripts/card-lint.sh`: `declared_seat_gaps`, `criterion_items`.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/tick.sh`: a gate beside `gui_battery_dispatch_gate` at the verifier's start, and one pass near the start of a repo's fire that settles waits whose attempt has ended. Keep the change to new functions and those two calls.
2. `schemas/state.yaml.json`: the stage field `evidence_wait`.
3. `scripts/lib/lifecycle_events.py` and `scripts/lib/wakeups.py`: one wake notice for each wait.
4. `scripts/card-lint.sh`: the finding `chat-evidence`, from card 509's parser.
5. `templates/stage-card.md`: the field as an optional line inside a comment, with what it is for and that the stage waits when no chat is present. Do not write the word receipt there: `receipts-for-deliverables-contract-smoke.sh` allows one sentence about receipts in the whole template, and it is already used.
6. `docs/tick-loop.md` (Escalations), `docs/chat-evidence.md` and `skills/autometta-escalations/SKILL.md`: the `evidence-wanted` escalation, who answers it and what settles it.

### The gate

It runs where the verifier would start, after the operator-hold and battery gates and before anything is reserved. The first row that applies wins.

| `chat-evidence check` says | Result |
| --- | --- |
| The card has no such field | As today, whatever else its prose says |
| `valid`, a recorded miss included | Settle any wait and carry on to the verifier in the same fire |
| `none` | The same |
| `absent`, `stale`, `partial`, `altered` or `malformed`, or no readable answer | Wait |

### The wait

| Situation | Result |
| --- | --- |
| It starts | `evidence_wait` is written on the stage: `worker_started_at`, `candidate_tree` (empty when the answer names none), `since` and `escalation` (its id). One `evidence-wanted` escalation names the stage, the reason, the verb to run and the card's field lines. One wake notice is published |
| Later fires, same attempt and candidate | One log line that names the stage and its evidence. No new escalation, even when a chat has acknowledged the first. No change to the queue |
| The candidate changes under it | The old escalation is settled and one new one raised |
| The receipt arrives | The next fire settles the escalation with a note that names the receipt, removes the field and starts the verifier |
| The attempt ends by another route: the stage leaves `in_progress`, or its `started_at` changes | The next fire that passes the budget checks settles the escalation and removes the field, though the operator holds the queue |
| The escalation cannot be written | No verifier starts and nothing is recorded, apart from the `worker_pid` that collecting the worker clears. The next fire tries again |
| A chat already acknowledged the escalation | Settling removes the field and leaves the file as it is |

While it waits, the stage stays `in_progress` and current. The wait uses no verifier attempt, failure, or clock tick after the fire that starts it, and never halts the repo.

### Phase by actor

| Phase | Tick | Chat | Fixer | Referee | Operator |
| --- | --- | --- | --- | --- | --- |
| Worker passed, no receipt | Waits, asks once | Runs `chat-evidence run` | None | None | A hold does not end the wait or stop the verifier of a stage in flight |
| Receipt valid | Settles, starts the verifier | Nothing | None | None | As today |
| Fix round changed the candidate | Asks again for the new candidate. The loop stays open | Runs it again | Has finished. Never writes a receipt | None | As today |
| Reassessment, same candidate | Starts at once on the standing receipt, else waits with the reassessment intact | Armed it | None | May have ruled. Its decision is unchanged | As today |
| Requeue, retirement or a new attempt | Settles the old wait. The new attempt asks for itself | May requeue | None | None | May requeue or retire |
| A tail behind the waiting head | A worker already running carries on. No tail is started. A dependant still on its head's snapshot is not asked for evidence | Nothing | None | None | As today |

### The lint

| Card | `chat-evidence` finding |
| --- | --- |
| No field, a well-formed field, or an example in a fence or comment | None |
| A malformed field | One, with the parser's reason |
| A criterion number the card does not have | One for each |

## Constraints

- The first fire that finds the worker returned may both collect it and start the wait.
- The wake notice has `wake_action` true and is an open decision while that wait stands. It is resolved once the wait ends. Its kind is yours to name.
- A wait is not a stall, a silent agent, a blocked stage or a finished run: the heartbeat raises no flag and no such notice is published. The fleet picture shows it through its escalation, so `scripts/lib/fleet_watch.py` needs no change. Card 512 owns that file in the other build clone.
- A card without the field behaves exactly as before. Its row gains no key.
- `scripts/tick.sh` changes in cards 498 to 502 too. Add functions; do not move or reformat neighbours.
- No setting or environment variable is added.
- A removal that the worker or the verifier runs is a plain `rm` command with an explicit path inside the checkout, never inside `sh -c`, `bash -c` or an inline script. Claude Code prompts for a removal it cannot inspect, and no rule can allow it. This governs the commands they run, not code inside the frozen test.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/verifier-waits-for-evidence-contract-smoke.sh
- green: bash scripts/verifier-waits-for-evidence-contract-smoke.sh unchanged_without_the_field
- green: bash scripts/review-due-notice-contract-smoke.sh
- green: bash scripts/finished-notice-precedes-landing-contract-smoke.sh
- green: bash scripts/rebased-stage-names-its-landed-commit-contract-smoke.sh
- green: bash scripts/verifier-route-matrix-smoke.sh
- green: bash scripts/fire-ends-without-a-slow-repo-contract-smoke.sh
- green: bash scripts/commit-rule-spellings-contract-smoke.sh
- green: bash scripts/strong-seating-contract-smoke.sh
- green: bash scripts/worker-commit-and-state-link-contract-smoke.sh
- green: bash scripts/lint-nested-commands-contract-smoke.sh
- green: bash scripts/lint-reader-follow-ups-contract-smoke.sh
- green: bash scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh
- green: bash scripts/operator-accept-and-role-routes-contract-smoke.sh
- green: bash scripts/repeated-fixer-refusals-contract-smoke.sh
- green: bash scripts/guidance-where-the-reader-meets-it-contract-smoke.sh
- green: bash scripts/receipts-for-deliverables-contract-smoke.sh
- green: bash scripts/author-fixer-and-cutover-guidance-contract-smoke.sh
- green: bash scripts/card-lint-checks-contract-smoke.sh
- green: bash scripts/reaper-keeps-the-pre-rebase-head-contract-smoke.sh
- green: bash scripts/slow-usage-read-retries-soon-contract-smoke.sh
- green: bash scripts/operator-hold-is-announced-contract-smoke.sh
- green: bash scripts/paused-tick-is-announced-contract-smoke.sh
- green: bash scripts/loop-notices-contract-smoke.sh
- green: bash scripts/fixer-collection-refusal-reason-contract-smoke.sh
- green: bash scripts/routine-share-shows-contract-smoke.sh
- green: bash scripts/wake-run-owner-contract-smoke.sh
- green: bash scripts/wake-delivery-gaps-contract-smoke.sh
- green: bash scripts/lease-until-bounds-the-wake-lease-contract-smoke.sh
- green: bash scripts/owed-prose-truth-ups-contract-smoke.sh
- red/green after 509-chat-evidence-record: bash scripts/chat-evidence-record-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The verifier waits and asks once.** `waits`, `answers` and `fails_closed`.
2. **The receipt releases it.** `released` and `miss_and_early`.
3. **Each candidate and attempt is asked for once.** `new_candidate`, `attempt_ends` and `reassessment`.
4. **The rest of the queue.** `tail`, `hold` and `not_a_stall`. The verifier reads the gate against the phase table.
5. **A chat is told.** `wakes_a_chat`.
6. **The card and its lint.** `lint` and `documented`. The verifier reads the three documents and the template against the tables.
7. **Nothing else moves.** `unchanged_without_the_field`, and Checks 2 onwards are green.
8. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed. This list is the whole of the criterion.

The listed cases are the whole of each criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/verifier-waits-for-evidence-contract-smoke.sh`
- **Assertions digest:** `sha256:18b017b5f5140b2208ae4f6eb9f600dd6e9124006e2fc5d40372a36e41c3bc85`
- **Oracle proof:** Red on `a0b780d3`: exit 1, first failure `waits`, because the verifier starts at once. `unchanged_without_the_field` passes there as the control. A stand-in on top of card 509's passes all 15 cases, and each of 40 altered stand-ins fails the case meant for it.
- **Preparation receipt:** The parent holds the neighbour sweep and the `card-test` receipt. Left out of Checks and rehearsed only, to keep the list short: the smokes for the wake-ups, escalations, card lint, card template, reassessment, pipeline pair, stacked start, fix loop, dead verifier and fleet picture. The other neighbours the lint names read files this card changes without exercising the changed lines.

## Out of scope

- The receipt, its verb and what the verifier is told (card 509).
- A limit on how long a stage waits. The operator chose an open wait.
- Starting a later card while this one waits. The operator chose to keep the queue held.
- A verifier started by hand with `scripts/spawn-verifier.sh`. Card 509 tells it that the evidence is missing.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 90 minutes
- **Verifier wall-clock:** 75 minutes
- **Spend basis:** 8M cache-inclusive tokens per worker/verifier pair. 472-rebased-stage-names-its-landed-commit, a small change on the same path, took 5.7M, and this one also touches the lint, the schema and the notices. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Use Bash 3.2, Git, jq, yq and Python 3. `set -e` is live inside a fire, so guard a command that may fail. Homes and repositories are disposable stand-ins. Never fire a live tick.
