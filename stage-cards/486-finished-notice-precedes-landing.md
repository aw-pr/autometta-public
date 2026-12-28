# Stage card 486: The verifier's finished notice comes before the landing it led to

## Metadata

- **Authored:** 2026-12-28
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/486-finished-notice-precedes-landing
- **Source:** Weekly review, 28 December 2026. Operator, asked whether to approve the fourteen proposals listed by id: "yes approve those 14".
- **Proposal:** P-20261227-05b7
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 485-reaper-keeps-the-pre-rebase-head
- **Scope:** scripts/tick.sh, scripts/lib/lifecycle_events.py, docs/tick-loop.md, scripts/finished-notice-precedes-landing-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), so Astra 6.3 takes one call in the landing path at medium effort. Opus 5.6 judges from the other family that no notice is lost, doubled or able to stop a landing.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 28 December 2026, at 37a40af8; findings folded in

## Surfacing concern

A chat reads notices in the order they were created. Card 447 on 25 December 2026 and card 481 on 27 December 2026 were announced as landed about three minutes before their verifier was announced as finished.

The cause, proved at `c9a50f9c` with the real per-repo fire: `process_repo` runs the heartbeat first and looks at the stage afterwards, and only the heartbeat writes the finished notice, when it retires the registry entry of a process that has gone. A verifier that exits between the two is still alive to the heartbeat and gone to the collector, so the same fire lands the stage. The finished notice waits for the heartbeat of the next fire.

## Objective

By the time a verdict lands, parks or stops a stage, the notice that its verifier finished already exists.

## Inputs (read these in your own context)

- `scripts/finished-notice-precedes-landing-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: `consume_verifier_artefact`, and `process_repo` for the order of a fire.
- `scripts/lib/lifecycle_events.py`: `emit`, `_agent_event` and `main`.
- `scripts/heartbeat.sh`: only the block under `if not alive:`.
- `scripts/lib/reassessment.py`: only `verifier_intake`, which can turn a PASS into a FAIL at collection.
- `docs/tick-loop.md`: the list under "The same hooks deliver routine lifecycle notices".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/tick.sh` and `scripts/lib/lifecycle_events.py`: when the tick collects a verdict, it publishes the `verifier_finished` notice of that verifier, from its entry in `state/active-agents/`, before the verdict is acted on.

| Situation | Finished notices |
| --- | --- |
| The heartbeat saw the verifier alive and the same fire collects its verdict | One, created before `stage_landed`, `stage_awaiting_integration` or `stage_blocked` |
| The heartbeat had already retired the verifier | One, the heartbeat's, as today. It stays as published, even if the collector then turns the PASS into a FAIL |
| A later heartbeat retires a verifier whose notice was published at collection | Still that one, unchanged |
| No notice is published yet and the collector turns a PASS into a FAIL | One, with the result FAIL |
| The registry holds no readable entry for the verifier | None at collection |
| Another role or another stage is still running | None for it |

   The notice has the same identity and fields as the heartbeat's, so that whichever comes second finds the first.
2. `docs/tick-loop.md`: in the bullet on worker and verifier exits, say that a verifier's exit is recorded at collection if that comes first.
3. `scripts/finished-notice-precedes-landing-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- A notice that cannot be written, or a registry entry that cannot be read, never delays, fails or changes a landing.
- The heartbeat still retires the entry and keeps it in `state/recent-agents/`.
- No change to `scripts/heartbeat.sh`, to who is woken, or to any other frozen test.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/finished-notice-precedes-landing-contract-smoke.sh
- green: bash scripts/finished-notice-precedes-landing-contract-smoke.sh controls
- green: bash scripts/verifier-not-judged-contract-smoke.sh
- green: bash scripts/verifier-evidence-per-dispatch-contract-smoke.sh
- green: bash scripts/dead-verifier-exit-is-recorded-contract-smoke.sh
- green: bash scripts/pause-accounting-contract-smoke.sh
- green: bash scripts/fixer-role-contract-smoke.sh
- green: bash scripts/loop-notices-contract-smoke.sh
- green: bash scripts/catch-up-collapse-contract-smoke.sh
- green: bash scripts/requeue-finish-contract-smoke.sh
- green: bash scripts/action-wake-policy-contract-smoke.sh
- green: bash scripts/session-start-escalations-smoke.sh
- green: bash scripts/landing-correctness-contract-smoke.sh
- green: bash scripts/reassessment-landing-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The verdict is announced first (P-20261227-05b7).** `landed`, `awaiting` and `failed`: one fire collects the verdict, and a chat reads the finished notice and then the notice it led to. `neighbour`: the same where the verdict is collected by the scan of every stage in progress.
2. **Once, and the right one.** In the same cases the notice names this verifier, its result and its report, and two more fires neither add nor change a finished notice. `not_judged`: the result is the verdict the tick acted on. `published_before`: a PASS the heartbeat had already published stays, and gets no second notice. `exited_before` and `no_entry`: the first half of the second row, and the fifth. `neighbour`: the running worker is not reported finished.
3. **A landing never waits on a notice.** `notice_fails`: a broken registry entry, then a notice folder that cannot be written, and the stage lands both times.
4. **By reading.** The verifier cites the lines that show the notice's identity is the one the heartbeat uses, and compares the bullet in `docs/tick-loop.md` with the table.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD` and `git status --short --untracked-files=all`. Outside `state/`, only the Scope paths changed.

This list is the whole of the criteria. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/finished-notice-precedes-landing-contract-smoke.sh`
- **Assertions digest:** `sha256:aa5f17dc859943e9560e4681349c1ec595034fe03b2bd88bd9690e0881f6b052`
- **Oracle proof:** At `c9a50f9c` Check 1 exits 1. First failure, `landed: the notices after the fire that collected the verdict: got [stage_landed], want [verifier_finished stage_landed]`; `awaiting`, `failed`, `not_judged` and `neighbour` fail at the same assertion. `exited_before`, `published_before`, `no_entry` and `notice_fails` are controls and pass on the base. All nine pass on a disposable stand-in of eight lines. Nine changes to it (published before the report is settled, published after the landing, published for every entry, another identity, an invented notice, a landing that needs the entry, a landing that needs the folder, an entry removed at collection, a published notice rewritten) each turned the cases for their rule red. Author scratch, not committed.
- **Residual risk:** The test stops the verifier inside `warn_if_vendor_stale`, which the fire calls between its heartbeat and its look at the stage. A card that moves that call has to move the hook.
- **Neighbours left out:** 91 smokes that run the tick or read its notices, those in the Checks among them, were run on a stand-in for this card and card 485 together, and each exits 0. The ones not listed stay out for length: `scripts/ready-siblings-landing-contract-smoke.sh` alone took 265 seconds.
- **Preparation receipt:** Harness card. The cause was traced to the gap between the heartbeat and collection, and seen in the live records of cards 447 and 481. Base red, stand-in, mutants and regression rehearsal done. Usage recorded by the parent.

## Out of scope

- The worker's finished notice, which can follow the verifier's started notice for the same reason.
- An existing fault: when the heartbeat retires the verifier before a PASS is turned into a FAIL, its notice says PASS.
- Panel members, which register under their own process IDs and are retired by the heartbeat as today.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 60 minutes
- **Spend basis:** 4.5M cache-inclusive tokens per worker/verifier pair. Comparable: 449-operator-hold-is-announced, a new notice in the same two files, measured 4,558,077 tokens. First attempt and up to nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the run worktree, and repeat the same call while it exits 3. Keep FILE outside the deliverables, under `state/`. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit and the printed result line for each. A Check that times out on a busy host is run again alone, and both runs are recorded. Leave the change uncommitted. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash, Git, jq, yq and Python 3. Agents are sleeping stand-ins that the test starts and stops itself. Everything runs offline. No Check reads the process table or opens a socket.
