# Stage card 395: Point a queued stage at another prerequisite

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/395-repoint-a-queued-stage
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261126-3bbf
- **Capabilities:** orchestration
- **Path claims:** scripts/phat-controller.sh, docs/dependency-graph.md, scripts/repoint-queued-stage-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 for one controller verb with a fixed contract. Opus 5.6 independently checks that the verb cannot carry any other card change into the queue.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

On 26 November 2026 stage 186 waited for the parked 185 and had to wait for the landed 184 instead. `add-stage.sh` answers `exists` for a queued card and `requeue-stage.sh` leaves `depends_on` alone, so the chat edited the card (`b0332ca4`) and then `state/state.yaml` with `yq`, under a tick lock it took by hand. At `dd62d7bc` no script changes the `depends_on` of a queued stage.

## Objective

One command makes a queued stage wait for the prerequisites its committed card now names, and carries no other card change into the queue.

## Inputs (read these in your own context)

- `scripts/repoint-queued-stage-contract-smoke.sh` (frozen). Read it first.
- `scripts/phat-controller.sh`: `pc_with_repair_lock`, `pc_queue_card`, `pc_accept`, `pc_journal_decision`, `usage`, `pc_main`.
- `scripts/tick.sh`: `state_apply_json`, `stage_card_for_id`, `validate_stage_id`, to read only.
- `scripts/add-stage.sh`: `extract_depends_on`, `validate_dependency_graph`, to read only.
- `scripts/dependency-graph.sh`.
- `docs/dependency-graph.md`: "Queue in topological order".

## Deliverables

1. `scripts/phat-controller.sh`: a verb `repoint <repo> <stage-id>`, listed in the usage text. The chat first edits the `Depends on` line of the card and commits it. The verb runs under the repo lock and, when every condition below holds:
   - writes the ids from the card, in card order, to the stage's `depends_on`, and the committed card's SHA-256 to its `queued_card_sha256`, through `state_apply_json`. Nothing else in the state changes;
   - journals a decision that names the old and new prerequisites, and its outcome;
   - asks for a fleet tick, as `queue-card` does;
   - ends its output with `repointed: <stage-id>: <old> -> <new>`, each list naming every id.
2. `docs/dependency-graph.md`: after "Queue in topological order" and before "How the tick executes it", add this section:

````markdown
### Change what a queued card waits for

Edit only the `Depends on` line of the card, commit it, then run:

```sh
autometta phat-controller repoint <repo-path> 23-wire-up
```

The verb updates the queued stage from the committed card. It refuses a stage
that has started, a card with any other change since it was queued, and an
invalid graph.
````

### Conditions

Exit 3, with the text below in the reason, and change nothing except the journal.

| Subject | Condition | Reason contains |
| --- | --- | --- |
| Lock | The repo lock is free | `locked` |
| Stage | It is in the queue | `is not in the queue` |
| Stage | `status` is `pending` and `started_at` and `worker_pid` are null. A stage put back in the queue after an attempt qualifies and keeps its other fields | `is not waiting in the queue` |
| Stage | It was queued with `Depends on` | `was queued without Depends on` |
| Card | The file is the version at HEAD: not edited, not only staged | `not committed` |
| Queued version | The stage records `queued_card_sha256` | `no queued card digest` |
| Queued version | A version of the card with that digest is in the card's Git history | `not in its history` |
| Card | It equals the queued version byte for byte, apart from the value of the `Depends on` line. So the objective, criteria, `Test file`, `Assertions digest`, roles and `Dispatch` are those that were queued | `differs from the queued version` |

### The Depends on line

| Card has | Result |
| --- | --- |
| One line `- **Depends on:** ID` or `ID, ID`, with or without the space | Accepted |
| No such line, or two | Refused: `Depends on line` or `differs from the queued version` |
| An empty entry, a number without its slug, or prose after an id | Refused: `Depends on line` |
| An id twice, an id not in the queue, the stage itself, or a cycle | Refused by `scripts/dependency-graph.sh` on the prospective queue: `dependency graph` |

### Other results

| Situation | Exit |
| --- | --- |
| The queue already matches the committed card. Nothing is written | 0 |
| The state file cannot be written. It stays as it was and the journal's outcome is `failed` | 1 |
| Wrong number of arguments, or a malformed stage id | 2 |

## Constraints

- The verb never writes a card, a commit or a frozen test, and starts and stops no agent.
- No change to `scripts/tick.sh`, `scripts/add-stage.sh` or any other frozen test. Card 405 owns `scripts/add-stage.sh`.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/repoint-queued-stage-contract-smoke.sh
- green: bash scripts/phat-controller-smoke.sh
- green: bash scripts/operator-accept-and-role-routes-contract-smoke.sh
- green: bash scripts/enqueue-tick-smoke.sh
- green: bash scripts/card-digest-at-queue-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all five Checks from the checkout root, one at a time. Named cases belong to Check 1.

1. **A queued stage changes what it waits for (P-20261126-3bbf).** `repoint` starts from a stage blocked by a parked one, and the graph inspector then calls it ready. It also takes two ids in card order. `requeued` does it for a stage that has had an attempt. Both check every effect in Deliverable 1. `unchanged` writes nothing.
2. **A started stage is refused.** `started` covers the six other statuses, `started_at` and `worker_pid`. `locked` covers a held lock.
3. **No other card change gets through.** `card` refuses a changed objective, criterion, assertions digest, test file, worker, dispatch line and added text. `provenance` refuses an uncommitted or staged card, a stage with no recorded digest and a queued version that Git does not hold.
4. **The new prerequisites are valid.** `grammar` has one refusal for each refused form in the table. `root` refuses a stage queued without `Depends on`.
5. **Failure and use.** `unsaved` fails the state write, `usage` checks the usage text, exit 2 and an unknown stage, and `guide` finds the instructions where Deliverable 2 puts them.
6. **Existing behaviour.** Checks 2 to 5 stay green.
7. **By reading.** The verifier cites the lines that show the write goes through `state_apply_json` and that the verb writes no card or test, and runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base: only claimed paths changed.

These cases are the whole of criteria 1 to 5. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/repoint-queued-stage-contract-smoke.sh`
- **Assertions digest:** `sha256:c475d649f473408da258ef3b942b8edb03adf6443da98e163c773ef058059fed`
- **Oracle proof:** At `dd62d7bc`, Check 1 exits 1. First failure, `repoint: one: repoint exited 2`: the verb does not exist. The other eleven cases fail for the same reason, `usage` and `guide` on the missing text. Each case drives the real `add-stage.sh` and `phat-controller.sh` in a disposable repository. All twelve pass on a disposable stand-in, on the host and in the Codex sandbox (`ct-stand395.log`). Thirty-eight altered stand-ins, each with one rule removed or one effect changed, turned their named case red (`mutants-395.log`). The logs are author scratch, not committed.
- **Residual risk:** The verb does not say who agreed to the new order. The commit and the journal record it. The digest on the card is compared, and the frozen test file itself is left to the contract gate at verification.
- **Preparation receipt:** Harness card. Seats checked, claims closed over the readers of `depends_on` and `queued_card_sha256`, base red and stand-in green recorded, existing smokes compared between base and stand-in. `scripts/dependency-graph-smoke.sh` exits 1 on the base with five failures, and with the same five on the stand-in, so it is not a Check. Usage recorded by the parent.

## Out of scope

- Giving a first `Depends on` to a stage queued without one, or removing the last. Both also change dispatch and claims fields.
- Any other change to a queued card, and the order of the queue.
- A notice when the new prerequisite makes a pipeline pair serial, which `add-stage.sh` prints at queue time.
- P-20261125-7573, queueing a card that amends earlier frozen tests behind its predecessor. The queue already admits one when the amendment is a deliverable of the card, as on cards 364 and 404.
- The description of `queued_card_sha256` in `schemas/state.yaml.json`, which names only `add-stage.sh` as its writer.
- P-20261222-c241, registering the run's chat when a run is queued. The per-run wake slot is not on this base.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for one verb and one short passage. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. Colours in Checks describe the base; the candidate must exit 0 on all of them. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered test fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3. Subscribers and homes are disposable. No network or live credentials.
